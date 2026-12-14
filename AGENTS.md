# AGENTS.md — CHAMBA · Fase actual: VERSIÓN OFICIAL (implementar, probar y corregir en loop)

Proyecto: app **Flutter** (`lib/`) + backend **NestJS + Prisma** (`backend/`), marketplace de servicios del hogar en Chiclayo con dos roles: cliente y chambeador.

- **Qué debe hacer la app:** [`ALCANCE.md`](ALCANCE.md) (V1–V12).
- **Cómo trabajar y en qué orden:** `odd/tasks/version-oficial.md` (documento de feature ODD).
- **Punto de partida:** el mapeo en `odd/mapeo/` (resumen, código, flujos, botones).

## Modo continuo (pedido por el dueño)
- Haz todas las tareas seguidas, en un solo loop. No pidas confirmación ni envíes reportes parciales: **habla con el dueño solo cuando todo esté terminado**.
- El avance se guarda en el documento ODD y en Engram, no en el chat.
- Si la sesión se corta, retoma desde las Tasks y el Log sin preguntar.

## El loop de cada tarea
1. Leer su sección de `ALCANCE.md` y el código actual.
2. Implementar, con pruebas automáticas del comportamiento nuevo.
3. `flutter analyze`, `flutter test`, y en `backend/`: `npm run build` y `npm test`.
4. Probar en el emulador contra el **backend local**, con captura de cada flujo.
5. **Si algo falla, corrígelo ahí mismo y vuelve al paso 3.** No pases a la siguiente con algo roto.
6. Marcar los criterios con evidencia, hacer commit y guardar en Engram.

Tras 5 intentos sin éxito: deja el código estable, anota la tarea como BLOQUEADA con la causa y sigue con las demás.

## Entorno: todo local
- **Base de datos local** (PostgreSQL + PostGIS). La de Supabase es **compartida y se trata como producción**: prohibido conectarse a ella (Prisma, SQL, seeds, scripts, e2e).
- `backend/.env` puede apuntar a producción. **Nunca** ejecutes Prisma, el backend, seeds ni e2e sin cargar antes, **en el mismo comando**, `odd/scripts/entorno-local.ps1`:
  ```powershell
  . .\odd\scripts\entorno-local.ps1; cd backend; npx prisma migrate deploy
  ```
- App contra el backend local: `flutter run --dart-define=API_BASE_URL=http://10.0.2.2:3000`
- Contra Render, solo lectura (`GET`); no crees ni modifiques datos.

## Git
- Trabaja en la rama `feature/version-oficial`. Un commit por tarea terminada.
- **Prohibido** `push`, `merge` a `main`, `reset --hard` y reescribir historia. Cada push a `main` despliega producción: eso lo decide el dueño.
- No incluyas `.env`, `ios/`, `pubspec.lock` sin cambios de dependencias, ni nada de `odd/`.

## Idioma
Los textos de la app, los documentos de `odd/` y los informes van en **español neutro**. Los mensajes de commit pueden ir en inglés.

## Seguridad y honestidad
- No leas ni copies secretos; no pongas claves ni contraseñas en el chat ni en el repositorio.
- No ingreses datos reales, tarjetas ni DNI reales.
- Todo gratis: no uses servicios de pago ni que pidan tarjeta.
- Migraciones solo **aditivas** (columnas anulables, sin borrar ni renombrar).
- No debilites pruebas ni seguridad para que algo "pase". Si una prueba cambia porque cambió la regla, anótalo en el Log.
- **Nada se marca "funciona" sin haberlo visto en el emulador.** Lo que no se pudo probar se dice tal cual.
