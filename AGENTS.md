# AGENTS.md

## Propósito

Este archivo define las instrucciones de trabajo para cualquier agente que contribuya a este framework. El proyecto es un framework backend escrito en Swift, basado en SwiftNIO, con integración de Inertia.js y JavaScriptCore.

La arquitectura de referencia está documentada en `architecture.md`. Antes de modificar decisiones estructurales, leer ese documento y mantenerlo actualizado cuando una decisión cambie.

## 1. Reglas obligatorias de tecnología

- El lenguaje principal es **Swift**.
- El transporte HTTP y el servidor se construyen sobre **SwiftNIO**.
- La integración de páginas utiliza **Inertia.js**.
- **JavaScriptCore** se utiliza para ejecutar SSR cuando esté habilitado.
- Utilizar APIs nativas de Apple y Swift siempre que sea razonable.
- No introducir dependencias de terceros sin una necesidad concreta y justificada.
- No sustituir SwiftNIO por Vapor, Hummingbird, Express u otro framework HTTP.
- No introducir UIKit: este proyecto es backend y no necesita UIKit.
- No introducir macros en la primera implementación.
- No añadir una capa de abstracción solo por imitar NestJS, Laravel o Fastify.

## 2. Estilo de implementación

- Priorizar APIs modernas de Swift.
- Cuando exista una solución adecuada con `async`/`await`, preferirla frente a callbacks o APIs basadas en completion handlers.
- Respetar las reglas de concurrencia de Swift y las restricciones de `Sendable` cuando correspondan.
- No bloquear los EventLoop de SwiftNIO.
- Mantener los tipos y las responsabilidades explícitos.
- Preferir composición sobre jerarquías de herencia.
- Utilizar clases para los módulos concretos, tal como establece la arquitectura.
- No convertir automáticamente todos los servicios, controladores o modelos en clases.
- Evitar singletons globales y dependencias ocultas.
- Evitar contenedores mágicos basados en reflexión.
- No crear protocolos cuando un tipo concreto resuelva el problema de forma más sencilla.
- Mantener las APIs públicas pequeñas y estables.

## 3. API imperativa primero

La primera versión debe ser utilizable sin macros.

- `Application` debe permitir configurar el servidor.
- La aplicación debe poder registrar rutas directamente.
- La aplicación debe poder registrar middleware global.
- La aplicación debe poder registrar módulos.
- Cada módulo debe poder registrar sus propias rutas y providers.
- El registro de rutas globales y de módulos debe utilizar un único router.
- El registro de módulos debe ser una capacidad opcional, no un requisito para crear una aplicación.
- Las futuras macros deberán generar código que invoque las APIs imperativas existentes.

No implementar una API declarativa mediante macros hasta que la API imperativa esté probada y consolidada.

## 4. Arquitectura de módulos

- Cada módulo de dominio podrá ser un Swift Package independiente.
- Cada paquete tendrá su propio `Package.swift`.
- Cada módulo expondrá una API pública mínima, normalmente su tipo de módulo y los elementos estrictamente necesarios para integrarse.
- Mantener controladores, servicios, repositorios y modelos como `internal` cuando no deban formar parte de la API pública.
- No asumir que `package` access permite compartir tipos entre paquetes Swift diferentes.
- Las dependencias entre paquetes deben ser explícitas en Package.swift.
- Evitar ciclos de dependencias.
- No hacer que un módulo dependa de detalles internos de otro módulo.
- La aplicación consumidora será responsable de ensamblar y registrar los módulos.

`App/Modules/AppModules.swift` es una convención del scaffolding para agrupar el registro de módulos. No debe convertirse en un requisito interno del framework.

## 5. Routing y middleware

- Mantener un único motor de routing.
- Permitir rutas globales, rutas registradas por módulos y grupos de rutas.
- Los módulos no deben crear instancias independientes del servidor HTTP.
- Los grupos de rutas deben poder encapsular prefijos y middleware.
- Evitar duplicar lógica de resolución de rutas.
- Definir y probar el comportamiento ante rutas duplicadas y conflictos.
- Distinguir middleware global, middleware de módulo y middleware de grupo.
- No asumir que un middleware registrado globalmente debe aparecer como una propiedad privada de cada módulo.

## 6. Providers, dependencias y ciclo de vida

- El registro de dependencias debe ser explícito y tipado.
- Diferenciar servicios compartidos de servicios internos de cada módulo.
- No exponer automáticamente todos los providers de un módulo al resto de la aplicación.
- No utilizar singletons como sustituto del registro de dependencias.
- Respetar el ciclo de vida acordado: `register`, `configure`, `boot` y `shutdown`.
- No inicializar un módulo antes de que estén disponibles las dependencias requeridas.
- Garantizar que el apagado permita liberar conexiones y recursos.
- Documentar el orden de inicialización y apagado.

## 7. SwiftNIO y concurrencia

- No ejecutar operaciones bloqueantes en un EventLoop.
- No realizar SSR ni trabajo pesado de JavaScriptCore directamente en un EventLoop.
- Diseñar explícitamente cómo se trasladan resultados asíncronos entre el runtime JavaScript y SwiftNIO.
- Respetar la afinidad de EventLoop de los tipos de SwiftNIO.
- No asumir que un objeto de JavaScriptCore puede utilizarse concurrentemente desde varios hilos.
- No compartir contextos JavaScriptCore entre hilos sin una estrategia de aislamiento y sincronización válida.
- Gestionar el cierre del servidor y sus recursos de forma ordenada.
- Evitar introducir `DispatchQueue` como solución genérica cuando el modelo de concurrencia de Swift o SwiftNIO sea más apropiado.

## 8. Inertia y JavaScriptCore

- Mantener Inertia desacoplado del motor HTTP concreto tanto como sea razonable.
- Inertia debe funcionar sin SSR.
- JavaScriptCore es una capacidad opcional para SSR.
- No confundir el protocolo de navegación de Inertia con la ejecución del bundle SSR.
- Mantener separados el armado de respuestas Inertia y la ejecución JavaScript.
- Gestionar explícitamente errores de SSR y definir una respuesta de fallback apropiada.
- No bloquear EventLoops durante la ejecución JavaScript.
- No exponer JavaScriptCore en las APIs públicas de módulos que no lo necesiten.
- No asumir que el frontend se ejecuta dentro de JavaScriptCore: el navegador sigue siendo el entorno de ejecución cliente.

## 9. Visibilidad y API pública

- Utilizar `public` únicamente cuando un símbolo deba ser consumido desde otro paquete.
- Utilizar `package` solo para colaboración entre targets del mismo paquete.
- Utilizar `internal` por defecto para implementación privada del módulo.
- No hacer públicos controladores, repositorios o modelos solo para facilitar el registro.
- Si otro paquete necesita una capacidad, exponer una abstracción pequeña y estable en lugar de filtrar la implementación.
- Recordar que los límites de acceso de Swift y los límites de inyección de dependencias son conceptos diferentes.

## 10. Estructura y scaffolding

Respetar la estructura documentada en `architecture.md`.

En la aplicación generada:

- `Application.swift`: instancia y configuración de la aplicación.
- `Bootstrap.swift`: composición e inicialización.
- `Routes/`: rutas globales.
- `Providers/`: providers de aplicación.
- `Middleware/`: middleware global.
- `Modules/AppModules.swift`: registro convencional de módulos.
- `Resources/Views/app.html`: documento base de Inertia.
- `frontend/`: aplicación cliente.
- `public/`: recursos públicos.
- `Config/`: configuración.
- `Database/Migrations/`: migraciones.
- `Tests/`: pruebas.

No mover archivos ni cambiar convenciones sin una razón arquitectónica clara.

## 11. Calidad y pruebas

- Añadir pruebas para cada comportamiento nuevo.
- Probar tanto el modo router-first como el modo module-first.
- Probar que las rutas globales y las de módulos llegan al mismo router.
- Probar encapsulación y visibilidad de providers.
- Probar el orden del ciclo de vida.
- Probar middleware global y de módulo.
- Probar el manejo de errores HTTP.
- Probar respuestas Inertia normales y respuestas SSR.
- Probar fallos del runtime JavaScriptCore y su estrategia de fallback.
- Evitar pruebas que dependan de servicios externos cuando pueda utilizarse una implementación controlada.
- Ejecutar las pruebas relevantes antes de considerar terminado un cambio.

## 12. Cambios y documentación

Antes de implementar una característica:

1. Identificar qué capa es responsable.
2. Revisar si ya existe una abstracción que resuelva el problema.
3. Evitar duplicar capacidades entre Application, módulos y subsistemas.
4. Mantener la compatibilidad de las APIs públicas cuando sea posible.
5. Actualizar `architecture.md` si cambia una decisión arquitectónica.
6. Añadir o actualizar pruebas y documentación.

No cambiar silenciosamente una decisión arquitectónica. Si una decisión existente resulta inviable, explicar el problema, proponer una alternativa y actualizar la documentación correspondiente.

## 13. Límites de alcance

No implementar por anticipado:

- Un sistema de macros.
- Un contenedor de dependencias basado en reflexión.
- Un sistema de plugins dinámicos cargados en runtime.
- Un router diferente por módulo.
- Un runtime JavaScript propio.
- Una capa de abstracción que replique por completo NestJS o Laravel.

Implementar primero el núcleo mínimo, probarlo y ampliar a partir de necesidades verificadas.

## 14. Criterio de finalización

Un cambio está terminado cuando:

- Respeta las decisiones de `architecture.md`.
- Compila con la versión de Swift definida por el proyecto.
- No introduce dependencias injustificadas.
- No bloquea EventLoops.
- Tiene pruebas relevantes.
- Mantiene encapsuladas las implementaciones de los módulos.
- No rompe el modo router-first ni el modo module-first.
- Actualiza la documentación cuando corresponde.
