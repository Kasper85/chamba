# CHAMBA — Alcance: correcciones de la versión oficial (v5)

Decisiones del dueño del 2026-12-15, tras probar la app con dos teléfonos y soporte. `main` está en `52a07f0`: la v4 más los cambios que 6Edgar9 subió el 15/12 (reseñas, hoja de notificaciones, PIN, plazo, QR de carga, seguridad del servidor). Esta fase corrige lo que falló en el uso real. La v4 completa: `git show dda3ca4:ALCANCE.md`.

No hay pasarela de pagos. El saldo se carga con un QR de Yape/Plin **sin verificación automática** (decisión del dueño del 15/12); la app lo dice con claridad (ver C7). El retiro es solo una solicitud.

## Reglas de negocio (no cambian)
- Cliente paga **precio + S/ 2**; chambeador paga **8 %** de comisión. Precio mínimo **S/ 20**.
- El **cliente elige** la oferta; nunca se asigna sola.
- El dinero queda retenido **antes** de que salga el técnico.
- Se libera cuando el cliente confirma o **solo a las 2 h** sin respuesta ni reclamo (decisión del dueño del 15/12; antes 24 h). Todos los textos de la app y del servidor dicen 2 h.
- Si hay disputa, el dinero queda en custodia **hasta que soporte resuelve**. Soporte nunca puede ser una de las partes.
- Un precio solo cambia si **las dos partes** lo aceptan.
- PIN en puerta: el técnico muestra su código y **el cliente lo escribe** (decisión del dueño del 15/12; antes era al revés). Fotos antes y después; disputas con soporte; calificación mutua.

## Reglas de honestidad (mandan sobre todo lo demás)
1. La app **nunca** afirma algo que no hizo: ni "transferido", ni "enviado", ni "verificado", ni "soporte está analizando" si nadie lo está.
2. Si algo no se puede implementar de verdad, se **quita** de la interfaz. No se disfraza.
3. Lo que no es IA no se llama IA. Una regla fija sobre PIN y fotos es una "sugerencia automática".
4. Nada de datos ni frases inventadas: nombres, teléfonos, DNI, saldos, plazos, reseñas, veredictos.
5. Una función está terminada solo cuando **la otra persona la ve funcionando** en su pantalla.

---

## Qué falló y por qué (para no repetirlo)
| Lo que vio el dueño | Causa encontrada en el código |
|---|---|
| El cliente no ve las fotos que sube el técnico | La URL guardada apunta al endpoint privado de Cloudflare R2 (`storage.service.ts`: sin `R2_PUBLIC_URL`, `publicUrl` = `https://<cuenta>.r2.cloudflarestorage.com/…`), que no se puede leer sin firma. Con `s3rver` local sí se leía, por eso nadie lo notó. Además el cliente solo recibe la foto por el evento `jobPhaseUpdated`; no se vuelve a pedir al abrir la pantalla. |
| Reseñas siempre en 0 | No existía el camino: el backend solo tenía `POST /jobs/:id/rating`. **El 15/12 (`52a07f0`) se agregaron** `GET /worker-profile/:id/reviews` y `/me/reviews` y `worker_reviews_section.dart` (5 y "ver más"). Falta verificarlo en el emulador y corregir: devuelve el **nombre completo** del cliente, inventa el comentario "Servicio calificado con estrellas." y el nombre "Cliente Verificado", y corta en 50. |
| "Marcar leídas" tarda o exige salir y volver | La hoja no escuchaba el estado. **El 15/12 se corrigió** con `ListenableBuilder` (`52a07f0`); falta verificarlo. **Sigue abierto**: las notificaciones viven solo en memoria (`chat_state.dart`), se pierden al cerrar la app y se duplican porque una acción las crea localmente **y** llega el evento del socket (3 veces "Oferta en vivo", 2 veces "Especialista contratado"); ahora cada duplicado además lanza un aviso del sistema (`LocalNotificationService`). |
| La disputa queda sin resolver y el pago no se hace | (a) La tarjeta "Recomendación del Asistente IA" de `dispute_detail_screen.dart` es **texto fijo** ("Dividir 50/50… se constató inicio presencial") que se muestra en toda disputa; el backend calcula otra cosa con reglas y la app no la lee. (b) "Soporte humano está analizando… Meta 48 horas" también es fijo: nada lo cumple. (c) Una cuenta de soporte por `SUPPORT_EMAILS` pasa el guard del panel, pero el detalle de la disputa (`getDisputeById`) y el botón de resolver de la app solo reconocen el **rol** `SUPPORT`/`ADMIN`. (d) El panel solo ofrece "Reembolsar" y "Liberar"; no puede dividir ni escribir la nota; no muestra declaraciones, fotos ni la recomendación. (e) Nadie avisa a soporte de que hay una disputa nueva. |
| Por qué las pruebas no lo vieron | Las casillas se marcaron con una cuenta a la vez y con llamadas a la API; el entorno local leía todo sin firma y no tenía Gemini; `analyze` y los tests no detectan texto fijo ni pantallas que nunca cargan datos; el inventario buscaba "demo" y "simul", no frases plausibles escritas a mano. |

---

## C1 — Notificaciones reales
*Ya hecho por 6Edgar9, falta verificar en el emulador:* la hoja se redibuja al marcar leídas.
- [ ] Una notificación es **un registro del servidor** (tabla nueva, migración aditiva) con id, usuario, tipo, título, texto, chamba relacionada, fecha y leída. Se crea en el servidor cuando ocurre el hecho: oferta nueva, contraoferta, contraoferta aceptada, oferta aceptada, cambio de fase (en camino, en sitio, en ejecución, por confirmar, completada), disputa abierta, disputa resuelta, calificación recibida y cambio de estado de un ticket.
- [ ] Endpoints propios del usuario: listar (las más recientes primero), marcar una, marcar todas. Nadie ve las de otro.
- [ ] **Sin duplicados**: el mismo hecho produce una sola notificación; la app deduplica por id aunque llegue por socket y por consulta.
- [ ] **"Marcar leídas" es inmediato** (ya implementado, verificar) y **se conserva** al cerrar y abrir la app (falta). El aviso del sistema operativo se lanza **una sola vez** por notificación.
- [ ] El contador del icono coincide con las no leídas del servidor. Al tocar una, se abre la pantalla correcta de esa chamba (o la disputa, o el perfil).
- [ ] La app carga la lista al iniciar sesión, al volver a primer plano y al recibir un evento de socket.

## C2 — Reseñas visibles
- [ ] El endpoint de reseñas (ya existe) devuelve total, promedio y lista **paginada** con estrellas, comentario, fecha y **nombre y inicial del apellido** del cliente (sin correo ni teléfono). Si el cliente no escribió comentario, el campo va vacío y la app no muestra nada; **sin textos ni nombres inventados**.
- [ ] Perfil del técnico (el que ve el cliente y el propio): muestra **hasta 5 reseñas** y, si hay más, **"Ver todas (N)"** que despliega el resto, también cuando pasan de 50. El número del título es el total real. "Aún sin reseñas" solo si el total es 0. (La interfaz ya existe; verificar con 0, 3 y 12 reseñas.)
- [ ] La calificación promedio y las chambas completadas del encabezado coinciden con esos datos.
- [ ] Un cliente califica con estrellas y comentario al terminar y esa reseña aparece en el perfil del técnico en la misma sesión (al abrirlo o refrescar). El técnico recibe una notificación (C1).
- [ ] Estados de carga, error con reintento y vacío.

## C3 — El cliente ve las fotos del técnico
- [ ] Toda foto o audio que se muestre o reproduzca (antes y después, portafolio, foto de diagnóstico, nota de voz de la oferta) se sirve con **URL de lectura firmada** que expira, generada por el backend **solo para las partes de esa chamba** (o el perfil público, en el caso del portafolio). El bucket no necesita ser público.
- [ ] Lo que se guarda en la base sigue siendo estable (clave o URL base); la firma se agrega al responder. Las filas ya guardadas con URL completa siguen funcionando.
- [ ] El cliente ve la foto **"Antes"** apenas el técnico la sube y la **"Después"** igual: en tiempo real si tiene la pantalla abierta, y siempre al abrirla o refrescar (se vuelve a pedir la chamba).
- [ ] Si una imagen no carga, se ve el aviso "No se pudo cargar" con **reintentar**; tocar una foto la abre grande.
- [ ] El recibo, la confirmación del trabajo y el detalle de la disputa muestran esas mismas fotos.
- [ ] Una persona ajena a la chamba no puede obtener la URL firmada.

## C4 — Disputa y soporte hasta que el dinero se mueve
- [ ] **Una sola definición de "es soporte"** en el backend: rol `SUPPORT`/`ADMIN`, o correo en `SUPPORT_EMAILS`, o id en `SUPPORT_USER_IDS`. La usan el guard de roles, las disputas, el chat, el detalle de la chamba y el socket. El login y `/users/me` devuelven `isSupport` y la app lo usa en vez del rol.
- [ ] Soporte nunca puede resolver una disputa de una chamba donde es parte (se mantiene).
- [ ] La cuenta de soporte ve en su perfil y en "Soporte" un aviso con **cuántas disputas esperan** y cuáles llevan más de 48 h (resaltadas "Vencida").
- [ ] Desde el panel abre el **detalle completo**: motivo, declaraciones de las dos partes, fotos antes y después, si el PIN fue validado, apelación si hay, y la sugerencia automática.
- [ ] La **sugerencia automática** se calcula en el servidor al abrir la disputa (y al apelar), se guarda y se muestra tal cual, rotulada "Sugerencia automática basada en PIN y fotos. Soporte decide." No dice "IA" salvo que de verdad la genere Gemini. Se borra el texto fijo.
- [ ] Soporte puede **liberar al técnico, reembolsar al cliente o dividir** (porcentaje de 1 a 99 para el técnico) y **escribe la nota** (obligatoria). Antes de confirmar ve el desglose: "S/ X al técnico, S/ Y al cliente, S/ Z comisión".
- [ ] Al resolver, el dinero se mueve en el libro mayor según la regla de tarifas, la chamba queda `COMPLETADA` o `CANCELADA`, y **cliente y técnico ven el cambio en su billetera** y reciben notificación (C1) y evento en tiempo real.
- [ ] La tarjeta del ticket dice lo cierto: "Tu caso está pendiente de revisión de Soporte. Los fondos siguen en custodia." con la fecha de apertura; al resolver, quién resolvió y cuánto recibió cada parte. Sin "soporte está analizando" ni "meta de 48 h" si nada lo respalda.
- [ ] La apelación única sigue funcionando y también se puede resolver; no se puede apelar dos veces.
- [ ] Documentado en el informe cómo se da acceso a soporte en producción: poner en Render `SUPPORT_EMAILS` con el correo de una **tercera persona**, que no sea cliente ni técnico de esa chamba.

## C7 — Carga de saldo con QR, dicha con honestidad
- [ ] La hoja "Cargar saldo" (ya trae un QR de Yape/Plin y el botón "Ya pagué · Validar y Recargar") **no afirma lo que no hace**: nadie valida el pago. El botón se llama "Ya pagué · Acreditar saldo" y debajo dice: "El pago no se verifica automáticamente; Soporte puede revisarlo".
- [ ] El QR (`assets/images/qr_yape_plin.jpg`) es de una cuenta del dueño; el informe lo avisa para que lo confirme. Se mantienen los topes de S/ 500 por carga y S/ 2000 de saldo.
- [ ] Cada carga queda en el libro mayor con la descripción "Carga de saldo (QR Yape/Plin, sin verificar)".

## C5 — Texto fijo que parece real
- [ ] Inventario `textos-fijos.md`: pantalla, texto, ¿es cierto?, acción. Se revisan **todas** las pantallas de `lib/presentation/screens` y `widgets`. Cada afirmación sobre el sistema es cierta por construcción o se quita.
- [ ] Revisar al menos: disputa (veredicto, motivo, ticket, plazos), "En vivo"/"Offline" en Enviar cotización (¿refleja la conexión real?), radio y distritos de cobertura del técnico, distrito por defecto del registro (hoy "Lima - Miraflores" en una app de Chiclayo), "Precio justo" y "comisión 8 %" (el cálculo debe coincidir con el del backend), "Escudo de confianza", "Garantías de la plataforma".

## C6 — Recorrido completo con las tres cuentas
- [ ] Un recorrido seguido, con capturas de **cada lado** (ver `odd/tasks/correcciones-v5.md`, T6): publicar con foto → ofertar con nota de voz → cliente la escucha → contraoferta y aceptación → saldo insuficiente y carga → aceptar → en camino con ubicación → PIN → foto antes (cliente la ve) → foto después (cliente la ve) → confirmar → recibo → calificar → reseña en el perfil.
- [ ] Segunda chamba: el cliente reporta → disputa → soporte la ve, la abre, resuelve → saldos de cliente y técnico cambian → ambos reciben notificación. Se prueban los tres veredictos (liberar, reembolsar, dividir), cada uno con su chamba.
- [ ] Notificaciones del recorrido: sin duplicados, "Marcar leídas" al instante, siguen leídas tras cerrar y abrir.

---

## Heredado de la v4 (no se vuelve a hacer, solo no se rompe)
Modo real por defecto sin datos de prueba · saldo y "Cargar saldo" · retiro como solicitud · chat de texto · llamar y ubicación · DNI declarado · tickets de soporte · Gemini sin diagnóstico inventado · ajustes y sesión vencida · contraoferta con aceptación del técnico · subida con URL prefirmada.
Quedó pendiente de la v4 y **entra en esta fase**: recorrer los botones restantes (T7) y revisar que no queden textos de demo (C5).

## Fuera de alcance
- Pasarela de pagos y verificación automática de pagos. **Los retiros son solicitudes que nadie paga**, y el saldo se acredita sin comprobar el QR: no se debe pagar ningún retiro.
- Verificación oficial de identidad (RENIEC) y antecedentes.
- Notificaciones push con la app cerrada (requieren un proyecto Firebase del dueño). Las de C1 se ven dentro de la app.
- Recuperar contraseña por correo.
