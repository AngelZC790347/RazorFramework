import RazorHTTP

/// Public facade used by the application to register routes.
public struct Routing {
    private var router: any Router

    public init(router: any Router) {
        self.router = router
    }

    /// Routes registered so far, in registration order.
    public var routes: [Route] {
        router.routes
    }

    /// Human-readable tree with every registered route.
    public var routeTable: String {
        router.routeTable
    }

    /// Flat list with every registered route.
    public var routeList: String {
        router.routeList
    }

    /// Prints every registered route as a tree.
    public func dump() {
        router.dump()
    }

    /// Creates a dispatcher for the registered routes.
    public func dispatcher(
        middleware: [any Middleware] = []
    ) -> RouteDispatcher {
        RouteDispatcher(routes: routes, middleware: middleware)
    }

    // MARK: - Registration

    /// Registers a route using any HTTP method.
    public mutating func route(
        _ method: HTTPMethod,
        _ path: String,
        handler: @escaping RouteHandler
    ) {
        router.route(method, path, handler: handler)
    }

    // Generic routes
    public mutating func routes(
        _ closure: (inout any Router) -> Void
    ) {
        closure(&router)
    }

    public mutating func routes(
        _ collection: some RouteCollection
    ) {
        collection.register(on: &router)
    }

    // Web routes
    public mutating func web(
        _ closure: (inout any Router) -> Void
    ) {
        closure(&router)
    }

    // API routes
    public mutating func api(
        _ closure: (inout any Router) -> Void
    ) {
        closure(&router)
    }
}
