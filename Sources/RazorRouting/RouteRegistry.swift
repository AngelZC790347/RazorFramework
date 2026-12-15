/// Stores the routes registered by a router in registration order.
struct RouteRegistry {
    private(set) var routes: [Route] = []

    mutating func add(_ route: Route) {
        routes.append(route)
    }

    mutating func add(contentsOf routes: [Route]) {
        self.routes.append(contentsOf: routes)
    }
}
