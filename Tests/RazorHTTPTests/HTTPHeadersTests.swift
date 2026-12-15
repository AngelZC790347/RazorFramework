import Testing

@testable import RazorHTTP

@Suite("HTTP Headers")
struct HTTPHeadersTests {

    @Test("Starts empty")
    func empty() {
        let headers = HTTPHeaders()
        #expect(headers.isEmpty)
        #expect(headers.count == 0)
        #expect(headers.headerNames.isEmpty)
        #expect(headers.all.isEmpty)
        #expect(headers.first(name: "content-type") == nil)
        #expect(!headers.contains(name: "content-type"))
        #expect(headers["content-type"].isEmpty)
        #expect(headers.dictionary.isEmpty)
    }

    @Test("Adds headers and looks them up case-insensitively")
    func addAndLookup() {
        var headers = HTTPHeaders()
        headers.add(name: "Content-Type", value: "application/json")
        headers.add(name: "X-Custom", value: "value")

        #expect(!headers.isEmpty)
        #expect(headers.count == 2)
        #expect(headers.headerNames == ["Content-Type", "X-Custom"])
        #expect(headers.first(name: "content-type") == "application/json")
        #expect(headers.first(name: "CONTENT-TYPE") == "application/json")
        #expect(headers.values(for: "x-custom") == ["value"])
        #expect(headers["X-CUSTOM"] == ["value"])
        #expect(headers.contains(name: "Content-Type"))
        #expect(headers.dictionary["Content-Type"] == "application/json")
    }

    @Test("Keeps multiple values for the same header")
    func multipleValues() {
        var headers = HTTPHeaders()
        headers.add(name: "Accept", value: "text/html")
        headers.add(name: "accept", value: "application/json")

        #expect(headers.count == 2)
        #expect(headers.headerNames == ["Accept"])
        #expect(headers.values(for: "ACCEPT") == ["text/html", "application/json"])
        #expect(headers.all.count == 2)
        #expect(headers.all[0].name == "Accept")
        #expect(headers.all[0].value == "text/html")
        #expect(headers.all[1].value == "application/json")
    }

    @Test("Replaces all values for a header")
    func replaceOrAdd() {
        var headers = HTTPHeaders()
        headers.add(name: "Content-Type", value: "text/plain")
        headers.add(name: "Content-Type", value: "text/csv")

        headers.replaceOrAdd(name: "content-type", value: "application/json")

        #expect(headers.headerNames == ["Content-Type"])
        #expect(headers["content-type"] == ["application/json"])
        #expect(headers.count == 1)

        headers.replaceOrAdd(name: "X-New", value: "value")
        #expect(headers.headerNames == ["Content-Type", "X-New"])
    }

    @Test("Removes headers")
    func remove() {
        var headers = HTTPHeaders()
        headers.add(name: "A", value: "1")
        headers.add(name: "B", value: "2")
        headers.add(name: "A", value: "3")

        headers.remove(name: "a")

        #expect(!headers.contains(name: "A"))
        #expect(headers.headerNames == ["B"])
        #expect(headers.count == 1)

        headers.removeAll()
        #expect(headers.isEmpty)
        #expect(headers.headerNames.isEmpty)
    }

    @Test("Builds from arrays and dictionary literals")
    func initialization() {
        let pairs = HTTPHeaders([("A", "1"), ("B", "2")])
        #expect(pairs.headerNames == ["A", "B"])
        #expect(pairs["a"] == ["1"])

        let literal: HTTPHeaders = [
            "Content-Type": "application/json",
            "X-Custom": "value"
        ]
        #expect(literal.first(name: "content-type") == "application/json")
        #expect(literal.first(name: "x-custom") == "value")
    }

    @Test("Adds the contents of another collection")
    func addContentsOf() {
        var headers = HTTPHeaders([("A", "1")])
        headers.add(contentsOf: HTTPHeaders([("B", "2"), ("A", "3")]))

        #expect(headers.headerNames == ["A", "B"])
        #expect(headers["a"] == ["1", "3"])

        headers.add(contentsOf: [("C", "4")])
        #expect(headers["c"] == ["4"])
    }

    @Test("Splits values in canonical form")
    func canonicalForm() {
        var headers = HTTPHeaders()
        headers.add(name: "Accept", value: "text/html, application/json")
        #expect(
            headers[canonicalForm: "accept"].map(String.init)
                == ["text/html", "application/json"]
        )

        headers.add(name: "Set-Cookie", value: "a=1; Path=/, b=2")
        #expect(
            headers[canonicalForm: "set-cookie"].map(String.init)
                == ["a=1; Path=/, b=2"]
        )
    }

    @Test("Iterates over stored pairs")
    func iteration() {
        let headers = HTTPHeaders([("A", "1"), ("B", "2")])
        let pairs = Array(headers).map { "\($0.name)=\($0.value)" }
        #expect(pairs == ["A=1", "B=2"])
    }

    @Test("Compares and hashes case-insensitively by name")
    func equality() {
        let lhs: HTTPHeaders = ["Content-Type": "text/plain", "X": "1"]
        let rhs: HTTPHeaders = ["content-type": "text/plain", "x": "1"]
        #expect(lhs == rhs)
        #expect(Set([lhs, rhs]).count == 1)

        var first = HTTPHeaders()
        first.add(name: "A", value: "1")
        first.add(name: "A", value: "2")

        var second = HTTPHeaders()
        second.add(name: "a", value: "1")
        second.add(name: "a", value: "2")

        #expect(first == second)

        var different = second
        different.add(name: "A", value: "3")
        #expect(first != different)
    }

    @Test("Describes its contents")
    func description() {
        let headers = HTTPHeaders([("A", "1"), ("B", "2")])
        #expect(headers.description == "A: 1; B: 2")
    }
}
