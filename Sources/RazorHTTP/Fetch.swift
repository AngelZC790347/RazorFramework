import Foundation
import NIOCore

#if canImport(FoundationNetworking)
    import FoundationNetworking
#endif

/// A small `fetch`-style HTTP client built on `URLSession`.
///
/// Mirrors Bun/WHATWG `fetch` ergonomics (`Fetch.get`, `Fetch.post`,
/// `Fetch.json`, `Options`) and returns the shared `Response` type.
public enum Fetch {

    /// HTTP methods supported by `Fetch`.
    public enum Method: String, Sendable {
        case get = "GET"
        case post = "POST"
        case put = "PUT"
        case patch = "PATCH"
        case delete = "DELETE"
        case head = "HEAD"
        case options = "OPTIONS"
    }

    /// Options for a request.
    public struct Options: Sendable {
        public var method: Method
        public var headers: [String: String]
        public var body: Data?
        public var timeout: TimeInterval

        public init(
            method: Method = .get,
            headers: [String: String] = [:],
            body: Data? = nil,
            timeout: TimeInterval = 30
        ) {
            self.method = method
            self.headers = headers
            self.body = body
            self.timeout = timeout
        }
    }

    /// Errors thrown by `Fetch`.
    public enum Error: Swift.Error, Sendable {
        case invalidURL(String)
        case invalidResponse
    }

    // MARK: - Core request

    /// Performs an HTTP request to `urlString`.
    public static func request(
        _ urlString: String,
        options: Options = Options()
    ) async throws -> Response {
        guard let url = URL(string: urlString) else {
            throw Error.invalidURL(urlString)
        }
        return try await request(url, options: options)
    }

    /// Performs an HTTP request to `url`.
    public static func request(
        _ url: URL,
        options: Options = Options()
    ) async throws -> Response {
        var urlRequest = URLRequest(url: url, timeoutInterval: options.timeout)
        urlRequest.httpMethod = options.method.rawValue
        urlRequest.httpBody = options.body
        for (name, value) in options.headers {
            urlRequest.setValue(value, forHTTPHeaderField: name)
        }

        let (data, urlResponse) = try await URLSession.shared.data(for: urlRequest)
        guard let httpResponse = urlResponse as? HTTPURLResponse else {
            throw Error.invalidResponse
        }

        var headers = HTTPHeaders()
        for (name, value) in httpResponse.allHeaderFields {
            headers.add(
                name: String(describing: name),
                value: String(describing: value)
            )
        }

        var body = ByteBufferAllocator().buffer(capacity: data.count)
        body.writeBytes(data)

        return Response(
            status: httpResponse.statusCode,
            headers: headers,
            body: body,
            url: httpResponse.url
        )
    }

    // MARK: - Method helpers

    public static func get(
        _ url: String,
        headers: [String: String] = [:]
    ) async throws -> Response {
        try await request(
            url,
            options: Options(method: .get, headers: headers)
        )
    }

    public static func post(
        _ url: String,
        body: Data? = nil,
        headers: [String: String] = [:]
    ) async throws -> Response {
        try await request(
            url,
            options: Options(method: .post, headers: headers, body: body)
        )
    }

    public static func put(
        _ url: String,
        body: Data? = nil,
        headers: [String: String] = [:]
    ) async throws -> Response {
        try await request(
            url,
            options: Options(method: .put, headers: headers, body: body)
        )
    }

    public static func patch(
        _ url: String,
        body: Data? = nil,
        headers: [String: String] = [:]
    ) async throws -> Response {
        try await request(
            url,
            options: Options(method: .patch, headers: headers, body: body)
        )
    }

    public static func delete(
        _ url: String,
        headers: [String: String] = [:]
    ) async throws -> Response {
        try await request(
            url,
            options: Options(method: .delete, headers: headers)
        )
    }

    public static func head(
        _ url: String,
        headers: [String: String] = [:]
    ) async throws -> Response {
        try await request(
            url,
            options: Options(method: .head, headers: headers)
        )
    }

    public static func options(
        _ url: String,
        headers: [String: String] = [:]
    ) async throws -> Response {
        try await request(
            url,
            options: Options(method: .options, headers: headers)
        )
    }

    /// Sends `value` encoded as JSON.
    public static func json<T: Encodable>(
        _ url: String,
        method: Method = .post,
        value: T,
        headers: [String: String] = [:]
    ) async throws -> Response {
        var headers = headers
        let hasContentType = headers.keys.contains {
            $0.caseInsensitiveCompare("content-type") == .orderedSame
        }
        if !hasContentType {
            headers["Content-Type"] = "application/json"
        }
        let body = try JSONEncoder().encode(value)
        return try await request(
            url,
            options: Options(method: method, headers: headers, body: body)
        )
    }
}
