import RazorHTTP
import Testing

@testable import RazorRouting

private let ok: RouteHandler = { _ in Response.text("ok") }

@Suite("Route Registry")
struct RouteRegistryTests {

    @Test("Registers routes through the composite method")
    func registersRoutes() {
        var builder = RouteBuilder()
        builder.get("/", handler: ok)
        builder.post("/users", handler: ok)
        builder.put("/users/:id", handler: ok)
        builder.patch("/users/:id", handler: ok)
        builder.delete("/users/:id", handler: ok)
        builder.head("/users", handler: ok)
        builder.options("/users", handler: ok)
        builder.route(.CONNECT, "/connect", handler: ok)

        #expect(builder.routes.count == 8)
        #expect(
            builder.routes.map(\.method.rawValue)
                == ["GET", "POST", "PUT", "PATCH", "DELETE", "HEAD", "OPTIONS", "CONNECT"]
        )
        #expect(
            builder.routes.map(\.path)
                == [
                    "/", "/users", "/users/:id", "/users/:id", "/users/:id",
                    "/users", "/users", "/connect"
                ]
        )
    }

    @Test("Stores a handler for each route")
    func storesHandler() async throws {
        var builder = RouteBuilder()
        builder.put("/users/:id") { request in
            Response.text("updated \(request.param("id") ?? "")")
        }

        let route = try #require(builder.routes.first)
        #expect(route.method == .PUT)

        let response = try await route.handler(
            Request(method: .PUT, uri: "/users/42", params: ["id": "42"])
        )

        #expect(response.status == 200)
        #expect(try response.text() == "updated 42")
    }

    @Test("Composes prefixes for nested groups")
    func composesPrefixes() {
        var builder = RouteBuilder()
        builder.prefix("/api") { api in
            api.get("/health", handler: ok)
            api.prefix("/v1") { v1 in
                v1.post("/users", handler: ok)
            }
        }

        #expect(
            builder.routes.map(\.path)
                == ["/api/health", "/api/v1/users"]
        )
        #expect(builder.routes.map(\.method.rawValue) == ["GET", "POST"])
    }

    @Test("Normalizes prefix and path separators")
    func normalizesPaths() {
        var builder = RouteBuilder()
        builder.prefix("/api/") { api in
            api.get("users", handler: ok)
            api.get("/", handler: ok)
        }

        #expect(builder.routes.map(\.path) == ["/api/users", "/api"])
    }

    @Test("Builds a route tree of paths and sub-paths")
    func routeTable() {
        var builder = RouteBuilder()
        builder.get("/", handler: ok)
        builder.get("/api", handler: ok)
        builder.get("/api/users", handler: ok)
        builder.post("/api/users", handler: ok)
        builder.delete("/api/users/:id", handler: ok)
        builder.get("/health", handler: ok)
        builder.get("/teams/:id", handler: ok)

        #expect(
            builder.routeTable == """
                / [GET]
                ├── api [GET]
                │   └── users [GET, POST]
                │       └── :id [DELETE]
                ├── health [GET]
                └── teams
                    └── :id [GET]
                """
        )
        #expect(
            builder.routeList
                == """
                GET /
                GET /api
                GET /api/users
                POST /api/users
                DELETE /api/users/:id
                GET /health
                GET /teams/:id
                """
        )
    }

    @Test("Renders a controller prefix with its sub-routes")
    func controllerPrefix() {
        var builder = RouteBuilder()
        builder.prefix("/users") { users in
            users.get("/", handler: ok)
            users.post("/", handler: ok)
            users.get("/:id", handler: ok)
            users.delete("/:id", handler: ok)
        }

        #expect(
            builder.routeTable == """
                /
                └── users [GET, POST]
                    └── :id [GET, DELETE]
                """
        )
    }

    @Test("Reports an empty route table")
    func emptyRouteTable() {
        let builder = RouteBuilder()

        #expect(builder.routes.isEmpty)
        #expect(builder.routeTable == "No routes registered.")
    }

    @Test("Exposes routes through the Routing facade")
    func routingFacade() {
        var routing = Routing(router: RouteBuilder())
        routing.web {
            $0.get("/", handler: ok)
        }
        routing.api {
            $0.prefix("/users") { users in
                users.post("/", handler: ok)
            }
        }

        #expect(routing.routes.count == 2)
        #expect(
            routing.routeTable == """
                / [GET]
                └── users [POST]
                """
        )
    }
}
