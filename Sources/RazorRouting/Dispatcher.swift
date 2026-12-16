import RazorHTTP

/// Abstraction for turning a request into a response.
///
/// `RouteDispatcher` is the default routing implementation. Other dispatchers
/// can be introduced later for testing, middleware-only pipelines or custom
/// fallback behavior.
public protocol Dispatcher: Sendable {
    func dispatch(_ request: Request) async throws -> Response
}
