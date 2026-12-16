import { Injectable, NotFoundException, Optional } from '@nestjs/common';
import { TicketStatus } from '@prisma/client';
import { PrismaService } from '../prisma/prisma.service.js';
import { NotificationsService } from '../notifications/notifications.service.js';
import { StorageService } from '../storage/storage.service.js';
import { CreateTicketDto } from './dto/create-ticket.dto.js';

const OVERDUE_DISPUTE_MS = 48 * 60 * 60 * 1000;

@Injectable()
export class SupportService {
  constructor(
    private readonly prisma: PrismaService,
    @Optional() private readonly notificationsService?: NotificationsService,
    @Optional() private readonly storageService?: StorageService,
  ) {}

  async createTicket(userId: string, dto: CreateTicketDto) {
    if (dto.jobRequestId) {
      const job = await this.prisma.jobRequest.findUnique({
        where: { id: dto.jobRequestId },
        select: { id: true },
      });
      if (!job) {
        throw new NotFoundException('Trabajo relacionado no encontrado');
      }
    }

    return this.prisma.supportTicket.create({
      data: {
        userId,
        subject: dto.subject.trim(),
        message: dto.message.trim(),
        jobRequestId: dto.jobRequestId ?? null,
        status: TicketStatus.ABIERTO,
      },
      include: {
        jobRequest: {
          select: { id: true, title: true, status: true },
        },
      },
    });
  }

  async getMyTickets(userId: string) {
    return this.prisma.supportTicket.findMany({
      where: { userId },
      include: {
        jobRequest: {
          select: { id: true, title: true, status: true },
        },
      },
      orderBy: { createdAt: 'desc' },
    });
  }

  async getAllTickets() {
    return this.prisma.supportTicket.findMany({
      include: {
        user: {
          select: { id: true, fullName: true, email: true, phone: true },
        },
        jobRequest: {
          select: { id: true, title: true, status: true },
        },
      },
      orderBy: { createdAt: 'desc' },
    });
  }

  async updateTicketStatus(ticketId: string, status: TicketStatus) {
    const existing = await this.prisma.supportTicket.findUnique({
      where: { id: ticketId },
      select: { id: true },
    });
    if (!existing) {
      throw new NotFoundException('Ticket de soporte no encontrado');
    }

    const updated = await this.prisma.supportTicket.update({
      where: { id: ticketId },
      data: { status },
      include: {
        user: {
          select: { id: true, fullName: true, email: true, phone: true },
        },
        jobRequest: {
          select: { id: true, title: true, status: true },
        },
      },
    });

    await this.notificationsService?.createNotification({
      userId: updated.userId,
      type: 'SUPPORT_TICKET_UPDATED',
      title: 'Actualización de ticket de soporte',
      body: `Tu ticket "${updated.subject}" pasó a estado ${status}.`,
      jobRequestId: updated.jobRequestId,
    });

    return updated;
  }

  private isPendingDisputeStatus(status: string): boolean {
    return status === 'ABIERTA' || status === 'EN_REVISION';
  }

  private isOverdueDispute(status: string, createdAt: Date | string): boolean {
    if (!this.isPendingDisputeStatus(status)) return false;
    const createdMs = new Date(createdAt).getTime();
    return Number.isFinite(createdMs) && Date.now() - createdMs > OVERDUE_DISPUTE_MS;
  }

  async getDisputesSummary() {
    const disputes = await this.prisma.dispute.findMany({
      where: { status: { in: ['ABIERTA', 'EN_REVISION'] } },
      select: { id: true, status: true, createdAt: true },
    });

    let pendingCount = 0;
    let overdueCount = 0;
    for (const d of disputes) {
      if (!this.isPendingDisputeStatus(d.status)) continue;
      pendingCount += 1;
      if (this.isOverdueDispute(d.status, d.createdAt)) {
        overdueCount += 1;
      }
    }

    return { pendingCount, overdueCount };
  }

  async getAllDisputes() {
    const disputes = await this.prisma.dispute.findMany({
      include: {
        jobRequest: {
          select: {
            id: true,
            title: true,
            budget: true,
            status: true,
            district: true,
            isPinVerified: true,
            beforePhotoUrl: true,
            afterPhotoUrl: true,
            client: { select: { id: true, fullName: true } },
            worker: {
              select: {
                id: true,
                user: { select: { id: true, fullName: true } },
              },
            },
          },
        },
        openedBy: {
          select: { id: true, fullName: true, email: true },
        },
      },
      orderBy: { createdAt: 'desc' },
    });

    return Promise.all(
      disputes.map(async (d) => {
        const job = d.jobRequest;
        const [signedBefore, signedAfter] = await Promise.all([
          job?.beforePhotoUrl && this.storageService
            ? this.storageService.createPresignedReadUrl(job.beforePhotoUrl)
            : Promise.resolve(job?.beforePhotoUrl ?? null),
          job?.afterPhotoUrl && this.storageService
            ? this.storageService.createPresignedReadUrl(job.afterPhotoUrl)
            : Promise.resolve(job?.afterPhotoUrl ?? null),
        ]);

        return {
          ...d,
          isOverdue: this.isOverdueDispute(d.status, d.createdAt),
          jobRequest: job
            ? {
                ...job,
                beforePhotoUrl: signedBefore,
                afterPhotoUrl: signedAfter,
              }
            : null,
        };
      }),
    );
  }
}
