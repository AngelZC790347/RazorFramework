# Razor Web

A backend framework for **Swift**, built on **SwiftNIO**. It ships imperative routing, a route dispatcher, framework-owned HTTP types and a working HTTP/1.1 server.

The design borrows ideas from Laravel (conventions and controllers), NestJS (encapsulation and modules) and Fastify (composition), while keeping decisions explicit and avoiding third-party dependencies beyond SwiftNIO.

**English** | [Español](README.es.md)

> **Status: alpha.** The full HTTP path works end to end: server → adapter → dispatcher → handler → response. Modules, providers, Inertia, JavaScriptCore, the console and tooling are still placeholders.

---

## Current state

| Area | Status |
| --- | --- |
| SwiftNIO server with HTTP/1.1 | Implemented |
| `HTTPServerRequestPart` → `Request` adapter | Implemented |
| `Request`, `Response`, `HTTPMethod`, `HTTPHeaders` | Implemented |
| `QueryString` and `PathParameters` | Implemented |
| Routing: `RouteBuilder`, prefixes, controllers, dump | Implemented |
| Matching: `RoutePattern`, `RouteMatcher` | Implemented |
| `Dispatcher` and `RouteDispatcher` | Implemented |
| Middleware | Pipeline implemented; not wired into `Application.run()` |
| `Application` lifecycle | Basic `run()` / `stop()`, no signal-aware shutdown |
| Modules and providers | Placeholder |
| Inertia and JavaScriptCore SSR | Placeholder |
| Console, generator and build plugin | Placeholder |

---

## Requirements

- **Swift 6.2** or newer (tested with 6.2.4).
- **macOS 26** or **Linux** (the Docker image uses Ubuntu 22.04 / Jammy).
- **SwiftNIO 2.106.0** (pinned in `Package.resolved`).

Check your toolchain:

```bash
swift --version
```

> `Package.swift` declares macOS 26 as the minimum Apple platform. Linux builds ignore that constraint and use the toolchain's Foundation.

---

## Quick start (macOS or Linux)

```bash
git clone https://github.com/<user>/razor-web.git
cd razor-web
swift package resolve
swift build
swift run RazorDemo
```

Expected output:

```text
[Razor] Server state: initialized → starting
[Razor] Server state: starting → running
```

The demo listens on `http://127.0.0.1:3000` and blocks the terminal until you press `Ctrl+C`.

```bash
curl -i http://127.0.0.1:3000/da -X POST
curl -i http://127.0.0.1:3000/users
curl -i http://127.0.0.1:3000/api/hola
```

| Method | Path | Description |
| --- | --- | --- |
| `POST` | `/da` | Plain-text `da` |
| `GET` | `/users` | Calls `https://dummyjson.com/users?limit=1` and returns the `users` array as JSON |
| `GET` | `/api/hola` | Plain-text `Hola` |

The demo reads `HOST` and `PORT` from the environment, so you can change the bind address without touching code:

```bash
HOST=0.0.0.0 PORT=8080 swift run RazorDemo
```

> `GET /users` requires outbound internet access.

---

## Running on Linux with Docker

The repository includes a multi-stage `Dockerfile`. `swift:6.2-jammy` compiles the demo in release mode and the final image is based on `swift:6.2-jammy-slim`, so it only carries the Swift runtime, `curl` and the `RazorDemo` binary (~410 MB).

### Build the image

```bash
docker build -t razor-web .
```

On an amd64 host, or to cross-build for an amd64 server from Apple Silicon:

```bash
docker build --platform linux/amd64 -t razor-web .
```

### Run the container

```bash
docker run --rm -p 3000:3000 razor-web
```

```bash
curl -i http://127.0.0.1:3000/api/hola
curl -i http://127.0.0.1:3000/users
```

### Change the exposed port

```bash
docker run --rm -p 8080:8080 -e PORT=8080 razor-web
```

`HOST` defaults to `0.0.0.0` inside the image so Docker port publishing works. `PORT` defaults to `3000`.

### Run with Docker Compose

The repository ships a `compose.yaml` with a single service, `razor`. Start it:

```bash
docker compose up -d --build
```

```bash
curl -i http://127.0.0.1:3000/api/hola
```

The port is configurable with the `PORT` environment variable:

```bash
PORT=8080 docker compose up -d --build
curl -i http://127.0.0.1:8080/api/hola
```

`compose.yaml` publishes `${PORT:-3000}:${PORT:-3000}` and sets `PORT` accordingly. Stop with:

```bash
docker compose down
```

### Run the test suite inside the image

The runtime image has no compiler. Build the `build` stage instead, which contains the full toolchain and the sources:

```bash
docker build --target build -t razor-web-tests .
docker run --rm razor-web-tests swift test
```

Expected result: **119 tests in 25 suites**.

### Native Linux (without Docker)

Install the Swift 6.2 toolchain from [swift.org](https://www.swift.org/install/linux/), then:

```bash
swift build
HOST=0.0.0.0 swift run RazorDemo
```

### Notes about the image

- The builder stage uses the full `swift:6.2-jammy` toolchain; the runtime stage uses `swift:6.2-jammy-slim`.
- The runtime image installs `ca-certificates`, `libcurl4` and `curl`. Foundation's `URLSession` (used by `Fetch`) needs libcurl at runtime, and the health check uses curl.
- The health check calls `http://127.0.0.1:${PORT}/api/hola` every 30 seconds.
- The Dockerfile builds the `RazorDemo` product. Replace the `RUN`/`COPY --from=build` and `CMD` lines when you containerize your own executable.
- `.dockerignore` excludes `.build`, `.git`, `.swiftpm` and editor files so the macOS build cache never reaches the Linux image.

---

## Using the framework

### A complete example

```swift
import Foundation
import RazorCore
import RazorHTTP
import RazorRouting

struct CreateUser: Decodable {
    let name: String
    let email: String
}

struct User: Encodable {
    let id: Int
    let name: String
    let email: String
}

@main
struct App {
    static func main() async throws {
        let app = Application.configure(
            configuration: .init(port: 8080, host: "0.0.0.0")
        )

        app.withRouting { routing in
            routing.web {
                $0.get("/") { _ in
                    Response.text("Razor Web")
                }

                $0.get("/users/:id") { request in
                    guard let id = request.param("id").flatMap({ Int($0) }) else {
                        return Response.text("Invalid user id", status: 400)
                    }

                    let user = User(
                        id: id,
                        name: "Ada Lovelace",
                        email: "ada@example.com"
                    )
                    return try Response.json(user)
                }

                $0.post("/users") { request in
                    guard request.is("json") else {
                        return Response.text("Expected application/json", status: 415)
                    }

                    let payload = try request.json(CreateUser.self)
                    let user = User(id: 42, name: payload.name, email: payload.email)
                    return try Response.json(user, status: 201)
                }
            }

            routing.routes { router in
                router.prefix("/api") { api in
                    api.get("/health") { _ in
                        try Response.json(["status": "ok"])
                    }
                }
            }
        }

        try app.run()
    }
}
```

Try it with:

```bash
curl -i http://127.0.0.1:8080/users/7
curl -i http://127.0.0.1:8080/users \
  -X POST \
  -H 'content-type: application/json' \
  -d '{"name":"Grace Hopper","email":"grace@example.com"}'
curl -i http://127.0.0.1:8080/api/health
```

### Prefixes and groups

```swift
app.withRouting { routing in
    routing.routes { router in
        router.prefix("/api") { api in
            api.get("/health") { _ in
                try Response.json(["status": "ok"])
            }
            api.get("/version") { _ in
                try Response.json(["version": "0.1.0"])
            }
        }
    }
}
```

Routes keep their full paths: `/api/health` and `/api/version`.

### Controllers

```swift
import RazorRouting

final class UsersController: Controller {
    override var prefix: String { "/users" }

    override func routes(on router: inout any Router) {
        router.get("/") { _ in
            Response.text("index")
        }

        router.get("/:id") { request in
            Response.text("show \(request.param("id") ?? "")")
        }
    }
}

app.withController(UsersController())
```

`RouteCollection` is also available when you do not need `prefix`.

### Inspecting registered routes

```swift
app.routes       // [Route]
app.routeTable   // tree as String
app.routeList    // flat "GET /..." list
app.dump()       // prints the tree
```

Example `routeTable`:

```text
/
└── api
    └── health [GET]
```

### Dispatching without a server

```swift
let response = try await app.dispatcher().dispatch(
    Request(method: .GET, uri: "/users/42?page=2")
)

print(response.status)
print(try response.text())
```

### Middleware

```swift
import Foundation
import RazorHTTP
import RazorRouting

struct RequestIDMiddleware: Middleware {
    func handle(
        _ request: Request,
        next: @escaping @Sendable (Request) async throws -> Response
    ) async throws -> Response {
        var response = try await next(request)

        var headers = response.headers
        headers.add(name: "x-request-id", value: UUID().uuidString)

        return Response(
            status: response.status,
            headers: headers,
            body: response.body,
            version: response.version
        )
    }
}

let dispatcher = app.dispatcher(middleware: [RequestIDMiddleware()])
let response = try await dispatcher.dispatch(
    Request(method: .GET, uri: "/users/1")
)
```

Middleware runs inside `RouteDispatcher`. `Application.run()` currently starts without middleware; use a manually built dispatcher until middleware configuration is wired into the server.

### Outbound HTTP with `Fetch`

```swift
let response = try await Fetch.get("https://dummyjson.com/users?limit=1")
let payload = try response.json(UserResponse.self)
```

`Fetch` also provides `post`, `put`, `patch`, `delete`, `head`, `options`, `request(_:options:)` and `json(_:method:value:)`.

---

## Request flow

```mermaid
flowchart LR
    client["Client"] -->|"HTTP/1.1"| nio["SwiftNIO Server"]
    nio --> codec["HTTPRequestDecoder<br/>HTTPServerPipelineHandler"]
    codec --> adapter["HTTPerverHandler<br/>(HTTP adapter)"]
    adapter -->|"Request"| dispatcher["RouteDispatcher"]
    dispatcher --> matcher["RouteMatcher<br/>RoutePattern"]
    dispatcher --> middleware["MiddlewarePipeline"]
    dispatcher --> handler["RouteHandler"]
    handler -->|"Response"| adapter
    adapter -->|"head + body + end"| client
```

1. SwiftNIO accepts the connection and installs the HTTP/1.1 pipeline.
2. `HTTPerverHandler` accumulates the request `head` and body chunks.
3. On `.end` it builds a `Request` with method, URI, headers, body and remote address.
4. `RouteDispatcher` resolves the route with `RouteMatcher`, injects `PathParameters` into `request.params`, runs `MiddlewarePipeline` and calls the `RouteHandler`.
5. The adapter writes the `Response` `head`, `body` and `end` back to the channel.
6. Unmatched paths return `404`; known paths with other methods return `405` with an `Allow` header; thrown handler errors become `500 Internal Server Error`.

> Diagrams are standard Mermaid. GitHub renders them, and you can edit them in any Mermaid editor such as [Archyne](https://github.com/archyne/archyne).

---

## Repository layout

```text
razor-web/
├── Package.swift
├── Package.resolved
├── Dockerfile
├── .dockerignore
├── compose.yaml
├── .swift-format
├── AGENTS.md                    # contributor and agent rules
├── architecture.md              # architecture and real implementation state
├── README.md                    # English
├── README.es.md                 # Spanish
├── Sources/
│   ├── Razor/                   # umbrella library (placeholder)
│   ├── RazorCore/               # Application (routing + server)
│   ├── RazorHTTP/               # Request, Response, Server, Fetch, HTTP adapter
│   ├── RazorRouting/            # Router, matcher, dispatcher, middleware, controllers
│   ├── RazorModules/            # placeholder
│   ├── RazorConsole/            # placeholder
│   ├── RazorInertia/            # placeholder
│   ├── RazorJavaScript/         # placeholder
│   └── RazorDemo/               # runnable demo
├── Tests/
│   ├── RazorHTTPTests/
│   ├── RazorRoutingTests/
│   ├── RazorCoreTests/
│   └── ...                      # empty targets for pending areas
├── Plugins/                     # build plugin (placeholder)
└── Tools/                       # generator and CLI (placeholder)
```

### Package targets

| Target | Depends on | Status |
| --- | --- | --- |
| `RazorHTTP` | `NIOCore`, `NIOPosix`, `NIOHTTP1` | Implemented |
| `RazorRouting` | `RazorHTTP` | Implemented |
| `RazorCore` | `RazorHTTP`, `RazorRouting` | Partial (`Application`) |
| `Razor` | `RazorCore`, `RazorHTTP`, `RazorRouting`, `RazorModules` | Placeholder |
| `RazorModules` | `RazorCore`, `RazorRouting` | Placeholder |
| `RazorConsole` | `RazorCore`, `RazorRouting` | Placeholder |
| `RazorInertia` | `RazorHTTP` | Placeholder |
| `RazorJavaScript` | — | Placeholder |
| `RazorDemo` | `Razor`, `RazorCore`, SwiftNIO | Working demo |

---

## Public API overview

### `Request`

- Request line: `method`, `uri`, `path`.
- Headers and cookies: `headers`, `header(_:)`, `get(_:)`, `cookies`, `cookie(_:)`.
- Query: `queryString`, `queryParameters` (`QueryString`), `query` (first value), `queryValue(_:)`.
- Routing: `params` (`PathParameters`), `param(_:)`.
- Body: `body`, `bodyData`, `text()`, `json(_:)`, `jsonObject()`, `form()`.
- Connection: `url`, `scheme`, `isSecure`, `host`, `hostname`, `ips`, `ip`, `remoteAddress`.
- Content negotiation: `contentType`, `contentLength`, `userAgent`, `authorization`, `isXHR`, `is(_:)`, `accepts(_:)`.

### `Response`

- Status and headers: `status`, `headers`, `header(_:)`, `get(_:)`, `contentType`, `contentLength`, `location`, `isOk`, `ok`, `isRedirect`, `statusText`.
- Body: `body`, `bodyData`, `text()`, `json(_:)`, `jsonObject()`.
- Constructors: `text(_:)`, `html(_:)`, `json(_:)`, `jsonObject(_:)`, `redirect(to:)`, `empty()`, `noContent()`.

### Routing

- `RouteBuilder`: default router.
- `Router`: `route(_:_:handler:)`, `get/post/put/patch/delete/head/options`, `prefix(_:_:)`, `routes`, `routeTable`, `routeList`, `dump()`.
- `Controller` / `BaseController`: `prefix` and `routes(on:)`.
- `RouteCollection`: contract for registering routes.
- `RoutePattern`: literal segments and `:param`.
- `RouteMatcher`: method + path matching, preferring the most literal route.
- `RouteDispatcher`: `dispatch(_:) async throws -> Response`.
- `Middleware` and `MiddlewarePipeline`: composition around the handler.

### `Fetch`

`URLSession`-based HTTP client returning the framework's `Response`:

```swift
let response = try await Fetch.get("https://dummyjson.com/users?limit=1")
```

### `Application`

- `Application.configure(configuration:)`.
- `withRouting(_:)`, `withController(_:)`.
- `routes`, `routeTable`, `routeList`, `dump()`.
- `dispatcher(middleware:)`.
- `run()` and `stop()`.

`Server` is public as a type, but its lifecycle (`start`, `wait`, `stop`, `shutdown`) is `package`; use it through `Application`.

---

## Tests

```bash
swift test
```

Expected result with port 3000 free: **119 tests in 25 suites**.

> **Important:** `ServerIntegrationTests` binds the fixed address `127.0.0.1:3000`. If `swift run RazorDemo` is running, four of those tests fail with `Address already in use (errno: 48)`. Stop the demo before running the suite.

Run a single suite:

```bash
swift test --filter RouteDispatcherTests
swift test --filter QueryStringTests
```

---

## Formatting

The project uses `swift-format` with `.swift-format`:

```bash
# Check
swift format lint --configuration .swift-format --recursive Sources Tests

# Apply
swift format --in-place --configuration .swift-format --recursive Sources Tests
```

---

## Known limitations

- `Application.run()` blocks and does not install signal handlers; `Ctrl+C` does not run `stop()`.
- Routes are resolved when the server starts; there is no hot reload.
- `Application.run()` starts without middleware. The pipeline exists and can be used through `app.dispatcher(middleware:)`, but it is not yet connected to the server.
- The HTTP adapter buffers the whole body in memory, with no size limit and no `Expect: 100-continue` support.
- Handler errors become `500 Internal Server Error` with a plain-text body.
- `404` and `405` responses have fixed bodies and cannot be customized.
- `HEAD` responses still write a body.
- No TLS, HTTP/2, static files, sessions or response cookies.
- `HTTPerverHandler` keeps a typo in its name (pending rename to `HTTPRequestHandler`).
- `Sources/RazorRouting/RouteHandler.swift` contains an unnecessary `import RazorRouting` that emits a compiler warning.
- No CI configuration and no `LICENSE` file.

---

## Troubleshooting

### `Address already in use (errno: 48)`

Port `3000` is taken, usually by the demo itself:

```bash
lsof -nP -iTCP:3000 -sTCP:LISTEN
kill <PID>
```

Or change the port with `Application.configure(configuration: .init(port: 8080))` (or `PORT=8080` for the demo).

### `curl: (7) Failed to connect`

The server is not running, or it listens on a different host/port. Check the `swift run RazorDemo` output and try:

```bash
curl -i http://127.0.0.1:3000/api/hola
```

### `GET /users` fails

The demo calls `https://dummyjson.com`. Without outbound internet access (including inside Docker), the handler returns `500`.

### Docker container starts but the port is unreachable

Make sure you publish the port with `-p 3000:3000`. Inside the image the demo binds `0.0.0.0`; if you override `HOST`, keep it as `0.0.0.0` to accept traffic from outside the container.

---

## Documentation

- `architecture.md`: architecture decisions and the real state of each subsystem.
- `AGENTS.md`: technology, style, concurrency and quality rules.
- `README.es.md`: Spanish version of this document.

---

## Contributing

1. Read `AGENTS.md` and `architecture.md` before changing structural decisions.
2. Keep Swift as the primary language and SwiftNIO as the HTTP transport.
3. Do not add third-party dependencies without a concrete, justified need.
4. Add tests for every new behavior.
5. Run `swift build`, `swift test` and the formatter before opening a PR.
6. Update `architecture.md` when an architectural decision changes.

---

## License

There is no `LICENSE` file yet. Until a license is chosen, the code should not be considered redistributable.
