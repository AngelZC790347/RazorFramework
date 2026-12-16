import RazorHTTP
import RazorRouting

/// Function that produces the response for a registered route.
///
/// ```swift
/// router.get("/users") { request in
///     Response.text("Hello, \(request.queryValue("name") ?? "world")")
/// }
/// ```
public typealias RouteHandler = @Sendable (Request) async throws -> Response

public struct RouteRequestHandler: RequestHandler {
    public init(dispatcher: RouteDispatcher) {
        self.dispatcher = dispatcher
    }

    let dispatcher: RouteDispatcher
    public func handle(_ request: Request) async throws -> Response {
        try await dispatcher.dispatch(request)

    }

}
