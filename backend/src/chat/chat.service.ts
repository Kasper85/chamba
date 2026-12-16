import {
  BadRequestException,
  ForbiddenException,
  Injectable,
  NotFoundException,
} from '@nestjs/common';
import { PrismaService } from '../prisma/prisma.service.js';
import { EventsGateway } from '../events/events.gateway.js';
import { isSupportUser } from '../auth/utils/support-user.util.js';
import { CreateChatMessageDto } from './dto/create-chat-message.dto.js';

@Injectable()
export class ChatService {
  constructor(
    private readonly prisma: PrismaService,
    private readonly eventsGateway: EventsGateway,
  ) {}

  private async ensureAccess(
    userId: string,
    userRole: string,
    jobId: string,
    userEmail?: string,
  ) {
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

    const isSupport = isSupportUser({ id: userId, email: userEmail, role: userRole });
    const isClient = job.clientId === userId;
    const isAssignedWorker = job.worker?.userId === userId;

    if (!isSupport && !isClient && !isAssignedWorker) {
      throw new ForbiddenException('Solo el cliente y el técnico asignado pueden acceder al chat de esta chamba');
    }

    return { job, isAssignedWorker };
  }

  async getMessages(userId: string, userRole: string, jobId: string, userEmail?: string) {
    await this.ensureAccess(userId, userRole, jobId, userEmail);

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
    userEmail?: string,
  ) {
    const { isAssignedWorker } = await this.ensureAccess(
      userId,
      userRole,
      jobId,
      userEmail,
    );

    const user = await this.prisma.user.findUnique({ where: { id: userId } });
    if (!user) {
      throw new NotFoundException('Usuario no encontrado');
    }

    if (dto.isCounterOffer === true) {
      throw new BadRequestException(
        'Las contraofertas se negocian únicamente en la tarjeta de oferta.',
      );
    }

    const created = await this.prisma.chatMessage.create({
      data: {
        jobRequestId: jobId,
        senderId: userId,
        senderName: user.fullName,
        isFromWorker: isAssignedWorker,
        text: dto.text.trim(),
        isCounterOffer: false,
        offerAmount: null,
        counterOfferStatus: null,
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
    userEmail?: string,
  ) {
    await this.ensureAccess(userId, userRole, jobId, userEmail);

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
