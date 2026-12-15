import Foundation
import NIOCore
import NIOHTTP1

/// An HTTP response.
///
/// The API blends the Bun/WHATWG `Response` shape (`status`, `headers`, `ok`,
/// `text()`, `json()`) with NestJS/Express helpers (`header(_:)`, `get(_:)`,
/// `contentType`, `contentLength`). The same value type is returned by `Fetch`
/// and can be built by handlers to send back to a client.
public struct Response: Sendable, Equatable {

    /// Errors thrown while reading the response body.
    public enum Error: Swift.Error {
        case invalidBodyEncoding
        case invalidJSONObject
    }

    // MARK: - Status

    /// HTTP status code, e.g. `200` or `404`.
    public let status: Int

    /// HTTP version of the response.
    public let version: HTTPVersion

    /// URL the response came from, when known (populated by `Fetch`).
    public let url: URL?

    // MARK: - Headers

    /// Response headers (case-insensitive lookups).
    public let headers: HTTPHeaders

    // MARK: - Body

    /// Raw body bytes.
    public let body: ByteBuffer

    // MARK: - Initializers

    /// Creates a response from its individual parts.
    public init(
        status: Int = 200,
        headers: HTTPHeaders = HTTPHeaders(),
        body: ByteBuffer = ByteBuffer(),
        version: HTTPVersion = .http1_1,
        url: URL? = nil
    ) {
        self.status = status
        self.headers = headers
        self.body = body
        self.version = version
        self.url = url
    }

    /// Creates a response from a NIO `HTTPResponseStatus`.
    ///
    /// This initializer belongs to the NIO bridge and is not part of the
    /// framework's public API.
    package init(
        status: HTTPResponseStatus,
        headers: HTTPHeaders = HTTPHeaders(),
        body: ByteBuffer = ByteBuffer(),
        version: HTTPVersion = .http1_1,
        url: URL? = nil
    ) {
        self.init(
            status: Int(status.code),
            headers: headers,
            body: body,
            version: version,
            url: url
        )
    }

    /// Creates a response from NIO's `HTTPResponseHead` plus the body.
    ///
    /// This initializer belongs to the NIO bridge and is not part of the
    /// framework's public API.
    package init(
        head: HTTPResponseHead,
        body: ByteBuffer = ByteBuffer(),
        url: URL? = nil
    ) {
        self.init(
            status: Int(head.status.code),
            headers: HTTPHeaders(head.headers),
            body: body,
            version: head.version,
            url: url
        )
    }

    // MARK: - Status helpers

    /// `true` for 2xx status codes.
    public var isOk: Bool {
        (200..<300).contains(status)
    }

    /// Web-standard alias of `isOk`.
    public var ok: Bool {
        isOk
    }

    /// `true` for 3xx status codes.
    public var isRedirect: Bool {
        (300..<400).contains(status)
    }

    /// Standard reason phrase for `status`.
    public var statusText: String {
        httpStatus.reasonPhrase
    }

    /// NIO status value corresponding to `status`.
    ///
    /// This property belongs to the NIO bridge and is not part of the
    /// framework's public API.
    package var httpStatus: HTTPResponseStatus {
        HTTPResponseStatus(statusCode: status)
    }

    /// NIO head representation of this response.
    ///
    /// This property belongs to the NIO bridge and is not part of the
    /// framework's public API.
    package var head: HTTPResponseHead {
        HTTPResponseHead(version: version, status: httpStatus, headers: headers.nioHeaders)
    }

    // MARK: - Headers (NestJS-style helpers)

    /// Returns the first value of a header, or `nil` when absent.
    public func header(_ name: String) -> String? {
        headers.first(name: name)
    }

    /// Alias of `header(_:)`, matching Express/NestJS `res.get(name)`.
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

    /// Value of the `Location` header.
    public var location: String? {
        header("location")
    }

    // MARK: - Body (Bun/WHATWG-style)

    /// Raw body as `Data`.
    public var bodyData: Data {
        Data(body.readableBytesView)
    }

    /// Alias of `bodyData`, matching the fetch response API.
    public var data: Data {
        bodyData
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

    // MARK: - Convenience constructors

    /// Creates a plain-text response.
    public static func text(
        _ text: String,
        status: Int = 200,
        headers: HTTPHeaders = HTTPHeaders()
    ) -> Response {
        make(
            status: status,
            headers: headers,
            contentType: "text/plain; charset=utf-8",
            data: Data(text.utf8)
        )
    }

    /// Creates an HTML response.
    public static func html(
        _ html: String,
        status: Int = 200,
        headers: HTTPHeaders = HTTPHeaders()
    ) -> Response {
        make(
            status: status,
            headers: headers,
            contentType: "text/html; charset=utf-8",
            data: Data(html.utf8)
        )
    }

    /// Creates a JSON response from an `Encodable` value.
    public static func json<T: Encodable>(
        _ value: T,
        status: Int = 200,
        headers: HTTPHeaders = HTTPHeaders()
    ) throws -> Response {
        let data = try JSONEncoder().encode(value)
        return make(
            status: status,
            headers: headers,
            contentType: "application/json; charset=utf-8",
            data: data
        )
    }

    /// Creates a JSON response from a dictionary.
    public static func jsonObject(
        _ value: [String: Any],
        status: Int = 200,
        headers: HTTPHeaders = HTTPHeaders()
    ) throws -> Response {
        let data = try JSONSerialization.data(withJSONObject: value, options: [.fragmentsAllowed])
        return make(
            status: status,
            headers: headers,
            contentType: "application/json; charset=utf-8",
            data: data
        )
    }

    /// Creates a redirect response.
    public static func redirect(
        to location: String,
        status: Int = 302,
        headers: HTTPHeaders = HTTPHeaders()
    ) -> Response {
        var headers = headers
        headers.replaceOrAdd(name: "location", value: location)
        return make(status: status, headers: headers, contentType: nil, data: Data())
    }

    /// Creates an empty response.
    public static func empty(
        status: Int = 204,
        headers: HTTPHeaders = HTTPHeaders()
    ) -> Response {
        make(status: status, headers: headers, contentType: nil, data: Data())
    }

    /// Creates a `204 No Content` response.
    public static func noContent(
        headers: HTTPHeaders = HTTPHeaders()
    ) -> Response {
        empty(status: 204, headers: headers)
    }

    // MARK: - Private helpers

    private static func make(
        status: Int,
        headers: HTTPHeaders,
        contentType: String?,
        data: Data
    ) -> Response {
        var headers = headers
        if let contentType, !headers.contains(name: "content-type") {
            headers.add(name: "content-type", value: contentType)
        }
        if !headers.contains(name: "content-length"), status != 204, status != 304 {
            headers.add(name: "content-length", value: String(data.count))
        }
        return Response(
            status: status,
            headers: headers,
            body: makeBuffer(data)
        )
    }

    private static func makeBuffer(_ data: Data) -> ByteBuffer {
        var buffer = ByteBufferAllocator().buffer(capacity: data.count)
        buffer.writeBytes(data)
        return buffer
    }
}
