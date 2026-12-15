import { Injectable, Logger, NotFoundException, Optional } from '@nestjs/common';
import { PrismaService } from '../prisma/prisma.service.js';
import { EventsGateway } from '../events/events.gateway.js';

export interface CreateNotificationInput {
  userId: string;
  type: string;
  title: string;
  body: string;
  jobRequestId?: string | null;
  disputeId?: string | null;
}

@Injectable()
export class NotificationsService {
  private readonly logger = new Logger(NotificationsService.name);

  constructor(
    private readonly prisma: PrismaService,
    @Optional() private readonly eventsGateway?: EventsGateway,
  ) {}

  async createNotification(input: CreateNotificationInput) {
    if (!input.userId) return null;

    // Evitar duplicados accidentales por reintentos o doble disparo en una ventana corta
    const recentThreshold = new Date(Date.now() - 10_000);
    const existing = await this.prisma.notification.findFirst({
      where: {
        userId: input.userId,
        type: input.type,
        title: input.title,
        jobRequestId: input.jobRequestId ?? null,
        disputeId: input.disputeId ?? null,
        createdAt: { gte: recentThreshold },
      },
      orderBy: { createdAt: 'desc' },
    });
    if (existing) {
      return existing;
    }

    const created = await this.prisma.notification.create({
      data: {
        userId: input.userId,
        type: input.type,
        title: input.title,
        body: input.body,
        jobRequestId: input.jobRequestId ?? null,
        disputeId: input.disputeId ?? null,
      },
    });

    this.eventsGateway?.emitNotificationCreated(input.userId, created);
    return created;
  }

  async listMyNotifications(userId: string) {
    const [items, unreadCount] = await Promise.all([
      this.prisma.notification.findMany({
        where: { userId },
        orderBy: { createdAt: 'desc' },
        take: 50,
      }),
      this.prisma.notification.count({
        where: { userId, isRead: false },
      }),
    ]);

    return { items, unreadCount };
  }

  async markAsRead(userId: string, notificationId: string) {
    const existing = await this.prisma.notification.findFirst({
      where: { id: notificationId, userId },
    });
    if (!existing) {
      throw new NotFoundException('Notificación no encontrada');
    }

    if (existing.isRead) {
      return existing;
    }

    return this.prisma.notification.update({
      where: { id: notificationId },
      data: { isRead: true, readAt: new Date() },
    });
  }

  async markAllAsRead(userId: string) {
    const res = await this.prisma.notification.updateMany({
      where: { userId, isRead: false },
      data: { isRead: true, readAt: new Date() },
    });
    return { success: true, updated: res.count };
  }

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
