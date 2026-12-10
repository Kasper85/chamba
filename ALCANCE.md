# CHAMBA — Alcance: arreglos v3

Decisiones del dueño del 2026-12-10, tras probar el APK contra el backend real.

## Reglas de negocio vigentes
- Cliente paga **precio + S/ 2**; chambeador paga **8 %** de comisión. Precio mínimo **S/ 20**.
- El **cliente elige** la oferta; nunca se asigna sola.
- El dinero queda retenido **antes** de que salga el técnico.
- Se libera cuando el cliente confirma o **solo a las 24 h** sin respuesta ni reclamo.
- PIN en puerta; fotos antes y después; disputas con soporte; calificación mutua.
- Spec completa anterior: `git show 5f914ec:ALCANCE.md`.

Las referencias `archivo:línea` son de `main` en `6dfe19e`; compruébalas antes de tocar.

---

## L1 — Pagar al aceptar la oferta (app + backend)
**Hoy:** al aceptar sale "Saldo insuficiente" con un solo botón "Entendido" y no hay dónde recargar (`received_bids_screen.dart:311-350`). El servidor tampoco exige depósito para avanzar.

**Flujo pedido:**
1. El cliente toca *Aceptar*. Si su saldo alcanza, confirma y se retiene.
2. Si no alcanza: mensaje "No tienes saldo suficiente. ¿Quieres recargar?" → opciones **Yape/Plin (DEMO)** o **Tarjeta (DEMO)** → se recarga **exactamente lo que falta**, se retiene y la oferta queda aceptada.
3. Si cancela, la oferta sigue pendiente y no se mueve dinero.

**Criterios:**
- [x] Aceptar + recargar (si falta) + retener es **una sola operación en el servidor**, que calcula el monto desde la oferta. Propuesta: `POST /jobs/:id/bids/:bidId/accept` con `paymentMethod` opcional; sin él y sin saldo, error con código `SALDO_INSUFICIENTE`, total, disponible y faltante.
- [x] No puede existir una chamba `ACEPTADA` sin retención. Por eso **no hay plazo de 15 min para depositar**.
- [x] El servidor rechaza `EN_CAMINO` y fases siguientes si no hay retención.
- [x] `POST /finance/deposit` queda restringido a `SUPPORT`/`ADMIN`.
- [x] La app ya no llama a retener y aceptar por separado, y un error de red no se muestra como "saldo insuficiente".
- [x] El chambeador ve **"Pago asegurado: S/ X retenido"** antes de salir.
- [x] Pruebas: saldo suficiente, insuficiente, doble toque (sin asientos duplicados).

## L2 — PIN del técnico (app + backend)
**Hoy:** el servidor oculta el PIN al técnico (`jobs.service.ts:307`), la app rellena el vacío con `4829` (`job_request.dart:149, 265`) y compara en el teléfono (`worker_job_tracking_view.dart:68, 82-99`). El PIN correcto sale como incorrecto.

**Criterios:**
- [x] El **servidor** valida el PIN (endpoint de verificación, y se vuelve a exigir al pasar a `EN_EJECUCION`).
- [x] 5 intentos fallidos → espera de 5 minutos, controlada por el servidor y persistida.
- [x] En modo real no hay PIN ni código por defecto (`4829`, `CH-1234`); el PIN solo lo ve el cliente.
- [x] Pruebas: correcto, incorrecto, bloqueo, usuario que no es el técnico asignado.

## L3 — Pagar al técnico al confirmar (backend + app)
**Hoy:** confirmar solo marca `COMPLETADA` (`jobs.service.ts:608`); el dinero únicamente se libera en el cron (`:704`), que ya no ve esa chamba. La app dice "Pago liberado".

**Criterios:**
- [x] Confirmar libera el pago (con 8 % de comisión) en la misma transacción; si falla, la chamba no queda `COMPLETADA`.
- [x] Antes de liberar: diálogo **"¿Seguro? No se podrá deshacer."**
- [x] Confirmar dos veces, o confirmar y que luego corra el cron, no duplica asientos.
- [x] El chambeador ve el ingreso en su billetera.
- [x] Anotar en el registro que las chambas ya completadas sin pago quedan retenidas (no tocar la base).

## L4 — Reportar un problema (app + backend)
**Hoy:** `job_confirmation_screen.dart` (`_handleReportProblem`) solo cambia la fase; no crea ninguna disputa.

**Criterios:**
- [x] La app llama a `POST /disputes/jobs/:jobId/open` con **motivo obligatorio** (foto opcional solo si el backend ya la admite).
- [x] `PUT /jobs/:id/phase` ya no permite pasar a `EN_DISPUTA`.
- [x] La disputa se ve en la pantalla de detalle y los fondos quedan congelados (el cron la salta).

## L5 — Cambios en vivo (app)
**Hoy:** el backend emite `jobPhaseUpdated`, `jobCancelled`, `jobAutoReleased`, `disputeOpened`, `disputeResolved`, pero la app no los escucha.

**Criterios:**
- [x] La pantalla de la otra parte se actualiza sola; ambos entran a la sala de la chamba.
- [x] Al reconectar o volver a la app se vuelve a consultar el estado.
- [x] **Sin** avisos o banners adicionales.

## L6 — Una sola oferta activa por técnico (app + backend)
**Hoy:** la app envía la oferta por Socket.IO y por REST a la vez (`jobs_state.dart:709-739`) y el servidor no impide ofertas repetidas.

**Criterios:**
- [x] En modo real la oferta se envía **solo por REST**.
- [x] Segunda oferta activa del mismo técnico en la misma chamba → `409`, comprobado dentro de una transacción. **No** agregues índice único (puede haber duplicados en producción y rompería el despliegue).
- [x] Botón **"Retirar mi oferta"**; después puede enviar una nueva. Estado nuevo `RETIRADA` en `BidStatus` con su migración; el cliente no ve las retiradas.
- [x] El botón de enviar se bloquea mientras espera respuesta.
- [x] La oferta entrante muestra los datos reales del técnico, no `4.9 / 42 / verificado` fijos (`jobs_state.dart:1088-1090`).

## L7 — Oferta y tarifa claras (app)
- [x] La tarjeta de oferta muestra **"S/ 70 + S/ 2 = S/ 72"** (según la oferta o contraoferta).
- [x] Al publicar se avisa la tarifa de S/ 2.
- [x] Si la oferta iguala el presupuesto: etiqueta **"Acepta tu precio"**. No se asigna sola.

## L7b — Correcciones de la revisión de L1–L7 (backend) · hacer ANTES de L8
Encontradas leyendo el código; ninguna prueba actual las cubre.

**1. Endpoints de dinero abiertos.** `POST /finance/escrow/hold`, `/release` y `/refund` siguen disponibles para cualquier usuario (`finance.controller.ts`):
- Retener S/ 1 en una chamba y luego aceptar: `acceptBid` encuentra una retención y no cobra más, pero al confirmar el técnico recibe el precio completo.
- `release` admite un `amount` mayor que lo retenido y un `workerUserId` cualquiera: crea saldo de la nada.
- Tras un `refund`, `releaseEscrow` paga igual, porque solo mira `RELEASE_ESCROW`.

- [x] Los tres endpoints quedan restringidos a `SUPPORT`/`ADMIN`; quitar de la app los métodos que ya no se usan.
- [x] `acceptBid` y el paso a `EN_CAMINO` exigen una retención igual a precio + S/ 2 y no reembolsada.
- [x] `releaseEscrow` rechaza montos mayores que lo retenido y chambas ya reembolsadas.

**2. Se puede aceptar una oferta retirada.** `acceptBid` no revisa el estado de la oferta.
- [x] Solo se aceptan ofertas `PENDIENTE` o `CONTRAOFERTA` (sin romper la idempotencia del doble toque).
- [x] Al rechazar las demás ofertas no se pisa el estado `RETIRADA`.

**3. Límite de PIN con peticiones simultáneas.** El contador se lee y luego se escribe.
- [x] Incremento atómico, para que no se puedan superar los 5 intentos en paralelo.

- [x] Una prueba unitaria por cada caso anterior.

## L8 — Foto con cámara en SOS (app)
**Hoy:** al tomar la foto la app vuelve al inicio. Causa probable (**sin reproducir**): Android recrea la actividad y no se usa `retrieveLostData()`.

La foto sirve para que **la IA detecte el problema**.

**Criterios:**
- [x] Guardar el borrador antes de abrir la cámara.
- [x] Recuperar la foto, volver al formulario SOS con lo escrito y continuar el análisis.
- [x] Registrar los pasos de prueba con "No mantener actividades" activado.

## L9 — Foto de galería: "No se pudo subir la foto" (app + backend + configuración)
**Causa probable (sin confirmar):** faltan las variables `R2_*` en Render y `storage.service.ts:25-32` firma URLs con credenciales falsas.

**Criterios:**
- [ ] Sin `R2_*`, el backend responde un error claro en vez de firmar una URL falsa.
- [ ] La app codifica el nombre del archivo y envía el tipo MIME real.
- [ ] El mensaje explica qué falló y deja seguir llenando la solicitud.
- [ ] Sin `GEMINI_API_KEY` la IA usa un respaldo que **no mira la foto**: la app debe decirlo, no presentarlo como diagnóstico real.
- [ ] En el registro, lista de variables que el compañero debe cargar en Render y si el bucket necesita CORS.

## L10 — Nota de voz real (app)
**Hoy:** un temporizador simula la grabación y se inventa una transcripción (`send_bid_screen.dart:88-149, 206-230`). El backend ya acepta `voiceNoteUrl` y subir audio.

**Criterios:**
- [ ] Grabar de verdad (máx. 15 s), con permiso de micrófono en Android.
- [ ] Subir el audio, enviar `voiceNoteUrl` y reproducirlo en la tarjeta del cliente.
- [ ] Sin transcripción inventada; "con nota de voz" solo si el audio se subió.
- [ ] Si falla la subida, se avisa y se puede enviar la oferta sin audio.
- [ ] Probarlo de punta a punta depende de que L9 tenga `R2_*` configurado; si no, dejarlo anotado como no verificado.

## L11 — Métodos de pago y chat (app)
- [ ] Quitar **"Efectivo contra entrega"** de todas partes.
- [ ] El método elegido (Yape/Plin o Tarjeta, DEMO) se guarda y aparece preseleccionado en la recarga de L1; sin número de tarjeta inventado.
- [ ] El chat solo es local: marcarlo como **"Próximamente"**, sin simular envíos.

## L12 — Revisión general y entrega
- [ ] `flutter analyze`, `flutter test`, build y pruebas del backend.
- [ ] APK con `--dart-define=USE_MOCKS=false --dart-define=API_BASE_URL=<URL de Render>`. Si no tienes la URL, **no la inventes**: deja el comando y pídela.
- [ ] Informe final en el registro: qué quedó, qué no se pudo verificar, **qué debe hacer el compañero** (redesplegar, variables) y pasos de prueba para el dueño, loop por loop.
- [ ] Mencionar que el APK nuevo necesita el backend nuevo, y que en el plan gratis de Render la liberación automática puede retrasarse si el servidor está dormido.

## Fuera de alcance
- Perfiles de cliente y chambeador (salvo lo de L11): se verán más adelante.
- Verificación de DNI: se queda como está. El registro real, para cuentas nuevas, es una fase futura.
- Número y correo de soporte: se quedan; el soporte va por una aplicación externa.
- Apelación, recomendación de IA en disputas y direcciones: no tocar.
