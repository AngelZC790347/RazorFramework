import RazorHTTP

/// Runs a list of middleware around a terminal route handler.
///
/// Middleware runs in the order it was added. The last middleware is the one
/// closest to the route handler, matching Laravel's pipeline behavior.
public struct MiddlewarePipeline: Sendable {
    private let middleware: [any Middleware]

    public init(_ middleware: [any Middleware] = []) {
        self.middleware = middleware
    }

    /// Handles a request through the middleware chain.
    public func handle(
        _ request: Request,
        next: @escaping @Sendable (Request) async throws -> Response
    ) async throws -> Response {
        var next = next

        for item in middleware.reversed() {
            let current = next
            next = { request in
                try await item.handle(request, next: current)
            }
        }

        return try await next(request)
    }
}
