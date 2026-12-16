import { ConfigService } from '@nestjs/config';

export interface SupportUserCandidate {
  id?: string | null;
  sub?: string | null;
  email?: string | null;
  role?: string | null;
}

function parseCsvEnv(
  key: string,
  configService?: ConfigService,
  lowercase = false,
): string[] {
  const raw = configService?.get<string>(key) ?? process.env[key] ?? '';
  return raw
    .split(',')
    .map((v) => (lowercase ? v.trim().toLowerCase() : v.trim()))
    .filter((v) => v.length > 0);
}

export function getSupportEmails(configService?: ConfigService): string[] {
  return parseCsvEnv('SUPPORT_EMAILS', configService, true);
}

export function getSupportUserIds(configService?: ConfigService): string[] {
  return parseCsvEnv('SUPPORT_USER_IDS', configService, false);
}

export function isSupportByRole(user?: SupportUserCandidate | null): boolean {
  if (!user) return false;
  const role = (user.role ?? '').toUpperCase();
  return role === 'SUPPORT' || role === 'ADMIN';
}

export function isSupportByEnv(
  user?: SupportUserCandidate | null,
  configService?: ConfigService,
): boolean {
  if (!user) return false;
  const userEmail = (user.email ?? '').trim().toLowerCase();
  const userId = (user.id ?? user.sub ?? '').trim();

  const supportEmails = getSupportEmails(configService);
  const supportIds = getSupportUserIds(configService);

  return (
    (userEmail.length > 0 && supportEmails.includes(userEmail)) ||
    (userId.length > 0 && supportIds.includes(userId))
  );
}

export function isSupportUser(
  user?: SupportUserCandidate | null,
  configService?: ConfigService,
): boolean {
  return isSupportByRole(user) || isSupportByEnv(user, configService);
}
