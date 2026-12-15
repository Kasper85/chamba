import {
  BadRequestException,
  ConflictException,
  ForbiddenException,
  Injectable,
  Logger,
  NotFoundException,
  Optional,
} from '@nestjs/common';
import { Cron, CronExpression } from '@nestjs/schedule';
import { Prisma } from '@prisma/client';
import { PrismaService } from '../prisma/prisma.service.js';
import { EventsGateway } from '../events/events.gateway.js';
import { FinanceService } from '../finance/finance.service.js';
import { NotificationsService } from '../notifications/notifications.service.js';
import { StorageService } from '../storage/storage.service.js';
import { CreateJobDto } from './dto/create-job.dto.js';
import { CreateBidDto } from './dto/create-bid.dto.js';
import { CounterBidDto } from './dto/counter-bid.dto.js';
import { FindJobsDto } from './dto/find-jobs.dto.js';
import { UpdateJobPhaseDto } from './dto/update-job-phase.dto.js';
import { CancelJobDto } from './dto/cancel-job.dto.js';
import { CreateRatingDto } from './dto/create-rating.dto.js';
import { JobStateMachine, JobStatus } from '../common/job-state-machine.js';

@Injectable()
export class JobsService {
  private readonly logger = new Logger(JobsService.name);

  constructor(
    private readonly prisma: PrismaService,
    private readonly eventsGateway?: EventsGateway,
    private readonly financeService?: FinanceService,
    @Optional() private readonly notificationsService?: NotificationsService,
    @Optional() private readonly storageService?: StorageService,
  ) {}

  private async signMediaUrl(url: string | null | undefined): Promise<string | null> {
    if (!url) return null;
    if (!this.storageService) return url;
    return this.storageService.createPresignedReadUrl(url);
  }

  private async signJobBids(
    bids: any[] | undefined,
    canSeeAllBids: boolean,
    userId?: string,
    workerProfileId?: string | null,
  ) {
    if (!Array.isArray(bids)) return bids;
    return Promise.all(
      bids.map(async (bid) => {
        const isBidOwner =
          Boolean(userId) &&
          (bid.worker?.user?.id === userId ||
            bid.worker?.userId === userId ||
            (Boolean(workerProfileId) && bid.workerId === workerProfileId) ||
            bid.workerId === userId);
        const canSeeVoice = canSeeAllBids || isBidOwner;
        return {
          ...bid,
          voiceNoteUrl: canSeeVoice ? await this.signMediaUrl(bid.voiceNoteUrl) : null,
        };
      }),
    );
  }

  /**
   * Crea una nueva solicitud de trabajo (JobRequest) con estado inicial BUSCANDO
   * y genera un PIN de seguridad de 4 dígitos para validación presencial.
   */
  async createJob(userId: string, dto: CreateJobDto) {
    const pendingCount = await this.prisma.jobRequest.count({
      where: {
        clientId: userId,
        status: JobStatus.POR_CONFIRMAR,
      },
    });

    if (pendingCount > 0) {
      throw new BadRequestException(
        'Tienes un servicio pendiente de confirmación. Debes confirmar o reportar la labor anterior antes de publicar una nueva solicitud.',
      );
    }

    if (dto.budget < 20) {
      throw new BadRequestException('El presupuesto mínimo en CHAMBA es de S/ 20.00 (ALCANCE.md §3).');
    }

    const securityPin = Math.floor(1000 + Math.random() * 9000).toString();

    const createdJob = await this.prisma.jobRequest.create({
      data: {
        clientId: userId,
        title: dto.title,
        description: dto.description,
        category: dto.category,
        budget: dto.budget,
        district: dto.district,
        address: dto.address,
        reference: dto.reference,
        latitude: dto.latitude,
        longitude: dto.longitude,
        isSos: dto.isSos ?? false,
        urgency: dto.urgency ?? 'MEDIA',
        status: JobStatus.BUSCANDO,
        securityPin,
      },
      include: {
        client: {
          select: {
            id: true,
            fullName: true,
            email: true,
            phone: true,
            district: true,
            address: true,
          },
        },
        bids: true,
      },
    });

    this.logger.log(`📋 Chamba creada: ${createdJob.id} ("${createdJob.title}") por cliente ${userId}`);

    // Notificar en tiempo real a técnicos disponibles
    if (this.eventsGateway?.server) {
      this.eventsGateway.server.emit('newJobAvailable', {
        id: createdJob.id,
        title: createdJob.title,
        category: createdJob.category,
        budget: createdJob.budget,
        district: createdJob.district,
        isSos: createdJob.isSos,
        createdAt: createdJob.createdAt,
      });
    }

    return createdJob;
  }

  /**
   * Lista chambas filtradas por rol del usuario o estado.
   */
  private isPostDepositStatus(status: unknown): boolean {
    return [
      JobStatus.EN_CAMINO,
      JobStatus.EN_SITIO,
      JobStatus.EN_EJECUCION,
      JobStatus.POR_CONFIRMAR,
      JobStatus.COMPLETADA,
      JobStatus.EN_DISPUTA,
    ].includes(status as JobStatus);
  }

  private async sanitizeListJob(
    job: any,
    userId: string,
    workerProfileId?: string | null,
  ) {
    const isClient = job.clientId === userId;
    const isAssignedWorker =
      Boolean(workerProfileId && job.workerId === workerProfileId) ||
      job.worker?.user?.id === userId ||
      job.worker?.userId === userId;
    const isPostDeposit = this.isPostDepositStatus(job.status);
    const hasAssignedDeposit =
      job.status === JobStatus.ACEPTADA || isPostDeposit;
    const canSeeExactAddress =
      isClient || (isAssignedWorker && isPostDeposit);
    const canSeeClientPhone =
      isClient || (isAssignedWorker && hasAssignedDeposit);
    const canSeeWorkerPhone =
      (isClient && hasAssignedDeposit) || isAssignedWorker;

    const sanitizedClient = job.client
      ? {
          ...job.client,
          ...(canSeeClientPhone ? {} : { phone: undefined }),
        }
      : job.client;

    const sanitizedWorker = job.worker?.user
      ? {
          ...job.worker,
          user: {
            ...job.worker.user,
            ...(canSeeWorkerPhone ? {} : { phone: undefined }),
          },
        }
      : job.worker;

    const canSeeSecurityPin =
      (isAssignedWorker && hasAssignedDeposit) ||
      (isClient && Boolean(job.isPinVerified));
    const isParty = isClient || isAssignedWorker;
    const [signedBefore, signedAfter, signedBids] = await Promise.all([
      isParty ? this.signMediaUrl(job.beforePhotoUrl) : Promise.resolve(null),
      isParty ? this.signMediaUrl(job.afterPhotoUrl) : Promise.resolve(null),
      this.signJobBids(job.bids, isParty, userId, workerProfileId),
    ]);

    return {
      ...job,
      client: sanitizedClient,
      worker: sanitizedWorker,
      bids: signedBids,
      beforePhotoUrl: signedBefore,
      afterPhotoUrl: signedAfter,
      securityPin: canSeeSecurityPin ? job.securityPin : null,
      address: canSeeExactAddress ? job.address : null,
      reference: canSeeExactAddress ? job.reference : null,
    };
  }

  async findAll(userId: string, query: FindJobsDto) {
    if (query.role === 'client') {
      const jobs = await this.prisma.jobRequest.findMany({
        where: {
          clientId: userId,
          ...(query.status ? { status: query.status } : {}),
        },
        include: {
          client: {
            select: {
              id: true,
              fullName: true,
              district: true,
              address: true,
              phone: true,
            },
          },
          worker: {
            include: {
              user: {
                select: {
                  id: true,
                  fullName: true,
                  phone: true,
                },
              },
            },
          },
          bids: {
            where: { status: { not: 'RETIRADA' } },
            include: {
              worker: {
                include: {
                  user: {
                    select: {
                      id: true,
                      fullName: true,
                    },
                  },
                },
              },
            },
            orderBy: { createdAt: 'desc' },
          },
        },
        orderBy: { createdAt: 'desc' },
      });
      return Promise.all(jobs.map((j) => this.sanitizeListJob(j, userId, null)));
    }

    const workerProfile = await this.prisma.workerProfile.findUnique({
      where: { userId },
    });

    if (query.role === 'worker') {
      const workerFilter = workerProfile
        ? [
            { status: { in: [JobStatus.BUSCANDO, JobStatus.NEGOCIANDO] } },
            { workerId: workerProfile.id },
            { bids: { some: { workerId: workerProfile.id } } },
          ]
        : [{ status: { in: [JobStatus.BUSCANDO, JobStatus.NEGOCIANDO] } }];

      const jobs = await this.prisma.jobRequest.findMany({
        where: query.status
          ? { AND: [{ status: query.status }, { OR: workerFilter }] }
          : { OR: workerFilter },
        include: {
          client: {
            select: {
              id: true,
              fullName: true,
              district: true,
              phone: true,
            },
          },
          bids: {
            include: {
              worker: {
                include: {
                  user: {
                    select: {
                      id: true,
                      fullName: true,
                    },
                  },
                },
              },
            },
            orderBy: { createdAt: 'desc' },
          },
        },
        orderBy: { createdAt: 'desc' },
      });
      return Promise.all(jobs.map((j) => this.sanitizeListJob(j, userId, workerProfile?.id)));
    }

    // Consulta general por defecto: restringida al usuario autenticado o chambas abiertas (sanitizadas)
    const visibilityFilter = [
      { clientId: userId },
      { status: { in: [JobStatus.BUSCANDO, JobStatus.NEGOCIANDO] } },
      ...(workerProfile
        ? [
            { workerId: workerProfile.id },
            { bids: { some: { workerId: workerProfile.id } } },
          ]
        : []),
    ];

    const jobs = await this.prisma.jobRequest.findMany({
      where: query.status
        ? { AND: [{ status: query.status }, { OR: visibilityFilter }] }
        : { OR: visibilityFilter },
      include: {
        client: {
          select: {
            id: true,
            fullName: true,
            district: true,
            phone: true,
          },
        },
        bids: {
          where: { status: { not: 'RETIRADA' } },
          include: {
            worker: {
              include: {
                user: {
                  select: {
                    id: true,
                    fullName: true,
                  },
                },
              },
            },
          },
          orderBy: { createdAt: 'desc' },
        },
      },
      orderBy: { createdAt: 'desc' },
    });
    return jobs.map((j) => this.sanitizeListJob(j, userId, workerProfile?.id));
  }

  /**
   * Obtiene el detalle de una chamba por ID (§3, §8 L14).
   * Aplica políticas de privacidad y protección de datos:
   * - El PIN de seguridad solo se expone al cliente o soporte.
   * - El correo del cliente se oculta a no-soporte.
   * - La dirección exacta y teléfono del cliente solo se revelan al chambeador asignado tras el depósito de garantía.
   */
  async findOne(jobId: string, requestingUser?: { id: string; role?: string }) {
    const job = await this.prisma.jobRequest.findUnique({
      where: { id: jobId },
      include: {
        client: {
          select: {
            id: true,
            fullName: true,
            email: true,
            phone: true,
            district: true,
            address: true,
          },
        },
        worker: {
          include: {
            user: {
              select: {
                id: true,
                fullName: true,
                phone: true,
              },
            },
          },
        },
        bids: {
          where: { status: { not: 'RETIRADA' } },
          include: {
            worker: {
              include: {
                user: {
                  select: {
                    id: true,
                    fullName: true,
                  },
                },
              },
            },
          },
          orderBy: { createdAt: 'desc' },
        },
      },
    });

    if (!job) {
      throw new NotFoundException(`Solicitud de trabajo con ID "${jobId}" no encontrada`);
    }

    const isClient = requestingUser ? job.clientId === requestingUser.id : true;
    const workerUserId = job.worker?.user?.id;
    const isAssignedWorker = requestingUser
      ? workerUserId === requestingUser.id || job.workerId === requestingUser.id
      : false;
    const isSupport = requestingUser
      ? requestingUser.role === 'SUPPORT' || requestingUser.role === 'ADMIN'
      : false;
    const isDiscoveryPhase =
      job.status === JobStatus.BUSCANDO || job.status === JobStatus.NEGOCIANDO;

    if (requestingUser && !isClient && !isAssignedWorker && !isSupport && !isDiscoveryPhase) {
      throw new ForbiddenException(
        'No tienes permiso para acceder al detalle de esta solicitud',
      );
    }

    const isPostDeposit = this.isPostDepositStatus(job.status);

    const canSeeExactAddress = isClient || isSupport || (isAssignedWorker && isPostDeposit);
    const canSeePhone = isClient || isSupport || (isAssignedWorker && isPostDeposit);

    const sanitizedClient = job.client
      ? {
          id: job.client.id,
          fullName: job.client.fullName,
          district: job.client.district,
          ...(canSeeExactAddress ? { address: job.client.address } : {}),
          ...(canSeePhone ? { phone: job.client.phone } : {}),
          ...(isSupport ? { email: job.client.email } : {}),
        }
      : null;

    const hasAssignedDeposit =
      job.status === JobStatus.ACEPTADA || isPostDeposit;
    const sanitizedSecurityPin =
      (isAssignedWorker && hasAssignedDeposit) ||
      isSupport ||
      (isClient && Boolean(job.isPinVerified))
        ? job.securityPin
        : null;

    const isPartyOrSupport = isClient || isAssignedWorker || isSupport;
    const [signedBefore, signedAfter, signedBids] = await Promise.all([
      isPartyOrSupport ? this.signMediaUrl(job.beforePhotoUrl) : Promise.resolve(null),
      isPartyOrSupport ? this.signMediaUrl(job.afterPhotoUrl) : Promise.resolve(null),
      this.signJobBids(job.bids, isPartyOrSupport, requestingUser?.id),
    ]);

    return {
      ...job,
      bids: signedBids,
      beforePhotoUrl: signedBefore,
      afterPhotoUrl: signedAfter,
      address: canSeeExactAddress ? job.address : null,
      reference: canSeeExactAddress ? job.reference : null,
      securityPin: sanitizedSecurityPin,
      client: sanitizedClient,
    };
  }

  /**
   * Registra una propuesta económica (Bid) por parte de un trabajador.
   * Si la solicitud estaba en BUSCANDO, pasa a NEGOCIANDO.
   */
  async createBid(userId: string, jobId: string, dto: CreateBidDto) {
    const workerProfile = await this.prisma.workerProfile.findUnique({
      where: { userId },
      include: { user: true },
    });

    if (!workerProfile) {
      throw new NotFoundException('Perfil de trabajador no encontrado para este usuario');
    }

    const job = await this.prisma.jobRequest.findUnique({
      where: { id: jobId },
    });

    if (!job) {
      throw new NotFoundException(`Solicitud ${jobId} no encontrada`);
    }

    if (job.clientId === userId) {
      throw new ForbiddenException('No puedes postularte ni enviar ofertas a tu propia solicitud de chamba');
    }

    if (job.status !== JobStatus.BUSCANDO && job.status !== JobStatus.NEGOCIANDO) {
      throw new BadRequestException(
        `No se puede ofertar en una solicitud con estado "${job.status}"`,
      );
    }

    if (dto.amount < 20) {
      throw new BadRequestException('El monto mínimo para una oferta en CHAMBA es de S/ 20.00 (ALCANCE.md §3).');
    }

    const newBid = await this.prisma.$transaction(
      async (tx) => {
        const existingActiveBid = await tx.bid.findFirst({
          where: {
            jobRequestId: jobId,
            workerId: workerProfile.id,
            status: { in: ['PENDIENTE', 'CONTRAOFERTA'] },
          },
        });

        if (existingActiveBid) {
          throw new ConflictException(
            'Ya tienes una oferta activa en esta chamba. Retírala antes de enviar otra.',
          );
        }

        const created = await tx.bid.create({
          data: {
            jobRequestId: jobId,
            workerId: workerProfile.id,
            amount: dto.amount,
            message: dto.message,
            estimatedEtaMinutes: dto.estimatedEtaMinutes ?? 20,
            voiceNoteUrl: dto.voiceNoteUrl,
            status: 'PENDIENTE',
          },
        });

        // Si el estado era BUSCANDO, pasa a NEGOCIANDO
        if (job.status === JobStatus.BUSCANDO) {
          JobStateMachine.assertCanTransition(job.status as unknown as JobStatus, JobStatus.NEGOCIANDO);
          await tx.jobRequest.update({
            where: { id: jobId },
            data: { status: JobStatus.NEGOCIANDO },
          });
        }

        return created;
      },
      { isolationLevel: Prisma.TransactionIsolationLevel.Serializable },
    );

    const signedVoiceNoteUrl = await this.signMediaUrl(newBid.voiceNoteUrl);

    // Emitir por Socket.IO a la sala del trabajo
    if (this.eventsGateway?.server) {
      const room = `job:${jobId}`;
      this.eventsGateway.server.to(room).emit('newBidReceived', {
        id: newBid.id,
        jobRequestId: jobId,
        workerId: workerProfile.id,
        workerName: workerProfile.user?.fullName || 'Técnico Especialista',
        workerRating: workerProfile.rating,
        workerCompletedJobs: workerProfile.completedJobs,
        isWorkerVerified: workerProfile.user?.status === 'ACTIVE',
        amount: Number(newBid.amount),
        message: newBid.message,
        estimatedArrival: `${newBid.estimatedEtaMinutes || 20} min`,
        hasVoiceNote: Boolean(newBid.voiceNoteUrl),
        voiceNoteUrl: signedVoiceNoteUrl,
        createdAt: newBid.createdAt instanceof Date ? newBid.createdAt.toISOString() : (newBid.createdAt || new Date().toISOString()),
        status: newBid.status,
      });
    }

    await this.notificationsService?.createNotification({
      userId: job.clientId,
      type: 'NEW_BID',
      title: 'Nueva oferta recibida',
      body: `${workerProfile.user?.fullName || 'Un especialista'} ofertó S/ ${Number(newBid.amount).toFixed(0)} en "${job.title}".`,
      jobRequestId: jobId,
    });

    this.logger.log(`💼 Oferta de S/. ${dto.amount} creada en job ${jobId} por trabajador ${workerProfile.id}`);
    return {
      ...newBid,
      voiceNoteUrl: signedVoiceNoteUrl,
    };
  }

  /**
   * Retira una oferta activa (PENDIENTE o CONTRAOFERTA) de un técnico (L6).
   */
  async withdrawBid(userId: string, jobId: string, bidId: string) {
    const workerProfile = await this.prisma.workerProfile.findUnique({
      where: { userId },
    });

    if (!workerProfile) {
      throw new NotFoundException('Perfil de trabajador no encontrado para este usuario');
    }

    const bid = await this.prisma.bid.findUnique({
      where: { id: bidId },
    });

    if (!bid || bid.jobRequestId !== jobId) {
      throw new NotFoundException(`Oferta ${bidId} no encontrada en la chamba ${jobId}`);
    }

    if (bid.workerId !== workerProfile.id) {
      throw new ForbiddenException('Solo el técnico que envió la oferta puede retirarla');
    }

    if (bid.status !== 'PENDIENTE' && bid.status !== 'CONTRAOFERTA') {
      throw new BadRequestException(
        `Solo se puede retirar una oferta activa (estado actual: "${bid.status}")`,
      );
    }

    const updated = await this.prisma.bid.update({
      where: { id: bidId },
      data: { status: 'RETIRADA' },
    });

    if (this.eventsGateway?.server) {
      this.eventsGateway.server.to(`job:${jobId}`).emit('bidWithdrawn', {
        jobRequestId: jobId,
        bidId,
        workerId: workerProfile.id,
        timestamp: new Date().toISOString(),
      });
    }

    this.logger.log(`↩️ Oferta ${bidId} retirada en chamba ${jobId} por trabajador ${workerProfile.id}`);
    return updated;
  }

  /**
   * Registra una contraoferta del cliente (§3, §8 L14).
   * Es solo una propuesta: no cambia el precio de la oferta hasta que el técnico
   * la acepte con acceptCounterBid.
   */
  async counterBid(userId: string, jobId: string, bidId: string, dto: CounterBidDto) {
    const bid = await this.prisma.bid.findUnique({
      where: { id: bidId },
      include: {
        jobRequest: true,
        worker: {
          include: { user: true },
        },
      },
    });

    if (!bid || bid.jobRequestId !== jobId) {
      throw new NotFoundException(`Oferta ${bidId} no encontrada en la solicitud ${jobId}`);
    }

    if (bid.jobRequest.clientId !== userId) {
      throw new ForbiddenException(
        'Solo el cliente de la chamba puede contraofertar. El técnico puede aceptar la contraoferta o enviar una nueva oferta',
      );
    }

    if (
      bid.jobRequest.status &&
      bid.jobRequest.status !== JobStatus.BUSCANDO &&
      bid.jobRequest.status !== JobStatus.NEGOCIANDO
    ) {
      throw new BadRequestException(
        'Solo se pueden enviar contraofertas cuando la chamba está en BUSCANDO o NEGOCIANDO',
      );
    }

    if (
      bid.status === 'ACEPTADA' ||
      bid.status === 'RECHAZADA' ||
      bid.status === 'RETIRADA'
    ) {
      throw new BadRequestException(
        'No se puede contraofertar una propuesta ya aceptada, rechazada o retirada',
      );
    }

    if (!Number.isFinite(Number(dto.counterAmount)) || Number(dto.counterAmount) < 20) {
      throw new BadRequestException('El monto mínimo de contraoferta permitido es S/ 20.00');
    }

    const updatedBid = await this.prisma.bid.update({
      where: { id: bidId },
      data: {
        counterAmount: dto.counterAmount,
        status: 'CONTRAOFERTA',
      },
    });

    if (this.eventsGateway?.server) {
      const room = `job:${jobId}`;
      this.eventsGateway.server.to(room).emit('counterOfferReceived', {
        jobRequestId: jobId,
        bidId: bid.id,
        counterAmount: dto.counterAmount,
        note: dto.note,
        timestamp: new Date().toISOString(),
      });
    }

    if (bid.worker?.userId) {
      await this.notificationsService?.createNotification({
        userId: bid.worker.userId,
        type: 'COUNTER_OFFER',
        title: 'Nueva contraoferta del cliente',
        body: `El cliente propuso S/ ${dto.counterAmount.toFixed(0)} para "${bid.jobRequest.title}".`,
        jobRequestId: jobId,
      });
    }

    return updatedBid;
  }

  /**
   * El técnico acepta la contraoferta del cliente: recién entonces pasa a ser el precio de su oferta.
   * expectedAmount evita aceptar un monto que el cliente cambió mientras tanto.
   */
  async acceptCounterBid(userId: string, jobId: string, bidId: string, expectedAmount: number) {
    const bid = await this.prisma.bid.findUnique({
      where: { id: bidId },
      include: { jobRequest: true, worker: true },
    });

    if (!bid || bid.jobRequestId !== jobId) {
      throw new NotFoundException(`Oferta ${bidId} no encontrada en la solicitud ${jobId}`);
    }

    if (bid.worker?.userId !== userId) {
      throw new ForbiddenException('Solo el técnico que envió la oferta puede aceptar la contraoferta');
    }

    if (
      bid.jobRequest.status !== JobStatus.BUSCANDO &&
      bid.jobRequest.status !== JobStatus.NEGOCIANDO
    ) {
      throw new BadRequestException('Esta chamba ya no está en negociación');
    }

    const { count } = await this.prisma.bid.updateMany({
      where: { id: bidId, status: 'CONTRAOFERTA', counterAmount: expectedAmount },
      data: { amount: expectedAmount, counterAmount: null, status: 'PENDIENTE' },
    });

    if (count === 0) {
      throw new ConflictException('La contraoferta cambió o ya no está vigente. Actualiza la pantalla');
    }

    if (this.eventsGateway?.server) {
      this.eventsGateway.server.to(`job:${jobId}`).emit('counterOfferAccepted', {
        jobRequestId: jobId,
        bidId,
        amount: expectedAmount,
        timestamp: new Date().toISOString(),
      });
    }

    await this.notificationsService?.createNotification({
      userId: bid.jobRequest.clientId,
      type: 'COUNTER_OFFER_ACCEPTED',
      title: 'Contraoferta aceptada',
      body: `El técnico aceptó tu contraoferta de S/ ${expectedAmount.toFixed(0)} en "${bid.jobRequest.title}".`,
      jobRequestId: jobId,
    });

    return this.prisma.bid.findUnique({ where: { id: bidId } });
  }

  /**
   * El cliente acepta una oferta y retiene los fondos en garantía desde Saldo CHAMBA (V2).
   * - Si el saldo alcanza, retiene directamente (precio + S/ 2).
   * - Si no alcanza, lanza SALDO_INSUFICIENTE con totalRequired, available y missing.
   * - Idempotente ante doble toque: si ya está ACEPTADA para el mismo bid/trabajador y con HOLD_ESCROW, no duplica asientos.
   */
  async acceptBid(
    userId: string,
    jobId: string,
    bidId: string,
  ) {
    const { updatedJob, agreedPrice, alreadyAccepted } = await this.prisma.$transaction(
      async (tx) => {
        const job = await tx.jobRequest.findUnique({
          where: { id: jobId },
          include: {
            bids: true,
            worker: true,
            client: true,
          },
        });

        if (!job) {
          throw new NotFoundException(`Solicitud ${jobId} no encontrada`);
        }

        if (job.clientId !== userId) {
          throw new ForbiddenException('Solo el cliente que creó la solicitud puede aceptar una oferta');
        }

        const bid = await tx.bid.findUnique({
          where: { id: bidId },
        });

        if (!bid || bid.jobRequestId !== jobId) {
          throw new NotFoundException(`Oferta ${bidId} no encontrada en la solicitud ${jobId}`);
        }

        // Idempotencia ante doble toque
        if (
          job.status === JobStatus.ACEPTADA &&
          job.workerId === bid.workerId &&
          bid.status === 'ACEPTADA'
        ) {
          const existingHold = await tx.ledgerEntry.findFirst({
            where: { jobRequestId: jobId, type: 'HOLD_ESCROW' },
          });
          if (existingHold) {
            return {
              updatedJob: job,
              agreedPrice: Number(job.agreedPrice ?? job.budget),
              alreadyAccepted: true,
            };
          }
        }

        JobStateMachine.assertCanTransition(job.status as unknown as JobStatus, JobStatus.ACEPTADA);

        if (bid.status !== 'PENDIENTE' && bid.status !== 'CONTRAOFERTA') {
          throw new BadRequestException(
            `Solo se pueden aceptar ofertas en estado PENDIENTE o CONTRAOFERTA (estado actual: "${bid.status}").`,
          );
        }

        // Solo se cobra el precio aprobado por el técnico; una contraoferta pendiente no cuenta.
        const price = Number(bid.amount);
        const serviceFee = 2.0;
        const totalRequired = Number((price + serviceFee).toFixed(2));

        // Obtener o crear billetera del cliente y bloquearla
        let wallet = await tx.wallet.findUnique({ where: { userId } });
        if (!wallet) {
          wallet = await tx.wallet.create({ data: { userId } });
        }
        await tx.$queryRaw`SELECT id FROM "wallets" WHERE id = ${wallet.id} FOR UPDATE`;

        const existingHold = await tx.ledgerEntry.findFirst({
          where: {
            walletId: wallet.id,
            jobRequestId: jobId,
            type: 'HOLD_ESCROW',
          },
        });

        if (existingHold) {
          const refundedEntry = await tx.ledgerEntry.findFirst({
            where: {
              jobRequestId: jobId,
              type: 'REFUND_ESCROW',
            },
          });
          if (refundedEntry) {
            throw new ConflictException(
              'La garantía de esta chamba ya fue reembolsada; no se puede reutilizar.',
            );
          }
          const heldAmount = Math.abs(Number(existingHold.amount));
          if (Math.abs(heldAmount - totalRequired) > 0.01) {
            throw new BadRequestException(
              `La retención existente (S/ ${heldAmount.toFixed(2)}) no coincide con el total requerido (S/ ${totalRequired.toFixed(2)}).`,
            );
          }
        } else {
          const balanceResult = await tx.$queryRaw<{ balance: number }[]>`
            SELECT COALESCE(SUM(amount), 0)::float AS balance
            FROM "ledger_entries"
            WHERE wallet_id = ${wallet.id}
          `;
          const available = Number((balanceResult[0]?.balance ?? 0).toFixed(2));
          const missing = Number(Math.max(0, totalRequired - available).toFixed(2));

          if (missing > 0) {
            throw new BadRequestException({
              code: 'SALDO_INSUFICIENTE',
              message: `Saldo insuficiente. Necesitas S/ ${totalRequired.toFixed(2)}, tienes S/ ${available.toFixed(2)} y te faltan S/ ${missing.toFixed(2)}.`,
              totalRequired,
              available,
              missing,
            });
          }

          await tx.ledgerEntry.create({
            data: {
              walletId: wallet.id,
              amount: -totalRequired,
              type: 'HOLD_ESCROW',
              jobRequestId: jobId,
              description: `Garantía retenida (S/ ${price.toFixed(2)} + S/ 2.00 tarifa) para chamba #${jobId}`,
            },
          });
        }

        // Actualizar oferta aceptada y rechazar el resto
        await tx.bid.update({
          where: { id: bidId },
          data: { status: 'ACEPTADA', counterAmount: null },
        });

        await tx.bid.updateMany({
          where: {
            jobRequestId: jobId,
            id: { not: bidId },
            status: { in: ['PENDIENTE', 'CONTRAOFERTA'] },
          },
          data: { status: 'RECHAZADA' },
        });

        const savedJob = await tx.jobRequest.update({
          where: { id: jobId },
          data: {
            status: JobStatus.ACEPTADA,
            workerId: bid.workerId,
            agreedPrice: price,
            budget: price,
            acceptedAt: new Date(),
            depositDeadline: null,
          },
          include: {
            bids: true,
            worker: true,
            client: true,
          },
        });

        return { updatedJob: savedJob, agreedPrice: price, alreadyAccepted: false };
      },
      { isolationLevel: Prisma.TransactionIsolationLevel.Serializable },
    );

    if (!alreadyAccepted && this.eventsGateway?.server) {
      const room = `job:${jobId}`;
      this.eventsGateway.server.to(room).emit('bidAccepted', {
        jobRequestId: jobId,
        bidId,
        agreedAmount: agreedPrice,
        acceptedBy: userId,
        timestamp: new Date().toISOString(),
      });
    }

    if (!alreadyAccepted && updatedJob.worker?.userId) {
      await this.notificationsService?.createNotification({
        userId: updatedJob.worker.userId,
        type: 'BID_ACCEPTED',
        title: '¡Oferta aceptada!',
        body: `Tu oferta de S/ ${agreedPrice.toFixed(0)} fue aceptada en "${updatedJob.title}".`,
        jobRequestId: jobId,
      });
    }

    this.logger.log(`✅ Oferta ${bidId} aceptada con Escrow retenido para job ${jobId}.`);
    return updatedJob;
  }

  /**
   * Valida el PIN presencial de 4 dígitos para el técnico asignado (L2).
   * - Solo el chambeador asignado puede validar.
   * - 5 intentos fallidos consecutivos bloquean por 5 minutos (persistido en BD).
   */
  async verifyPin(userId: string, jobId: string, pin: string) {
    const job = await this.prisma.jobRequest.findUnique({
      where: { id: jobId },
      include: { worker: true },
    });

    if (!job) {
      throw new NotFoundException(`Solicitud ${jobId} no encontrada`);
    }

    if (job.clientId !== userId) {
      throw new ForbiddenException('Solo el cliente titular puede validar el PIN de ingreso');
    }

    await this.assertAndRecordPinAttempt(job, pin);

    await this.prisma.jobRequest.update({
      where: { id: jobId },
      data: {
        isPinVerified: true,
        pinAttempts: 0,
        pinLockedUntil: null,
      },
    });

    this.eventsGateway?.server
      ?.to(`job:${jobId}`)
      .emit('jobPhaseUpdated', { jobId, isPinVerified: true });

    return {
      verified: true,
      isPinVerified: true,
    };
  }

  private async assertAndRecordPinAttempt(
    job: {
      id: string;
      securityPin: string | null;
      pinAttempts?: number | null;
      pinLockedUntil?: Date | null;
    },
    pin?: string,
  ) {
    const now = new Date();
    const lockExpired = Boolean(job.pinLockedUntil && new Date(job.pinLockedUntil) <= now);
    if (job.pinLockedUntil && new Date(job.pinLockedUntil) > now) {
      const remainingSeconds = Math.ceil((new Date(job.pinLockedUntil).getTime() - now.getTime()) / 1000);
      throw new BadRequestException({
        code: 'PIN_BLOQUEADO',
        message: `Demasiados intentos fallidos. Espera ${Math.ceil(remainingSeconds / 60)} minuto(s) para volver a intentar.`,
        lockedUntil: new Date(job.pinLockedUntil).toISOString(),
        remainingSeconds,
      });
    }

    if (!pin || !job.securityPin || pin.trim() !== job.securityPin) {
      const updated = await this.prisma.jobRequest.update({
        where: { id: job.id },
        data: lockExpired
          ? {
              pinAttempts: 1,
              pinLockedUntil: null,
            }
          : {
              pinAttempts: { increment: 1 },
            },
        select: { pinAttempts: true },
      });
      const nextAttempts = updated?.pinAttempts ?? (lockExpired ? 1 : (job.pinAttempts ?? 0) + 1);
      if (nextAttempts >= 5) {
        const lockedUntil = new Date(now.getTime() + 5 * 60 * 1000);
        await this.prisma.jobRequest.update({
          where: { id: job.id },
          data: {
            pinLockedUntil: lockedUntil,
          },
        });
        throw new BadRequestException({
          code: 'PIN_BLOQUEADO',
          message: 'Superaste los 5 intentos fallidos. Espera 5 minutos antes de volver a intentar.',
          attempts: nextAttempts,
          lockedUntil: lockedUntil.toISOString(),
        });
      }

      throw new BadRequestException({
        code: 'PIN_INCORRECTO',
        message: `PIN de seguridad incorrecto. Te quedan ${5 - nextAttempts} intento(s).`,
        remainingAttempts: 5 - nextAttempts,
      });
    }
  }

  /**
   * Actualiza la fase de una chamba con validaciones de rol y máquina de estados (ALCANCE.md §8 L4)
   */
  async updatePhase(userId: string, jobId: string, dto: UpdateJobPhaseDto) {
    const job = await this.prisma.jobRequest.findUnique({
      where: { id: jobId },
      include: {
        worker: true,
      },
    });

    if (!job) {
      throw new NotFoundException(`Solicitud ${jobId} no encontrada`);
    }

    // L4: PUT /jobs/:id/phase ya no permite pasar directamente a EN_DISPUTA
    if (dto.phase === JobStatus.EN_DISPUTA) {
      throw new BadRequestException(
        'Para reportar un problema y congelar fondos debes usar POST /api/v1/disputes/jobs/:jobId/open',
      );
    }

    // L3: Idempotencia si el cliente confirma dos veces una chamba ya COMPLETADA y liberada
    if (dto.phase === JobStatus.COMPLETADA && job.status === JobStatus.COMPLETADA) {
      const alreadyReleased = await this.prisma.ledgerEntry.findFirst({
        where: { jobRequestId: jobId, type: 'RELEASE_ESCROW' },
      });
      if (alreadyReleased) {
        return job;
      }
    }

    // Validar transición según la máquina de estados
    JobStateMachine.assertCanTransition(
      job.status as unknown as JobStatus,
      dto.phase as unknown as JobStatus,
    );

    const isClient = job.clientId === userId;
    let isWorker = false;
    if (!isClient) {
      if (job.worker?.userId === userId || job.workerId === userId) {
        isWorker = true;
      } else {
        const profile = await this.prisma.workerProfile.findUnique({
          where: { userId },
        });
        if (profile && profile.id === job.workerId) {
          isWorker = true;
        }
      }
    }

    if (!isClient && !isWorker) {
      throw new ForbiddenException('No tienes permiso para actualizar esta chamba');
    }

    // Reglas de roles por fase (§4.2, §4.3, §7, §8 L4):
    // 1. Fases del chambeador: EN_CAMINO, EN_SITIO, EN_EJECUCION, POR_CONFIRMAR
    const workerPhases = [
      JobStatus.EN_CAMINO,
      JobStatus.EN_SITIO,
      JobStatus.EN_EJECUCION,
      JobStatus.POR_CONFIRMAR,
    ];

    if (workerPhases.includes(dto.phase)) {
      if (!isWorker) {
        throw new ForbiddenException('Solo el chambeador asignado puede avanzar esta fase');
      }
      // L1 + L7b: Rechazar EN_CAMINO y fases siguientes si no existe retención vigente igual a precio + S/ 2
      const holdEntry = await this.prisma.ledgerEntry.findFirst({
        where: {
          jobRequestId: jobId,
          type: 'HOLD_ESCROW',
        },
      });
      const refundEntry = await this.prisma.ledgerEntry.findFirst({
        where: {
          jobRequestId: jobId,
          type: 'REFUND_ESCROW',
        },
      });
      if (!holdEntry || refundEntry) {
        throw new BadRequestException(
          'No existe retención de garantía (Escrow) vigente para esta chamba. El cliente debe pagar al aceptar la oferta.',
        );
      }
      const expectedHold = Number((Number(job.agreedPrice ?? job.budget) + 2.0).toFixed(2));
      const heldAmount = Math.abs(Number(holdEntry.amount));
      if (Math.abs(heldAmount - expectedHold) > 0.01) {
        throw new BadRequestException(
          `La retención en garantía (S/ ${heldAmount.toFixed(2)}) no coincide con el monto requerido (S/ ${expectedHold.toFixed(2)}).`,
        );
      }
    }

    // 2. Fases del cliente: COMPLETADA
    if (dto.phase === JobStatus.COMPLETADA) {
      if (isWorker && !isClient) {
        throw new ForbiddenException('El chambeador no puede auto-aprobarse el trabajo');
      }
      if (!isClient) {
        throw new ForbiddenException('Solo el cliente puede confirmar la finalización del trabajo');
      }
    }

    // Validaciones específicas de contenido según la fase
    const updateData: any = {
      status: dto.phase,
    };

    if (dto.phase === JobStatus.EN_EJECUCION) {
      const hasPinInput = Boolean(dto.pin && dto.pin.trim().length > 0);
      if (!job.isPinVerified || hasPinInput) {
        await this.assertAndRecordPinAttempt(job, dto.pin);
      }
      if (!dto.photoBefore || dto.photoBefore.trim() === '') {
        throw new BadRequestException('La foto del antes es obligatoria para iniciar la ejecución del trabajo.');
      }
      updateData.isPinVerified = true;
      updateData.pinAttempts = 0;
      updateData.pinLockedUntil = null;
      updateData.beforePhotoUrl = dto.photoBefore;
    }

    if (dto.phase === JobStatus.POR_CONFIRMAR) {
      if (!dto.photoAfter || dto.photoAfter.trim() === '') {
        throw new BadRequestException('La foto del después es obligatoria para finalizar el trabajo.');
      }
      updateData.afterPhotoUrl = dto.photoAfter;
      updateData.autoReleaseAt = new Date(Date.now() + 2 * 60 * 60 * 1000);
    }

    if (dto.phase === JobStatus.COMPLETADA) {
      updateData.confirmedAt = new Date();
    }

    let updatedJob: any;
    if (dto.phase === JobStatus.COMPLETADA) {
      const workerUserId = job.worker?.userId;
      if (!workerUserId) {
        throw new BadRequestException('No se encontró el técnico asignado para liberar el pago.');
      }

      updatedJob = await this.prisma.$transaction(
        async (tx) => {
          if (this.financeService) {
            const alreadyReleased = await tx.ledgerEntry.findFirst({
              where: { jobRequestId: jobId, type: 'RELEASE_ESCROW' },
            });
            if (!alreadyReleased) {
              await this.financeService.releaseEscrow(
                job.clientId,
                workerUserId,
                jobId,
                Number(job.agreedPrice ?? job.budget),
                tx,
              );
            }
          }

          const savedJob = await tx.jobRequest.update({
            where: { id: jobId },
            data: updateData,
            include: {
              bids: true,
              worker: true,
              client: true,
            },
          });

          if (job.workerId && typeof (tx as any).workerProfile?.update === 'function') {
            await tx.workerProfile.update({
              where: { id: job.workerId },
              data: { completedJobs: { increment: 1 } },
            });
          }

          return savedJob;
        },
        { isolationLevel: Prisma.TransactionIsolationLevel.Serializable },
      );
    } else {
      updatedJob = await this.prisma.jobRequest.update({
        where: { id: jobId },
        data: updateData,
        include: {
          bids: true,
          worker: true,
          client: true,
        },
      });
    }

    const [signedBefore, signedAfter] = await Promise.all([
      this.signMediaUrl(updatedJob.beforePhotoUrl),
      this.signMediaUrl(updatedJob.afterPhotoUrl),
    ]);

    if (this.eventsGateway?.server) {
      const room = `job:${jobId}`;
      this.eventsGateway.server.to(room).emit('jobPhaseUpdated', {
        jobRequestId: jobId,
        status: dto.phase,
        isPinVerified: updatedJob.isPinVerified,
        beforePhotoUrl: signedBefore,
        afterPhotoUrl: signedAfter,
        confirmedAt: updatedJob.confirmedAt?.toISOString(),
        updatedBy: userId,
        timestamp: new Date().toISOString(),
      });
    }

    const phaseLabels: Partial<Record<JobStatus, string>> = {
      [JobStatus.EN_CAMINO]: 'Técnico en camino',
      [JobStatus.EN_SITIO]: 'Técnico en sitio',
      [JobStatus.EN_EJECUCION]: 'Trabajo en ejecución',
      [JobStatus.POR_CONFIRMAR]: 'Trabajo listo para confirmar',
      [JobStatus.COMPLETADA]: 'Servicio completado',
    };
    const phaseTitle = phaseLabels[dto.phase as JobStatus];
    if (phaseTitle) {
      const targetUserId =
        dto.phase === JobStatus.COMPLETADA && userId === updatedJob.clientId
          ? updatedJob.worker?.userId
          : updatedJob.clientId;
      if (targetUserId) {
        await this.notificationsService?.createNotification({
          userId: targetUserId,
          type: 'JOB_PHASE',
          title: phaseTitle,
          body: `La chamba "${updatedJob.title}" pasó a ${phaseTitle.toLowerCase()}.`,
          jobRequestId: jobId,
        });
      }
    }

    this.logger.log(`🔄 Chamba ${jobId} avanzó a fase ${dto.phase} por usuario ${userId}`);
    return {
      ...updatedJob,
      beforePhotoUrl: signedBefore,
      afterPhotoUrl: signedAfter,
    };
  }

  @Cron(CronExpression.EVERY_5_MINUTES)
  async handleAutoReleaseCron() {
    this.logger.debug('Ejecutando cron de auto-liberación de chambas expiradas (2h)...');
    return this.autoReleaseExpiredConfirmedJobs(2);
  }

  /**
   * Liberación automática a las 2 horas sin respuesta ni reclamo (§3, §8 L5, §8 L12).
   * - Libera el pago en garantía con comisión del 8% a través de FinanceService.
   * - Se salta trabajos en estado EN_DISPUTA o con disputas activas.
   * - Es estrictamente idempotente: dos ejecuciones consecutivas NO duplican asientos.
   * - Notifica a ambas partes vía Socket.IO (cliente y chambeador).
   */
  async autoReleaseExpiredConfirmedJobs(hoursLimit: number = 2) {
    const now = new Date();
    const threshold = new Date(Date.now() - hoursLimit * 60 * 60 * 1000);
    const expiredJobs = await this.prisma.jobRequest.findMany({
      where: {
        status: JobStatus.POR_CONFIRMAR,
        OR: [
          { autoReleaseAt: { lte: now } },
          { autoReleaseAt: null, updatedAt: { lte: threshold } },
        ],
        disputes: {
          none: {
            status: { in: ['ABIERTA', 'EN_REVISION'] },
          },
        },
      },
      include: {
        worker: true,
        disputes: true,
      },
    });

    const releasedJobs = [];
    for (const job of expiredJobs) {
      if (job.status !== JobStatus.POR_CONFIRMAR) {
        continue;
      }

      const workerUserId = job.worker?.userId;
      if (!workerUserId) {
        this.logger.error(`Chamba #${job.id} en POR_CONFIRMAR sin técnico asignado.`);
        continue;
      }

      const updatedJob = await this.prisma.$transaction(
        async (tx) => {
          // Idempotencia: Verificar dentro de la transacción que no exista ya RELEASE_ESCROW
          const alreadyReleased = await tx.ledgerEntry.findFirst({
            where: {
              jobRequestId: job.id,
              type: 'RELEASE_ESCROW',
            },
          });

          if (alreadyReleased) {
            this.logger.warn(
              `Chamba #${job.id} ya contaba con liberación en ledger. Se omite duplicación de asiento.`,
            );
            return null;
          }

          // 1. Liberar pago en custodia con comisión dentro de la misma transacción
          if (this.financeService) {
            await this.financeService.releaseEscrow(
              job.clientId,
              workerUserId,
              job.id,
              undefined,
              tx,
            );
          }

          // 2. Transicionar estado a COMPLETADA
          const savedJob = await tx.jobRequest.update({
            where: { id: job.id },
            data: {
              status: JobStatus.COMPLETADA,
              confirmedAt: new Date(),
            },
          });

          if (job.workerId && typeof (tx as any).workerProfile?.update === 'function') {
            await tx.workerProfile.update({
              where: { id: job.workerId },
              data: { completedJobs: { increment: 1 } },
            });
          }

          return savedJob;
        },
        { isolationLevel: Prisma.TransactionIsolationLevel.Serializable },
      );

      if (!updatedJob) {
        continue;
      }

      // 3. Notificar en tiempo real a ambas partes
      if (this.eventsGateway?.server) {
        const room = `job:${job.id}`;
        this.eventsGateway.server.to(room).emit('jobPhaseUpdated', {
          jobRequestId: job.id,
          status: JobStatus.COMPLETADA,
          confirmedAt: updatedJob.confirmedAt?.toISOString(),
          autoReleased: true,
          timestamp: new Date().toISOString(),
        });

        this.eventsGateway.server.to(room).emit('jobAutoReleased', {
          jobRequestId: job.id,
          clientId: job.clientId,
          workerUserId,
          message:
            'El pago ha sido liberado automáticamente al técnico tras cumplirse las 2 horas sin reclamo.',
          timestamp: new Date().toISOString(),
        });
      }

      this.logger.log(`⏰ Chamba #${job.id} liberada automáticamente tras ${hoursLimit}h sin respuesta.`);
      releasedJobs.push(updatedJob);
    }

    return releasedJobs;
  }

  /**
   * Cancelación de chamba según matriz de ALCANCE.md §4:
   * - Antes de depositar (BUSCANDO, NEGOCIANDO, ACEPTADA sin pagar): sin movimiento de dinero.
   * - Depositado, técnico aún no sale: Cliente cancela -> reembolso total.
   * - Técnico EN_CAMINO cancelado por cliente: Compensación 10% (mín S/ 5, máx S/ 20) al técnico y resto reembolsado.
   * - Técnico no llega (>30 min retraso): Reembolso total + incidente de reputación al técnico.
   * - Chambeador cancela tras el depósito: Reembolso total + incidente de reputación al técnico.
   * - Si el técnico acumula 3 o más incidentes en 30 días -> suspensión temporal (SUSPENDED).
   * - Con PIN validado en adelante (EN_EJECUCION, POR_CONFIRMAR, COMPLETADA): Solo con soporte (Disputa §5).
   * - La tarifa de servicio (S/ 2) se reembolsa en toda cancelación.
   */
  async cancelJob(userId: string, jobId: string, dto: CancelJobDto) {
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
      throw new NotFoundException(`Solicitud ${jobId} no encontrada`);
    }

    const isClient = job.clientId === userId;
    const workerUserId = job.worker?.userId;
    const isWorker = workerUserId === userId;

    if (!isClient && !isWorker) {
      throw new ForbiddenException('No tienes permiso para cancelar esta solicitud');
    }

    // Regla: Desde PIN validado (EN_EJECUCION en adelante) o con disputa/reembolso, no se puede cancelar directamente
    if (
      job.status === JobStatus.EN_EJECUCION ||
      job.status === JobStatus.POR_CONFIRMAR ||
      job.status === JobStatus.COMPLETADA ||
      job.status === JobStatus.EN_DISPUTA ||
      job.status === JobStatus.REEMBOLSADA
    ) {
      throw new BadRequestException(
        'El servicio ya cuenta con validación presencial de PIN, está por confirmar o en disputa. Para cualquier reclamo debes gestionarlo con soporte (§5).',
      );
    }

    if (job.status === JobStatus.CANCELADA) {
      throw new BadRequestException('Esta solicitud ya ha sido cancelada previamente.');
    }

    const { updatedJob, refundResult } = await this.prisma.$transaction(
      async (tx) => {
        const holdEntry = await tx.ledgerEntry.findFirst({
          where: {
            jobRequestId: jobId,
            type: 'HOLD_ESCROW',
          },
        });

        let txRefundResult: any = null;

        if (holdEntry && this.financeService) {
          if (isClient) {
            if (job.status === JobStatus.EN_CAMINO && !dto.isWorkerDelay) {
              // Cliente cancela con técnico en camino: compensación 10% (mín S/ 5, máx S/ 20) al técnico
              txRefundResult = await this.financeService.refundEscrow(
                job.clientId,
                jobId,
                true,
                workerUserId,
                tx,
              );
            } else if (dto.isWorkerDelay) {
              // Técnico no llega (>30 min retraso): Reembolso total + incidente de reputación
              txRefundResult = await this.financeService.refundEscrow(
                job.clientId,
                jobId,
                false,
                undefined,
                tx,
              );
              await this._applyReputationIncident(job.workerId, workerUserId, tx);
            } else {
              // Depositado, técnico aún no sale: Reembolso total
              txRefundResult = await this.financeService.refundEscrow(
                job.clientId,
                jobId,
                false,
                undefined,
                tx,
              );
            }
          } else if (isWorker) {
            // Chambeador cancela tras el depósito: Reembolso total + incidente de reputación
            txRefundResult = await this.financeService.refundEscrow(
              job.clientId,
              jobId,
              false,
              undefined,
              tx,
            );
            await this._applyReputationIncident(job.workerId, workerUserId, tx);
          }
        }

        const savedJob = await tx.jobRequest.update({
          where: { id: jobId },
          data: {
            status: JobStatus.CANCELADA,
          },
          include: {
            bids: true,
            worker: true,
            client: true,
          },
        });

        return { updatedJob: savedJob, refundResult: txRefundResult };
      },
      { isolationLevel: Prisma.TransactionIsolationLevel.Serializable },
    );

    if (this.eventsGateway?.server) {
      const room = `job:${jobId}`;
      this.eventsGateway.server.to(room).emit('jobCancelled', {
        jobRequestId: jobId,
        cancelledBy: userId,
        reason: dto.reason,
        refundResult,
        timestamp: new Date().toISOString(),
      });
    }

    this.logger.log(`🚫 Chamba ${jobId} cancelada por usuario ${userId}. Razón: ${dto.reason}`);
    return {
      job: updatedJob,
      refundResult,
    };
  }

  private async _applyReputationIncident(
    workerProfileId?: string | null,
    workerUserId?: string,
    tx: Prisma.TransactionClient = this.prisma,
  ) {
    if (!workerProfileId) return;

    const updatedProfile = await tx.workerProfile.update({
      where: { id: workerProfileId },
      data: {
        incidentsCount: { increment: 1 },
      },
    });

    this.logger.warn(
      `⚠️ Incidente de reputación aplicado al técnico ${workerProfileId}. Total incidentes: ${updatedProfile.incidentsCount}`,
    );

    if (updatedProfile.incidentsCount >= 3 && workerUserId) {
      await tx.user.update({
        where: { id: workerUserId },
        data: { status: 'SUSPENDED' },
      });
      this.logger.error(
        `🚫 Técnico ${workerProfileId} suspendido por acumular 3 o más incidentes de reputación.`,
      );
    }
  }

  /**
   * Calificación mutua (1 a 5 estrellas + comentario) y propina opcional (§6, §8 L8).
   * La propina va 100% al técnico sin comisión y se liquida atómicamente en el ledger.
   */
  async createRating(userId: string, jobId: string, dto: CreateRatingDto) {
    const job = await this.prisma.jobRequest.findUnique({
      where: { id: jobId },
      include: {
        worker: {
          include: {
            user: true,
          },
        },
        client: true,
      },
    });

    if (!job) {
      throw new NotFoundException(`Solicitud #${jobId} no encontrada`);
    }

    if (job.status !== JobStatus.COMPLETADA) {
      throw new BadRequestException('Solo se pueden emitir calificaciones para chambas COMPLETADAS');
    }

    const isClient = job.clientId === userId;
    const workerUserId = job.worker?.userId;
    const isWorker = workerUserId === userId;

    if (!isClient && !isWorker) {
      throw new ForbiddenException('No tienes permiso para calificar esta chamba');
    }

    const toUserId = isClient ? workerUserId! : job.clientId;
    const tip = isClient && dto.tipAmount ? Number(dto.tipAmount) : 0;

    const rating = await this.prisma.$transaction(
      async (tx) => {
        if (typeof (tx as any).rating?.findFirst === 'function') {
          const existingRating = await tx.rating.findFirst({
            where: {
              jobRequestId: jobId,
              fromUserId: userId,
            },
          });
          if (existingRating) {
            throw new ConflictException(
              'Ya registraste una calificación para esta chamba.',
            );
          }
        }

        if (isClient && tip > 0 && this.financeService && workerUserId) {
          await this.financeService.transferTip(
            job.clientId,
            workerUserId,
            jobId,
            tip,
            tx,
          );
        }

        const created = await tx.rating.create({
          data: {
            jobRequestId: jobId,
            fromUserId: userId,
            toUserId,
            stars: dto.stars,
            comment: dto.comment,
            tipAmount: tip,
          },
        });

        // Si se calificó al técnico, recalcular promedio de rating en su WorkerProfile
        if (toUserId === workerUserId && job.workerId) {
          const ratings = await tx.rating.findMany({
            where: { toUserId: workerUserId },
            select: { stars: true },
          });

          if (ratings.length > 0) {
            const avg = ratings.reduce((sum, r) => sum + r.stars, 0) / ratings.length;
            await tx.workerProfile.update({
              where: { id: job.workerId },
              data: { rating: Number(avg.toFixed(1)) },
            });
          }
        }

        return created;
      },
      { isolationLevel: Prisma.TransactionIsolationLevel.Serializable },
    );

    await this.notificationsService?.createNotification({
      userId: toUserId,
      type: 'RATING_RECEIVED',
      title: `Recibiste ${dto.stars}★`,
      body: dto.comment?.trim()
        ? `Te calificaron en "${job.title}": "${dto.comment.trim()}"`
        : `Te calificaron con ${dto.stars} estrellas en "${job.title}".`,
      jobRequestId: jobId,
    });

    if (this.eventsGateway?.server) {
      const room = `job:${jobId}`;
      this.eventsGateway.server.to(room).emit('jobRated', {
        jobRequestId: jobId,
        fromUserId: userId,
        toUserId,
        stars: dto.stars,
        comment: dto.comment,
        tipAmount: tip,
        timestamp: new Date().toISOString(),
      });
    }

    if (toUserId === workerUserId && workerUserId) {
      // TODO(01-notificaciones): persistir notificación en servidor cuando NotificationsService.createNotification esté disponible
      await this.notificationsService
        ?.sendPushToUser(
          workerUserId,
          'Nueva calificación recibida',
          `Recibiste ${dto.stars} estrella${dto.stars === 1 ? '' : 's'} por "${job.title}".`,
          { type: 'job_rated', jobRequestId: jobId, stars: String(dto.stars) },
        )
        .catch(() => {});
    }

    this.logger.log(`⭐ Calificación registrada para chamba #${jobId} (${dto.stars} estrellas de ${userId} a ${toUserId})`);
    return rating;
  }

  /**
   * Genera el recibo formal de la chamba completada (§6, §7, §8 L8, §8 L14):
   * Desglose: precio P, comisión 8%, tarifa S/ 2, propina, fotos y fechas.
   * Valida autorización: solo cliente, trabajador asignado o soporte/admin.
   * Scoping de privacidad:
   * - Cliente ve lo que pagó (precio, tarifa, propina, total pagado); comisión y neto del técnico se ocultan.
   * - Trabajador ve su liquidación (precio, comisión, propina, neto a recibir); tarifa de servicio y total pagado por cliente se ocultan.
   * - Soporte/Admin ve la vista completa.
   */
  async getJobReceipt(jobId: string, requestingUser?: { id: string; role?: string }) {
    const job = await this.prisma.jobRequest.findUnique({
      where: { id: jobId },
      include: {
        client: true,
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

    const isClient = requestingUser ? job.clientId === requestingUser.id : true;
    const workerUserId = job.worker?.user?.id;
    const isWorker = requestingUser
      ? workerUserId === requestingUser.id || job.workerId === requestingUser.id
      : true;
    const isSupport = requestingUser
      ? requestingUser.role === 'SUPPORT' || requestingUser.role === 'ADMIN'
      : true;

    if (requestingUser && !isClient && !isWorker && !isSupport) {
      throw new ForbiddenException('No tienes permiso para consultar el recibo de este trabajo');
    }

    const ratings = await this.prisma.rating.findMany({
      where: { jobRequestId: jobId },
    });

    const tip = ratings.reduce((sum, r) => sum + Number(r.tipAmount ?? 0), 0);
    const agreedPrice = Number(job.budget);
    const commission = Number((agreedPrice * 0.08).toFixed(2));
    const serviceFee = 2.0;
    const totalPaidByClient = Number((agreedPrice + serviceFee + tip).toFixed(2));
    const totalReceivedByWorker = Number((agreedPrice - commission + tip).toFixed(2));

    const [signedBefore, signedAfter] = await Promise.all([
      this.signMediaUrl(job.beforePhotoUrl),
      this.signMediaUrl(job.afterPhotoUrl),
    ]);

    return {
      jobId: job.id,
      title: job.title,
      category: job.category,
      clientName: job.client?.fullName ?? 'Cliente',
      workerName: job.worker?.user?.fullName ?? 'Técnico Especialista',
      agreedPrice,
      commission: isClient && !isSupport ? null : commission,
      serviceFee: isWorker && !isSupport ? null : serviceFee,
      tipAmount: tip,
      totalPaidByClient: isWorker && !isSupport ? null : totalPaidByClient,
      totalReceivedByWorker: isClient && !isSupport ? null : totalReceivedByWorker,
      beforePhotoUrl: signedBefore,
      afterPhotoUrl: signedAfter,
      completedAt: job.confirmedAt ?? job.updatedAt,
      district: job.district,
    };
  }
}
