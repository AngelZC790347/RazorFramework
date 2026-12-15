import Foundation
import NIOCore
import NIOHTTP1
import Testing

@testable import RazorHTTP

@Suite("Fetch", .serialized)
struct FetchTests {

    private static let port: Int16 = 28123
    private static let baseURL = "http://127.0.0.1:\(port)"

    // MARK: - Core request

    @Test("GET returns a decoded response")
    func get() async throws {
        try await withServer { base in
            let response = try await Fetch.get(base + "/echo?x=1&y=two")
            #expect(response.isOk)
            #expect(response.ok)
            #expect(response.status == 200)

            let echo = try response.json(Echo.self)
            #expect(echo.method == "GET")
            #expect(echo.uri == "/echo?x=1&y=two")
            #expect(echo.body.isEmpty)
            #expect(try response.text().contains("\"method\":\"GET\""))
        }
    }

    @Test("POST sends body and headers")
    func post() async throws {
        try await withServer { base in
            let response = try await Fetch.post(
                base + "/echo",
                body: Data("hello".utf8),
                headers: [
                    "Content-Type": "text/plain",
                    "Authorization": "Bearer abc"
                ]
            )
            #expect(response.status == 200)

            let echo = try response.json(Echo.self)
            #expect(echo.method == "POST")
            #expect(echo.body == "hello")
            #expect(echo.contentType == "text/plain")
            #expect(echo.authorization == "Bearer abc")
        }
    }

    @Test("PUT and PATCH use their methods")
    func putAndPatch() async throws {
        try await withServer { base in
            let put = try await Fetch.put(base + "/echo", body: Data("put".utf8))
            #expect(try put.json(Echo.self).method == "PUT")
            #expect(try put.json(Echo.self).body == "put")

            let patch = try await Fetch.patch(
                base + "/echo",
                body: Data("patch".utf8)
            )
            #expect(try patch.json(Echo.self).method == "PATCH")
            #expect(try patch.json(Echo.self).body == "patch")
        }
    }

    @Test("DELETE, HEAD and OPTIONS use their methods")
    func deleteHeadAndOptions() async throws {
        try await withServer { base in
            let deleted = try await Fetch.delete(base + "/echo")
            #expect(try deleted.json(Echo.self).method == "DELETE")

            let head = try await Fetch.head(base + "/echo")
            #expect(head.isOk)
            #expect(head.status == 200)

            let options = try await Fetch.options(base + "/echo")
            #expect(try options.json(Echo.self).method == "OPTIONS")
        }
    }

    @Test("Options carry method, headers and body")
    func options() async throws {
        try await withServer { base in
            let options = Fetch.Options(
                method: .patch,
                headers: [
                    "Content-Type": "text/plain",
                    "Authorization": "Bearer xyz"
                ],
                body: Data("payload".utf8),
                timeout: 5
            )
            let response = try await Fetch.request(
                base + "/echo",
                options: options
            )
            let echo = try response.json(Echo.self)
            #expect(echo.method == "PATCH")
            #expect(echo.body == "payload")
            #expect(echo.contentType == "text/plain")
            #expect(echo.authorization == "Bearer xyz")
        }
    }

    @Test("JSON helper encodes the body and sets its content type")
    func jsonHelper() async throws {
        try await withServer { base in
            let payload = Payload(name: "Angel", age: 30)
            let response = try await Fetch.json(
                base + "/echo",
                value: payload
            )
            let echo = try response.json(Echo.self)
            #expect(echo.method == "POST")
            #expect(echo.contentType == "application/json")

            let decoded = try JSONDecoder().decode(
                Payload.self,
                from: Data(echo.body.utf8)
            )
            #expect(decoded == payload)
        }
    }

    @Test("JSON helper preserves an explicit content type")
    func jsonHelperCustomContentType() async throws {
        try await withServer { base in
            let response = try await Fetch.json(
                base + "/echo",
                value: Payload(name: "Angel", age: 30),
                headers: ["content-type": "application/vnd.api+json"]
            )
            let echo = try response.json(Echo.self)
            #expect(echo.contentType == "application/vnd.api+json")
        }
    }

    @Test("Captures status codes and response headers")
    func statusAndHeaders() async throws {
        try await withServer { base in
            let created = try await Fetch.get(base + "/created")
            #expect(created.status == 201)
            #expect(created.isOk)
            #expect(created.statusText == "Created")
            #expect(created.httpStatus == .created)
            #expect(
                created.header("content-type")
                    == "application/json; charset=utf-8"
            )
            #expect(created.url?.absoluteString == base + "/created")

            let missing = try await Fetch.get(base + "/missing")
            #expect(!missing.isOk)
            #expect(missing.status == 404)
            #expect(missing.statusText == "Not Found")
        }
    }

    @Test("Rejects invalid URLs")
    func invalidURL() async {
        await #expect(throws: Fetch.Error.self) {
            try await Fetch.request("")
        }
        await #expect(throws: Fetch.Error.self) {
            try await Fetch.get("ht tp://bad url")
        }
    }

    // MARK: - Helpers

    private func withServer<T>(
        _ body: (String) async throws -> T
    ) async throws -> T {
        let server = Server(port: Self.port, host: "127.0.0.1")
        try server.addPipelineHandler(named: "echo") { EchoHandler() }
        try server.start()
        defer { try? server.stop() }
        return try await body(Self.baseURL)
    }
}

// MARK: - Fixtures

private struct Payload: Codable, Equatable {
    let name: String
    let age: Int
}

private struct Echo: Decodable {
    let method: String
    let uri: String
    let body: String
    let contentType: String
    let authorization: String
}

private final class EchoHandler: ChannelInboundHandler, @unchecked Sendable {
    typealias InboundIn = HTTPServerRequestPart
    typealias OutboundOut = HTTPServerResponsePart

    private var head: HTTPRequestHead?
    private var buffer = ByteBuffer()

    func channelRead(context: ChannelHandlerContext, data: NIOAny) {
        switch self.unwrapInboundIn(data) {
        case .head(let head):
            self.head = head
            self.buffer = ByteBuffer()
        case .body(var chunk):
            self.buffer.writeBuffer(&chunk)
        case .end:
            guard let head = self.head else { return }
            self.respond(context: context, head: head)
            self.head = nil
        }
    }

    private func respond(
        context: ChannelHandlerContext,
        head: HTTPRequestHead
    ) {
        let bodyText =
            buffer.getString(at: buffer.readerIndex, length: buffer.readableBytes)
            ?? ""
        let payload: [String: String] = [
            "method": head.method.rawValue,
            "uri": head.uri,
            "body": bodyText,
            "contentType": head.headers.first(name: "content-type") ?? "",
            "authorization": head.headers.first(name: "authorization") ?? ""
        ]
        let data = (try? JSONEncoder().encode(payload)) ?? Data()

        let status: HTTPResponseStatus
        switch head.uri {
        case "/created": status = .created
        case "/missing": status = .notFound
        default: status = .ok
        }

        var headers = NIOHTTP1.HTTPHeaders()
        headers.add(name: "Content-Type", value: "application/json; charset=utf-8")
        headers.add(name: "Content-Length", value: String(data.count))
        headers.add(name: "Connection", value: "close")

        let responseHead = HTTPResponseHead(
            version: head.version,
            status: status,
            headers: headers
        )
        context.write(self.wrapOutboundOut(.head(responseHead)), promise: nil)
        if head.method != .HEAD {
            var body = context.channel.allocator.buffer(capacity: data.count)
            body.writeBytes(data)
            context.write(
                self.wrapOutboundOut(.body(.byteBuffer(body))),
                promise: nil
            )
        }
        context.writeAndFlush(
            self.wrapOutboundOut(.end(nil)),
            promise: nil
        )
    }
}
