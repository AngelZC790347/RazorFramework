import Testing

@testable import RazorHTTP

@Suite("HTTP Method")
struct HTTPMethodTests {

    @Test("Exposes the standard methods")
    func standardMethods() {
        #expect(HTTPMethod.GET.rawValue == "GET")
        #expect(HTTPMethod.HEAD.rawValue == "HEAD")
        #expect(HTTPMethod.POST.rawValue == "POST")
        #expect(HTTPMethod.PUT.rawValue == "PUT")
        #expect(HTTPMethod.PATCH.rawValue == "PATCH")
        #expect(HTTPMethod.DELETE.rawValue == "DELETE")
        #expect(HTTPMethod.OPTIONS.rawValue == "OPTIONS")
        #expect(HTTPMethod.CONNECT.rawValue == "CONNECT")
        #expect(HTTPMethod.TRACE.rawValue == "TRACE")

        #expect(HTTPMethod.standard.count == 9)
        #expect(HTTPMethod.standard.contains(.GET))
        #expect(!HTTPMethod(rawValue: "PURGE").isStandard)
    }

    @Test("Normalizes string literals and convenience init")
    func normalization() {
        let literal: HTTPMethod = "get"
        #expect(literal == .GET)
        #expect(HTTPMethod("post") == .POST)
        #expect(HTTPMethod("PATCH") == .PATCH)

        // Raw values are preserved exactly.
        #expect(HTTPMethod(rawValue: "get").rawValue == "get")
    }

    @Test("Reports semantic properties")
    func semantics() {
        #expect(HTTPMethod.GET.isSafe)
        #expect(HTTPMethod.HEAD.isSafe)
        #expect(HTTPMethod.OPTIONS.isSafe)
        #expect(HTTPMethod.TRACE.isSafe)
        #expect(!HTTPMethod.POST.isSafe)

        #expect(HTTPMethod.PUT.isIdempotent)
        #expect(HTTPMethod.DELETE.isIdempotent)
        #expect(!HTTPMethod.POST.isIdempotent)

        #expect(HTTPMethod.GET.isCacheable)
        #expect(HTTPMethod.HEAD.isCacheable)
        #expect(!HTTPMethod.POST.isCacheable)

        #expect(!HTTPMethod.GET.allowsRequestBody)
        #expect(!HTTPMethod.HEAD.allowsRequestBody)
        #expect(HTTPMethod.POST.allowsRequestBody)
        #expect(HTTPMethod.PATCH.allowsRequestBody)

        // Semantic checks normalize the raw value.
        #expect(HTTPMethod(rawValue: "get").isSafe)
    }

    @Test("Compares and hashes by raw value")
    func comparison() {
        #expect(HTTPMethod.GET < HTTPMethod.POST)
        #expect(HTTPMethod.DELETE < HTTPMethod.GET)
        #expect(Set([HTTPMethod.GET, HTTPMethod.get]).count == 1)
        #expect(HTTPMethod.GET.description == "GET")
    }

    @Test("Supports custom methods")
    func customMethods() {
        let purge = HTTPMethod(rawValue: "PURGE")
        #expect(purge.rawValue == "PURGE")
        #expect(!purge.isSafe)
        #expect(!purge.isStandard)
    }
}
