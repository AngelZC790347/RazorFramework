import RazorHTTP
import RazorRouting

// MARK: - Application

public class Application {
    public let server: Server
    private var routing: Routing

    public struct Configuration {
        public let port: Int
        public let host: String

        public init(
            port: Int = 3000,
            host: String = "127.0.0.1"
        ) {
            self.port = port
            self.host = host
        }
    }

    init(
        server: Server,
        routing: Routing
    ) {
        self.server = server
        self.routing = routing
    }

    public static func configure(
        configuration: Configuration = .init()
    ) -> Application {
        let router = RouteBuilder()
        return Application(
            server: Server(
                port: Int16(configuration.port),
                host: configuration.host,
                http1: true
            ),
            routing: Routing(router: router)
        )
    }

    @discardableResult
    public func withRouting(
        _ closure: (inout Routing) -> Void
    ) -> Self {
        closure(&routing)
        return self
    }

    /// Registers all routes owned by a controller.
    @discardableResult
    public func withController(_ controller: some RouteCollection) -> Self {
        withRouting { routing in
            routing.routes(controller)
        }
    }

    /// Routes registered so far, in registration order.
    public var routes: [Route] {
        routing.routes
    }

    /// Human-readable tree with every registered route.
    public var routeTable: String {
        routing.routeTable
    }

    /// Flat list with every registered route.
    public var routeList: String {
        routing.routeList
    }

    /// Prints every registered route as a tree.
    public func dump() {
        routing.dump()
    }

    /// Creates a dispatcher for the registered routes.
    public func dispatcher(
        middleware: [any Middleware] = []
    ) -> RouteDispatcher {
        routing.dispatcher(middleware: middleware)
    }
    public func run() throws {
        try configureHTTPPipeline()
        try server.start()
        try server.wait()
    }
    public func stop() throws {
        try server.stop()
        try server.shutdown()
    }
    deinit {
        try? stop()
    }
}

extension Application {
    private func configureHTTPPipeline() throws {
        let dispatcher = routing.dispatcher()
        let handler = RouteRequestHandler(
            dispatcher: dispatcher
        )

        try server.addPipelineHandler(
            named: "http",
        factory: {
                HTTPerverHandler(requestHandler: handler)
            }
        )
    }
}
