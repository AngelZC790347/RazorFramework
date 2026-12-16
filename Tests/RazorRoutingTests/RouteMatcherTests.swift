import RazorHTTP
import Testing

@testable import RazorRouting

private func route(
    _ method: HTTPMethod,
    _ path: String
) -> Route {
    Route(method: method, path: path, handler: { _ in Response.text("ok") })
}

@Suite("Route Matcher")
struct RouteMatcherTests {

    @Test("Matches method and path")
    func matchesRoute() {
        let matcher = RouteMatcher(routes: [
            route(.GET, "/users"),
            route(.POST, "/users"),
            route(.GET, "/users/:id")
        ])

        let match = matcher.match(
            method: .GET,
            path: "/users/42"
        )

        #expect(match?.route.path == "/users/:id")
        #expect(match?.parameters["id"] == "42")
    }

    @Test("Does not match a different method")
    func methodMismatch() {
        let matcher = RouteMatcher(routes: [route(.GET, "/users")])

        #expect(matcher.match(method: .POST, path: "/users") == nil)
    }

    @Test("Reports allowed methods in registration order")
    func allowedMethods() {
        let matcher = RouteMatcher(routes: [
            route(.POST, "/users"),
            route(.GET, "/users"),
            route(.POST, "/users")
        ])

        #expect(matcher.allowedMethods(for: "/users") == [.POST, .GET])
        #expect(matcher.matchesPath("/users"))
        #expect(!matcher.matchesPath("/missing"))
    }

    @Test("Prefers exact routes over dynamic routes")
    func prefersExactRoute() {
        let matcher = RouteMatcher(routes: [
            route(.GET, "/users/:id"),
            route(.GET, "/users/me")
        ])

        let match = matcher.match(method: .GET, path: "/users/me")

        #expect(match?.route.path == "/users/me")
        #expect(match?.parameters.isEmpty == true)
    }
}
