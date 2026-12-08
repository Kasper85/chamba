import {
  BadRequestException,
  ForbiddenException,
  Injectable,
  NotFoundException,
} from '@nestjs/common';
import { PrismaService } from '../prisma/prisma.service.js';
import { EventsGateway } from '../events/events.gateway.js';
import { CreateChatMessageDto } from './dto/create-chat-message.dto.js';

@Injectable()
export class ChatService {
  constructor(
    private readonly prisma: PrismaService,
    private readonly eventsGateway: EventsGateway,
  ) {}

  private async ensureAccess(userId: string, userRole: string, jobId: string) {
    const job = await this.prisma.jobRequest.findUnique({
      where: { id: jobId },
      include: {
        worker: true,
        bids: { include: { worker: true } },
      },
    });
    if (!job) {
      throw new NotFoundException('Chamba no encontrada');
    }

    const isSupport = userRole === 'SUPPORT' || userRole === 'ADMIN';
    const isClient = job.clientId === userId;
    const isAssignedWorker = job.worker?.userId === userId;
    const isBiddingWorker = job.bids.some((b) => b.worker?.userId === userId);

    if (!isSupport && !isClient && !isAssignedWorker && !isBiddingWorker) {
      throw new ForbiddenException('No tienes permiso para acceder al chat de esta chamba');
    }

    return { job, isAssignedWorker, isBiddingWorker };
  }

  async getMessages(userId: string, userRole: string, jobId: string) {
    await this.ensureAccess(userId, userRole, jobId);

    return this.prisma.chatMessage.findMany({
      where: { jobRequestId: jobId },
      orderBy: { createdAt: 'asc' },
    });
  }

  async createMessage(
    userId: string,
    userRole: string,
    jobId: string,
    dto: CreateChatMessageDto,
  ) {
    const { isAssignedWorker, isBiddingWorker } = await this.ensureAccess(
      userId,
      userRole,
      jobId,
    );

    const user = await this.prisma.user.findUnique({ where: { id: userId } });
    if (!user) {
      throw new NotFoundException('Usuario no encontrado');
    }

    const isCounter = dto.isCounterOffer === true;
    if (isCounter && (dto.offerAmount === undefined || dto.offerAmount < 20)) {
      throw new BadRequestException('La contraoferta mínima es S/ 20.00');
    }

    const created = await this.prisma.chatMessage.create({
      data: {
        jobRequestId: jobId,
        senderId: userId,
        senderName: user.fullName,
        isFromWorker: isAssignedWorker || isBiddingWorker,
        text: dto.text.trim(),
        isCounterOffer: isCounter,
        offerAmount: isCounter ? dto.offerAmount : null,
        counterOfferStatus: isCounter ? 'PENDIENTE' : null,
      },
    });

    if (this.eventsGateway?.server) {
      this.eventsGateway.server.to(`job:${jobId}`).emit('chatMessageReceived', created);
    }

    return created;
  }

  async respondToCounterOffer(
    userId: string,
    userRole: string,
    jobId: string,
    messageId: string,
    accept: boolean,
  ) {
    await this.ensureAccess(userId, userRole, jobId);

    const message = await this.prisma.chatMessage.findUnique({
      where: { id: messageId },
    });

    if (!message || message.jobRequestId !== jobId) {
      throw new NotFoundException('Mensaje de contraoferta no encontrado');
    }
    if (!message.isCounterOffer) {
      throw new BadRequestException('El mensaje no corresponde a una contraoferta');
    }
    if (message.senderId === userId) {
      throw new ForbiddenException('No puedes responder a tu propia contraoferta');
    }
    if (message.counterOfferStatus !== 'PENDIENTE') {
      throw new BadRequestException('Esta contraoferta ya fue respondida');
    }

    const updated = await this.prisma.chatMessage.update({
      where: { id: messageId },
      data: {
        counterOfferStatus: accept ? 'ACEPTADA' : 'RECHAZADA',
      },
    });

    if (accept && message.offerAmount != null) {
      await this.prisma.jobRequest.update({
        where: { id: jobId },
        data: { budget: message.offerAmount },
      });
    }

    if (this.eventsGateway?.server) {
      this.eventsGateway.server.to(`job:${jobId}`).emit('chatMessageUpdated', updated);
    }

    return updated;
  }
}
