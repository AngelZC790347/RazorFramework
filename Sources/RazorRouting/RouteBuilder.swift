import RazorHTTP

/// Default router implementation.
public struct RouteBuilder: Router {
    private var registry: RouteRegistry
    private let pathPrefix: String

    public init() {
        self.init(pathPrefix: "")
    }

    private init(pathPrefix: String) {
        self.registry = RouteRegistry()
        self.pathPrefix = pathPrefix
    }

    public var routes: [Route] {
        registry.routes
    }

    public mutating func route(
        _ method: HTTPMethod,
        _ path: String,
        handler: @escaping RouteHandler
    ) {
        registry.add(
            Route(
                method: method,
                path: resolve(path),
                handler: handler
            )
        )
    }

    public mutating func prefix(
        _ path: String,
        _ closure: (inout any Router) -> Void
    ) {
        var child: any Router = RouteBuilder(pathPrefix: resolve(path))
        closure(&child)
        registry.add(contentsOf: child.routes)
    }

    private func resolve(_ path: String) -> String {
        let base = pathPrefix.hasSuffix("/") ? String(pathPrefix.dropLast()) : pathPrefix
        if path.isEmpty || path == "/" {
            return base.isEmpty ? "/" : base
        }
        let suffix = path.hasPrefix("/") ? path : "/" + path
        let joined = base + suffix
        return joined.isEmpty ? "/" : joined
    }
}
