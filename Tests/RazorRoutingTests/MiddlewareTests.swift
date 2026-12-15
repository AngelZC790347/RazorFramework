import RazorHTTP
import Testing

@testable import RazorRouting

private struct DenyMiddleware: Middleware {
    func handle(
        _ request: Request,
        next: @escaping @Sendable (Request) async throws -> Response
    ) async throws -> Response {
        Response.text("denied", status: 401)
    }
}

private struct HeaderMiddleware: Middleware {
    let value: String

    func handle(
        _ request: Request,
        next: @escaping @Sendable (Request) async throws -> Response
    ) async throws -> Response {
        var response = try await next(request)
        var headers = response.headers
        headers.add(name: "x-order", value: value)
        return Response(
            status: response.status,
            headers: headers,
            body: response.body,
            version: response.version
        )
    }
}

@Suite("Middleware Pipeline")
struct MiddlewareTests {

    @Test("Runs the terminal handler when the chain is empty")
    func emptyPipeline() async throws {
        let pipeline = MiddlewarePipeline()
        let response = try await pipeline.handle(Request(method: .GET, uri: "/")) { _ in
            Response.text("handler")
        }

        #expect(response.status == 200)
        #expect(try response.text() == "handler")
    }

    @Test("Stops the chain when middleware short-circuits")
    func shortCircuit() async throws {
        let pipeline = MiddlewarePipeline([DenyMiddleware()])
        let response = try await pipeline.handle(Request(method: .GET, uri: "/")) { _ in
            Response.text("handler")
        }

        #expect(response.status == 401)
        #expect(try response.text() == "denied")
    }

    @Test("Runs middleware in registration order")
    func ordering() async throws {
        let pipeline = MiddlewarePipeline([
            HeaderMiddleware(value: "first"),
            HeaderMiddleware(value: "second")
        ])

        let response = try await pipeline.handle(Request(method: .GET, uri: "/")) { _ in
            Response.text("handler")
        }

        #expect(response.headers["x-order"] == ["second", "first"])
        #expect(try response.text() == "handler")
    }
}
