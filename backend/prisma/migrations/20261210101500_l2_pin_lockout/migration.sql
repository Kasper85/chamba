-- L2: Persistencia de intentos fallidos y bloqueo temporal (5 min tras 5 fallos) en validación de PIN
ALTER TABLE "job_requests"
  ADD COLUMN IF NOT EXISTS "pin_attempts" INTEGER NOT NULL DEFAULT 0,
  ADD COLUMN IF NOT EXISTS "pin_locked_until" TIMESTAMP(3);
