import RazorHTTP

/// A route registered in the router.
public struct Route: Sendable, CustomStringConvertible {
    /// HTTP method the route responds to.
    public let method: HTTPMethod

    /// Full path of the route, including any prefix.
    public let path: String

    /// Handler invoked when the route matches a request.
    public let handler: RouteHandler

    public init(
        method: HTTPMethod,
        path: String,
        handler: @escaping RouteHandler
    ) {
        self.method = method
        self.path = path
        self.handler = handler
    }

    public var description: String {
        "\(method.rawValue) \(path)"
    }
}
