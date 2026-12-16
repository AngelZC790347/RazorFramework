import RazorHTTP
import Testing

@testable import RazorRouting

private struct ParameterMiddleware: Middleware {
    func handle(
        _ request: Request,
        next: @escaping @Sendable (Request) async throws -> Response
    ) async throws -> Response {
        var response = try await next(request)
        var headers = response.headers
        headers.add(
            name: "x-route-param",
            value: request.params["id"] ?? "none"
        )
        return Response(
            status: response.status,
            headers: headers,
            body: response.body,
            version: response.version
        )
    }
}

@Suite("Route Dispatcher")
struct RouteDispatcherTests {

    @Test("Dispatches to the matching handler with path parameters")
    func dispatchesToHandler() async throws {
        var builder = RouteBuilder()
        builder.get("/users/:id") { request in
            let id = request.param("id") ?? ""
            let page = request.queryValue("page") ?? ""
            return Response.text("user \(id) page \(page)")
        }

        let dispatcher = RouteDispatcher(router: builder)
        let response = try await dispatcher.dispatch(
            Request(method: .GET, uri: "/users/42?page=2")
        )

        #expect(response.status == 200)
        #expect(try response.text() == "user 42 page 2")
    }

    @Test("Runs middleware around the route handler")
    func runsMiddleware() async throws {
        var builder = RouteBuilder()
        builder.get("/users/:id") { _ in Response.text("ok") }

        let dispatcher = RouteDispatcher(
            routes: builder.routes,
            middleware: [ParameterMiddleware()]
        )
        let response = try await dispatcher.dispatch(
            Request(method: .GET, uri: "/users/42")
        )

        #expect(response.headers["x-route-param"] == ["42"])
        #expect(try response.text() == "ok")
    }

    @Test("Returns 404 when no route matches")
    func notFound() async throws {
        let dispatcher = RouteDispatcher(routes: [])

        let response = try await dispatcher.dispatch(
            Request(method: .GET, uri: "/missing")
        )

        #expect(response.status == 404)
        #expect(try response.text() == "Not Found")
    }

    @Test("Returns 405 and Allow when the method does not match")
    func methodNotAllowed() async throws {
        var builder = RouteBuilder()
        builder.get("/users") { _ in Response.text("ok") }
        builder.post("/users") { _ in Response.text("created", status: 201) }

        let dispatcher = RouteDispatcher(routes: builder.routes)
        let response = try await dispatcher.dispatch(
            Request(method: .DELETE, uri: "/users")
        )

        #expect(response.status == 405)
        #expect(response.headers["allow"] == ["GET, POST"])
        #expect(try response.text() == "Method Not Allowed")
    }
}
