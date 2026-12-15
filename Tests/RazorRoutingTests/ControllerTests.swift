import RazorHTTP
import Testing

@testable import RazorRouting

private let ok: RouteHandler = { _ in Response.text("ok") }

private final class UserController: RouteCollection {
    func register(on router: inout any Router) {
        router.get("/users", handler: ok)
        router.get("/users/:id", handler: ok)
        router.post("/users", handler: ok)
    }
}

private final class PrefixedController: Controller {
    override var prefix: String {
        "/api"
    }

    override func routes(on router: inout any Router) {
        router.get("/users", handler: ok)
        router.prefix("/teams") { teams in
            teams.get("/", handler: ok)
            teams.post("/", handler: ok)
        }
    }
}

@Suite("Controller Registration")
struct ControllerTests {

    @Test("Registers a plain RouteCollection")
    func registersRouteCollection() {
        var routing = Routing(router: RouteBuilder())
        routing.routes(UserController())

        #expect(routing.routes.count == 3)
        #expect(
            routing.routeList == """
                GET /users
                GET /users/:id
                POST /users
                """
        )
    }

    @Test("Applies the controller prefix to its routes")
    func appliesControllerPrefix() {
        var routing = Routing(router: RouteBuilder())
        routing.routes(PrefixedController())

        #expect(
            routing.routes.map(\.path)
                == ["/api/users", "/api/teams", "/api/teams"]
        )
        #expect(
            routing.routeTable == """
                /
                └── api
                    ├── users [GET]
                    └── teams [GET, POST]
                """
        )
    }
}
