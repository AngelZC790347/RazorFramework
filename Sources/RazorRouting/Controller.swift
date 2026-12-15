import RazorHTTP

/// Base class for controllers that own a route collection.
///
/// A controller can register its routes directly by overriding `register(on:)`
/// or let the base class apply its `prefix` by overriding `routes(on:)`.
///
/// ```swift
/// final class UserController: Controller {
///     override var prefix: String { "/users" }
///
///     override func routes(on router: inout any Router) {
///         router.get("/") { _ in Response.text("index") }
///         router.get("/:id") { request in
///             Response.text("show \(request.param("id") ?? "")")
///         }
///         router.post("/") { _ in Response.text("store", status: 201) }
///     }
/// }
/// ```
open class Controller: RouteCollection {
    /// Prefix applied to every route declared in `routes(on:)`.
    open var prefix: String {
        ""
    }

    public init() {}

    /// Registers the controller routes.
    ///
    /// The default implementation applies `prefix` and calls `routes(on:)`.
    /// Override this method when you need full control over registration.
    open func register(on router: inout any Router) {
        guard !prefix.isEmpty else {
            routes(on: &router)
            return
        }

        router.prefix(prefix) { scoped in
            routes(on: &scoped)
        }
    }

    /// Override to declare routes. `prefix` is applied automatically.
    open func routes(on router: inout any Router) {}
}

/// Alias for teams that prefer the `BaseController` name.
public typealias BaseController = Controller
