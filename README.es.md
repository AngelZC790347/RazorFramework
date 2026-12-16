# Razor Web

Framework backend para **Swift** construido sobre **SwiftNIO**. Incluye routing imperativo, un dispatcher de rutas, tipos HTTP propios y un servidor HTTP/1.1 funcional.

El diseño toma ideas de Laravel (convenciones y controladores), NestJS (encapsulación y módulos) y Fastify (composición), manteniendo las decisiones explícitas y sin dependencias de terceros más allá de SwiftNIO.

[English](README.md) | **Español**

> **Estado: alfa.** El camino HTTP completo funciona de punta a punta: servidor → adaptador → dispatcher → handler → respuesta. Módulos, providers, Inertia, JavaScriptCore, consola y tooling todavía son placeholders.

---

## Estado actual

| Área | Estado |
| --- | --- |
| Servidor SwiftNIO con HTTP/1.1 | Implementado |
| Adaptador `HTTPServerRequestPart` → `Request` | Implementado |
| `Request`, `Response`, `HTTPMethod`, `HTTPHeaders` | Implementado |
| `QueryString` y `PathParameters` | Implementado |
| Routing: `RouteBuilder`, prefijos, controladores y dump | Implementado |
| Matching: `RoutePattern` y `RouteMatcher` | Implementado |
| `Dispatcher` y `RouteDispatcher` | Implementado |
| Middleware | Pipeline implementado; no conectado a `Application.run()` |
| Ciclo de vida de `Application` | `run()` y `stop()` básicos, sin apagado por señal |
| Módulos y providers | Placeholder |
| Inertia y SSR con JavaScriptCore | Placeholder |
| Consola, generador y build plugin | Placeholder |

---

## Requisitos

- **Swift 6.2** o superior (probado con 6.2.4).
- **macOS 26** o **Linux** (la imagen Docker usa Ubuntu 22.04 / Jammy).
- **SwiftNIO 2.106.0** (fijado en `Package.resolved`).

Comprueba tu toolchain:

```bash
swift --version
```

> `Package.swift` declara macOS 26 como plataforma mínima de Apple. Las compilaciones en Linux ignoran esa restricción y usan la Foundation del toolchain.

---

## Arranque rápido (macOS o Linux)

```bash
git clone https://github.com/<usuario>/razor-web.git
cd razor-web
swift package resolve
swift build
swift run RazorDemo
```

Salida esperada:

```text
[Razor] Server state: initialized → starting
[Razor] Server state: starting → running
```

El demo escucha en `http://127.0.0.1:3000` y bloquea la terminal hasta que pulses `Ctrl+C`.

```bash
curl -i http://127.0.0.1:3000/da -X POST
curl -i http://127.0.0.1:3000/users
curl -i http://127.0.0.1:3000/api/hola
```

| Método | Ruta | Descripción |
| --- | --- | --- |
| `POST` | `/da` | Texto plano `da` |
| `GET` | `/users` | Consulta `https://dummyjson.com/users?limit=1` y devuelve el array `users` en JSON |
| `GET` | `/api/hola` | Texto plano `Hola` |

El demo lee `HOST` y `PORT` del entorno, así que puedes cambiar la dirección de escucha sin tocar código:

```bash
HOST=0.0.0.0 PORT=8080 swift run RazorDemo
```

> `GET /users` necesita conexión a internet.

---

## Correr en Linux con Docker

El repositorio incluye un `Dockerfile` multi-stage. `swift:6.2-jammy` compila el demo en modo release y la imagen final usa `swift:6.2-jammy-slim`, así que solo lleva el runtime de Swift, `curl` y el binario `RazorDemo` (~410 MB).

### Construir la imagen

```bash
docker build -t razor-web .
```

En un host amd64, o para compilar para un servidor amd64 desde Apple Silicon:

```bash
docker build --platform linux/amd64 -t razor-web .
```

### Ejecutar el contenedor

```bash
docker run --rm -p 3000:3000 razor-web
```

```bash
curl -i http://127.0.0.1:3000/api/hola
curl -i http://127.0.0.1:3000/users
```

### Cambiar el puerto expuesto

```bash
docker run --rm -p 8080:8080 -e PORT=8080 razor-web
```

Dentro de la imagen `HOST` vale `0.0.0.0` por defecto para que funcione la publicación de puertos de Docker. `PORT` vale `3000` por defecto.

### Ejecutar con Docker Compose

El repositorio incluye un `compose.yaml` con un único servicio, `razor`. Arrancarlo:

```bash
docker compose up -d --build
```

```bash
curl -i http://127.0.0.1:3000/api/hola
```

El puerto es configurable con la variable de entorno `PORT`:

```bash
PORT=8080 docker compose up -d --build
curl -i http://127.0.0.1:8080/api/hola
```

`compose.yaml` publica `${PORT:-3000}:${PORT:-3000}` y define `PORT` en consecuencia. Parar con:

```bash
docker compose down
```

### Ejecutar las pruebas dentro de la imagen

La imagen de runtime no incluye compilador. Construye la etapa `build`, que conserva el toolchain y el código:

```bash
docker build --target build -t razor-web-tests .
docker run --rm razor-web-tests swift test
```

Resultado esperado: **119 tests en 25 suites**.

### Linux nativo (sin Docker)

Instala el toolchain de Swift 6.2 desde [swift.org](https://www.swift.org/install/linux/) y después:

```bash
swift build
HOST=0.0.0.0 swift run RazorDemo
```

### Notas sobre la imagen

- La etapa de compilación usa el toolchain completo `swift:6.2-jammy`; la etapa de runtime usa `swift:6.2-jammy-slim`.
- La imagen de runtime instala `ca-certificates`, `libcurl4` y `curl`. La `URLSession` de Foundation (usada por `Fetch`) necesita libcurl en runtime, y el health check usa curl.
- El health check llama a `http://127.0.0.1:${PORT}/api/hola` cada 30 segundos.
- El Dockerfile compila el producto `RazorDemo`. Cambia las líneas `RUN`/`COPY --from=build` y `CMD` cuando quieras containerizar tu propio ejecutable.
- `.dockerignore` excluye `.build`, `.git`, `.swiftpm` y archivos del editor para que la caché de compilación de macOS nunca llegue a la imagen Linux.

---

## Uso del framework

### Ejemplo completo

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

Pruébalo con:

```bash
curl -i http://127.0.0.1:8080/users/7
curl -i http://127.0.0.1:8080/users \
  -X POST \
  -H 'content-type: application/json' \
  -d '{"name":"Grace Hopper","email":"grace@example.com"}'
curl -i http://127.0.0.1:8080/api/health
```

### Prefijos y grupos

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

Las rutas conservan su path completo: `/api/health` y `/api/version`.

### Controladores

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

También está disponible `RouteCollection` cuando no necesitas `prefix`.

### Inspeccionar las rutas registradas

```swift
app.routes       // [Route]
app.routeTable   // árbol como String
app.routeList    // lista plana "GET /..."
app.dump()       // imprime el árbol
```

Ejemplo de `routeTable`:

```text
/
└── api
    └── health [GET]
```

### Despachar sin servidor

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

El middleware se ejecuta dentro de `RouteDispatcher`. `Application.run()` arranca sin middleware; hasta que esa configuración se conecte al servidor, usa un dispatcher construido a mano.

### HTTP saliente con `Fetch`

```swift
let response = try await Fetch.get("https://dummyjson.com/users?limit=1")
let payload = try response.json(UserResponse.self)
```

`Fetch` también ofrece `post`, `put`, `patch`, `delete`, `head`, `options`, `request(_:options:)` y `json(_:method:value:)`.

---

## Flujo de una petición

```mermaid
flowchart LR
    client["Cliente"] -->|"HTTP/1.1"| nio["SwiftNIO Server"]
    nio --> codec["HTTPRequestDecoder<br/>HTTPServerPipelineHandler"]
    codec --> adapter["HTTPerverHandler<br/>(adaptador HTTP)"]
    adapter -->|"Request"| dispatcher["RouteDispatcher"]
    dispatcher --> matcher["RouteMatcher<br/>RoutePattern"]
    dispatcher --> middleware["MiddlewarePipeline"]
    dispatcher --> handler["RouteHandler"]
    handler -->|"Response"| adapter
    adapter -->|"head + body + end"| client
```

1. SwiftNIO acepta la conexión e instala el pipeline HTTP/1.1.
2. `HTTPerverHandler` acumula el `head` y los fragmentos de body.
3. Al recibir `.end` construye un `Request` con método, URI, headers, body y dirección remota.
4. `RouteDispatcher` resuelve la ruta con `RouteMatcher`, inyecta los `PathParameters` en `request.params`, ejecuta `MiddlewarePipeline` y llama al `RouteHandler`.
5. El adaptador escribe `head`, `body` y `end` de la `Response` en el canal.
6. Si no hay ruta devuelve `404`; si el path existe con otros métodos, `405` con header `Allow`; si el handler lanza un error, `500 Internal Server Error`.

> Los diagramas son Mermaid estándar. GitHub los renderiza y puedes editarlos en cualquier editor de Mermaid, por ejemplo [Archyne](https://github.com/archyne/archyne).

---

## Estructura del repositorio

```text
razor-web/
├── Package.swift
├── Package.resolved
├── Dockerfile
├── .dockerignore
├── compose.yaml
├── .swift-format
├── AGENTS.md                    # reglas para contribuidores y agentes
├── architecture.md              # arquitectura y estado real de implementación
├── README.md                    # inglés
├── README.es.md                 # español
├── Sources/
│   ├── Razor/                   # librería umbrella (placeholder)
│   ├── RazorCore/               # Application (routing + servidor)
│   ├── RazorHTTP/               # Request, Response, Server, Fetch, adaptador HTTP
│   ├── RazorRouting/            # Router, matcher, dispatcher, middleware, controladores
│   ├── RazorModules/            # placeholder
│   ├── RazorConsole/            # placeholder
│   ├── RazorInertia/            # placeholder
│   ├── RazorJavaScript/         # placeholder
│   └── RazorDemo/               # demo ejecutable
├── Tests/
│   ├── RazorHTTPTests/
│   ├── RazorRoutingTests/
│   ├── RazorCoreTests/
│   └── ...                      # targets vacíos para lo pendiente
├── Plugins/                     # build plugin (placeholder)
└── Tools/                       # generador y CLI (placeholder)
```

### Targets de `Package.swift`

| Target | Depende de | Estado |
| --- | --- | --- |
| `RazorHTTP` | `NIOCore`, `NIOPosix`, `NIOHTTP1` | Implementado |
| `RazorRouting` | `RazorHTTP` | Implementado |
| `RazorCore` | `RazorHTTP`, `RazorRouting` | Parcial (`Application`) |
| `Razor` | `RazorCore`, `RazorHTTP`, `RazorRouting`, `RazorModules` | Placeholder |
| `RazorModules` | `RazorCore`, `RazorRouting` | Placeholder |
| `RazorConsole` | `RazorCore`, `RazorRouting` | Placeholder |
| `RazorInertia` | `RazorHTTP` | Placeholder |
| `RazorJavaScript` | — | Placeholder |
| `RazorDemo` | `Razor`, `RazorCore`, SwiftNIO | Demo funcional |

---

## API pública principal

### `Request`

- Línea de petición: `method`, `uri`, `path`.
- Headers y cookies: `headers`, `header(_:)`, `get(_:)`, `cookies`, `cookie(_:)`.
- Query: `queryString`, `queryParameters` (`QueryString`), `query` (primer valor), `queryValue(_:)`.
- Routing: `params` (`PathParameters`), `param(_:)`.
- Body: `body`, `bodyData`, `text()`, `json(_:)`, `jsonObject()`, `form()`.
- Conexión: `url`, `scheme`, `isSecure`, `host`, `hostname`, `ips`, `ip`, `remoteAddress`.
- Negociación: `contentType`, `contentLength`, `userAgent`, `authorization`, `isXHR`, `is(_:)`, `accepts(_:)`.

### `Response`

- Estado y headers: `status`, `headers`, `header(_:)`, `get(_:)`, `contentType`, `contentLength`, `location`, `isOk`, `ok`, `isRedirect`, `statusText`.
- Body: `body`, `bodyData`, `text()`, `json(_:)`, `jsonObject()`.
- Constructores: `text(_:)`, `html(_:)`, `json(_:)`, `jsonObject(_:)`, `redirect(to:)`, `empty()`, `noContent()`.

### Routing

- `RouteBuilder`: router por defecto.
- `Router`: `route(_:_:handler:)`, `get/post/put/patch/delete/head/options`, `prefix(_:_:)`, `routes`, `routeTable`, `routeList`, `dump()`.
- `Controller` / `BaseController`: `prefix` y `routes(on:)`.
- `RouteCollection`: contrato para registrar rutas.
- `RoutePattern`: segmentos literales y `:param`.
- `RouteMatcher`: matching por método y path, con prioridad para la ruta más literal.
- `RouteDispatcher`: `dispatch(_:) async throws -> Response`.
- `Middleware` y `MiddlewarePipeline`: composición alrededor del handler.

### `Fetch`

Cliente HTTP basado en `URLSession` que devuelve la `Response` del framework:

```swift
let response = try await Fetch.get("https://dummyjson.com/users?limit=1")
```

### `Application`

- `Application.configure(configuration:)`.
- `withRouting(_:)`, `withController(_:)`.
- `routes`, `routeTable`, `routeList`, `dump()`.
- `dispatcher(middleware:)`.
- `run()` y `stop()`.

`Server` es público como tipo, pero su ciclo de vida (`start`, `wait`, `stop`, `shutdown`) es `package`: se usa a través de `Application`.

---

## Pruebas

```bash
swift test
```

Resultado esperado con el puerto 3000 libre: **119 tests en 25 suites**.

> **Importante:** `ServerIntegrationTests` usa la dirección fija `127.0.0.1:3000`. Si `swift run RazorDemo` está corriendo, cuatro de esos tests fallan con `Address already in use (errno: 48)`. Detén el demo antes de ejecutar la suite.

Ejecutar una sola suite:

```bash
swift test --filter RouteDispatcherTests
swift test --filter QueryStringTests
```

---

## Formato

El proyecto usa `swift-format` con `.swift-format`:

```bash
# Comprobar
swift format lint --configuration .swift-format --recursive Sources Tests

# Aplicar
swift format --in-place --configuration .swift-format --recursive Sources Tests
```

---

## Limitaciones conocidas

- `Application.run()` bloquea y no instala manejadores de señales; `Ctrl+C` no ejecuta `stop()`.
- Las rutas se resuelven al arrancar; no hay recarga en caliente.
- `Application.run()` arranca sin middleware. El pipeline existe y se puede usar con `app.dispatcher(middleware:)`, pero todavía no está conectado al servidor.
- El adaptador HTTP acumula todo el body en memoria, sin límite de tamaño ni soporte para `Expect: 100-continue`.
- Los errores de handler se convierten en `500 Internal Server Error` con texto plano.
- `404` y `405` tienen cuerpo fijo y no son personalizables.
- Un `HEAD` escribe body igualmente.
- No hay TLS, HTTP/2, archivos estáticos, sesiones ni cookies de respuesta.
- `HTTPerverHandler` conserva un typo en el nombre (pendiente de renombrar a `HTTPRequestHandler`).
- `Sources/RazorRouting/RouteHandler.swift` tiene un `import RazorRouting` innecesario que genera un warning.
- No hay CI configurada ni archivo `LICENSE`.

---

## Solución de problemas

### `Address already in use (errno: 48)`

El puerto `3000` está ocupado, normalmente por el propio demo:

```bash
lsof -nP -iTCP:3000 -sTCP:LISTEN
kill <PID>
```

O cambia el puerto con `Application.configure(configuration: .init(port: 8080))` (o `PORT=8080` para el demo).

### `curl: (7) Failed to connect`

El servidor no está levantado o escucha en otro host/puerto. Revisa la salida de `swift run RazorDemo` y prueba:

```bash
curl -i http://127.0.0.1:3000/api/hola
```

### `GET /users` falla

El demo llama a `https://dummyjson.com`. Sin salida a internet (también dentro de Docker), el handler responde `500`.

### El contenedor arranca pero el puerto no responde

Asegúrate de publicar el puerto con `-p 3000:3000`. Dentro de la imagen el demo escucha en `0.0.0.0`; si sobrescribes `HOST`, mantenlo en `0.0.0.0` para aceptar tráfico desde fuera del contenedor.

---

## Documentación

- `architecture.md`: decisiones de arquitectura y estado real de cada subsistema.
- `AGENTS.md`: reglas de tecnología, estilo, concurrencia y calidad.
- `README.md`: versión en inglés de este documento.

---

## Contribuir

1. Lee `AGENTS.md` y `architecture.md` antes de cambiar decisiones estructurales.
2. Mantén Swift como lenguaje principal y SwiftNIO como transporte HTTP.
3. No añadas dependencias de terceros sin una necesidad concreta y justificada.
4. Añade pruebas para cada comportamiento nuevo.
5. Ejecuta `swift build`, `swift test` y el formateador antes de abrir un PR.
6. Actualiza `architecture.md` cuando cambie una decisión arquitectónica.

---

## Licencia

Todavía no hay un archivo `LICENSE`. Hasta que se defina una licencia, el código no debe considerarse distribuible.
