import Testing

@testable import RazorRouting

@Suite("Route Pattern")
struct RoutePatternTests {

    @Test("Matches literal paths")
    func literalPath() {
        let pattern = RoutePattern("/users")
        let parameters = pattern.match("/users")

        #expect(parameters != nil)
        #expect(parameters?.isEmpty == true)
        #expect(pattern.isDynamic == false)
    }

    @Test("Matches dynamic segments and extracts parameters")
    func dynamicPath() {
        let pattern = RoutePattern("/users/:id/posts/:postID")
        let parameters = pattern.match("/users/42/posts/hello%20world")

        #expect(parameters?["id"] == "42")
        #expect(parameters?["postID"] == "hello world")
        #expect(pattern.parameterNames == ["id", "postID"])
        #expect(pattern.isDynamic)
    }

    @Test("Matches the root path")
    func rootPath() {
        let pattern = RoutePattern("/")

        #expect(pattern.match("/") != nil)
        #expect(pattern.match("") != nil)
        #expect(pattern.match("/users") == nil)
    }

    @Test("Ignores trailing slashes")
    func trailingSlash() {
        let pattern = RoutePattern("/users/:id")

        #expect(pattern.match("/users/42/") != nil)
        #expect(RoutePattern("/users/").match("/users") != nil)
    }

    @Test("Rejects paths with different shapes")
    func mismatch() {
        let pattern = RoutePattern("/users/:id")

        #expect(pattern.match("/users") == nil)
        #expect(pattern.match("/users/42/comments") == nil)
        #expect(pattern.match("/accounts/42") == nil)
    }

    @Test("Counts literal segments")
    func literalCount() {
        #expect(RoutePattern("/users/me").literalCount == 2)
        #expect(RoutePattern("/users/:id").literalCount == 1)
        #expect(RoutePattern("/").literalCount == 0)
    }
}
