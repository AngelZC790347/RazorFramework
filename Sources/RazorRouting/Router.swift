import RazorHTTP

/// A router that registers HTTP routes.
public protocol Router {
    /// Routes registered so far, in registration order.
    var routes: [Route] { get }

    /// Registers a route using the given method and handler.
    ///
    /// This is the composite method used by every verb helper.
    mutating func route(
        _ method: HTTPMethod,
        _ path: String,
        handler: @escaping RouteHandler
    )

    mutating func get(_ path: String, handler: @escaping RouteHandler)
    mutating func post(_ path: String, handler: @escaping RouteHandler)
    mutating func put(_ path: String, handler: @escaping RouteHandler)
    mutating func patch(_ path: String, handler: @escaping RouteHandler)
    mutating func delete(_ path: String, handler: @escaping RouteHandler)
    mutating func head(_ path: String, handler: @escaping RouteHandler)
    mutating func options(_ path: String, handler: @escaping RouteHandler)

    mutating func prefix(
        _ path: String,
        _ closure: (inout any Router) -> Void
    )
}

extension Router {
    public mutating func get(_ path: String, handler: @escaping RouteHandler) {
        route(.GET, path, handler: handler)
    }

    public mutating func post(_ path: String, handler: @escaping RouteHandler) {
        route(.POST, path, handler: handler)
    }

    public mutating func put(_ path: String, handler: @escaping RouteHandler) {
        route(.PUT, path, handler: handler)
    }

    public mutating func patch(_ path: String, handler: @escaping RouteHandler) {
        route(.PATCH, path, handler: handler)
    }

    public mutating func delete(_ path: String, handler: @escaping RouteHandler) {
        route(.DELETE, path, handler: handler)
    }

    public mutating func head(_ path: String, handler: @escaping RouteHandler) {
        route(.HEAD, path, handler: handler)
    }

    public mutating func options(_ path: String, handler: @escaping RouteHandler) {
        route(.OPTIONS, path, handler: handler)
    }

    /// Human-readable tree with every registered route.
    public var routeTable: String {
        RouteTree(routes: routes).render()
    }

    /// Flat list with every registered route.
    public var routeList: String {
        guard !routes.isEmpty else {
            return "No routes registered."
        }
        return routes.map(\.description).joined(separator: "\n")
    }

    /// Prints every registered route as a tree.
    public func dump() {
        print(routeTable)
    }
}
