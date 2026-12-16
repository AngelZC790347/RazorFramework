import RazorHTTP
import RazorRouting
import Testing

@testable import RazorCore

private let ok: RouteHandler = { _ in Response.text("ok") }

private final class ApplicationController: Controller {
    override var prefix: String {
        "/users"
    }

    override func routes(on router: inout any Router) {
        router.get("/", handler: ok)
        router.post("/", handler: ok)
        router.get("/:id", handler: ok)
    }
}

@Suite("Application Routing")
struct ApplicationTests {

    @Test("Exposes registered routes and their dump")
    func routesAndDump() {
        let app = Application.configure()
        app.withRouting { routing in
            routing.web {
                $0.get("/", handler: ok)
                $0.post("/users", handler: ok)
            }
        }

        #expect(app.routes.count == 2)
        #expect(
            app.routeTable == """
                / [GET]
                └── users [POST]
                """
        )
    }

    @Test("Registers controllers on the application")
    func registersControllers() {
        let app = Application.configure()
        app.withController(ApplicationController())

        #expect(app.routes.count == 3)
        #expect(
            app.routeTable == """
                /
                └── users [GET, POST]
                    └── :id [GET]
                """
        )
    }

    @Test("Creates a dispatcher from the application routes")
    func dispatcher() async throws {
        let app = Application.configure()
        app.withRouting { routing in
            routing.web {
                $0.get("/users/:id") { request in
                    Response.text("user \(request.param("id") ?? "")")
                }
            }
        }

        let response = try await app.dispatcher().dispatch(
            Request(method: .GET, uri: "/users/42")
        )

        #expect(response.status == 200)
        #expect(try response.text() == "user 42")
    }
}
