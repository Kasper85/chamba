# AGENTS.md — CHAMBA · Correcciones v5 (modo ligero, sin emulador ni MCP de móvil)

App **Flutter** (`lib/`) + backend **NestJS + Prisma** (`backend/`). Roles: cliente, chambeador y soporte.
Empieza siempre por `odd/ligero/LEEME.md` y haz **solo la tarea que te pidan**. De `ALCANCE.md` lee únicamente la sección que cite la tarea.

## Cómo se trabaja
1. Lee la tarea y el código que nombra. No leas `odd/mapeo/` ni otros documentos.
2. Escribe primero el test que falla (backend en `backend/src/**/*.spec.ts`, app en `test/`). Después el arreglo.
3. Corre solo lo que tocaste: `npm test -- <archivo>` o `flutter test <archivo>`. Al final de la tarea, todo: `flutter analyze`, `flutter test --dart-define=API_BASE_URL=http://127.0.0.1:1`, `npm run build`, `npm test`.
4. Si falla, corrige y repite. Tras 5 intentos, anota la tarea como BLOQUEADA con la causa y sigue.
5. Un commit por tarea. Actualiza las casillas de la tarea y una línea en `odd/ligero/progreso.md`.

## Qué cuenta como "hecho"
- **Probado por tests**: el test cubre las dos puntas (quien hace y quien recibe). Ejemplo: el técnico sube la foto y el cliente, pidiendo la chamba, recibe una URL firmada.
- **Verificado a mano**: solo lo marca el dueño en `odd/ligero/verificacion-manual.md`. Tú no marcas nada como "visto en pantalla".
- No uses emulador, capturas ni mobile-mcp salvo que la tarea lo pida. No gastes tokens mirando imágenes.

## Reglas fijas
- **Texto fijo = afirmación.** Una frase escrita a mano que describa lo que hace el sistema debe ser cierta o salir. No llames "IA" a reglas fijas.
- **Fotos y audios** se sirven con URL de lectura firmada del backend (Cloudflare R2 es privado), nunca con una URL pública fija.
- Una función no está terminada si solo existe en el backend o solo en la app.
- Cada error corregido deja un test que falle sin el arreglo.

## Entorno
- Base local PostgreSQL + PostGIS (puerto 5433). La de Supabase es **producción compartida**: prohibido tocarla (Prisma, SQL, seeds, e2e).
- `backend/.env` puede apuntar a producción. Prisma, backend, seeds y e2e **solo** con `. .\odd\scripts\entorno-local.ps1` en el mismo comando:
  ```powershell
  . .\odd\scripts\entorno-local.ps1; cd backend; npx prisma migrate deploy
  ```
- Si la base local está apagada: `pg_ctl -D odd\local\pgdata -o "-p 5433" -l odd\local\pg.log start` (sin `initdb` ni `createdb`).
- El servidor limita a 60 peticiones por minuto: un script que reciba 429 debe esperar.
- Contra Render, solo `GET`; no crees ni modifiques datos.

## Git
- Trabaja en `main`, sin ramas. Un commit por tarea (mensajes en inglés). **Sin push** hasta la tarea 06, que hace un único push a `main` y solo con todo en verde.
- Prohibido `--force`, `reset --hard` y reescribir historia.
- No subas `.env`, `ios/`, `odd/` ni `pubspec.lock` sin cambios de dependencias.
- Migraciones solo **aditivas**. Antes de subir, abre cada `migration.sql`: si trae `DROP` (Prisma agrega `DROP INDEX "worker_profiles_location_idx"`), bórralo.

## Idioma y seguridad
- Textos de la app, documentos e informes en **español neutro**.
- Sin claves ni contraseñas en el chat ni en el repositorio (es **público**). Sin datos reales, tarjetas ni DNI.
- Todo gratis. No debilites pruebas ni seguridad para que algo "pase"; si una prueba cambia porque cambió la regla, anótalo en `progreso.md`.
