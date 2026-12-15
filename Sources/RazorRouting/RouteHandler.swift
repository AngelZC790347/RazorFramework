import RazorHTTP

/// Function that produces the response for a registered route.
///
/// ```swift
/// router.get("/users") { request in
///     Response.text("Hello, \(request.queryValue("name") ?? "world")")
/// }
/// ```
public typealias RouteHandler = @Sendable (Request) async throws -> Response
