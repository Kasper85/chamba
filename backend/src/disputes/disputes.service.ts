import {
  BadRequestException,
  ConflictException,
  ForbiddenException,
  Injectable,
  Logger,
  NotFoundException,
  Optional,
} from '@nestjs/common';
import { ConfigService } from '@nestjs/config';
import { Prisma } from '@prisma/client';
import { PrismaService } from '../prisma/prisma.service.js';
import { EventsGateway } from '../events/events.gateway.js';
import { FinanceService } from '../finance/finance.service.js';
import { NotificationsService } from '../notifications/notifications.service.js';
import { StorageService } from '../storage/storage.service.js';
import {
  getSupportEmails,
  getSupportUserIds,
  isSupportUser,
} from '../auth/utils/support-user.util.js';
import { JobStateMachine, JobStatus } from '../common/job-state-machine.js';
import { OpenDisputeDto } from './dto/open-dispute.dto.js';
import { ResolveDisputeDto, DisputeVerdict } from './dto/resolve-dispute.dto.js';
import { AppealDisputeDto } from './dto/appeal-dispute.dto.js';

@Injectable()
export class DisputesService {
  private readonly logger = new Logger(DisputesService.name);

  constructor(
    private readonly prisma: PrismaService,
    private readonly financeService: FinanceService,
    private readonly eventsGateway?: EventsGateway,
    @Optional() private readonly notificationsService?: NotificationsService,
    @Optional() private readonly storageService?: StorageService,
    @Optional() private readonly configService?: ConfigService,
  ) {}

  private async signMediaUrl(url: string | null | undefined): Promise<string | null> {
    if (!url) return null;
    if (!this.storageService) return url;
    return this.storageService.createPresignedReadUrl(url);
  }

  private buildRecommendation(job: {
    isPinVerified?: boolean | null;
    beforePhotoUrl?: string | null;
    afterPhotoUrl?: string | null;
  }) {
    const hasPinVerified = Boolean(job.isPinVerified);
    const hasBeforePhoto = Boolean(job.beforePhotoUrl);
    const hasAfterPhoto = Boolean(job.afterPhotoUrl);

    let verdict: DisputeVerdict = DisputeVerdict.SPLIT;
    let confidence = 0.70;
    let justification = '';

    if (hasPinVerified && hasBeforePhoto && hasAfterPhoto) {
      verdict = DisputeVerdict.RELEASE_WORKER;
      confidence = 0.88;
      justification =
        'Evidencia fotográfica completa (antes y después) y PIN de 4 dígitos validado presencialmente en puerta. El servicio cuenta con constancia de culminación.';
    } else if (!hasAfterPhoto && !hasPinVerified) {
      verdict = DisputeVerdict.REFUND_CLIENT;
      confidence = 0.92;
      justification =
        'No se registra validación presencial de PIN ni foto de labor concluida. Procede el reembolso total de los fondos en custodia al cliente.';
    } else {
      verdict = DisputeVerdict.SPLIT;
      confidence = 0.75;
      justification =
        'Intervención parcial confirmada. Se recomienda dividir los fondos en custodia proporcionalmente (50% técnico / 50% cliente).';
    }

    return {
      verdict,
      confidence,
      justification,
      generatedAt: new Date().toISOString(),
      auditNote: 'Sugerencia automática basada en PIN y fotos. Soporte decide.',
    };
  }

  private async saveRecommendation(
    disputeId: string,
    job: {
      isPinVerified?: boolean | null;
      beforePhotoUrl?: string | null;
      afterPhotoUrl?: string | null;
    },
  ) {
    const rec = this.buildRecommendation(job);
    const aiReport = JSON.stringify(rec);
    const updated = await this.prisma.dispute.update({
      where: { id: disputeId },
      data: {
        aiRecommendation: aiReport,
        aiConfidence: rec.confidence,
      },
    });
    return { rec, updated };
  }

  private parseRecommendation(raw: string | null | undefined) {
    if (!raw) return null;
    try {
      return JSON.parse(raw) as {
        verdict: string;
        confidence?: number;
        justification?: string;
        generatedAt?: string;
        auditNote?: string;
      };
    } catch {
      return null;
    }
  }

  private async notifySupportUsers(params: {
    excludeUserIds: string[];
    type: string;
    title: string;
    body: string;
    jobRequestId: string;
    disputeId: string;
  }) {
    if (!this.notificationsService || typeof this.prisma.user?.findMany !== 'function') {
      return;
    }
    const supportEmails = getSupportEmails(this.configService);
    const supportIds = getSupportUserIds(this.configService);
    const supportUsers = await this.prisma.user.findMany({
      where: {
        OR: [
          { role: { in: ['SUPPORT', 'ADMIN'] } },
          ...(supportEmails.length > 0
            ? [{ email: { in: supportEmails, mode: 'insensitive' as const } }]
            : []),
          ...(supportIds.length > 0 ? [{ id: { in: supportIds } }] : []),
        ],
      },
      select: { id: true },
    });

    const excluded = new Set(params.excludeUserIds);
    for (const sUser of supportUsers) {
      if (excluded.has(sUser.id)) continue;
      await this.notificationsService.createNotification({
        userId: sUser.id,
        type: params.type,
        title: params.title,
        body: params.body,
        jobRequestId: params.jobRequestId,
        disputeId: params.disputeId,
      });
    }
  }

  /**
   * Abre una disputa para una chamba (§5, §8 L7):
   * - Congela los fondos pasando el estado a EN_DISPUTA.
   * - Registra la disputa con la declaración inicial.
   * - Crea un ticket de soporte en backend.
   * - Notifica a ambas partes vía WebSockets.
   * - Desencadena la recomendación preliminar de IA.
   */
  async openDispute(userId: string, jobId: string, dto: OpenDisputeDto) {
    const job = await this.prisma.jobRequest.findUnique({
      where: { id: jobId },
      include: {
        worker: {
          include: {
            user: true,
          },
        },
      },
    });

    if (!job) {
      throw new NotFoundException(`Solicitud #${jobId} no encontrada`);
    }

    const isClient = job.clientId === userId;
    const workerUserId = job.worker?.userId;
    const isWorker = workerUserId === userId;

    if (!isClient && !isWorker) {
      throw new ForbiddenException('No tienes permiso para abrir una disputa en esta solicitud');
    }

    if (!JobStateMachine.canTransition(job.status as JobStatus, JobStatus.EN_DISPUTA)) {
      throw new BadRequestException(
        `No se puede abrir una disputa desde el estado ${job.status}.`,
      );
    }

    const { dispute, ticket } = await this.prisma.$transaction(
      async (tx) => {
        const existingDispute = await tx.dispute.findFirst({
          where: {
            jobRequestId: jobId,
            status: { in: ['ABIERTA', 'EN_REVISION'] },
          },
        });

        if (existingDispute) {
          throw new BadRequestException('Ya existe un proceso de disputa activo para esta solicitud');
        }

        // Congelar fondos actualizando estado a EN_DISPUTA
        await tx.jobRequest.update({
          where: { id: jobId },
          data: { status: JobStatus.EN_DISPUTA },
        });

        // Crear registro de disputa
        const createdDispute = await tx.dispute.create({
          data: {
            jobRequestId: jobId,
            openedById: userId,
            reason: dto.reason,
            clientStatement: isClient ? dto.statement : null,
            workerStatement: isWorker ? dto.statement : null,
            status: 'ABIERTA',
          },
        });

        // Crear ticket de soporte
        const createdTicket = await tx.supportTicket.create({
          data: {
            jobRequestId: jobId,
            userId,
            subject: `Disputa en Chamba: ${job.title}`,
            message: `Motivo: ${dto.reason}\nDeclaración: ${dto.statement}`,
            status: 'ABIERTO',
          },
        });

        return { dispute: createdDispute, ticket: createdTicket };
      },
      { isolationLevel: Prisma.TransactionIsolationLevel.Serializable },
    );

    const { updated: disputeWithRec } = await this.saveRecommendation(dispute.id, job);
    const finalDispute = disputeWithRec ?? dispute;

    if (this.eventsGateway?.server) {
      const room = `job:${jobId}`;
      this.eventsGateway.server.to(room).emit('disputeOpened', {
        jobRequestId: jobId,
        disputeId: finalDispute.id,
        ticketId: ticket.id,
        openedBy: userId,
        reason: dto.reason,
        timestamp: new Date().toISOString(),
      });
    }

    const otherPartyId = isClient ? workerUserId : job.clientId;
    if (otherPartyId) {
      await this.notificationsService?.createNotification({
        userId: otherPartyId,
        type: 'DISPUTE_OPENED',
        title: 'Se abrió una disputa',
        body: `Hay una disputa en "${job.title}". Los fondos quedan en custodia hasta que Soporte resuelva.`,
        jobRequestId: jobId,
        disputeId: finalDispute.id,
      });
    }

    await this.notifySupportUsers({
      excludeUserIds: [job.clientId, workerUserId].filter(
        (id): id is string => Boolean(id),
      ),
      type: 'DISPUTE_OPENED',
      title: 'Nueva disputa abierta',
      body: `Se abrió una disputa en "${job.title}". Requiere revisión de Soporte.`,
      jobRequestId: jobId,
      disputeId: finalDispute.id,
    });

    this.logger.warn(`⚖️ Disputa #${finalDispute.id} abierta para chamba #${jobId} por usuario ${userId}. Fondos congelados.`);

    return {
      dispute: finalDispute,
      ticket,
    };
  }

  /**
   * Envía la declaración y evidencias de la contraparte (§5.3).
   */
  async submitStatement(userId: string, disputeId: string, statement: string) {
    const dispute = await this.prisma.dispute.findUnique({
      where: { id: disputeId },
      include: {
        jobRequest: {
          include: { worker: true },
        },
      },
    });

    if (!dispute) {
      throw new NotFoundException(`Disputa #${disputeId} no encontrada`);
    }

    const isClient = dispute.jobRequest.clientId === userId;
    const workerUserId = dispute.jobRequest.worker?.userId;
    const isWorker = workerUserId === userId;

    if (!isClient && !isWorker) {
      throw new ForbiddenException('No tienes autorización para declarar en esta disputa');
    }

    const updateData: any = {};
    if (isClient) updateData.clientStatement = statement;
    if (isWorker) updateData.workerStatement = statement;
    updateData.status = 'EN_REVISION';

    const updated = await this.prisma.dispute.update({
      where: { id: disputeId },
      data: updateData,
    });

    return updated;
  }

  /**
   * Motor de IA para recomendación de veredicto (§5, §8 L7):
   * Analiza: fotos antes/después, PIN validado, chat y declaraciones.
   * REGLA DURA: La IA RECOMIENDA, NUNCA DECIDE NI EJECUTA DINERO SOLA.
   */
  async generateAiRecommendation(disputeId: string, callerUserId?: string) {
    const dispute = await this.prisma.dispute.findUnique({
      where: { id: disputeId },
      include: {
        jobRequest: {
          include: {
            worker: true,
          },
        },
      },
    });

    if (!dispute) {
      throw new NotFoundException(`Disputa #${disputeId} no encontrada`);
    }

    if (callerUserId) {
      const isClient = dispute.jobRequest.clientId === callerUserId;
      const workerUserId = dispute.jobRequest.worker?.userId;
      const isWorker = workerUserId === callerUserId;
      if (isClient || isWorker || dispute.openedById === callerUserId) {
        throw new ForbiddenException(
          'Conflicto de interés: Las partes involucradas en la disputa no pueden solicitar recomendaciones de soporte',
        );
      }
    }

    const { rec } = await this.saveRecommendation(disputeId, dispute.jobRequest);

    this.logger.log(`🤖 Sugerencia para disputa #${disputeId}: ${rec.verdict} (Confianza: ${(rec.confidence * 100).toFixed(0)}%)`);

    return {
      verdict: rec.verdict,
      confidence: rec.confidence,
      justification: rec.justification,
    };
  }

  /**
   * Resolución de disputa por un operador humano de soporte (§5.5, §8 L7):
   * Soporte aprueba con un clic (liberar / reembolsar / dividir).
   * Ejecuta los movimientos del ledger a través de FinanceService.
   */
  async resolveDispute(supportUserId: string, disputeId: string, dto: ResolveDisputeDto) {
    const dispute = await this.prisma.dispute.findUnique({
      where: { id: disputeId },
      include: {
        jobRequest: {
          include: {
            worker: true,
          },
        },
      },
    });

    if (!dispute) {
      throw new NotFoundException(`Disputa #${disputeId} no encontrada`);
    }

    const job = dispute.jobRequest;
    const clientUserId = job.clientId;
    const workerUserId = job.worker?.userId ?? 'worker-unknown';

    // Regla de Seguridad Crítica (ALCANCE.md §8 L12): Ninguna parte involucrada puede resolver su propia disputa
    if (
      clientUserId === supportUserId ||
      workerUserId === supportUserId ||
      dispute.openedById === supportUserId
    ) {
      throw new ForbiddenException(
        'Conflicto de interés: Las partes involucradas (cliente o chambeador) no pueden resolver su propia disputa, incluso si cuentan con privilegios de soporte.',
      );
    }

    if (
      ['RESUELTA_TRABAJADOR', 'RESUELTA_CLIENTE', 'RESUELTA_DIVIDIDA'].includes(
        dispute.status,
      )
    ) {
      throw new ConflictException(
        `La disputa #${disputeId} ya se encuentra resuelta (${dispute.status}).`,
      );
    }

    const { settlement, updatedDispute } = await this.prisma.$transaction(
      async (tx) => {
        // Liquidar el Escrow según la regla contable de tarifas §5 (ALCANCE.md §8 L13)
        const txSettlement = await this.financeService.resolveDisputeEscrow(
          clientUserId,
          workerUserId,
          job.id,
          dto.verdict,
          dto.workerSplitPercent ?? 50,
          tx,
        );

        let statusDispute = 'RESUELTA_TRABAJADOR';
        if (dto.verdict === DisputeVerdict.RELEASE_WORKER) {
          statusDispute = 'RESUELTA_TRABAJADOR';
          await tx.jobRequest.update({
            where: { id: job.id },
            data: { status: JobStatus.COMPLETADA, confirmedAt: new Date() },
          });
          if (job.workerId && typeof (tx as any).workerProfile?.update === 'function') {
            await tx.workerProfile.update({
              where: { id: job.workerId },
              data: { completedJobs: { increment: 1 } },
            });
          }
        } else if (dto.verdict === DisputeVerdict.REFUND_CLIENT) {
          statusDispute = 'RESUELTA_CLIENTE';
          await tx.jobRequest.update({
            where: { id: job.id },
            data: { status: JobStatus.CANCELADA },
          });
        } else if (dto.verdict === DisputeVerdict.SPLIT) {
          statusDispute = 'RESUELTA_DIVIDIDA';
          await tx.jobRequest.update({
            where: { id: job.id },
            data: { status: JobStatus.COMPLETADA },
          });
          if (job.workerId && typeof (tx as any).workerProfile?.update === 'function') {
            await tx.workerProfile.update({
              where: { id: job.workerId },
              data: { completedJobs: { increment: 1 } },
            });
          }
        }

        // Actualizar disputa con nota de auditoría de soporte
        const txUpdatedDispute = await tx.dispute.update({
          where: { id: disputeId },
          data: {
            status: statusDispute as any,
            resolutionNotes: dto.notes,
            resolvedById: supportUserId,
            workerSplitPercent: dto.workerSplitPercent,
            resolvedAt: new Date(),
          },
        });

        // Cerrar tickets asociados
        await tx.supportTicket.updateMany({
          where: { jobRequestId: job.id },
          data: { status: 'CERRADO' },
        });

        return { settlement: txSettlement, updatedDispute: txUpdatedDispute };
      },
      { isolationLevel: Prisma.TransactionIsolationLevel.Serializable },
    );

    const resolver = await this.prisma.user.findUnique({
      where: { id: supportUserId },
      select: { id: true, email: true, fullName: true, role: true },
    });

    const audit = await this.financeService.getJobFinancialAudit(job.id);

    if (this.eventsGateway?.server) {
      const room = `job:${job.id}`;
      this.eventsGateway.server.to(room).emit('disputeResolved', {
        jobRequestId: job.id,
        disputeId,
        verdict: dto.verdict,
        resolvedBy: supportUserId,
        notes: dto.notes,
        timestamp: new Date().toISOString(),
      });
    }

    const notifyIds = [job.clientId, job.worker?.userId].filter(
      (id): id is string => Boolean(id),
    );
    for (const targetId of notifyIds) {
      await this.notificationsService?.createNotification({
        userId: targetId,
        type: 'DISPUTE_RESOLVED',
        title: 'Disputa resuelta por Soporte',
        body: `Se resolvió la disputa en "${job.title}" (${dto.verdict}).`,
        jobRequestId: job.id,
        disputeId,
      });
    }

    this.logger.log(`⚖️ Disputa #${disputeId} resuelta por soporte (${supportUserId}): ${dto.verdict}`);

    return {
      success: true,
      dispute: updatedDispute,
      settlement,
      audit,
      resolvedBy: resolver,
    };
  }

  private async formatDisputeResponse(
    dispute: any,
    requestingUser?: { id: string; email?: string; role?: string },
  ) {
    const isClient = requestingUser ? dispute.jobRequest.clientId === requestingUser.id : true;
    const workerUserId = dispute.jobRequest.worker?.userId;
    const isWorker = requestingUser
      ? workerUserId === requestingUser.id || dispute.jobRequest.workerId === requestingUser.id
      : true;
    const isSupport = requestingUser
      ? isSupportUser(requestingUser, this.configService)
      : true;

    if (requestingUser && !isClient && !isWorker && !isSupport) {
      throw new ForbiddenException('No tienes permiso para consultar esta disputa');
    }

    let resolver: any = null;
    if (dispute.resolvedById) {
      resolver = await this.prisma.user.findUnique({
        where: { id: dispute.resolvedById },
        select: { id: true, email: true, fullName: true, role: true },
      });
    }

    const audit = await this.financeService.getJobFinancialAudit(dispute.jobRequestId);

    const sanitizedOpenedBy = dispute.openedBy
      ? {
          id: dispute.openedBy.id,
          fullName: dispute.openedBy.fullName,
          ...(isSupport ? { email: dispute.openedBy.email } : {}),
        }
      : null;

    const sanitizedResolver = resolver
      ? {
          id: resolver.id,
          fullName: resolver.fullName,
          role: resolver.role,
          ...(isSupport ? { email: resolver.email } : {}),
        }
      : null;

    const job = dispute.jobRequest;
    const [signedBefore, signedAfter] = await Promise.all([
      this.signMediaUrl(job.beforePhotoUrl),
      this.signMediaUrl(job.afterPhotoUrl),
    ]);

    const recommendation =
      this.parseRecommendation(dispute.aiRecommendation) ?? this.buildRecommendation(job);

    const { openedBy: _openedBy, jobRequest: _jobRequest, ...disputeData } = dispute;

    return {
      dispute: {
        ...disputeData,
        openedBy: sanitizedOpenedBy,
      },
      evidence: {
        title: job.title,
        budget: Number(job.budget ?? 0),
        district: job.district ?? null,
        status: job.status,
        isPinVerified: Boolean(job.isPinVerified),
        beforePhotoUrl: signedBefore,
        afterPhotoUrl: signedAfter,
        clientName: job.client?.fullName ?? null,
        workerName: job.worker?.user?.fullName ?? null,
      },
      recommendation,
      audit,
      resolvedBy: sanitizedResolver,
    };
  }

  /**
   * Consulta una disputa por su disputeId con auditoría de ledger y resolutor (§5, §8 L14).
   * Valida autorización: solo cliente, técnico asignado o Soporte.
   * Política de privacidad: correos de personas involucradas u operador solo para Soporte.
   */
  async getDisputeById(
    disputeId: string,
    requestingUser?: { id: string; email?: string; role?: string },
  ) {
    const dispute = await this.prisma.dispute.findUnique({
      where: { id: disputeId },
      include: {
        jobRequest: {
          include: {
            worker: {
              include: { user: true },
            },
            client: true,
          },
        },
        openedBy: {
          select: { id: true, fullName: true, email: true },
        },
      },
    });
    if (!dispute) throw new NotFoundException(`Disputa #${disputeId} no encontrada`);

    return this.formatDisputeResponse(dispute, requestingUser);
  }

  /**
   * Consulta una disputa por su jobRequestId con auditoría de ledger y resolutor (§5, §8 L14).
   * Valida autorización: solo cliente, técnico asignado o Soporte.
   * Política de privacidad: correos de personas involucradas u operador solo para Soporte.
   */
  async getDisputeByJobId(
    jobId: string,
    requestingUser?: { id: string; email?: string; role?: string },
  ) {
    const dispute = await this.prisma.dispute.findFirst({
      where: { jobRequestId: jobId },
      orderBy: { createdAt: 'desc' },
      include: {
        jobRequest: {
          include: {
            worker: {
              include: { user: true },
            },
            client: true,
          },
        },
        openedBy: {
          select: { id: true, fullName: true, email: true },
        },
      },
    });
    if (!dispute) throw new NotFoundException(`No hay disputa para el trabajo #${jobId}`);

    return this.formatDisputeResponse(dispute, requestingUser);
  }

  /**
   * Permite una sola apelación con evidencia nueva (§5.6, §8 L7).
   */
  async appealDispute(userId: string, disputeId: string, dto: AppealDisputeDto) {
    const dispute = await this.prisma.dispute.findUnique({
      where: { id: disputeId },
      include: {
        jobRequest: {
          include: { worker: true },
        },
      },
    });

    if (!dispute) {
      throw new NotFoundException(`Disputa #${disputeId} no encontrada`);
    }

    const isClient = dispute.jobRequest.clientId === userId;
    const workerUserId = dispute.jobRequest.worker?.userId;
    const isWorker = workerUserId === userId || dispute.jobRequest.workerId === userId;
    if (!isClient && !isWorker) {
      throw new ForbiddenException('Solo las partes de la disputa pueden presentar una apelación');
    }

    if (dispute.appealsCount >= 1) {
      throw new BadRequestException('Solo se permite una única apelación por disputa.');
    }

    const rec = this.buildRecommendation(dispute.jobRequest);
    const updated = await this.prisma.dispute.update({
      where: { id: disputeId },
      data: {
        status: 'EN_REVISION',
        appealsCount: { increment: 1 },
        appealReason: `${dto.appealReason}\nNueva evidencia: ${dto.newEvidence}`,
        aiRecommendation: JSON.stringify(rec),
        aiConfidence: rec.confidence,
      },
    });

    await this.notifySupportUsers({
      excludeUserIds: [dispute.jobRequest.clientId, workerUserId].filter(
        (id): id is string => Boolean(id),
      ),
      type: 'DISPUTE_APPEALED',
      title: 'Apelación presentada en disputa',
      body: `Se presentó una apelación en "${dispute.jobRequest.title}". Requiere revisión de Soporte.`,
      jobRequestId: dispute.jobRequestId,
      disputeId,
    });

    this.logger.log(`📢 Apelación registrada para disputa #${disputeId} por usuario ${userId}.`);
    return updated;
  }
}

