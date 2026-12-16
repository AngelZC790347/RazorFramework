// The Swift Programming Language
// https://docs.swift.org/swift-book
import Foundation
import RazorCore
import RazorHTTP

@main
struct RazorDemo {
    static func main() async throws {
        let environment = ProcessInfo.processInfo.environment
        let port = environment["PORT"].flatMap(Int.init) ?? 3000
        let host = environment["HOST"] ?? "127.0.0.1"

        let app = Application.configure(
            configuration: .init(port: port, host: host)
        )
        app.withRouting { routing in
            routing.web {
                $0.post("da") { _ in
                    Response.text("da\n")
                }
                $0.get("users") { _ in
                    let data = try await Fetch.get("https://dummyjson.com/users?limit=1")
                    let response = try data.json(UserResponse.self)
                    return try Response.json(response.users)
                }
            }
            routing.routes({ router in
                router.prefix(
                    "/api",
                    { router in
                        router.get(
                            "hola",
                            handler: { _ in
                                Response.text("Hola")
                            })
                    })
            })
        }
        try app.run()
    }
}
