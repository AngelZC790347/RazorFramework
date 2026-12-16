import Testing

@testable import RazorHTTP

@Suite("Path Parameters")
struct PathParametersTests {

    @Test("Creates parameters from a dictionary literal")
    func dictionaryLiteral() {
        let parameters: PathParameters = ["id": "42", "slug": "hello"]

        #expect(parameters["id"] == "42")
        #expect(parameters["slug"] == "hello")
        #expect(parameters.count == 2)
        #expect(parameters.isEmpty == false)
    }

    @Test("Reads missing parameters as nil")
    func missingParameter() {
        let parameters: PathParameters = ["id": "42"]

        #expect(parameters["missing"] == nil)
        #expect(parameters.dictionary["id"] == "42")
    }

    @Test("Mutates parameters")
    func mutation() {
        var parameters = PathParameters()

        parameters.set("id", "42")
        parameters["slug"] = "hello"
        #expect(parameters["id"] == "42")
        #expect(parameters["slug"] == "hello")

        parameters["id"] = nil
        #expect(parameters["id"] == nil)
        #expect(parameters.names == ["slug"])

        parameters.remove(name: "slug")
        #expect(parameters.isEmpty)
    }

    @Test("Preserves insertion order")
    func insertionOrder() {
        var parameters = PathParameters()
        parameters.set("team", "core")
        parameters.set("id", "42")

        #expect(parameters.names == ["team", "id"])
        #expect(
            parameters.all.map { "\($0.name)=\($0.value)" }
                == ["team=core", "id=42"]
        )
    }

    @Test("Iterates over stored parameters")
    func sequence() {
        let parameters: PathParameters = ["id": "42"]

        #expect(Array(parameters).map(\.name) == ["id"])
        #expect(Array(parameters).map(\.value) == ["42"])
    }
}
