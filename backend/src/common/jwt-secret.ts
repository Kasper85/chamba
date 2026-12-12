import * as crypto from 'crypto';
import { ConfigService } from '@nestjs/config';

let ephemeralDevSecret: string | null = null;

/**
 * Resuelve el secreto JWT sin recurrir a un literal estático predecible.
 * En producción (`NODE_ENV === 'production'`), exige `JWT_SECRET` explícito.
 * En desarrollo/pruebas sin variable de entorno, genera un secreto efímero por proceso.
 */
export function getJwtSecret(configService?: ConfigService): string {
  const configured =
    configService?.get<string>('JWT_SECRET')?.trim() ?? process.env.JWT_SECRET?.trim();

  if (configured && configured.length > 0) {
    return configured;
  }

  if (process.env.NODE_ENV === 'production') {
    throw new Error(
      'ERROR CRÍTICO DE SEGURIDAD: JWT_SECRET debe estar configurado en producción.',
    );
  }

  if (!ephemeralDevSecret) {
    ephemeralDevSecret = crypto.randomBytes(32).toString('hex');
  }

  return ephemeralDevSecret;
}
