import RazorHTTP

/// Dispatches requests to the matching route handler.
///
/// The dispatcher resolves the route, injects the captured path parameters into
/// the request, runs the configured middleware and returns the handler
/// response. Unmatched paths produce `404`; paths registered with other methods
/// produce `405` with an `Allow` header.
public struct RouteDispatcher: Dispatcher {
    private let matcher: RouteMatcher
    private let pipeline: MiddlewarePipeline

    public init(
        routes: [Route],
        middleware: [any Middleware] = []
    ) {
        self.matcher = RouteMatcher(routes: routes)
        self.pipeline = MiddlewarePipeline(middleware)
    }

    public init(
        router: some Router,
        middleware: [any Middleware] = []
    ) {
        self.init(routes: router.routes, middleware: middleware)
    }

    public func dispatch(_ request: Request) async throws -> Response {
        guard let match = matcher.match(request) else {
            return methodNotAllowedOrNotFound(for: request)
        }

        var request = request
        request.params = match.parameters

        return try await pipeline.handle(request) { request in
            try await match.route.handler(request)
        }
    }

    private func methodNotAllowedOrNotFound(for request: Request) -> Response {
        let allowed = matcher.allowedMethods(for: request.path)
        guard !allowed.isEmpty else {
            return Response.text("Not Found", status: 404)
        }

        var headers = HTTPHeaders()
        headers.add(
            name: "Allow",
            value: allowed.map(\.rawValue).joined(separator: ", ")
        )
        return Response.text(
            "Method Not Allowed",
            status: 405,
            headers: headers
        )
    }
}
