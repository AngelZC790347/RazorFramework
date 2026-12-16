# Arquitectura del framework

> Documento de arquitectura evolutivo. Describe las decisiones acordadas para el framework y su estado real en el repositorio. Las secciones distinguen explícitamente entre lo **implementado**, lo **parcial** y lo **pendiente**. Las decisiones pueden modificarse cuando exista una razón técnica y queden reflejadas aquí.

**Estado actual:** el núcleo HTTP, el routing imperativo, el dispatcher de rutas, el ciclo de vida básico de `Application` y el adaptador HTTP del servidor están implementados. Los módulos, providers, Inertia, JavaScriptCore, la consola y el scaffolding todavía no existen o son placeholders.

## 1. Visión del proyecto

Construir un framework backend en **Swift**, basado en **SwiftNIO**, con integración de **Inertia.js** y **JavaScriptCore** para renderizado del lado del servidor (SSR).

La experiencia de desarrollo combinará ideas de:

- **Laravel:** convenciones, estructura de proyecto, rutas directas, controladores, middleware y providers.
- **NestJS:** módulos, encapsulación y composición de dependencias.
- **Fastify:** plugins, grupos de rutas y encapsulación de funcionalidades.
- **Swift:** protocolos, tipos concretos, control explícito de dependencias y concurrencia moderna.

El framework no debe copiar literalmente ninguno de estos modelos. Debe ofrecer una API idiomática de Swift y mantener separadas las responsabilidades de aplicación, HTTP, módulos, Inertia y ejecución JavaScript.

## 2. Principios arquitectónicos

1. **Imperativo primero.** La primera versión no utiliza macros.
2. **Declarativo después.** Las futuras macros deberán generar o facilitar el uso de la API imperativa existente, sin introducir un segundo sistema de ejecución.
3. **Módulos opcionales.** Una aplicación pequeña puede declarar rutas directamente sin crear módulos.
4. **Módulos como paquetes.** Cada módulo de dominio podrá distribuirse como un Swift Package independiente.
5. **Un solo motor de routing.** Las rutas globales, de controladores y de módulos acabarán en el mismo sistema de routing.
6. **Encapsulación real.** Cada paquete expondrá una API pública mínima y mantendrá su implementación interna oculta.
7. **Composición explícita.** Evitar un contenedor mágico o una arquitectura basada en reflexión. Los registros y las dependencias deben ser comprensibles.
8. **Separación de responsabilidades.** SwiftNIO, HTTP, routing, Inertia y JavaScriptCore no deben quedar acoplados innecesariamente.
9. **Sin dependencias de terceros por defecto.** Priorizar APIs nativas y dependencias justificadas. SwiftNIO es la base de transporte elegida.
10. **Evolución incremental.** No introducir abstracciones, protocolos o paquetes independientes sin una necesidad demostrable.

## 3. Arquitectura de alto nivel

### 3.1 Estado implementado

```text
                         Application
                              |
              +---------------+----------------+
              |                                |
       Server (SwiftNIO)                  Routing
              |                                |
   pipeline de conexiones             Router / RouteBuilder
   HTTP/1 activado por defecto                 |
              |                          RouteRegistry
              |                                |
              |                    Route(method, path, handler)
              |                                |
              |                        RouteDispatcher
              |                                |
              |                +---------------+---------------+
              |                |               |               |
              |         RouteMatcher   MiddlewarePipeline  RouteHandler
              |                |
              |          RoutePattern
              |
   cliente ── HTTP/1.1 ──▶ pipeline del servidor
                              ├─ HTTPResponseEncoder
                              ├─ ByteToMessageHandler(HTTPRequestDecoder)
                              ├─ HTTPServerPipelineHandler
                              ├─ ChannelTrackingHandler
                              └─ HTTPerverHandler ── Request ──▶ RouteRequestHandler
                                                                  = RouteDispatcher
```

Puntos importantes del estado actual:

- `Application` contiene un `Server` y un `Routing`.
- `Server` gestiona el ciclo de vida de SwiftNIO, canales y pipeline de conexión.
- `Routing` registra rutas y handlers.
- `Dispatcher` es la abstracción de despacho y `RouteDispatcher` su implementación actual.
- `RouteDispatcher` resuelve método + path, extrae `PathParameters`, aplica `MiddlewarePipeline` y ejecuta el `RouteHandler`.
- El dispatcher devuelve `404` cuando no hay ruta y `405` con `Allow` cuando el path existe con otros métodos.
- `QueryString` y `PathParameters` viven en `RazorHTTP` y se usan desde `Request`.
- `Middleware` y `MiddlewarePipeline` ya se ejecutan dentro de `RouteDispatcher`, pero no existe configuración global, por grupo o por módulo.
- `HTTPerverHandler` convierte `HTTPServerRequestPart` en `Request`, acumula el body y escribe la `Response` en el canal.
- `RouteRequestHandler` conecta el servidor con `RouteDispatcher`; `Application.run()` instala ese handler en el pipeline.
- Los errores lanzados por la ruta se convierten en `500 Internal Server Error` en el adaptador.

El camino HTTP completo funciona de punta a punta; la deuda principal es configurar middleware desde `Application` y ampliar el ciclo de vida (apagado por señal, TLS, límites de body).

### 3.2 Subsistemas planificados

Inertia y JavaScriptCore se integrarán como subsistemas:

```text
Controller
    |
    v
Inertia response
    |
    +---- Navegación normal / respuesta JSON
    |
    +---- SSR solicitado
              |
              v
       SSR abstraction
              |
              v
       JavaScriptCore runtime
              |
              v
       Bundle SSR de Vue o React
              |
              v
          HTML final
```

JavaScriptCore no debe ser una dependencia obligatoria del servidor HTTP ni del router. Inertia debe poder responder sin ejecutar JavaScriptCore cuando no se requiera SSR.

Actualmente los targets `RazorInertia` y `RazorJavaScript` existen, pero sus archivos están vacíos.

## 4. Estructura del repositorio del framework

La distribución se organiza como un Swift Package con targets separados. No todos los targets tienen implementación todavía.

### 4.1 Targets actuales

```text
Sources/
├── Razor/
│   └── Razor.swift                     # target umbrella, vacío
├── RazorCore/
│   ├── Application.swift               # implementado
│   ├── Configuration.swift             # placeholder vacío
│   ├── Container.swift                 # placeholder vacío
│   ├── Environment.swift               # placeholder vacío
│   └── ServiceProvider.swift           # placeholder vacío
├── RazorHTTP/
│   ├── Fetch.swift                     # cliente HTTP basado en URLSession
│   ├── HTTPHandlers.swift              # handlers internos de pipeline NIO
│   ├── HTTPHeaders.swift               # tipo propio de headers
│   ├── HTTPMethod.swift                # tipo propio de métodos
│   ├── HTTPServer.swift                # servidor SwiftNIO
│   ├── HTTPStatus.swift                # placeholder vacío
│   ├── PathParameters.swift            # parámetros de ruta propios
│   ├── QueryString.swift               # parser de query params
│   ├── Request.swift                   # request propio
│   └── Response.swift                  # response propio
├── RazorRouting/
│   ├── Controller.swift                # clase base de controladores
│   ├── Dispatcher.swift                # abstracción de despacho
│   ├── Middleware/
│   │   ├── Middleware.swift            # protocolo Middleware
│   │   └── MiddlewarePipeline.swift    # composición de middleware
│   ├── Route.swift                     # método, ruta y handler
│   ├── RouteBuilder.swift              # router por defecto
│   ├── RouteCollection.swift           # contrato de colección de rutas
│   ├── RouteDispatcher.swift           # dispatcher basado en rutas
│   ├── RouteHandler.swift              # typealias del handler
│   ├── RouteMatcher.swift              # matching de método + path
│   ├── RoutePattern.swift              # patrón compilado de path
│   ├── RouteRegistry.swift             # registro ordenado de rutas
│   ├── RouteTree.swift                 # dump en forma de árbol
│   ├── Router.swift                    # protocolo de routing
│   └── Routing.swift                   # fachada pública de routing
├── RazorModules/
│   ├── ApplicationModules.swift        # placeholder vacío
│   ├── Module.swift                    # placeholder vacío
│   ├── ModuleContext.swift             # placeholder vacío
│   ├── ModuleDescriptor.swift          # placeholder vacío
│   └── ModuleRegistry.swift            # placeholder vacío
├── RazorConsole/
│   ├── Command.swift                   # placeholder vacío
│   ├── ConsoleApplication.swift        # placeholder vacío
│   └── Commands/
│       └── RouteListCommand.swift      # placeholder vacío
├── RazorInertia/
│   ├── Inertia.swift                   # placeholder vacío
│   ├── InertiaResponse.swift           # placeholder vacío
│   ├── Page.swift                      # placeholder vacío
│   ├── Props.swift                     # placeholder vacío
│   └── SSR.swift                       # placeholder vacío
├── RazorJavaScript/
│   ├── JavaScriptContext.swift         # placeholder vacío
│   ├── JavaScriptExecutor.swift        # placeholder vacío
│   └── JavaScriptRuntime.swift         # placeholder vacío
└── RazorDemo/
    ├── Logging.swift
    └── RazorDemo.swift                 # ejemplo ejecutable de routing
```

### 4.2 Dependencias entre targets

```text
Razor
├── RazorCore
├── RazorHTTP
├── RazorRouting
└── RazorModules

RazorCore
├── RazorHTTP
└── RazorRouting

RazorRouting
└── RazorHTTP

RazorHTTP
├── NIOCore
├── NIOPosix
└── NIOHTTP1

RazorModules
├── RazorCore
└── RazorRouting

RazorConsole
├── RazorCore
└── RazorRouting

RazorInertia
└── RazorHTTP

RazorJavaScript
└── (sin dependencias)

RazorDemo
├── Razor
├── RazorCore
└── NIOCore / NIOHTTP1 (declarados)
```

Reglas actuales:

- SwiftNIO queda confinado a `RazorHTTP` en el código implementado.
- `RazorRouting` depende de `RazorHTTP` porque sus handlers producen `Response` y consumen `Request`.
- `RazorCore` depende de `RazorRouting` para montar `Application`.
- `RazorModules`, `RazorInertia`, `RazorJavaScript` y `RazorConsole` todavía no participan del runtime.

### 4.3 Estado de implementación

| Área | Estado |
|---|---|
| `Application` | Implementado el montaje básico con `Server` y `Routing` |
| HTTP request/response | Implementado, incluyendo `QueryString` y `PathParameters` |
| Tipos HTTP propios | `HTTPMethod` y `HTTPHeaders` implementados |
| Servidor SwiftNIO | Implementado con HTTP/1, adaptador `HTTPServerRequestPart` → `Request` y `RouteRequestHandler` |
| Routing imperativo | Implementado: registro, prefijos, controladores y dump |
| Handlers de ruta | Implementados como closures async |
| Matching de rutas | Implementado con `RouteMatcher` y `RoutePattern` |
| Dispatcher | `Dispatcher` y `RouteDispatcher` implementados |
| Middleware | Protocolo y pipeline implementados, ejecutados por `RouteDispatcher`; sin configuración por ruta o grupo |
| Módulos | No implementados; solo archivos vacíos |
| Providers / contenedor | No implementados; solo archivos vacíos |
| Ciclo de vida de aplicación | Básico: `Application.run()` bloquea y `Application.stop()` cierra el servidor; sin apagado por señal |
| Inertia | No implementado; solo target y placeholders |
| JavaScriptCore / SSR | No implementado; solo target y placeholders |
| Console | No implementado; solo target y placeholders |
| Scaffolding | No implementado |

### 4.4 Frontera con SwiftNIO

La intención es que la API pública no dependa de los tipos HTTP de NIO. Estado actual:

- **Aislados:** `HTTPMethod` y `HTTPHeaders` son tipos propios. Sus conversiones a `NIOHTTP1` son `package`.
- **Aislados:** `QueryString` y `PathParameters` son tipos propios y no dependen de SwiftNIO.
- **Aislados:** `Response.httpStatus` y `Response.head` son `package`.
- **Aislados:** `Request.init(head:)` y `Response.init(head:)` son `package`.
- **Todavía visibles:** `Request.body` y `Response.body` usan `ByteBuffer`; `Request.remoteAddress` usa `SocketAddress`; `Response.version` usa `HTTPVersion`.

Envolver esos tipos es una decisión pendiente. No se debe asumir que la frontera NIO está completamente cerrada.

Opción de socket importante: `Server` aplica `TCP_NODELAY` con `.tcpOption(.tcp_nodelay)`. No debe usarse `.socketOption(.tcp_nodelay)`: se envía a nivel `SOL_SOCKET` con el número de opción `1`, que en Linux corresponde a `SO_DEBUG`, requiere `CAP_NET_ADMIN` y hace que todo canal aceptado se cierre. El fallo es silencioso, así que las pruebas de integración del servidor deben ejecutarse también en Linux.

### 4.5 Pruebas

Actualmente existen pruebas para:

- `RazorHTTP`: métodos, headers, request, response, fetch, servidor, pipeline, `QueryString` y `PathParameters`.
- `RazorRouting`: registro de rutas, handlers, prefijos, controladores, árbol de rutas, registry, middleware, `RoutePattern`, `RouteMatcher` y `RouteDispatcher`.
- `RazorCore`: regresión del montaje de `Application`, controladores y creación del dispatcher.

También existen targets y archivos de prueba vacíos para módulos, consola, Inertia, JavaScript, integración y test support.

Estado verificado: **119 tests en 25 suites**.

## 5. Estructura del proyecto generado

> Esta sección describe el scaffolding objetivo. Todavía no existe un generador de proyectos.

El scaffolding inicial de una aplicación tendrá esta forma:

```text
Blog/
├── Package.swift
├── Sources/
│   └── App/
│       ├── Application.swift
│       ├── Bootstrap.swift
│       ├── Routes/
│       │   ├── Web.swift
│       │   └── API.swift
│       ├── Providers/
│       │   └── AppServiceProvider.swift
│       ├── Middleware/
│       │   └── AppMiddleware.swift
│       └── Modules/
│           └── AppModules.swift
├── Resources/
│   └── Views/
│       └── app.html
├── frontend/
│   ├── app.ts
│   └── Pages/
├── public/
├── Config/
├── Database/
│   └── Migrations/
└── Tests/
```

### Responsabilidades

| Archivo o directorio | Responsabilidad |
|---|---|
| `Application.swift` | Crear y configurar la aplicación. |
| `Bootstrap.swift` | Coordinar el registro e inicialización. |
| `Routes/` | Declarar rutas globales de la aplicación. |
| `Providers/` | Registrar servicios compartidos de la aplicación. |
| `Middleware/` | Declarar middleware global. |
| `Modules/AppModules.swift` | Convención del scaffolding para registrar módulos. |
| `Resources/Views/app.html` | Documento HTML base de Inertia. |
| `frontend/` | Código cliente de Vue o React e integración Inertia. |
| `public/` | Recursos públicos servidos estáticamente. |
| `Config/` | Configuración de la aplicación. |
| `Database/Migrations/` | Migraciones de base de datos. |
| `Tests/` | Pruebas de la aplicación. |

`AppModules.swift` es una convención útil, no un requisito del runtime. La API debe permitir registrar módulos desde cualquier punto válido de composición.

## 6. Dos estilos de construcción de aplicaciones

La dirección es ofrecer dos estilos sobre la misma infraestructura. **Hoy solo existe el estilo router-first.**

### 6.1 Router-first: sin módulos obligatorios

Adecuado para aplicaciones pequeñas, servicios HTTP y APIs. Es el único estilo implementado.

```swift
import RazorCore
import RazorHTTP

let app = Application.configure()

app.withRouting { routing in
    routing.web {
        $0.get("/") { _ in
            Response.text("Hola")
        }

        $0.put("/users/:id") { request in
            Response.text("Actualizando \(request.param("id") ?? "")")
        }
    }
}

app.dump()
```

API actual de `Application`:

```swift
Application.configure(configuration:)
app.withRouting { routing in ... }
app.withController(controller)
app.routes
app.routeTable
app.routeList
app.dump()
app.dispatcher(middleware:)
app.run()
app.stop()
```

`Routing` expone:

```swift
routing.web { ... }
routing.api { ... }
routing.routes { ... }
routing.routes(collection)
routing.route(method, path, handler:)
routing.dispatcher(middleware:)
```

También se puede despachar una petición de forma programática, sin servidor:

```swift
let response = try await app.dispatcher().dispatch(
    Request(method: .GET, uri: "/users/42?page=2")
)
```

Limitaciones actuales:

- `Application.run()` bloquea el hilo llamador y no instala manejadores de señales; `Ctrl+C` no ejecuta `stop()`.
- `Server` no expone su ciclo de vida (`start`, `wait`, `stop`, `shutdown`) fuera del paquete; se usa a través de `Application`.
- `Application.configure()` crea el servidor con `http1: true` e instala el adaptador al arrancar.
- El servidor entrega peticiones al dispatcher, pero `Application` todavía no permite configurar middleware global.

### 6.2 Module-first: aplicación modular

> Diseño objetivo. `RazorModules` contiene solo placeholders; esta API no está implementada.

```swift
let app = Application.configure()

app.withModules {
    UserModule()
    AuthModule()
}

app.withRoutes { routes in
    routes.get("/") { _ in Response.text("Home") }
}
```

Ambos estilos deberán compartir el mismo router, el mismo pipeline HTTP y el mismo mecanismo de resolución de dependencias.

## 7. Contrato de módulos

> Estado: no implementado. `Sources/RazorModules/Module.swift` y el resto de archivos del target están vacíos.

El contrato propuesto inicialmente era un protocolo restringido a tipos de referencia:

```swift
public protocol Module: AnyObject {
    func configure(_ module: ModuleBuilder)
}
```

Ejemplo conceptual de un módulo:

```swift
public final class UserModule: Module {
    public init() {}

    public func configure(_ module: ModuleBuilder) {
        module.withRoutes { routes in
            UserRoutes.register(routes)
        }

        module.withProviders { providers in
            providers.register(UserRepository())
            providers.register(UserService())
        }
    }
}
```

Las firmas definitivas de `ModuleBuilder`, `RoutesBuilder` y el registro de providers deberán ajustarse a las restricciones reales de Swift y SwiftNIO.

### Responsabilidades de un módulo

- Registrar sus rutas.
- Registrar sus dependencias/providers.
- Añadir middleware al ámbito que corresponda.
- Inicializar recursos propios cuando el ciclo de vida lo permita.
- Liberar sus recursos al detener la aplicación.

### Encapsulación

Cada módulo podrá ser un paquete Swift independiente:

```text
Modules/
└── Users/
    ├── Package.swift
    ├── Sources/
    │   └── Users/
    │       ├── UserModule.swift
    │       ├── Routes/
    │       │   └── UserRoutes.swift
    │       ├── Controllers/
    │       │   └── UserController.swift
    │       ├── Services/
    │       │   └── UserService.swift
    │       ├── Repositories/
    │       │   └── UserRepository.swift
    │       └── Models/
    │           └── User.swift
    └── Tests/
```

El producto público del paquete será, por ejemplo, `Users`. El consumidor importará ese producto y registrará `UserModule`.

Los controladores, servicios, repositorios y modelos que no necesiten formar parte de la API del paquete permanecerán `internal` o con el nivel de acceso más restrictivo posible.

**Restricción de Swift:** `package` access solo permite acceso dentro del mismo paquete Swift. No permite compartir directamente tipos `package` entre paquetes independientes. Las fronteras entre paquetes deben diseñarse mediante APIs públicas pequeñas y estables.

## 8. Ámbitos y visibilidad

Deben distinguirse tres conceptos:

### Application scope

Contiene recursos y registros globales. Implementado parcialmente:

- `Application` mantiene `Server` y `Routing`.
- Las rutas se registran mediante `withRouting` / `withController`.
- No existe todavía un registro de providers, middleware global ni configuración avanzada.
- `Configuration` solo contiene `port` y `host` como struct anidado dentro de `Application`.

### Module scope

Cada módulo podrá tener:

- Rutas propias.
- Providers propios.
- Middleware propio o asociado a grupos de rutas.
- Estado y recursos internos.

Estado actual: no implementado.

### Shared services

Los módulos podrán consumir servicios compartidos cuando se registren y expongan explícitamente, por ejemplo:

- Logger.
- Database.
- Cache.
- Configuration.
- Inertia.
- SSR service.

Estado actual: no existe contenedor de servicios. `Container.swift` está vacío.

Los servicios internos de un módulo no deben quedar automáticamente visibles para los demás módulos.

No confundir visibilidad de Swift con visibilidad de dependencias: que un tipo sea `public` no implica que deba registrarse globalmente en el contenedor.

## 9. Routing y encapsulación

### 9.1 Implementado

Existe un único motor de routing compuesto por:

- `Router`: protocolo con `route`, verbos HTTP y `prefix`.
- `RouteBuilder`: implementación por defecto.
- `RouteRegistry`: almacén ordenado de rutas.
- `Route`: método, path completo y handler.
- `RouteHandler`: closure `@Sendable (Request) async throws -> Response`.
- `Routing`: fachada pública usada por `Application`.
- `RouteCollection`: contrato para colecciones de rutas.
- `Controller` / `BaseController`: clase base con `prefix` y `routes(on:)`.
- `RouteTree`: representación del árbol de rutas.
- `RoutePattern`: patrón compilado de path con segmentos literales y `:param`.
- `RouteMatcher`: matching por método y path, con extracción de parámetros.
- `Dispatcher`: abstracción `dispatch(_:) async throws -> Response`.
- `RouteDispatcher`: implementación que ejecuta el handler y aplica middleware.
- `Middleware` y `MiddlewarePipeline`: pipeline ejecutado por `RouteDispatcher`.

#### Registro compuesto

Todos los verbos delegan en un único método:

```swift
mutating func route(
    _ method: HTTPMethod,
    _ path: String,
    handler: @escaping RouteHandler
)
```

Los helpers actuales son:

```swift
get, post, put, patch, delete, head, options
```

Ejemplo:

```swift
router.get("/users") { request in
    Response.text("List users")
}

router.put("/users/:id") { request in
    Response.text("Update \(request.param("id") ?? "")")
}

router.route(.CONNECT, "/tunnel", handler: handler)
```

#### Prefijos

`prefix` crea un `RouteBuilder` hijo con el prefijo resuelto y fusiona sus rutas en el padre:

```swift
routing.web {
    $0.prefix("/api") { api in
        api.get("/health") { _ in Response.text("ok") }
        api.prefix("/v1") { v1 in
            v1.post("/users") { _ in Response.text("created", status: 201) }
        }
    }
}
```

Las rutas resultantes conservan el path completo: `/api/health`, `/api/v1/users`.

#### QueryString y PathParameters

`RazorHTTP` incorpora dos tipos propios para los datos de una petición:

```swift
public struct QueryString: Sendable, Hashable, Sequence { ... }
public struct PathParameters: Sendable, Hashable, Sequence { ... }
```

`Request` los usa directamente:

```swift
let request = Request(method: .GET, uri: "/users/42?tag=swift&tag=server")

request.queryString             // "tag=swift&tag=server"
request.queryParameters          // QueryString
request.queryParameters["tag"]   // ["swift", "server"]
request.query                    // ["tag": "swift"] (primer valor)
request.params                   // PathParameters
request.params["id"]             // nil hasta que el dispatcher lo rellena
```

El parser de query:

- decodifica `%XX` y convierte `+` en espacio;
- conserva valores repetidos;
- mantiene el orden de nombres y de valores;
- ignora nombres vacíos;
- expone `first(name:)`, `values(for:)`, `dictionary`, `names` y `all`.

`Request.form()` reutiliza `QueryString` para parsear bodies `application/x-www-form-urlencoded`.

#### Controladores

```swift
final class UserController: Controller {
    override var prefix: String { "/users" }

    override func routes(on router: inout any Router) {
        router.get("/") { _ in Response.text("index") }
        router.get("/:id") { request in
            Response.text("show \(request.param("id") ?? "")")
        }
        router.put("/:id") { request in
            Response.text("update \(request.param("id") ?? "")")
        }
    }
}
```

Registro:

```swift
app.withController(UserController())
```

También se admite el contrato directo sin heredar de `Controller`:

```swift
final class UserController: RouteCollection {
    func register(on router: inout any Router) {
        router.get("/users") { _ in Response.text("index") }
    }
}
```

`Controller` y `RouteCollection` pertenecen a `RazorRouting`, porque dependen de `Router` y `Request`/`Response`.

#### Dump de rutas

Disponible en `Router`, `Routing` y `Application`:

```swift
app.routes       // [Route]
app.routeTable   // árbol como String
app.routeList    // lista plana "GET /..."
app.dump()       // imprime el árbol
```

Ejemplo de árbol:

```text
/
└── users [GET, POST]
    └── :id [GET, PUT]
```

El dump agrupa por segmentos de path y muestra los métodos como etiqueta. No muestra handlers.

#### Middleware

`RazorRouting/Middleware/` contiene:

- `Middleware`: protocolo con `handle(_:next:)`.
- `MiddlewarePipeline`: ejecuta middleware en orden de registro y permite cortocircuitar.

```swift
let pipeline = MiddlewarePipeline([
    AuthMiddleware(),
    LoggingMiddleware()
])

let response = try await pipeline.handle(request) { request in
    try await route.handler(request)
}
```

Estado: el pipeline funciona y es ejecutado por `RouteDispatcher`. Todavía no existe configuración de middleware global, por grupo, por módulo o por ruta.

#### Dispatch

`Dispatcher` es la abstracción:

```swift
public protocol Dispatcher: Sendable {
    func dispatch(_ request: Request) async throws -> Response
}
```

`RouteDispatcher` es la implementación basada en rutas:

```swift
let dispatcher = RouteDispatcher(
    routes: app.routes,
    middleware: [AuthMiddleware()]
)

let response = try await dispatcher.dispatch(
    Request(method: .GET, uri: "/users/42?page=2")
)
```

También se puede construir desde la aplicación:

```swift
let dispatcher = app.dispatcher(middleware: [AuthMiddleware()])
```

Comportamiento actual:

1. `RouteMatcher` busca una ruta por método y path.
2. `RoutePattern` compara segmentos literales y captura segmentos `:param`.
3. Las rutas con más segmentos literales tienen prioridad sobre las dinámicas; en empate gana el orden de registro.
4. Las barras finales se ignoran (`/users/42/` equivale a `/users/42`).
5. `PathParameters` se inyecta en `request.params` antes de ejecutar middleware y handler.
6. `MiddlewarePipeline` envuelve el `RouteHandler`.
7. Si no hay ruta, devuelve `404 Not Found`.
8. Si el path existe con otros métodos, devuelve `405 Method Not Allowed` con header `Allow`.
9. Los errores lanzados por un handler se propagan a `RouteDispatcher`; el adaptador HTTP los convierte en `500 Internal Server Error`.

Limitaciones del matching actual:

- Solo soporta segmentos `:param`; no hay wildcards ni parámetros opcionales.
- No distingue rutas duplicadas.
- No hay prioridad configurable ni ranking más allá de contar segmentos literales.
- La integración con `Server` existe a través de `RouteRequestHandler`.

### 9.2 Pendiente

- Detección de rutas duplicadas y conflictos de prefijos.
- Información de procedencia o metadatos por ruta.
- Middleware global, de módulo, de grupo y por ruta.
- Política de errores de handler y respuestas `500`.
- Personalización de respuestas `404` y `405`.
- `routing.web` y `routing.api` son alias del mismo registro; no aplican prefijos ni middleware distintos.

La composición de rutas no debe duplicar el motor ni implementar un router independiente por módulo. El registro podrá conservar información de procedencia para diagnóstico, documentación y resolución de conflictos.

La inspiración de Fastify se limita principalmente a la composición y encapsulación mediante plugins. No se pretende replicar su runtime de Node.js.

## 10. Providers y dependencias

> Estado: no implementado. `RazorCore/Container.swift` y `RazorCore/ServiceProvider.swift` están vacíos.

El registro de dependencias será explícito y tipado. Debe permitir distinguir, como mínimo:

- Instancias compartidas.
- Construcción de servicios.
- Dependencias registradas por la aplicación.
- Dependencias registradas por módulos.

Hoy las dependencias se construyen manualmente:

```swift
let app = Application.configure()
app.withController(UserController())
```

No existe un contenedor, inyección automática, resolución por reflexión ni singletons globales. `Application` únicamente mantiene `Server` y `Routing`.

No implementar un contenedor excesivamente dinámico por analogía con frameworks de otros lenguajes. Evaluar primero las necesidades reales de ciclo de vida, concurrencia y aislamiento.

Los módulos deberán declarar qué necesitan y qué exponen. Evitar resolver dependencias ocultas mediante singletons globales.

## 11. Ciclo de vida

El ciclo de vida objetivo para módulos tiene cuatro etapas:

1. **Register:** registrar providers y dependencias.
2. **Configure:** configurar rutas y middleware.
3. **Boot:** inicializar recursos cuando los registros necesarios estén disponibles.
4. **Shutdown:** cerrar conexiones, liberar recursos y detener servicios.

### Estado actual

- **Server:** implementa `initialized`, `starting`, `running`, `stopping`, `stopped` y `shutdown` a nivel interno.
- **Server:** puede iniciar, esperar, detener y apagar; también rastrea canales y permite añadir handlers de pipeline.
- **Application:** expone `run()` (configura el pipeline, arranca y espera) y `stop()` (detiene y apaga).
- **Routing:** `register` y `configure` ocurren inmediatamente al llamar `withRouting`.
- **Módulos:** no existe ciclo de vida.

`Application.configure()` crea el servidor con HTTP/1 activado y, al llamar `run()`, instala `HTTPerverHandler` con un `RouteRequestHandler`:

```swift
Server(port: ..., host: ..., http1: true)
```

El apagado por señal y la configuración de middleware desde `Application` siguen pendientes.

El orden exacto y las reglas de concurrencia del ciclo de vida de aplicación deben definirse antes de implementar `boot`.

## 12. Inertia y JavaScriptCore

> Estado: no implementado. Los targets `RazorInertia` y `RazorJavaScript` existen, pero todos sus archivos están vacíos.

### Inertia

El subsistema Inertia será responsable de:

- Construir respuestas de página.
- Serializar props.
- Gestionar los datos de página y las respuestas JSON.
- Gestionar las particularidades del protocolo Inertia.
- Integrarse con el middleware HTTP.
- Coordinar SSR cuando esté habilitado.

### JavaScriptCore

El subsistema JavaScript será responsable de:

- Crear y administrar contextos JavaScript.
- Cargar y ejecutar el bundle SSR.
- Aislar la ejecución JavaScript de las responsabilidades del router.
- Gestionar errores y recursos del runtime.

JavaScriptCore se utilizará para SSR de Vue o React, no para ejecutar el frontend dentro del proceso Swift como sustituto del navegador.

La arquitectura debe permitir que Inertia funcione sin SSR. El uso de JavaScriptCore será una capacidad adicional.

La integración deberá tener en cuenta el aislamiento de contextos, la seguridad, la concurrencia y el hecho de que JavaScriptCore no debe bloquear los EventLoop de SwiftNIO.

`RazorHTTP` no depende de `RazorInertia` ni de `RazorJavaScript`. `RazorInertia` solo depende de `RazorHTTP`. `RazorJavaScript` no depende de ningún target del framework.

## 13. Evolución hacia macros

La primera versión será completamente imperativa. Actualmente no existe ninguna macro.

Las futuras macros podrán simplificar:

- Declaración de módulos.
- Registro de rutas.
- Declaración de controladores.
- Registro de providers.

Regla fundamental: las macros deben generar código que utilice las mismas APIs públicas imperativas. No deben crear un segundo mecanismo de routing, registro o ciclo de vida.

Antes de implementar macros, la API imperativa debe estar estable y probada.

## 14. Decisiones pendientes

Estas decisiones no deben darse por resueltas sin diseño y pruebas:

- Adaptador HTTP del servidor: convertir `HTTPServerRequestPart` en `Request`, agregar body y llamar a `Dispatcher.dispatch`.
- Política de matching: wildcards, parámetros opcionales, sensibilidad a mayúsculas y ranking configurable.
- Comportamiento ante rutas duplicadas y conflictos de prefijos.
- Carga útil pública de `Route`: nombre, procedencia, metadatos y middleware.
- Asociación de middleware a ruta, grupo, módulo y aplicación.
- Política de errores del dispatcher y mapeo a respuestas `500`.
- Personalización de `404` y `405`.
- API pública de ciclo de vida de `Application` y `Server`.
- Activación de HTTP/1 en `Application.configure()`.
- API definitiva de `ModuleBuilder`.
- Modelo de providers y ciclo de vida de instancias.
- Orden de inicialización y apagado de módulos.
- Resolución de dependencias entre módulos.
- Frontera pública con SwiftNIO: `ByteBuffer`, `SocketAddress` y `HTTPVersion`.
- Estrategia de concurrencia del runtime JavaScriptCore.
- Política de aislamiento y reutilización de contextos SSR.
- Estrategia de recursos estáticos y compilación del frontend.
- Límites definitivos entre targets y paquetes Swift.
- Implementación de consola y comando de listado de rutas.

## 15. Orden de implementación recomendado

Estado de avance sobre el orden propuesto:

| Paso | Estado |
|---|---|
| 1. Definir targets y dependencias | Implementado |
| 2. Núcleo de `Application` y `Configuration` | Parcial: `Application` existe; `Configuration.swift` está vacío y la configuración vive dentro de `Application` |
| 3. Routing imperativo sin módulos | Implementado: registro, handlers, prefijos, controladores, dump, matching y `RouteDispatcher` |
| 4. Integrar el router con SwiftNIO | Implementado: `HTTPerverHandler` + `RouteRequestHandler` conectan el servidor con `RouteDispatcher` |
| 5. Middleware y pipeline HTTP | Parcial: protocolo y pipeline existen y se ejecutan en `RouteDispatcher`; falta configuración por ámbito desde `Application` |
| 6. `Module`, `ModuleBuilder` y registro de módulos | Pendiente |
| 7. Providers y ciclo de vida | Pendiente |
| 8. Módulo de ejemplo como Swift Package | Pendiente |
| 9. Inertia sin SSR | Pendiente |
| 10. JavaScriptCore y SSR | Pendiente |
| 11. Scaffolding de aplicaciones y módulos | Pendiente |
| 12. Macros | Pendiente |

El siguiente paso técnico recomendado es ampliar el paso 5: permitir configurar middleware desde `Application` y aplicarlo en el pipeline que ya usa `RouteRequestHandler`. Después, abordar el apagado ordenado por señal y los límites de tamaño de body.

---

## Referencias de diseño

- Laravel: https://laravel.com/docs
- NestJS Modules: https://docs.nestjs.com/modules
- Fastify Plugins: https://fastify.dev/docs/latest/Reference/Plugins/
- Swift Package Manager: https://docs.swift.org/swiftpm/documentation/packagemanagerdocs/
- SwiftNIO: https://github.com/apple/swift-nio
- Inertia.js: https://inertiajs.com/
- JavaScriptCore: https://developer.apple.com/documentation/javascriptcore
