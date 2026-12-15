import RazorHTTP

/// Intercepts a request before or after its route handler runs.
///
/// Middleware composes around the route handler: it can inspect or modify the
/// request, short-circuit with a response, or delegate with `next` and inspect
/// the resulting response.
///
/// ```swift
/// struct AuthMiddleware: Middleware {
///     func handle(
///         _ request: Request,
///         next: @escaping @Sendable (Request) async throws -> Response
///     ) async throws -> Response {
///         guard request.authorization != nil else {
///             return .text("Unauthorized", status: 401)
///         }
///         return try await next(request)
///     }
/// }
/// ```
public protocol Middleware: Sendable {
    /// Handles a request and optionally delegates to the next middleware or
    /// the final route handler.
    func handle(
        _ request: Request,
        next: @escaping @Sendable (Request) async throws -> Response
    ) async throws -> Response
}
