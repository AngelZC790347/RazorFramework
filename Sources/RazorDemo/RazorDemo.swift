// The Swift Programming Language
// https://docs.swift.org/swift-book
import RazorCore
import RazorHTTP

struct User: Codable {
    let id: String
    let name: String
}

@main
struct RazorDemo {
    static func main() async throws {
        // let argv = CommandLine.arguments
        // let argc = argv.count
        let users = [
            User.init(id: "hadad", name: "Angel")

        ]
        let app = Application.configure()
        app.withRouting { routing in
            routing.web {
                $0.post("da") { _ in
                    Response.text("da")
                }
                $0.get("users") { _ in
                    try Response.json(users)
                }
            }
        }
        app.dump()
    }
}
