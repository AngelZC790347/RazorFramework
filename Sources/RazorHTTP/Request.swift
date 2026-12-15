import Foundation
import NIOCore
import NIOHTTP1

/// An HTTP request received by the server.
///
/// The API blends the web-standard `Request` shape used by Bun/WHATWG
/// (`method`, `url`, `headers`, `text()`, `json()`) with routing and
/// connection conveniences similar to NestJS/Express (`params`, `query`,
/// `cookies`, `header(_:)`, `ip`, `hostname`, `scheme`, `is(_:)`).
public struct Request: Sendable {
    /// Errors thrown while reading the request body.
    public enum Error: Swift.Error {
        case invalidBodyEncoding
        case invalidJSONObject
    }

    // MARK: - Request line

    /// HTTP method of the request.
    public let method: HTTPMethod

    /// Raw request target, e.g. `/users/1?page=2`.
    public let uri: String

    /// Path portion of the request target, without the query string.
    public let path: String

    // MARK: - Headers

    /// Request headers (case-insensitive lookups).
    public let headers: HTTPHeaders

    // MARK: - Routing

    /// Route parameters extracted by the router, e.g. `id` for `/users/:id`.
    public var params: [String: String]

    /// Parsed query string parameters (first value wins).
    public let query: [String: String]

    /// Raw query string without the leading `?`.
    public let queryString: String

    /// Parsed cookies from the `Cookie` header.
    public let cookies: [String: String]

    // MARK: - Body

    /// Raw body bytes.
    public let body: ByteBuffer

    // MARK: - Connection

    /// Address of the connected peer, when known.
    public let remoteAddress: SocketAddress?

    // MARK: - Initializers

    /// Creates a request from NIO's `HTTPRequestHead` plus the aggregated body.
    ///
    /// This initializer belongs to the NIO bridge and is not part of the
    /// framework's public API.
    package init(
        head: HTTPRequestHead,
        body: ByteBuffer = ByteBuffer(),
        params: [String: String] = [:],
        remoteAddress: SocketAddress? = nil
    ) {
        self.init(
            method: HTTPMethod(head.method),
            uri: head.uri,
            headers: HTTPHeaders(head.headers),
            body: body,
            params: params,
            remoteAddress: remoteAddress
        )
    }

    /// Creates a request from its individual parts.
    public init(
        method: HTTPMethod,
        uri: String,
        headers: HTTPHeaders = HTTPHeaders(),
        body: ByteBuffer = ByteBuffer(),
        params: [String: String] = [:],
        remoteAddress: SocketAddress? = nil
    ) {
        self.method = method
        self.uri = uri
        self.headers = headers
        self.body = body
        self.params = params
        self.remoteAddress = remoteAddress

        let target = Self.splitTarget(uri)
        self.path = target.path
        self.queryString = target.query
        self.query = Self.parseQuery(target.query)
        self.cookies = Self.parseCookies(headers)
    }

    // MARK: - URL and connection info

    /// Full URL of the request built from the scheme and the `Host` header.
    public var url: String {
        "\(scheme)://\(host ?? "localhost")\(uri)"
    }

    /// Application protocol, either `http` or `https`.
    ///
    /// Honors the first value of `X-Forwarded-Proto` when present.
    public var scheme: String {
        let forwarded = header("x-forwarded-proto")?
            .split(separator: ",").first?
            .trimmingCharacters(in: .whitespaces)
        if let forwarded, !forwarded.isEmpty {
            return forwarded.lowercased()
        }
        return "http"
    }

    /// `true` when the request was made over HTTPS.
    public var isSecure: Bool {
        scheme == "https"
    }

    /// Value of the `Host` header, including the port when present.
    public var host: String? {
        header("host")?.trimmingCharacters(in: .whitespaces)
    }

    /// Host name without the port.
    public var hostname: String? {
        guard let host, !host.isEmpty else { return nil }
        if host.hasPrefix("[") {
            // IPv6 literal, e.g. `[::1]:3000`.
            guard let end = host.firstIndex(of: "]") else { return host }
            return String(host[host.startIndex...end])
        }
        return host.split(separator: ":", maxSplits: 1, omittingEmptySubsequences: false)
            .first
            .map(String.init)
    }

    /// Client IP addresses, preferring `X-Forwarded-For` when present.
    public var ips: [String] {
        let forwarded = headers["x-forwarded-for"]
            .flatMap { $0.split(separator: ",") }
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
        if !forwarded.isEmpty {
            return forwarded
        }
        if let address = remoteAddress?.ipAddress {
            return [address]
        }
        return []
    }

    // swiftlint:disable identifier_name
    /// Client IP address, preferring `X-Forwarded-For` when present.
    public var ip: String? {
        ips.first
    }
    // swiftlint:enable identifier_name

    // MARK: - Headers (NestJS-style helpers)

    /// Returns the first value of a header, or `nil` when absent.
    public func header(_ name: String) -> String? {
        headers.first(name: name)
    }

    /// Alias of `header(_:)`, matching Express/NestJS `req.get(name)`.
    public func get(_ name: String) -> String? {
        header(name)
    }

    /// Value of the `Content-Type` header.
    public var contentType: String? {
        header("content-type")
    }

    /// Value of the `Content-Length` header parsed as an integer.
    public var contentLength: Int? {
        header("content-length").flatMap(Int.init)
    }

    /// Value of the `User-Agent` header.
    public var userAgent: String? {
        header("user-agent")
    }

    /// Value of the `Authorization` header.
    public var authorization: String? {
        header("authorization")
    }

    /// `true` when the request was sent with `X-Requested-With: XMLHttpRequest`.
    public var isXHR: Bool {
        header("x-requested-with")?.lowercased() == "xmlhttprequest"
    }

    /// Checks the `Content-Type` against a MIME type or a short alias such as
    /// `json`, `text`, `html`, `form`, `urlencoded` or `multipart`.
    public func `is`(_ type: String) -> Bool {
        guard let contentType else { return false }
        let mime =
            contentType
            .split(separator: ";").first
            .map { $0.trimmingCharacters(in: .whitespaces).lowercased() } ?? ""
        let wanted = Self.mediaType(type)

        switch type.lowercased() {
        case "json":
            return mime == "application/json" || mime.hasSuffix("+json")
        case "text":
            return mime.hasPrefix("text/")
        default:
            return mime == wanted
        }
    }

    /// Returns the first supplied type accepted by the client's `Accept`
    /// header, or `nil` when none match.
    public func accepts(_ types: String...) -> String? {
        guard !types.isEmpty else { return nil }
        guard let accept = header("accept")?.lowercased(), !accept.isEmpty else {
            return types.first
        }

        let ranges = accept.split(separator: ",").map { entry -> (range: String, quality: Double) in
            let parts =
                entry
                .split(separator: ";")
                .map { $0.trimmingCharacters(in: .whitespaces) }
            let range = parts.first ?? ""
            var quality = 1.0
            for param in parts.dropFirst() where param.hasPrefix("q=") {
                quality = Double(param.dropFirst(2)) ?? 0
            }
            return (String(range), quality)
        }
        .filter { $0.quality > 0 }
        .sorted { $0.quality > $1.quality }

        for entry in ranges {
            for type in types where Self.mediaRange(entry.range, matches: Self.mediaType(type)) {
                return type
            }
        }
        return nil
    }

    // MARK: - Routing and query helpers

    /// Looks up a route parameter, falling back to a query parameter.
    public func param(_ name: String) -> String? {
        params[name] ?? query[name]
    }

    /// Returns a cookie value by name.
    public func cookie(_ name: String) -> String? {
        cookies[name]
    }

    /// Returns a query parameter value by name.
    public func queryValue(_ name: String) -> String? {
        query[name]
    }

    // MARK: - Body (Bun/WHATWG-style)

    /// Raw body as `Data`.
    public var bodyData: Data {
        Data(body.readableBytesView)
    }

    /// Body decoded as UTF-8 text.
    public func text() throws -> String {
        guard let string = String(data: bodyData, encoding: .utf8) else {
            throw Error.invalidBodyEncoding
        }
        return string
    }

    /// Body decoded as JSON.
    public func json<T: Decodable>(_ type: T.Type) throws -> T {
        try JSONDecoder().decode(type, from: bodyData)
    }

    /// Body decoded as a JSON object.
    public func jsonObject() throws -> [String: Any] {
        let object = try JSONSerialization.jsonObject(with: bodyData, options: [.fragmentsAllowed])
        guard let dictionary = object as? [String: Any] else {
            throw Error.invalidJSONObject
        }
        return dictionary
    }

    /// Body parsed as `application/x-www-form-urlencoded`.
    public func form() throws -> [String: String] {
        Self.parseQuery(try text())
    }

}

extension Request {
    // MARK: - Private parsing helpers

    private static func splitTarget(_ uri: String) -> (path: String, query: String) {
        let withoutFragment =
            uri
            .split(separator: "#", maxSplits: 1, omittingEmptySubsequences: false)
            .first
            .map(String.init) ?? uri
        guard let question = withoutFragment.firstIndex(of: "?") else {
            return (withoutFragment, "")
        }
        return (
            String(withoutFragment[..<question]),
            String(withoutFragment[withoutFragment.index(after: question)...])
        )
    }

    private static func parseQuery(_ query: String) -> [String: String] {
        guard !query.isEmpty else { return [:] }
        var result: [String: String] = [:]
        for pair in query.split(separator: "&", omittingEmptySubsequences: true) {
            let parts = pair.split(separator: "=", maxSplits: 1, omittingEmptySubsequences: false)
            let key = decodeComponent(String(parts[0]))
            let value = parts.count > 1 ? decodeComponent(String(parts[1])) : ""
            guard !key.isEmpty, result[key] == nil else { continue }
            result[key] = value
        }
        return result
    }

    private static func decodeComponent(_ value: String) -> String {
        let spaced = value.replacingOccurrences(of: "+", with: " ")
        return spaced.removingPercentEncoding ?? spaced
    }

    private static func parseCookies(_ headers: HTTPHeaders) -> [String: String] {
        var result: [String: String] = [:]
        for header in headers["cookie"] {
            for pair in header.split(separator: ";", omittingEmptySubsequences: true) {
                let parts = pair.split(
                    separator: "=", maxSplits: 1, omittingEmptySubsequences: false)
                let name = parts[0].trimmingCharacters(in: .whitespaces)
                guard !name.isEmpty, result[name] == nil else { continue }
                let value =
                    parts.count > 1
                    ? parts[1].trimmingCharacters(in: .whitespaces)
                    : ""
                result[name] = value.removingPercentEncoding ?? value
            }
        }
        return result
    }

    private static func mediaType(_ type: String) -> String {
        switch type.lowercased() {
        case "json": return "application/json"
        case "html": return "text/html"
        case "text": return "text/plain"
        case "form", "urlencoded": return "application/x-www-form-urlencoded"
        case "multipart": return "multipart/form-data"
        default: return type.lowercased()
        }
    }

    private static func mediaRange(_ range: String, matches mediaType: String) -> Bool {
        if range == "*/*" {
            return true
        }
        if range.hasSuffix("/*") {
            return mediaType.hasPrefix(String(range.dropLast()))
        }
        return range == mediaType
    }
}
