import Foundation
import NIOCore
import NIOHTTP1
import Testing

@testable import RazorHTTP

// MARK: - Initialization

@Suite("Response Initialization")
struct ResponseInitializationTests {

    @Test("Initializes with default values")
    func initialization() {
        let response = Response()
        #expect(response.status == 200)
        #expect(response.isOk)
        #expect(response.version == .http1_1)
        #expect(response.headers.isEmpty)
        #expect(response.bodyData.isEmpty)
        #expect(response.url == nil)
    }
    @Test("Initializes from HTTPResponseHead")
    func initializationFromHead() {
        var headers = NIOHTTP1.HTTPHeaders()
        headers.add(name: "X-Custom", value: "value")
        let head = HTTPResponseHead(
            version: .http2,
            status: .created,
            headers: headers
        )
        let response = Response(head: head)
        #expect(response.status == 201)
        #expect(response.version == .http2)
        #expect(response.header("X-Custom") == "value")
    }
    @Test("Initializes from HTTPResponseStatus")
    func initializationFromStatus() {
        let response = Response(status: .notFound)
        #expect(response.status == 404)
        #expect(response.httpStatus == .notFound)
    }

}

// MARK: - Status

@Suite("Response Status")
struct ResponseStatusTests {

    @Test("Reports success for 2xx codes")
    func success() {
        #expect(Response(status: 200).isOk)
        #expect(Response(status: 200).ok)
        #expect(Response(status: 204).isOk)
        #expect(Response(status: 299).isOk)
        #expect(!Response(status: 199).isOk)
        #expect(!Response(status: 300).isOk)
        #expect(!Response(status: 404).isOk)
    }
    @Test("Reports redirects for 3xx codes")
    func redirects() {
        #expect(Response(status: 301).isRedirect)
        #expect(Response(status: 302).isRedirect)
        #expect(!Response(status: 200).isRedirect)
        #expect(!Response(status: 404).isRedirect)
    }
    @Test("Exposes standard status text")
    func statusText() {
        #expect(Response(status: 200).statusText == "OK")
        #expect(Response(status: 201).statusText == "Created")
        #expect(Response(status: 404).statusText == "Not Found")
    }
    @Test("Builds a NIO head preserving version and headers")
    func nioHead() {
        var headers = RazorHTTP.HTTPHeaders()
        headers.add(name: "Content-Type", value: "text/plain")
        let response = Response(
            status: 202,
            headers: headers,
            version: .http1_1
        )
        let head = response.head
        #expect(head.status == .accepted)
        #expect(head.version == .http1_1)
        #expect(head.headers.first(name: "content-type") == "text/plain")
    }

}

// MARK: - Headers

@Suite("Response Headers")
struct ResponseHeaderTests {

    @Test("Reads headers case-insensitively")
    func headers() {
        var headers = RazorHTTP.HTTPHeaders()
        headers.add(name: "Content-Type", value: "application/json")
        headers.add(name: "Content-Length", value: "42")
        headers.add(name: "Location", value: "/next")
        let response = Response(status: 200, headers: headers)
        #expect(response.header("content-type") == "application/json")
        #expect(response.get("CONTENT-TYPE") == "application/json")
        #expect(response.contentType == "application/json")
        #expect(response.contentLength == 42)
        #expect(response.location == "/next")
        #expect(response.header("missing") == nil)
    }

}

// MARK: - Body

@Suite("Response Body")
struct ResponseBodyTests {

    @Test("Reads body as Data and UTF-8 text")
    func text() throws {
        var body = ByteBuffer()
        body.writeString("Hello, World!")
        let response = Response(status: 200, body: body)
        #expect(response.bodyData == Data("Hello, World!".utf8))
        #expect(response.data == response.bodyData)
        #expect(try response.text() == "Hello, World!")
    }
    @Test("Throws on invalid UTF-8")
    func invalidEncoding() {
        var body = ByteBuffer()
        body.writeBytes([0xFF, 0xFE])
        let response = Response(status: 200, body: body)
        #expect(throws: Response.Error.invalidBodyEncoding) {
            try response.text()
        }
    }
    @Test("Decodes JSON into Decodable types")
    func json() throws {
        struct User: Decodable, Equatable {
            let id: Int
            let name: String
        }
        var body = ByteBuffer()
        body.writeString(#"{"id":1,"name":"Angel"}"#)
        let response = Response(status: 200, body: body)
        #expect(try response.json(User.self) == User(id: 1, name: "Angel"))
    }
    @Test("Throws on invalid JSON")
    func invalidJSON() {
        var body = ByteBuffer()
        body.writeString("{invalid}")
        let response = Response(status: 200, body: body)
        #expect(throws: DecodingError.self) {
            try response.json([String: String].self)
        }
    }
    @Test("Reads JSON object")
    func jsonObject() throws {
        var body = ByteBuffer()
        body.writeString(#"{"name":"Angel"}"#)
        let response = Response(status: 200, body: body)
        let object = try response.jsonObject()
        #expect(object["name"] as? String == "Angel")
    }
    @Test("Rejects JSON arrays as objects")
    func invalidJSONObject() {
        var body = ByteBuffer()
        body.writeString("[1, 2, 3]")
        let response = Response(status: 200, body: body)
        #expect(throws: Response.Error.invalidJSONObject) {
            try response.jsonObject()
        }
    }

}

// MARK: - Convenience constructors

@Suite("Response Convenience")
struct ResponseConvenienceTests {

    @Test("Creates a plain-text response")
    func textFactory() throws {
        let response = Response.text("Hello", status: 201)
        #expect(response.status == 201)
        #expect(response.contentType == "text/plain; charset=utf-8")
        #expect(response.contentLength == 5)
        #expect(try response.text() == "Hello")
    }
    @Test("Creates an HTML response")
    func htmlFactory() throws {
        let response = Response.html("<h1>Hello</h1>")
        #expect(response.status == 200)
        #expect(response.contentType == "text/html; charset=utf-8")
        #expect(response.contentLength == 14)
        #expect(try response.text() == "<h1>Hello</h1>")
    }
    @Test("Preserves caller headers and fills only missing defaults")
    func headerDefaults() {
        var headers = RazorHTTP.HTTPHeaders()
        headers.add(name: "Content-Type", value: "application/custom")
        headers.add(name: "Cache-Control", value: "no-store")
        let response = Response.text("Hi", headers: headers)
        #expect(response.contentType == "application/custom")
        #expect(response.header("cache-control") == "no-store")
        #expect(response.contentLength == 2)
    }
    @Test("Creates a JSON response from an Encodable value")
    func jsonFactory() throws {
        struct User: Codable, Equatable {
            let id: Int
            let name: String
        }
        let user = User(id: 1, name: "Angel")
        let response = try Response.json(user, status: 201)
        #expect(response.status == 201)
        #expect(response.contentType == "application/json; charset=utf-8")
        #expect(try response.json(User.self) == user)
    }
    @Test("Creates a JSON response from a dictionary")
    func jsonObjectFactory() throws {
        let response = try Response.jsonObject(["count": 2])
        #expect(response.status == 200)
        #expect(response.contentType == "application/json; charset=utf-8")
        let object = try response.jsonObject()
        #expect(object["count"] as? Int == 2)
    }
    @Test("Creates a redirect response")
    func redirect() {
        let response = Response.redirect(to: "/login")
        #expect(response.status == 302)
        #expect(response.isRedirect)
        #expect(response.location == "/login")
        #expect(response.bodyData.isEmpty)

        let permanent = Response.redirect(to: "/new", status: 301)
        #expect(permanent.status == 301)
        #expect(permanent.location == "/new")
    }
    @Test("Creates empty and no-content responses")
    func emptyResponses() {
        let empty = Response.empty(status: 204)
        #expect(empty.status == 204)
        #expect(empty.bodyData.isEmpty)
        #expect(empty.contentLength == nil)

        let noContent = Response.noContent()
        #expect(noContent.status == 204)
        #expect(noContent.bodyData.isEmpty)
        #expect(noContent.contentLength == nil)
    }

}
