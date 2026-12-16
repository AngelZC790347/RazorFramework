// The Swift Programming Language
// https://docs.swift.org/swift-book
import RazorCore
import RazorHTTP

@main
struct RazorDemo {
    static func main() async throws {
        let app = Application.configure()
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
