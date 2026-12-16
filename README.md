# Razor Web

Framework backend en **Swift** construido sobre **SwiftNIO**. Incluye routing imperativo, un dispatcher de rutas, tipos HTTP propios y un servidor HTTP/1.1 funcional.

La dirección del proyecto toma ideas de Laravel (convenciones, controladores), NestJS (encapsulación y módulos) y Fastify (composición de funcionalidades), manteniendo las decisiones explícitas y sin dependencias de terceros más allá de SwiftNIO.

> **Estado: alfa.** El camino HTTP completo funciona: servidor → adaptador → dispatcher → handler → respuesta. Módulos, providers, Inertia, JavaScriptCore, consola y tooling todavía son placeholders.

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
| Middleware | Pipeline implementado; no se configura desde `Application.run()` |
| Ciclo de vida de `Application` | `run()` y `stop()` básicos, sin apagado ordenado por señal |
| Módulos y providers | Placeholder |
| Inertia y SSR con JavaScriptCore | Placeholder |
| Consola, generador y build plugin | Placeholder |

---

## Requisitos

- **Swift 6.2** o superior (probado con 6.2.4).
- **macOS 26** (plataforma declarada en `Package.swift`).
- **SwiftNIO 2.106.0** (fijado en `Package.resolved`).

Comprueba tu toolchain con:

```bash
swift --version
```

---

## Puesta en marcha

### 1. Clonar y compilar

```bash
git clone https://github.com/<usuario>/razor-web.git
cd razor-web
swift package resolve
swift build
```

La primera compilación descarga SwiftNIO y puede tardar unos minutos.

### 2. Levantar el servidor de ejemplo

```bash
swift run RazorDemo
```

Salida esperada:

```text
[Razor] Server state: initialized → starting
[Razor] Server state: starting → running
```

El demo escucha en `http://127.0.0.1:3000` y bloquea la terminal hasta que lo detengas con `Ctrl+C`.

### 3. Probar los endpoints

| Método | Ruta | Descripción |
| --- | --- | --- |
| `POST` | `/da` | Devuelve `da` como texto plano |
| `GET` | `/users` | Consulta `https://dummyjson.com/users?limit=1` y devuelve el array `users` en JSON |
| `GET` | `/api/hola` | Devuelve `Hola` como texto plano |

```bash
curl -i http://127.0.0.1:3000/da -X POST
curl -i http://127.0.0.1:3000/users
curl -i http://127.0.0.1:3000/api/hola
```

> `GET /users` necesita conexión a internet porque el demo hace una petición saliente con `Fetch`.

### 4. Detener el servidor

```bash
Ctrl+C
```

`Ctrl+C` termina el proceso sin ejecutar el apagado ordenado de `Application.stop()`.

---

## Cómo se usa el framework

### Crear la aplicación y registrar rutas

```swift
import RazorCore
import RazorHTTP

@main
struct App {
    static func main() async throws {
        let app = Application.configure()

        app.withRouting { routing in
            routing.web {
                $0.get("/") { _ in
                    Response.text("Hola")
                }

                $0.get("/users/:id") { request in
                    let id = request.param("id") ?? ""
                    let page = request.queryValue("page") ?? "1"
                    return Response.text("user \(id) page \(page)")
                }

                $0.post("/users") { request in
                    let body = try request.text()
                    return Response.text("created: \(body)", status: 201)
                }
            }
        }

        try app.run()
    }
}
```

`routing.web`, `routing.api` y `routing.routes` son alias del mismo registro; todavía no aplican prefijos ni middleware distintos.

### Prefijos y grupos

```swift
app.withRouting { routing in
    routing.routes { router in
        router.prefix("/api") { api in
            api.get("/health") { _ in
                Response.text("ok")
            }
            api.get("/version") { _ in
                Response.text("0.1.0")
            }
        }
    }
}
```

Las rutas quedan registradas con su path completo: `/api/health` y `/api/version`.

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
            Response.text("user \(request.param("id") ?? "")")
        }
    }
}

app.withController(UsersController())
```

También se puede implementar `RouteCollection` directamente si no se necesita `prefix`.

### Ver las rutas registradas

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
    └── hola [GET]
```

### Despachar sin servidor

El dispatcher también se puede usar de forma programática, por ejemplo en pruebas:

```swift
let response = try await app.dispatcher().dispatch(
    Request(method: .GET, uri: "/users/42?page=2")
)

print(response.status)
print(try response.text())
```

### Configurar puerto y host

```swift
let app = Application.configure(
    configuration: .init(port: 8080, host: "0.0.0.0")
)
```

Por defecto: `127.0.0.1:3000`.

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
2. `HTTPerverHandler` acumula el `head` y los fragmentos de `body` de la petición.
3. Al recibir `.end` construye un `Request` con método, URI, headers, body y dirección remota.
4. `RouteDispatcher` busca la ruta con `RouteMatcher`, inyecta los `PathParameters` en `request.params`, ejecuta el `MiddlewarePipeline` y llama al `RouteHandler`.
5. El adaptador escribe `head`, `body` y `end` de la `Response` en el canal.
6. Si no hay ruta se devuelve `404`; si el path existe con otros métodos, `405` con header `Allow`. Si el handler lanza un error, se devuelve `500 Internal Server Error`.

> Los diagramas están en Mermaid estándar, así que GitHub los renderiza y puedes editarlos en cualquier editor de Mermaid, por ejemplo [Archyne](https://github.com/archyne/archyne).

---

## Estructura del repositorio

```text
razor-web/
├── Package.swift
├── Package.resolved
├── .swift-format
├── AGENTS.md                    # reglas de trabajo para agentes y contribuidores
├── architecture.md              # documento de arquitectura y estado real
├── Sources/
│   ├── Razor/                   # librería umbrella (placeholder)
│   ├── RazorCore/               # Application (routing + servidor)
│   ├── RazorHTTP/               # Request, Response, Server, Fetch, adaptador HTTP
│   ├── RazorRouting/            # Router, matcher, dispatcher, middleware, controladores
│   ├── RazorModules/            # placeholder
│   ├── RazorConsole/            # placeholder
│   ├── RazorInertia/            # placeholder
│   ├── RazorJavaScript/         # placeholder
│   └── RazorDemo/               # ejecutable de ejemplo
├── Tests/
│   ├── RazorHTTPTests/
│   ├── RazorRoutingTests/
│   ├── RazorCoreTests/
│   └── ...                      # targets de prueba vacíos para lo pendiente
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
- `Router`: `route(_:_:handler:)`, helpers `get/post/put/patch/delete/head/options`, `prefix(_:_:)`, `routes`, `routeTable`, `routeList`, `dump()`.
- `Controller` / `BaseController`: `prefix` y `routes(on:)`.
- `RouteCollection`: contrato para registrar rutas.
- `RoutePattern`: segmentos literales y `:param`.
- `RouteMatcher`: matching por método y path, con prioridad para rutas más literales.
- `RouteDispatcher`: `dispatch(_:) async throws -> Response`.
- `Middleware` y `MiddlewarePipeline`: composición alrededor del handler.

### `Fetch`

Cliente HTTP basado en `URLSession` con la misma `Response` del framework:

```swift
let response = try await Fetch.get("https://dummyjson.com/users?limit=1")
let users = try response.json(UserResponse.self)
```

También dispone de `post`, `put`, `patch`, `delete`, `head`, `options` y `request(_:options:)`.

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

Estado esperado con el puerto libre: **119 tests en 25 suites**.

> **Importante:** los tests de `ServerIntegrationTests` levantan el servidor en el puerto fijo `127.0.0.1:3000`. Si `swift run RazorDemo` está corriendo, cuatro de esos tests fallan con `Address already in use (errno: 48)`. Detén el demo antes de ejecutar la suite.

Para ejecutar solo una suite:

```bash
swift test --filter RouteDispatcherTests
swift test --filter QueryStringTests
```

---

## Formato y estilo

El proyecto usa `swift-format` con la configuración de `.swift-format`:

```bash
# Comprobar
swift format lint --configuration .swift-format --recursive Sources Tests

# Aplicar cambios
swift format --in-place --configuration .swift-format --recursive Sources Tests
```

---

## Limitaciones conocidas

- `Application.run()` bloquea y no instala manejadores de señales; `Ctrl+C` no ejecuta `stop()`.
- El dispatcher se construye al arrancar: no hay recarga de rutas en caliente.
- `Application.run()` arranca sin middleware. El pipeline existe y se puede usar construyendo el dispatcher a mano con `app.dispatcher(middleware:)`, pero todavía no está conectado al servidor.
- El adaptador HTTP acumula todo el body en memoria, sin límite de tamaño ni soporte para `Expect: 100-continue`.
- Los errores de handler se convierten en `500 Internal Server Error` con texto plano.
- `404` y `405` tienen cuerpo fijo y no son personalizables.
- Un `HEAD` escribe body igualmente.
- No hay TLS, HTTP/2, archivos estáticos, sesiones ni cookies de respuesta.
- `HTTPerverHandler` conserva un typo en el nombre (pendiente de renombrar a `HTTPRequestHandler`).
- `Sources/RazorRouting/RouteHandler.swift` tiene un `import RazorRouting` innecesario que genera un warning de compilación.
- No hay CI configurada ni archivo `LICENSE`.

---

## Solución de problemas

### `Address already in use (errno: 48)`

El puerto `3000` está ocupado, normalmente por el propio demo:

```bash
lsof -nP -iTCP:3000 -sTCP:LISTEN
kill <PID>
```

También puedes cambiar el puerto del demo con `Application.configure(configuration: .init(port: 8080))`.

### `curl: (7) Failed to connect`

El servidor no está levantado o escucha en otro host/puerto. Revisa la salida de `swift run RazorDemo` y confirma con:

```bash
curl -i http://127.0.0.1:3000/
```

### `GET /users` devuelve error

El demo depende de `https://dummyjson.com`. Sin conexión a internet, la petición saliente falla y el handler responde `500`.

---

## Documentación

- `architecture.md`: decisiones de arquitectura y estado real de cada subsistema.
- `AGENTS.md`: reglas de tecnología, estilo, concurrencia y calidad.
- Este README: arranque rápido y referencia de uso.

---

## Contribuir

1. Lee `AGENTS.md` y `architecture.md` antes de cambiar decisiones estructurales.
2. Mantén Swift como lenguaje principal y SwiftNIO como transporte HTTP.
3. No añadas dependencias de terceros sin una necesidad justificada.
4. Añade pruebas para cada comportamiento nuevo.
5. Ejecuta `swift build`, `swift test` y el linter de formato antes de abrir un PR.
6. Si cambia una decisión arquitectónica, actualiza `architecture.md`.

---

## Licencia

Todavía no hay un archivo `LICENSE` en el repositorio. Hasta que se defina una licencia, el código no debe considerarse distribuible.
