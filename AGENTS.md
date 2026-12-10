# AGENTS.md — CHAMBA · Fase actual: IMPLEMENTACIÓN de arreglos v3

Proyecto: app **Flutter** (`lib/`) + backend **NestJS + Prisma** (`backend/`), marketplace de servicios del hogar en Chiclayo con dos roles: cliente y chambeador.

**Qué hacer está en [`ALCANCE.md`](ALCANCE.md).** El análisis previo está en `odd/tasks/analisis-v3.md`; úsalo como referencia, pero si contradice a `ALCANCE.md`, manda `ALCANCE.md`.

## Modo de trabajo (loop continuo)
- Haz los loops **en orden**, uno tras otro, sin pedir permiso entre ellos. El dueño revisa al final.
- Un loop está cerrado cuando cumple sus criterios, pasan las pruebas y queda registrado y commiteado.
- Si algo te bloquea (falta un dato, una credencial o una decisión), anótalo como pendiente, sigue con lo que no dependa de ello y **no inventes**.
- **Registro ODD:** `odd/tasks/arreglos-v3-registro.md`, una entrada por loop: Qué · Por qué · Para qué · Archivos · Pruebas (con resultado real) · Decisiones · Pendiente. No crees otros `.md`.

## Pruebas por loop
- App: `flutter analyze` y `flutter test`.
- Backend: `npm run build` y `npm test` (solo pruebas unitarias que **no** se conecten a una base de datos).
- **No compiles APK ni uses emulador/Mobile MCP en cada loop**; solo en el loop final.
- Si una prueba falla, dilo con su salida. No marques como probado lo que no se ejecutó.

## Despliegue y base de datos
- Backend en **Render** (`render.yaml`, servicio `chamba-api`). Lo redespliega el compañero de equipo: **no lo levantes en local ni lo redespliegues.**
- Base de datos en **Supabase**, compartida y tratada como producción. `backend/.env` puede apuntar a ella.
- **Prohibido** conectarse a la base: nada de `prisma migrate dev/deploy`, `db push`, `seed`, SQL, e2e ni scripts que lean o escriban datos. `prisma generate` sí está permitido.
- Las migraciones se **escriben como archivo** en `backend/prisma/migrations/` (a mano o con `prisma migrate diff` entre esquemas, sin conexión). Render las aplica al arrancar. Nunca incluyas un `DROP` del índice PostGIS `worker_profiles_location_idx`.

## Git
- Trabaja en la rama `feature/arreglos-v3`, creada desde `main`.
- **Un commit local por loop cerrado.** Nunca commitees en `main`, nunca hagas push ni merge, nunca reescribas historia (`--amend`, `rebase`, `reset --hard`, `push --force`).
- No incluyas en los commits el cambio local de `README.md` ni la carpeta `ios/`.

## Reglas del producto
- **Dinero:** el ledger es la fuente de verdad; el saldo nunca es negativo; los montos los calcula el servidor. Operaciones de dinero en una sola transacción e idempotentes.
- **Pagos 100 % simulados.** Sin pasarelas reales; no pidas números de tarjeta ni credenciales de pago.
- **Prohibido** un botón de recarga libre que consuma `POST /finance/deposit`. La única recarga permitida es la atada a una chamba (L1).
- **Honestidad de UI:** nada de datos inventados ni "éxito" falso; lo simulado dice "DEMO"; con `USE_MOCKS=false` un error de red se muestra, no cae a mocks. *Excepción decidida por el dueño:* la verificación de DNI en demo se queda como está en esta fase.
- **Sin botones muertos.**
- **Privacidad:** no mostrar correos; la dirección exacta y el teléfono del cliente se revelan al chambeador solo tras el pago retenido.
- **Seguridad:** no commitear `.env` ni secretos; no loguear tokens ni PIN; validar entradas en el backend.
- La IA recomienda, no decide, y nunca mueve dinero.
- El modo demo (`USE_MOCKS=true`) debe seguir funcionando.
