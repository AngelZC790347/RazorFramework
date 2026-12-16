import RazorHTTP

/// Matches requests against registered routes.
///
/// Matching uses the compiled `RoutePattern`. Exact routes are preferred over
/// dynamic ones; ties keep registration order.
public struct RouteMatcher: Sendable {
    /// A matched route and the parameters captured from the request path.
    public struct Match: Sendable {
        public let route: Route
        public let parameters: PathParameters

        public init(route: Route, parameters: PathParameters) {
            self.route = route
            self.parameters = parameters
        }
    }

    /// Routes in registration order.
    public let routes: [Route]

    private let compiled: [(route: Route, pattern: RoutePattern)]

    public init(routes: [Route]) {
        self.routes = routes
        self.compiled = routes.map { route in
            (route: route, pattern: RoutePattern(route.path))
        }
    }

    /// Matches a request using its method and path.
    public func match(_ request: Request) -> Match? {
        match(method: request.method, path: request.path)
    }

    /// Matches a method and path.
    public func match(method: HTTPMethod, path: String) -> Match? {
        var best: (literalCount: Int, match: Match)?

        for entry in compiled where entry.route.method == method {
            guard let parameters = entry.pattern.match(path) else {
                continue
            }

            let literalCount = entry.pattern.literalCount
            if best == nil || literalCount > best!.literalCount {
                best = (
                    literalCount: literalCount,
                    match: Match(route: entry.route, parameters: parameters)
                )
            }
        }

        return best?.match
    }

    /// Methods registered for a path, in registration order.
    ///
    /// Useful to build a `405 Method Not Allowed` response.
    public func allowedMethods(for path: String) -> [HTTPMethod] {
        var seen: Set<HTTPMethod> = []
        var methods: [HTTPMethod] = []

        for entry in compiled where entry.pattern.match(path) != nil {
            if seen.insert(entry.route.method).inserted {
                methods.append(entry.route.method)
            }
        }

        return methods
    }

    /// `true` when at least one route matches the path, regardless of method.
    public func matchesPath(_ path: String) -> Bool {
        compiled.contains { $0.pattern.match(path) != nil }
    }
}
