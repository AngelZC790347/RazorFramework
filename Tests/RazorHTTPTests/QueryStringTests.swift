import Testing

@testable import RazorHTTP

@Suite("Query String")
struct QueryStringTests {

    @Test("Parses and decodes values")
    func parsesValues() {
        let query = QueryString("name=John+Doe&city=New%20York")

        #expect(query.first(name: "name") == "John Doe")
        #expect(query.first(name: "city") == "New York")
        #expect(query.dictionary == ["name": "John Doe", "city": "New York"])
    }

    @Test("Keeps repeated values")
    func repeatedValues() {
        let query = QueryString("tag=swift&tag=server")

        #expect(query["tag"] == ["swift", "server"])
        #expect(query.dictionary["tag"] == "swift")
        #expect(query.count == 2)
    }

    @Test("Preserves parameter and value order")
    func insertionOrder() {
        let query = QueryString("page=2&sort=name&page=3")

        #expect(query.names == ["page", "sort"])
        #expect(
            query.all.map { "\($0.name)=\($0.value)" }
                == ["page=2", "page=3", "sort=name"]
        )
    }

    @Test("Handles empty and missing values")
    func emptyValues() {
        let query = QueryString("?a=1&b&c=")

        #expect(query.first(name: "a") == "1")
        #expect(query.first(name: "b") == "")
        #expect(query.first(name: "c") == "")
        #expect(query.first(name: "missing") == nil)
    }

    @Test("Ignores empty names")
    func emptyNames() {
        let query = QueryString("=value&name=Angel")

        #expect(query.names == ["name"])
        #expect(query.first(name: "name") == "Angel")
    }

    @Test("Mutates parameters")
    func mutation() {
        var query = QueryString()

        query.add(name: "tag", value: "swift")
        query.add(name: "tag", value: "server")
        query.set(name: "page", value: "2")
        #expect(query["tag"] == ["swift", "server"])
        #expect(query.first(name: "page") == "2")

        query.set(name: "tag", value: "nio")
        #expect(query["tag"] == ["nio"])

        query.remove(name: "page")
        #expect(query.first(name: "page") == nil)

        query.removeAll()
        #expect(query.isEmpty)
    }

    @Test("Iterates over stored pairs")
    func sequence() {
        let query = QueryString(pairs: [("a", "1"), ("b", "2")])

        #expect(Array(query).map(\.name) == ["a", "b"])
        #expect(Array(query).map(\.value) == ["1", "2"])
    }
}
