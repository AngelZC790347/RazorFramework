import Foundation
import NIOCore
import NIOHTTP1
import Testing

@testable import RazorHTTP

// MARK: - Initialization

@Suite("Request Initialization")
struct RequestInitializationTests {
    @Test("Initializes from individual components")
    func initialization() {
        let request = Request(method: .GET, uri: "/users")
        #expect(request.method == .GET)
        #expect(request.uri == "/users")
        #expect(request.path == "/users")
        #expect(request.bodyData.isEmpty)
        #expect(!request.isSecure)
    }
    @Test("Initializes from HTTPRequestHead")
    func initializationFromHead() {
        let head = HTTPRequestHead(
            version: .http2,
            method: .POST,
            uri: "/users",
            headers: NIOHTTP1.HTTPHeaders()
        )
        let request = Request(head: head)
        #expect(request.method == .POST)
        #expect(request.path == "/users")
    }

}

// MARK: - URL

@Suite("Request URL")
struct RequestURLTests {

    @Test("Builds URL using Host and forwarded scheme")
    func url() {
        var headers = RazorHTTP.HTTPHeaders()
        headers.add(name: "Host", value: "example.com:8080")
        headers.add(name: "X-Forwarded-Proto", value: "https")
        let request = Request(method: .GET, uri: "/users", headers: headers)
        #expect(request.url == "https://example.com:8080/users")
        #expect(request.scheme == "https")
        #expect(request.isSecure)
        #expect(request.host == "example.com:8080")
        #expect(request.hostname == "example.com")
    }
    @Test("Uses localhost when Host is missing")
    func missingHost() {
        let request = Request(method: .GET, uri: "/")
        #expect(request.url == "http://localhost/")
        #expect(request.hostname == nil)
    }
    @Test("Extracts IPv6 hostname")
    func ipv6Hostname() {
        var headers = RazorHTTP.HTTPHeaders()
        headers.add(name: "Host", value: "[::1]:8080")
        let request = Request(method: .GET, uri: "/", headers: headers)
        #expect(request.hostname == "[::1]")
    }

}

// MARK: - URI and Routing

@Suite("Request Routing")
struct RequestRoutingTests {

    @Test("Parses path and query parameters")
    func queryParsing() {
        let request = Request(
            method: .GET,
            uri: "/users?page=2&name=John+Doe#section"
        )
        #expect(request.path == "/users")
        #expect(request.queryString == "page=2&name=John+Doe")
        #expect(request.query["page"] == "2")
        #expect(request.query["name"] == "John Doe")
    }
    @Test("Keeps first occurrence of duplicate query parameters")
    func duplicateQuery() {
        let request = Request(method: .GET, uri: "/?id=1&id=2")
        #expect(request.query["id"] == "1")
    }
    @Test("Exposes typed query parameters")
    func typedQueryParameters() {
        let request = Request(
            method: .GET,
            uri: "/?tag=swift&tag=server&name=John+Doe"
        )
        #expect(request.queryParameters["tag"] == ["swift", "server"])
        #expect(request.queryParameters.first(name: "name") == "John Doe")
        #expect(request.query["tag"] == "swift")
    }
    @Test("Stores path parameters")
    func pathParameters() {
        let request = Request(
            method: .GET,
            uri: "/users/42",
            params: ["id": "42"]
        )
        #expect(request.params["id"] == "42")
        #expect(request.params.count == 1)
    }
    @Test("Route parameters take precedence over query parameters")
    func parameterPrecedence() {
        let request = Request(
            method: .GET,
            uri: "/users?id=10",
            params: ["id": "42"]
        )
        #expect(request.param("id") == "42")
        #expect(request.queryValue("id") == "10")
        #expect(request.param("missing") == nil)
    }

}

// MARK: - Cookies

@Suite("Request Cookies")
struct RequestCookieTests {

    @Test("Parses and decodes cookies")
    func cookies() {
        var headers = RazorHTTP.HTTPHeaders()
        headers.add(
            name: "Cookie",
            value: "session=abc123; name=John%20Doe"
        )
        let request = Request(method: .GET, uri: "/", headers: headers)
        #expect(request.cookie("session") == "abc123")
        #expect(request.cookie("name") == "John Doe")
        #expect(request.cookie("missing") == nil)
    }
    @Test("Keeps first occurrence of duplicate cookies")
    func duplicateCookies() {
        var headers = RazorHTTP.HTTPHeaders()
        headers.add(name: "Cookie", value: "session=first; session=second")
        let request = Request(method: .GET, uri: "/", headers: headers)
        #expect(request.cookie("session") == "first")
    }

}

// MARK: - Headers

@Suite("Request Headers")
struct RequestHeaderTests {

    @Test("Reads headers case-insensitively")
    func headers() {
        var headers = RazorHTTP.HTTPHeaders()
        headers.add(name: "Content-Type", value: "application/json")
        headers.add(name: "Content-Length", value: "128")
        headers.add(name: "User-Agent", value: "RazorClient/1.0")
        headers.add(name: "Authorization", value: "Bearer token")
        let request = Request(method: .GET, uri: "/", headers: headers)
        #expect(request.header("CONTENT-TYPE") == "application/json")
        #expect(request.get("content-type") == "application/json")
        #expect(request.contentType == "application/json")
        #expect(request.contentLength == 128)
        #expect(request.userAgent == "RazorClient/1.0")
        #expect(request.authorization == "Bearer token")
    }
    @Test("Detects XMLHttpRequest")
    func xhr() {
        var headers = RazorHTTP.HTTPHeaders()
        headers.add(name: "X-Requested-With", value: "XMLHttpRequest")
        let request = Request(method: .GET, uri: "/", headers: headers)
        #expect(request.isXHR)
    }

}

// MARK: - Content Negotiation

@Suite("Request Content Negotiation")
struct RequestContentNegotiationTests {

    @Test("Matches JSON and structured JSON content types")
    func jsonContentType() {
        var headers = RazorHTTP.HTTPHeaders()
        headers.add(name: "Content-Type", value: "application/problem+json")
        let request = Request(method: .POST, uri: "/", headers: headers)
        #expect(request.is("json"))
    }
    @Test("Matches MIME aliases")
    func mimeAliases() {
        var headers = RazorHTTP.HTTPHeaders()
        headers.add(
            name: "Content-Type",
            value: "application/x-www-form-urlencoded"
        )
        let request = Request(method: .POST, uri: "/", headers: headers)
        #expect(request.is("form"))
        #expect(request.is("urlencoded"))
        #expect(!request.is("json"))
    }
    @Test("Negotiates Accept header using quality values")
    func accepts() {
        var headers = RazorHTTP.HTTPHeaders()
        headers.add(
            name: "Accept",
            value: "application/json;q=0.5, text/html;q=1.0"
        )
        let request = Request(method: .GET, uri: "/", headers: headers)
        #expect(request.accepts("json", "html") == "html")
    }
    @Test("Supports wildcard media ranges")
    func wildcard() {
        var headers = RazorHTTP.HTTPHeaders()
        headers.add(name: "Accept", value: "text/*")
        let request = Request(method: .GET, uri: "/", headers: headers)
        #expect(request.accepts("html", "json") == "html")
    }
    @Test("Returns first type when Accept is missing")
    func missingAccept() {
        let request = Request(method: .GET, uri: "/")
        #expect(request.accepts("json", "html") == "json")
    }

}

// MARK: - Body

@Suite("Request Body")
struct RequestBodyTests {

    @Test("Reads body as Data and UTF-8 text")
    func text() throws {
        var body = ByteBuffer()
        body.writeString("Hello, World!")
        let request = Request(method: .POST, uri: "/", body: body)
        #expect(request.bodyData == Data("Hello, World!".utf8))
        #expect(try request.text() == "Hello, World!")
    }
    @Test("Throws on invalid UTF-8")
    func invalidEncoding() {
        var body = ByteBuffer()
        body.writeBytes([0xFF, 0xFE])
        let request = Request(method: .POST, uri: "/", body: body)
        #expect(throws: Request.Error.self) {
            try request.text()
        }
    }
    @Test("Decodes JSON into Decodable types")
    func json() throws {
        struct User: Decodable {
            let id: Int
            let name: String
        }
        var body = ByteBuffer()
        body.writeString(#"{"id":1,"name":"Angel"}"#)
        let request = Request(method: .POST, uri: "/", body: body)
        let user = try request.json(User.self)
        #expect(user.id == 1)
        #expect(user.name == "Angel")
    }
    @Test("Throws on invalid JSON")
    func invalidJSON() {
        var body = ByteBuffer()
        body.writeString("{invalid}")
        let request = Request(method: .POST, uri: "/", body: body)
        #expect(throws: DecodingError.self) {
            try request.json([String: String].self)
        }
    }
    @Test("Reads JSON object")
    func jsonObject() throws {
        var body = ByteBuffer()
        body.writeString(#"{"name":"Angel"}"#)
        let request = Request(method: .POST, uri: "/", body: body)
        let object = try request.jsonObject()
        #expect(object["name"] as? String == "Angel")
    }
    @Test("Rejects JSON arrays as objects")
    func invalidJSONObject() {
        var body = ByteBuffer()
        body.writeString("[1, 2, 3]")
        let request = Request(method: .POST, uri: "/", body: body)
        #expect(throws: Request.Error.invalidJSONObject) {
            try request.jsonObject()
        }
    }
    @Test("Parses URL-encoded form data")
    func form() throws {
        var body = ByteBuffer()
        body.writeString("name=John+Doe&age=30")
        let request = Request(method: .POST, uri: "/", body: body)
        let form = try request.form()
        #expect(form["name"] == "John Doe")
        #expect(form["age"] == "30")
    }
}
