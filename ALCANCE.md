# CHAMBA — Alcance: versión oficial (v4)

Decisiones del dueño del 2026-12-14: la app se presenta como **versión oficial**. Nada puede aparentar que funciona sin funcionar, y no queda ningún texto de "demo".

Única concesión: **no se mueve dinero real**. El cliente se asigna saldo con un botón.

## Reglas de negocio (no cambian)
- Cliente paga **precio + S/ 2**; chambeador paga **8 %** de comisión. Precio mínimo **S/ 20**.
- El **cliente elige** la oferta; nunca se asigna sola.
- El dinero queda retenido **antes** de que salga el técnico.
- Se libera cuando el cliente confirma o **solo a las 24 h** sin respuesta ni reclamo.
- Un precio solo cambia si **las dos partes** lo aceptan.
- PIN en puerta; fotos antes y después; disputas con soporte; calificación mutua.
- Specs anteriores: `git show f45b1a6:ALCANCE.md` (v3) y `git show 5f914ec:ALCANCE.md`.

## Reglas de honestidad (mandan sobre todo lo demás)
1. La app **nunca** afirma algo que no hizo: ni "transferido", ni "enviado", ni "verificado".
2. Si algo no se puede implementar de verdad, se **quita** de la interfaz. No se disfraza.
3. Cuando falta configuración (almacenamiento, IA), se dice claro y se deja seguir a mano.
4. Nada de datos inventados: nombres, teléfonos, DNI, saldos, posiciones, precios, reseñas.

---

## V1 — Modo real por defecto
- [x] `USE_MOCKS` por defecto **`false`** y `API_BASE_URL` por defecto `https://chamba-api-qq09.onrender.com` (`lib/core/config/app_config.dart`). Los tests piden mocks de forma explícita.
- [x] Ningún dato de `MockData` es alcanzable en un APK compilado sin parámetros.
- [x] Quitar: cuentas de prueba del login, "averías de prueba" y sus precios fijos (`post_job_screen.dart`), técnicos de relleno (`client_home_screen.dart`), mensajes y notificaciones inventados (`chat_state.dart`), etiquetas y ramas "DEMO".
- [x] Borrar código muerto con datos falsos (p. ej. `worker_earnings_dashboard.dart`, confirmar que nadie lo usa).

## V2 — Saldo y pago
- [x] Botón pequeño **"Cargar saldo"** para el cliente (perfil o billetera), con montos S/ 50, 100 y 200. Muestra el saldo real.
- [x] Endpoint propio (p. ej. `POST /finance/topup`): solo la billetera del usuario autenticado, máximo S/ 500 por carga y S/ 2000 de saldo, asiento `DEPOSIT` en el libro mayor. Se apaga con `DISABLE_SELF_TOPUP=true`. `POST /finance/deposit` sigue restringido.
- [x] Al aceptar una oferta sin saldo: "Te faltan S/ X" → **Cargar saldo** → vuelve y completa la aceptación.
- [x] Desaparece la elección Yape/Plin/Tarjeta y los valores `YAPE_PLIN_DEMO` / `TARJETA_DEMO` (app y backend). Se paga con **Saldo CHAMBA**.

## V3 — Retiro del chambeador
- [x] "Retirar" crea una **solicitud real**: `POST /finance/withdraw` con monto y número Yape/Plin, asiento `WITHDRAW`, sin poder retirar más que lo disponible ni duplicar con doble toque.
- [x] La app muestra "Solicitud de retiro registrada" y el historial. **Nunca** dice que el dinero fue transferido.
- [x] El saldo mostrado es siempre el del libro mayor (sin S/ 480, sin "Nivel Plata").

## V4 — Fotos antes y después
- [x] Cámara real (con `retrieveLostData`), subida al almacenamiento y URL guardada en la chamba (`photoBefore` / `photoAfter` ya existen en `update-job-phase.dto.ts`).
- [x] El cliente ve las dos fotos. Sin las etiquetas de texto fijas.
- [x] Portafolio: fotos reales de cámara o galería. Quitar "Simular carga".

## V5 — Chat
- [x] Chat real entre cliente y técnico asignado, solo texto, sobre lo que ya existe (`/jobs/:jobId/messages` y eventos `chatMessageReceived`). Historial y bandeja de mensajes reales.
- [x] Sin contraofertas dentro del chat: el precio se negocia en la tarjeta de oferta.

## V6 — Llamar y ubicación
- [x] "Llamar" abre el marcador (`url_launcher`, `tel:`) con el teléfono real de la otra parte, solo si la chamba está aceptada. Sin teléfono, no hay botón.
- [x] Teléfono obligatorio en el registro o antes de publicar/ofertar.
- [x] El mapa de seguimiento usa la **posición real** del técnico mientras está `EN_CAMINO` (envío periódico y `workerLocationUpdated`). Hoy la inventa: `client_job_tracking_view.dart:200`. Sin posición: "Esperando ubicación".

## V7 — Identidad y confianza
- [x] Quitar afirmaciones falsas: "DNI Verificado con RENIEC", "Antecedentes policiales limpios", "100 % técnicos verificados", insignias "verificado" y la validación de DNI de mentira (`welcome_screen.dart`, `chamba_badge.dart`, `received_bid_card.dart`, `user_profile_screen.dart`, etc.). Revisar toda promesa de garantía: debe corresponder a algo real.
- [x] En su lugar, decir lo que sí existe: pago en custodia, PIN en puerta, fotos antes y después, calificaciones y disputas.
- [x] El DNI que escribe el técnico se valida (8 dígitos), se guarda en el servidor (migración aditiva y anulable) y se muestra enmascarado como **"declarado"**. Sin `72384910`.

## V8 — Soporte
- [x] "Contactar soporte" crea un ticket real (modelo `SupportTicket` ya existe, falta su API). El usuario ve sus tickets y la respuesta.
- [x] Panel mínimo para cuentas de soporte (`SUPPORT_EMAILS` o rol `SUPPORT`/`ADMIN`): lista de disputas y tickets, recomendación de la IA, resolver disputa, responder ticket. Nadie más puede entrar (probarlo).
- [x] Teléfono y correo de soporte vienen de `--dart-define=SUPPORT_PHONE` y `SUPPORT_EMAIL`; si están vacíos, no se muestran. Sin `+51 974 812 345`.

## V9 — IA
- [x] Si Gemini no está configurado o falla, se dice "La IA no está disponible, completa los datos a mano". **Sin** diagnóstico, precios ni materiales inventados (`ai.service.ts`, `fallbackDiagnosis`).

## V10 — Ajustes y sesión
- [x] Cada interruptor de Ajustes guarda su valor y tiene un efecto comprobable (avisos dentro de la app, sonido/vibración de oferta, compartir ubicación). El que no pueda tenerlo, se quita.
- [x] Sesión vencida (401): cierra sesión sola y lleva al login con un mensaje (`onUnauthorized` no está conectado).

## V11 — Arreglos ya hechos, sin probar en dispositivo
Están en el código pero solo pasaron pruebas automáticas. **Verificarlos en el emulador**:
- [x] Contraoferta: cliente propone → técnico acepta en "Mis Trabajos" → se cobra ese precio. Sin aceptación, se cobra el original. Evidencia: chamba `b37b15e4` aceptada a S/ 55 con `HOLD_ESCROW -57.00`; chamba `cc962227` con contraoferta sin aceptar cobró el original S/ 35 + S/ 2 = S/ 37 (`odd/evidence/version-oficial/t1-receipt-no-overflow.png`).
- [x] Subida de foto y audio con URL prefirmada. Evidencia: foto de cámara del emulador subida por la app a `chamba-uploads/diagnostics/972523f5…jpg` y nota de voz `.m4a` en `chamba-uploads/voice-notes/` (`odd/evidence/version-oficial/t1-photo-upload-ai.png`); `PUT`/`GET` prefirmados responden 200.
- [x] Apelación de disputa (dos campos obligatorios). Evidencia: sin campos muestra "Completa los dos campos"; con ambos persiste en BD (`appeal_reason`, `appeals_count=1`, estado `EN_REVISION`) y la UI queda en "Apelación en curso".
- [x] Modelo `gemini-3.5-flash-lite`, espera de 60 s, recibo sin desbordamiento, botón Atrás del selector de rol, "Negociando" tras la primera oferta. Evidencia: `ai.service.ts:14` y `api_client.dart:71`; recibo de S/ 57 sin overflow; Atrás del selector regresa al inicio; capturas `t1-negociando-worker.png` y `t1-negociando-client.png`.

## V12 — Todo botón funciona
- [ ] Repasar el inventario `odd/mapeo/03-botones.md`: cada botón queda **FUNCIONA** o se quita. Incluye los **36 NO PROBADO** y los estados de error (sin internet, sin saldo, PIN incorrecto, permisos denegados).
- [ ] Búsqueda final en `lib/`: ningún texto visible con `demo`, `simul`, `de prueba`, `próximamente`, `prototipo` ni los datos inventados.

## Fuera de alcance
- Dinero real y pasarela de pagos.
- Verificación oficial de identidad (RENIEC) y antecedentes.
- Notificaciones push con la app cerrada (requieren un proyecto Firebase del dueño).
- Recuperar contraseña por correo (no hay servicio de correo configurado y la app no tiene esa pantalla).
