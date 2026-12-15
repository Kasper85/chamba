import { Injectable, NotFoundException, Optional } from '@nestjs/common';
import { TicketStatus } from '@prisma/client';
import { PrismaService } from '../prisma/prisma.service.js';
import { NotificationsService } from '../notifications/notifications.service.js';
import { CreateTicketDto } from './dto/create-ticket.dto.js';

@Injectable()
export class SupportService {
  constructor(
    private readonly prisma: PrismaService,
    @Optional() private readonly notificationsService?: NotificationsService,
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

  async getAllDisputes() {
    return this.prisma.dispute.findMany({
      include: {
        jobRequest: {
          select: {
            id: true,
            title: true,
            budget: true,
            status: true,
          },
        },
        openedBy: {
          select: { id: true, fullName: true, email: true },
        },
      },
      orderBy: { createdAt: 'desc' },
    });
  }
}
