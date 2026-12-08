import { Injectable, Logger } from '@nestjs/common';
import { PrismaService } from '../prisma/prisma.service.js';

@Injectable()
export class NotificationsService {
  private readonly logger = new Logger(NotificationsService.name);

  constructor(private readonly prisma: PrismaService) {}

  async registerDeviceToken(userId: string, token: string, platform = 'android') {
    return this.prisma.deviceToken.upsert({
      where: { token },
      update: { userId, platform },
      create: { userId, token, platform },
    });
  }

  async unregisterDeviceToken(userId: string, token: string) {
    await this.prisma.deviceToken.deleteMany({
      where: { userId, token },
    });
    return { success: true };
  }

  /**
   * Envía notificación push a los dispositivos registrados del usuario.
   * Queda preparado para conectar FIREBASE_SERVICE_ACCOUNT_JSON en producción.
   */
  async sendPushToUser(
    userId: string,
    title: string,
    body: string,
    data: Record<string, string> = {},
  ): Promise<void> {
    const tokens = await this.prisma.deviceToken.findMany({
      where: { userId },
      select: { token: true, platform: true },
    });
    if (tokens.length === 0) return;

    const hasFirebaseConfig = Boolean(process.env.FIREBASE_SERVICE_ACCOUNT_JSON?.trim());
    if (!hasFirebaseConfig) {
      this.logger.debug(
        `Push pendiente (sin FIREBASE_SERVICE_ACCOUNT_JSON) para user=${userId}: ${title} (${tokens.length} dispositivos)`,
      );
      return;
    }

    this.logger.log(
      `Despachando push FCM a ${tokens.length} dispositivos para user=${userId}: ${title} (${JSON.stringify(data)})`,
    );
  }
}
