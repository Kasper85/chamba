import { Test, TestingModule } from '@nestjs/testing';
import {
  BadRequestException,
  ConflictException,
  ForbiddenException,
  NotFoundException,
} from '@nestjs/common';
import { JobsService } from './jobs.service.js';
import { PrismaService } from '../prisma/prisma.service.js';
import { EventsGateway } from '../events/events.gateway.js';
import { FinanceService } from '../finance/finance.service.js';
import { JobStatus } from '../common/job-state-machine.js';

describe('JobsService (Unit Tests)', () => {
  let service: JobsService;

  const mockPrismaService = {
    jobRequest: {
      create: vi.fn(),
      findMany: vi.fn(),
      findUnique: vi.fn(),
      update: vi.fn(),
      count: vi.fn(),
    },
    bid: {
      create: vi.fn(),
      findFirst: vi.fn(),
      findUnique: vi.fn(),
      update: vi.fn(),
      updateMany: vi.fn(),
    },
    workerProfile: {
      findUnique: vi.fn(),
      update: vi.fn(),
    },
    ledgerEntry: {
      findFirst: vi.fn(),
      create: vi.fn(),
    },
    wallet: {
      findUnique: vi.fn(),
      create: vi.fn(),
    },
    $queryRaw: vi.fn(),
    user: {
      update: vi.fn(),
    },
    rating: {
      create: vi.fn(),
      findFirst: vi.fn(),
      findMany: vi.fn(),
    },
    $transaction: vi.fn((callback) => callback(mockPrismaService)),
  };

  const mockFinanceService = {
    releaseEscrow: vi.fn(),
    refundEscrow: vi.fn(),
    transferTip: vi.fn(),
  };

  const mockEventsGateway = {
    server: {
      to: vi.fn().mockReturnThis(),
      emit: vi.fn(),
    },
  };

  beforeEach(async () => {
    vi.clearAllMocks();

    const module: TestingModule = await Test.createTestingModule({
      providers: [
        JobsService,
        {
          provide: PrismaService,
          useValue: mockPrismaService,
        },
        {
          provide: EventsGateway,
          useValue: mockEventsGateway,
        },
        {
          provide: FinanceService,
          useValue: mockFinanceService,
        },
      ],
    }).compile();

    service = module.get<JobsService>(JobsService);
  });

  describe('createJob', () => {
    it('debe crear una chamba en estado BUSCANDO y generar un PIN de seguridad de 4 dígitos', async () => {
      const mockCreated = {
        id: 'job-test-1',
        clientId: 'user-client-1',
        title: 'Fuga de agua',
        description: 'Tubería rota en cocina',
        category: 'gasfiteria',
        budget: 60.0,
        district: 'Chiclayo',
        status: JobStatus.BUSCANDO,
        securityPin: '4821',
        createdAt: new Date(),
      };
      mockPrismaService.jobRequest.create.mockResolvedValue(mockCreated);

      const result = await service.createJob('user-client-1', {
        title: 'Fuga de agua',
        description: 'Tubería rota en cocina',
        category: 'gasfiteria',
        budget: 60.0,
        district: 'Chiclayo',
      });

      expect(mockPrismaService.jobRequest.create).toHaveBeenCalled();
      expect(result.status).toBe(JobStatus.BUSCANDO);
      expect(result.id).toBe('job-test-1');
    });

    it('debe bloquear la publicación si el cliente tiene una chamba POR_CONFIRMAR', async () => {
      mockPrismaService.jobRequest.count.mockResolvedValue(1);

      await expect(
        service.createJob('user-client-1', {
          title: 'Otra chamba',
          description: 'Intento de publicación bloqueada',
          category: 'gasfiteria',
          budget: 50.0,
          district: 'Chiclayo',
        }),
      ).rejects.toThrow(BadRequestException);
    });

    it('debe rechazar la publicación con presupuesto menor a S/ 20 (ALCANCE.md §3, L10)', async () => {
      mockPrismaService.jobRequest.count.mockResolvedValue(0);

      await expect(
        service.createJob('user-client-1', {
          title: 'Trabajo barato',
          description: 'Presupuesto por debajo del mínimo',
          category: 'gasfiteria',
          budget: 15.0,
          district: 'Chiclayo',
        }),
      ).rejects.toThrow(BadRequestException);
    });
  });

  describe('findAll', () => {
    it('debe listar chambas del cliente cuando role=client', async () => {
      mockPrismaService.jobRequest.findMany.mockResolvedValue([{ id: 'job-1', clientId: 'user-client-1' }]);

      const result = await service.findAll('user-client-1', { role: 'client' });
      expect(mockPrismaService.jobRequest.findMany).toHaveBeenCalledWith(
        expect.objectContaining({
          where: expect.objectContaining({ clientId: 'user-client-1' }),
        }),
      );
      expect(result).toHaveLength(1);
    });

    it('debe listar chambas disponibles (BUSCANDO, NEGOCIANDO) cuando role=worker', async () => {
      mockPrismaService.workerProfile.findUnique.mockResolvedValue({ id: 'wp-1', userId: 'user-worker-1' });
      mockPrismaService.jobRequest.findMany.mockResolvedValue([{ id: 'job-1', status: JobStatus.BUSCANDO }]);

      const result = await service.findAll('user-worker-1', { role: 'worker' });
      expect(result).toHaveLength(1);
    });
  });

  describe('createBid', () => {
    it('debe permitir a un técnico ofertar y cambiar la chamba a NEGOCIANDO', async () => {
      mockPrismaService.workerProfile.findUnique.mockResolvedValue({
        id: 'wp-1',
        userId: 'worker-user-1',
        rating: 4.8,
        completedJobs: 12,
        user: { fullName: 'Pedro Castillo', email: 'pedro@gmail.com' },
      });
      mockPrismaService.jobRequest.findUnique.mockResolvedValue({
        id: 'job-1',
        status: JobStatus.BUSCANDO,
      });
      mockPrismaService.bid.create.mockResolvedValue({
        id: 'bid-1',
        jobRequestId: 'job-1',
        workerId: 'wp-1',
        amount: 70.0,
        message: 'Llego en 20m',
        status: 'PENDIENTE',
        createdAt: new Date(),
      });
      mockPrismaService.jobRequest.update.mockResolvedValue({
        id: 'job-1',
        status: JobStatus.NEGOCIANDO,
      });

      const bid = await service.createBid('worker-user-1', 'job-1', {
        amount: 70.0,
        message: 'Llego en 20m',
      });

      expect(bid.id).toBe('bid-1');
      expect(mockPrismaService.jobRequest.update).toHaveBeenCalledWith(
        expect.objectContaining({
          where: { id: 'job-1' },
          data: { status: JobStatus.NEGOCIANDO },
        }),
      );
      expect(mockEventsGateway.server.to).toHaveBeenCalledWith('job:job-1');
    });

    it('debe lanzar NotFoundException si el usuario no tiene perfil de trabajador', async () => {
      mockPrismaService.workerProfile.findUnique.mockResolvedValue(null);

      await expect(
        service.createBid('user-sin-perfil', 'job-1', { amount: 50.0 }),
      ).rejects.toThrow(NotFoundException);
    });

    it('debe lanzar BadRequestException si la chamba ya no está en BUSCANDO o NEGOCIANDO', async () => {
      mockPrismaService.workerProfile.findUnique.mockResolvedValue({ id: 'wp-1' });
      mockPrismaService.jobRequest.findUnique.mockResolvedValue({
        id: 'job-1',
        status: JobStatus.ACEPTADA,
      });

      await expect(
        service.createBid('worker-user-1', 'job-1', { amount: 50.0 }),
      ).rejects.toThrow(BadRequestException);
    });

    it('debe rechazar ofertas menores a S/ 20 (ALCANCE.md §3, L10)', async () => {
      mockPrismaService.workerProfile.findUnique.mockResolvedValue({ id: 'wp-1' });
      mockPrismaService.jobRequest.findUnique.mockResolvedValue({
        id: 'job-1',
        status: JobStatus.BUSCANDO,
      });

      await expect(
        service.createBid('worker-user-1', 'job-1', { amount: 15.0 }),
      ).rejects.toThrow(BadRequestException);
    });
  });

  describe('acceptBid (L1 — Aceptar + Recargar si falta + Retener en una transacción)', () => {
    const mockJob = {
      id: 'job-1',
      clientId: 'client-user-1',
      status: JobStatus.NEGOCIANDO,
      budget: 70.0,
    };
    const mockBid = {
      id: 'bid-1',
      jobRequestId: 'job-1',
      workerId: 'wp-1',
      amount: 70.0,
      counterAmount: null,
      status: 'PENDIENTE',
    };

    it('debe aceptar y retener directamente cuando el saldo es suficiente (sin depósito extra)', async () => {
      mockPrismaService.jobRequest.findUnique.mockResolvedValue(mockJob);
      mockPrismaService.bid.findUnique.mockResolvedValue(mockBid);
      mockPrismaService.wallet.findUnique.mockResolvedValue({ id: 'wallet-c1', userId: 'client-user-1' });
      mockPrismaService.ledgerEntry.findFirst.mockResolvedValue(null);
      mockPrismaService.$queryRaw
        .mockResolvedValueOnce([{ id: 'wallet-c1' }]) // FOR UPDATE
        .mockResolvedValueOnce([{ balance: 100.0 }]); // SUM(amount)
      mockPrismaService.bid.update.mockResolvedValue({ ...mockBid, status: 'ACEPTADA' });
      mockPrismaService.jobRequest.update.mockResolvedValue({
        ...mockJob,
        status: JobStatus.ACEPTADA,
        workerId: 'wp-1',
        agreedPrice: 70.0,
        depositDeadline: null,
      });

      const updatedJob = await service.acceptBid('client-user-1', 'job-1', 'bid-1');

      expect(updatedJob.status).toBe(JobStatus.ACEPTADA);
      expect(mockPrismaService.ledgerEntry.create).toHaveBeenCalledTimes(1);
      expect(mockPrismaService.ledgerEntry.create).toHaveBeenCalledWith(
        expect.objectContaining({
          data: expect.objectContaining({
            walletId: 'wallet-c1',
            amount: -72.0,
            type: 'HOLD_ESCROW',
            jobRequestId: 'job-1',
          }),
        }),
      );
      expect(mockPrismaService.jobRequest.update).toHaveBeenCalledWith(
        expect.objectContaining({
          data: expect.objectContaining({
            depositDeadline: null,
          }),
        }),
      );
      expect(mockEventsGateway.server.to).toHaveBeenCalledWith('job:job-1');
    });

    it('debe lanzar SALDO_INSUFICIENTE con totalRequired, available y missing si no alcanza y no hay paymentMethod', async () => {
      mockPrismaService.jobRequest.findUnique.mockResolvedValue(mockJob);
      mockPrismaService.bid.findUnique.mockResolvedValue(mockBid);
      mockPrismaService.wallet.findUnique.mockResolvedValue({ id: 'wallet-c1', userId: 'client-user-1' });
      mockPrismaService.ledgerEntry.findFirst.mockResolvedValue(null);
      mockPrismaService.$queryRaw
        .mockResolvedValueOnce([{ id: 'wallet-c1' }])
        .mockResolvedValueOnce([{ balance: 20.0 }]);

      try {
        await service.acceptBid('client-user-1', 'job-1', 'bid-1');
        expect.unreachable('Debió lanzar BadRequestException');
      } catch (err: any) {
        expect(err).toBeInstanceOf(BadRequestException);
        const resp = err.getResponse();
        expect(resp.code).toBe('SALDO_INSUFICIENTE');
        expect(resp.totalRequired).toBe(72.0);
        expect(resp.available).toBe(20.0);
        expect(resp.missing).toBe(52.0);
      }
      expect(mockPrismaService.ledgerEntry.create).not.toHaveBeenCalled();
      expect(mockPrismaService.jobRequest.update).not.toHaveBeenCalled();
    });

    it('debe lanzar BadRequestException SALDO_INSUFICIENTE cuando el saldo es insuficiente', async () => {
      mockPrismaService.jobRequest.findUnique.mockResolvedValue(mockJob);
      mockPrismaService.bid.findUnique.mockResolvedValue(mockBid);
      mockPrismaService.wallet.findUnique.mockResolvedValue({ id: 'wallet-c1', userId: 'client-user-1' });
      mockPrismaService.ledgerEntry.findFirst.mockResolvedValue(null);
      mockPrismaService.$queryRaw
        .mockResolvedValueOnce([{ id: 'wallet-c1' }])
        .mockResolvedValueOnce([{ balance: 20.0 }]);

      await expect(
        service.acceptBid('client-user-1', 'job-1', 'bid-1'),
      ).rejects.toThrow(BadRequestException);
      expect(mockPrismaService.ledgerEntry.create).not.toHaveBeenCalled();
    });

    it('doble toque (idempotencia): si ya fue aceptada con HOLD_ESCROW, no duplica asientos', async () => {
      mockPrismaService.jobRequest.findUnique.mockResolvedValue({
        ...mockJob,
        status: JobStatus.ACEPTADA,
        workerId: 'wp-1',
        agreedPrice: 70.0,
      });
      mockPrismaService.bid.findUnique.mockResolvedValue({ ...mockBid, status: 'ACEPTADA' });
      mockPrismaService.ledgerEntry.findFirst.mockResolvedValue({ id: 'hold-1', type: 'HOLD_ESCROW' });

      const res = await service.acceptBid('client-user-1', 'job-1', 'bid-1');

      expect(res.status).toBe(JobStatus.ACEPTADA);
      expect(mockPrismaService.ledgerEntry.create).not.toHaveBeenCalled();
      expect(mockPrismaService.jobRequest.update).not.toHaveBeenCalled();
    });

    it('debe lanzar ForbiddenException si quien acepta no es el dueño de la solicitud', async () => {
      mockPrismaService.jobRequest.findUnique.mockResolvedValue({
        id: 'job-1',
        clientId: 'client-user-1',
        status: JobStatus.NEGOCIANDO,
      });

      await expect(
        service.acceptBid('impostor-user', 'job-1', 'bid-1'),
      ).rejects.toThrow(ForbiddenException);
    });
  });

  describe('verifyPin (L2 — Validación de PIN en servidor y bloqueo 5 intentos / 5 min)', () => {
    const jobWithPin = {
      id: 'job-pin-1',
      clientId: 'client-1',
      workerId: 'wp-1',
      status: JobStatus.EN_SITIO,
      securityPin: '7391',
      isPinVerified: false,
      pinAttempts: 0,
      pinLockedUntil: null,
      worker: { id: 'wp-1', userId: 'worker-user-1' },
    };

    it('debe validar el PIN correcto para el cliente titular y limpiar intentos', async () => {
      mockPrismaService.jobRequest.findUnique.mockResolvedValue(jobWithPin);
      mockPrismaService.jobRequest.update.mockResolvedValue({ ...jobWithPin, isPinVerified: true });

      const res = await service.verifyPin('client-1', 'job-pin-1', '7391');

      expect(res.verified).toBe(true);
      expect(mockPrismaService.jobRequest.update).toHaveBeenCalledWith(
        expect.objectContaining({
          where: { id: 'job-pin-1' },
          data: {
            isPinVerified: true,
            pinAttempts: 0,
            pinLockedUntil: null,
          },
        }),
      );
    });

    it('debe incrementar pinAttempts y devolver PIN_INCORRECTO si el PIN es incorrecto', async () => {
      mockPrismaService.jobRequest.findUnique.mockResolvedValue({ ...jobWithPin, pinAttempts: 2 });
      mockPrismaService.jobRequest.update.mockResolvedValueOnce({ pinAttempts: 3 });

      try {
        await service.verifyPin('client-1', 'job-pin-1', '0000');
        expect.unreachable('Debió lanzar BadRequestException');
      } catch (err: any) {
        expect(err).toBeInstanceOf(BadRequestException);
        const resp = err.getResponse();
        expect(resp.code).toBe('PIN_INCORRECTO');
        expect(resp.remainingAttempts).toBe(2);
      }

      expect(mockPrismaService.jobRequest.update).toHaveBeenCalledWith(
        expect.objectContaining({
          where: { id: 'job-pin-1' },
          data: { pinAttempts: { increment: 1 } },
        }),
      );
    });

    it('debe bloquear por 5 minutos al 5to intento fallido (PIN_BLOQUEADO)', async () => {
      mockPrismaService.jobRequest.findUnique.mockResolvedValue({ ...jobWithPin, pinAttempts: 4 });
      mockPrismaService.jobRequest.update.mockResolvedValueOnce({ pinAttempts: 5 });

      try {
        await service.verifyPin('client-1', 'job-pin-1', '0000');
        expect.unreachable('Debió lanzar BadRequestException');
      } catch (err: any) {
        expect(err).toBeInstanceOf(BadRequestException);
        const resp = err.getResponse();
        expect(resp.code).toBe('PIN_BLOQUEADO');
        expect(resp.attempts).toBe(5);
      }

      expect(mockPrismaService.jobRequest.update).toHaveBeenCalledWith(
        expect.objectContaining({
          where: { id: 'job-pin-1' },
          data: expect.objectContaining({
            pinLockedUntil: expect.any(Date),
          }),
        }),
      );
    });

    it('debe rechazar con PIN_BLOQUEADO si el trabajo ya está bloqueado incluso con PIN correcto', async () => {
      mockPrismaService.jobRequest.findUnique.mockResolvedValue({
        ...jobWithPin,
        pinAttempts: 5,
        pinLockedUntil: new Date(Date.now() + 3 * 60 * 1000),
      });

      try {
        await service.verifyPin('client-1', 'job-pin-1', '7391');
        expect.unreachable('Debió lanzar BadRequestException');
      } catch (err: any) {
        expect(err).toBeInstanceOf(BadRequestException);
        expect(err.getResponse().code).toBe('PIN_BLOQUEADO');
      }
    });

    it('debe rechazar con 403 Forbidden si quien valida NO es el cliente titular', async () => {
      mockPrismaService.jobRequest.findUnique.mockResolvedValue(jobWithPin);

      await expect(
        service.verifyPin('worker-user-1', 'job-pin-1', '7391'),
      ).rejects.toThrow(ForbiddenException);
    });
  });

  describe('updatePhase', () => {
    const baseJob = {
      id: 'job-phase-1',
      clientId: 'client-1',
      workerId: 'wp-1',
      status: JobStatus.ACEPTADA,
      agreedPrice: 80,
      budget: 80,
      securityPin: '4821',
      isPinVerified: false,
      beforePhotoUrl: null,
      afterPhotoUrl: null,
      worker: { id: 'wp-1', userId: 'worker-user-1' },
    };

    beforeEach(() => {
      mockPrismaService.ledgerEntry.findFirst.mockImplementation(async (args: any) => {
        if (args?.where?.type === 'REFUND_ESCROW') return null;
        return { id: 'hold-1', type: 'HOLD_ESCROW', amount: -82.0 };
      });
    });

    it('debe rechazar EN_CAMINO si no existe retención HOLD_ESCROW en el ledger (L1)', async () => {
      mockPrismaService.jobRequest.findUnique.mockResolvedValue(baseJob);
      mockPrismaService.ledgerEntry.findFirst.mockResolvedValueOnce(null);

      await expect(
        service.updatePhase('worker-user-1', 'job-phase-1', { phase: JobStatus.EN_CAMINO }),
      ).rejects.toThrow(BadRequestException);
    });

    it('debe permitir al chambeador avanzar a EN_CAMINO desde ACEPTADA', async () => {
      mockPrismaService.jobRequest.findUnique.mockResolvedValue(baseJob);
      mockPrismaService.jobRequest.update.mockResolvedValue({
        ...baseJob,
        status: JobStatus.EN_CAMINO,
      });

      const result = await service.updatePhase('worker-user-1', 'job-phase-1', {
        phase: JobStatus.EN_CAMINO,
      });

      expect(result.status).toBe(JobStatus.EN_CAMINO);
      expect(mockPrismaService.jobRequest.update).toHaveBeenCalledWith(
        expect.objectContaining({
          where: { id: 'job-phase-1' },
          data: expect.objectContaining({
            status: JobStatus.EN_CAMINO,
          }),
        }),
      );
      expect(mockEventsGateway.server.to).toHaveBeenCalledWith('job:job-phase-1');
    });

    it('debe permitir al chambeador avanzar a EN_SITIO desde EN_CAMINO', async () => {
      mockPrismaService.jobRequest.findUnique.mockResolvedValue({
        ...baseJob,
        status: JobStatus.EN_CAMINO,
      });
      mockPrismaService.jobRequest.update.mockResolvedValue({
        ...baseJob,
        status: JobStatus.EN_SITIO,
      });

      const result = await service.updatePhase('worker-user-1', 'job-phase-1', {
        phase: JobStatus.EN_SITIO,
      });

      expect(result.status).toBe(JobStatus.EN_SITIO);
    });

    it('debe requerir PIN válido y foto del antes para avanzar a EN_EJECUCION', async () => {
      mockPrismaService.jobRequest.findUnique.mockResolvedValue({
        ...baseJob,
        status: JobStatus.EN_SITIO,
      });
      mockPrismaService.jobRequest.update.mockResolvedValue({
        ...baseJob,
        status: JobStatus.EN_EJECUCION,
        isPinVerified: true,
        beforePhotoUrl: 'https://example.com/before.jpg',
      });

      const result = await service.updatePhase('worker-user-1', 'job-phase-1', {
        phase: JobStatus.EN_EJECUCION,
        pin: '4821',
        photoBefore: 'https://example.com/before.jpg',
      });

      expect(result.status).toBe(JobStatus.EN_EJECUCION);
      expect(mockPrismaService.jobRequest.update).toHaveBeenCalledWith(
        expect.objectContaining({
          data: expect.objectContaining({
            status: JobStatus.EN_EJECUCION,
            isPinVerified: true,
            beforePhotoUrl: 'https://example.com/before.jpg',
          }),
        }),
      );
    });

    it('debe rechazar EN_EJECUCION si el PIN es incorrecto', async () => {
      mockPrismaService.jobRequest.findUnique.mockResolvedValue({
        ...baseJob,
        status: JobStatus.EN_SITIO,
      });

      await expect(
        service.updatePhase('worker-user-1', 'job-phase-1', {
          phase: JobStatus.EN_EJECUCION,
          pin: '9999',
          photoBefore: 'https://example.com/before.jpg',
        }),
      ).rejects.toThrow(BadRequestException);
    });

    it('debe rechazar EN_EJECUCION si falta la foto del antes', async () => {
      mockPrismaService.jobRequest.findUnique.mockResolvedValue({
        ...baseJob,
        status: JobStatus.EN_SITIO,
      });

      await expect(
        service.updatePhase('worker-user-1', 'job-phase-1', {
          phase: JobStatus.EN_EJECUCION,
          pin: '4821',
        }),
      ).rejects.toThrow(BadRequestException);
    });

    it('debe requerir foto del después para avanzar a POR_CONFIRMAR', async () => {
      mockPrismaService.jobRequest.findUnique.mockResolvedValue({
        ...baseJob,
        status: JobStatus.EN_EJECUCION,
      });

      await expect(
        service.updatePhase('worker-user-1', 'job-phase-1', {
          phase: JobStatus.POR_CONFIRMAR,
        }),
      ).rejects.toThrow(BadRequestException);
    });

    it('debe permitir avanzar a POR_CONFIRMAR con foto del después', async () => {
      mockPrismaService.jobRequest.findUnique.mockResolvedValue({
        ...baseJob,
        status: JobStatus.EN_EJECUCION,
      });
      mockPrismaService.jobRequest.update.mockResolvedValue({
        ...baseJob,
        status: JobStatus.POR_CONFIRMAR,
        afterPhotoUrl: 'https://example.com/after.jpg',
      });

      const result = await service.updatePhase('worker-user-1', 'job-phase-1', {
        phase: JobStatus.POR_CONFIRMAR,
        photoAfter: 'https://example.com/after.jpg',
      });

      expect(result.status).toBe(JobStatus.POR_CONFIRMAR);
    });

    it('debe rechazar que el chambeador se auto-apruebe el trabajo a COMPLETADA', async () => {
      mockPrismaService.jobRequest.findUnique.mockResolvedValue({
        ...baseJob,
        status: JobStatus.POR_CONFIRMAR,
      });

      await expect(
        service.updatePhase('worker-user-1', 'job-phase-1', {
          phase: JobStatus.COMPLETADA,
        }),
      ).rejects.toThrow(ForbiddenException);
    });

    it('debe rechazar que el cliente avance fases del chambeador', async () => {
      mockPrismaService.jobRequest.findUnique.mockResolvedValue(baseJob);
      mockPrismaService.workerProfile.findUnique.mockResolvedValue(null);

      await expect(
        service.updatePhase('client-1', 'job-phase-1', {
          phase: JobStatus.EN_CAMINO,
        }),
      ).rejects.toThrow(ForbiddenException);
    });

    it('debe permitir al cliente confirmar y liberar el pago en la misma transacción (L3)', async () => {
      mockPrismaService.jobRequest.findUnique.mockResolvedValue({
        ...baseJob,
        status: JobStatus.POR_CONFIRMAR,
        budget: 100.0,
        agreedPrice: 100.0,
      });
      mockPrismaService.ledgerEntry.findFirst.mockResolvedValueOnce(null);
      mockFinanceService.releaseEscrow.mockResolvedValue({ success: true });
      mockPrismaService.jobRequest.update.mockResolvedValue({
        ...baseJob,
        status: JobStatus.COMPLETADA,
      });

      const result = await service.updatePhase('client-1', 'job-phase-1', {
        phase: JobStatus.COMPLETADA,
      });

      expect(result.status).toBe(JobStatus.COMPLETADA);
      expect(mockFinanceService.releaseEscrow).toHaveBeenCalledWith(
        'client-1',
        'worker-user-1',
        'job-phase-1',
        100.0,
        mockPrismaService,
      );
      expect(mockPrismaService.jobRequest.update).toHaveBeenCalledWith(
        expect.objectContaining({
          data: expect.objectContaining({
            status: JobStatus.COMPLETADA,
            confirmedAt: expect.any(Date),
          }),
        }),
      );
    });

    it('si releaseEscrow falla, la chamba NO queda COMPLETADA (L3)', async () => {
      mockPrismaService.jobRequest.findUnique.mockResolvedValue({
        ...baseJob,
        status: JobStatus.POR_CONFIRMAR,
        budget: 100.0,
      });
      mockPrismaService.ledgerEntry.findFirst.mockResolvedValueOnce(null);
      mockFinanceService.releaseEscrow.mockRejectedValueOnce(new Error('Fallo de ledger'));

      await expect(
        service.updatePhase('client-1', 'job-phase-1', {
          phase: JobStatus.COMPLETADA,
        }),
      ).rejects.toThrow('Fallo de ledger');
      expect(mockPrismaService.jobRequest.update).not.toHaveBeenCalled();
    });

    it('confirmar dos veces una chamba ya COMPLETADA y liberada es idempotente y no duplica asientos (L3)', async () => {
      mockPrismaService.jobRequest.findUnique.mockResolvedValue({
        ...baseJob,
        status: JobStatus.COMPLETADA,
      });
      mockPrismaService.ledgerEntry.findFirst.mockResolvedValueOnce({ id: 'rel-1', type: 'RELEASE_ESCROW' });

      const result = await service.updatePhase('client-1', 'job-phase-1', {
        phase: JobStatus.COMPLETADA,
      });

      expect(result.status).toBe(JobStatus.COMPLETADA);
      expect(mockFinanceService.releaseEscrow).not.toHaveBeenCalled();
      expect(mockPrismaService.jobRequest.update).not.toHaveBeenCalled();
    });

    it('debe rechazar PUT /jobs/:id/phase con EN_DISPUTA (L4)', async () => {
      mockPrismaService.jobRequest.findUnique.mockResolvedValue({
        ...baseJob,
        status: JobStatus.POR_CONFIRMAR,
      });

      await expect(
        service.updatePhase('client-1', 'job-phase-1', {
          phase: JobStatus.EN_DISPUTA,
        }),
      ).rejects.toThrow(BadRequestException);
    });
  });

  describe('autoReleaseExpiredConfirmedJobs (L5 - Confirmación 24h & L12)', () => {
    it('debe liberar automáticamente chambas en POR_CONFIRMAR con más de 24 horas y ejecutar releaseEscrow', async () => {
      const expiredJob = {
        id: 'job-expired-1',
        clientId: 'client-1',
        workerId: 'worker-1',
        status: JobStatus.POR_CONFIRMAR,
        updatedAt: new Date(Date.now() - 25 * 60 * 60 * 1000), // 25 horas atrás
        worker: {
          id: 'worker-1',
          userId: 'worker-user-1',
        },
      };

      mockPrismaService.jobRequest.findMany.mockResolvedValue([expiredJob]);
      mockPrismaService.ledgerEntry.findFirst.mockResolvedValue(null); // Sin liberación previa
      mockPrismaService.jobRequest.update.mockResolvedValue({
        ...expiredJob,
        status: JobStatus.COMPLETADA,
        confirmedAt: new Date(),
      });

      const released = await service.autoReleaseExpiredConfirmedJobs(24);

      expect(mockPrismaService.jobRequest.findMany).toHaveBeenCalledWith(
        expect.objectContaining({
          where: expect.objectContaining({
            status: JobStatus.POR_CONFIRMAR,
          }),
        }),
      );
      expect(mockFinanceService.releaseEscrow).toHaveBeenCalledWith(
        'client-1',
        'worker-user-1',
        'job-expired-1',
        undefined,
        mockPrismaService,
      );
      expect(mockPrismaService.jobRequest.update).toHaveBeenCalledWith(
        expect.objectContaining({
          where: { id: 'job-expired-1' },
          data: expect.objectContaining({
            status: JobStatus.COMPLETADA,
            confirmedAt: expect.any(Date),
          }),
        }),
      );
      expect(mockEventsGateway.server.to).toHaveBeenCalledWith('job:job-expired-1');
      expect(released).toHaveLength(1);
      expect(released[0].status).toBe(JobStatus.COMPLETADA);
    });

    it('no debe liberar trabajos si aún no han transcurrido 24 horas', async () => {
      // Si la consulta en BD no retorna registros (porque updatedAt no cumple el threshold de 24h)
      mockPrismaService.jobRequest.findMany.mockResolvedValue([]);

      const released = await service.autoReleaseExpiredConfirmedJobs(24);

      expect(released).toHaveLength(0);
      expect(mockFinanceService.releaseEscrow).not.toHaveBeenCalled();
      expect(mockPrismaService.jobRequest.update).not.toHaveBeenCalled();
    });

    it('no debe liberar trabajos que se encuentren en EN_DISPUTA', async () => {
      const disputeJob = {
        id: 'job-dispute-1',
        clientId: 'client-1',
        workerId: 'worker-1',
        status: JobStatus.EN_DISPUTA,
        updatedAt: new Date(Date.now() - 30 * 60 * 60 * 1000),
        worker: { id: 'worker-1', userId: 'worker-user-1' },
      };

      mockPrismaService.jobRequest.findMany.mockResolvedValue([disputeJob]);

      const released = await service.autoReleaseExpiredConfirmedJobs(24);

      expect(released).toHaveLength(0);
      expect(mockFinanceService.releaseEscrow).not.toHaveBeenCalled();
      expect(mockPrismaService.jobRequest.update).not.toHaveBeenCalled();
    });

    it('idempotencia estricta: doble ejecución no duplica liberación ni asientos', async () => {
      const expiredJob = {
        id: 'job-already-paid',
        clientId: 'client-1',
        workerId: 'worker-1',
        status: JobStatus.POR_CONFIRMAR,
        updatedAt: new Date(Date.now() - 26 * 60 * 60 * 1000),
        worker: { id: 'worker-1', userId: 'worker-user-1' },
      };

      mockPrismaService.jobRequest.findMany.mockResolvedValue([expiredJob]);
      // Simular que ya existe un asiento RELEASE_ESCROW en el ledger
      mockPrismaService.ledgerEntry.findFirst.mockResolvedValue({
        id: 'entry-released-1',
        type: 'RELEASE_ESCROW',
        jobRequestId: 'job-already-paid',
      });

      const released = await service.autoReleaseExpiredConfirmedJobs(24);

      // Debe omitir la liberación y retornar 0 trabajos liberados en la segunda ejecución
      expect(released).toHaveLength(0);
      expect(mockFinanceService.releaseEscrow).not.toHaveBeenCalled();
      expect(mockPrismaService.jobRequest.update).not.toHaveBeenCalled();
    });

    it('modificar el trabajo con updatedAt reciente no reinicia las 24 h si autoReleaseAt ya venció', async () => {
      const expiredJob = {
        id: 'job-updated-recently',
        clientId: 'client-1',
        workerId: 'worker-1',
        status: JobStatus.POR_CONFIRMAR,
        autoReleaseAt: new Date(Date.now() - 1000), // autoReleaseAt fijado al pasar a POR_CONFIRMAR ya venció
        updatedAt: new Date(), // Simula una modificación reciente que no debe reiniciar el plazo
        worker: {
          id: 'worker-1',
          userId: 'worker-user-1',
        },
      };

      mockPrismaService.jobRequest.findMany.mockResolvedValue([expiredJob]);
      mockPrismaService.ledgerEntry.findFirst.mockResolvedValue(null);
      mockPrismaService.jobRequest.update.mockResolvedValue({
        ...expiredJob,
        status: JobStatus.COMPLETADA,
        confirmedAt: new Date(),
      });

      const released = await service.autoReleaseExpiredConfirmedJobs(24);

      expect(released).toHaveLength(1);
      expect(mockFinanceService.releaseEscrow).toHaveBeenCalledWith(
        'client-1',
        'worker-user-1',
        'job-updated-recently',
        undefined,
        mockPrismaService,
      );
    });
  });

  describe('cancelJob (L6 - Cancelación y Reglas de §4)', () => {
    const baseJob = {
      id: 'job-cancel-1',
      clientId: 'client-1',
      workerId: 'worker-prof-1',
      status: JobStatus.BUSCANDO,
      worker: {
        id: 'worker-prof-1',
        userId: 'worker-user-1',
      },
    };

    it('debe cancelar sin movimiento financiero si no hay depósito en custodia', async () => {
      mockPrismaService.jobRequest.findUnique.mockResolvedValue(baseJob);
      mockPrismaService.ledgerEntry.findFirst.mockResolvedValue(null);
      mockPrismaService.jobRequest.update.mockResolvedValue({
        ...baseJob,
        status: JobStatus.CANCELADA,
      });

      const result = await service.cancelJob('client-1', 'job-cancel-1', {
        reason: 'Ya no requiero el servicio',
      });

      expect(result.job.status).toBe(JobStatus.CANCELADA);
      expect(mockFinanceService.refundEscrow).not.toHaveBeenCalled();
    });

    it('debe otorgar compensación al técnico si el cliente cancela cuando el técnico está EN_CAMINO', async () => {
      mockPrismaService.jobRequest.findUnique.mockResolvedValue({
        ...baseJob,
        status: JobStatus.EN_CAMINO,
      });
      mockPrismaService.ledgerEntry.findFirst.mockResolvedValue({ id: 'hold-1' });
      mockFinanceService.refundEscrow.mockResolvedValue({
        totalCustody: 102.0,
        refundAmount: 92.0,
        compensation: 10.0,
      });
      mockPrismaService.jobRequest.update.mockResolvedValue({
        ...baseJob,
        status: JobStatus.CANCELADA,
      });

      const result = await service.cancelJob('client-1', 'job-cancel-1', {
        reason: 'Emergencia cancelada por imprevisto familiar',
      });

      expect(mockFinanceService.refundEscrow).toHaveBeenCalledWith(
        'client-1',
        'job-cancel-1',
        true,
        'worker-user-1',
        mockPrismaService,
      );
      expect(result.job.status).toBe(JobStatus.CANCELADA);
    });

    it('debe registrar incidente de reputación al técnico si no llega (>30 min retraso)', async () => {
      mockPrismaService.jobRequest.findUnique.mockResolvedValue({
        ...baseJob,
        status: JobStatus.EN_CAMINO,
      });
      mockPrismaService.ledgerEntry.findFirst.mockResolvedValue({ id: 'hold-1' });
      mockFinanceService.refundEscrow.mockResolvedValue({
        totalCustody: 102.0,
        refundAmount: 102.0,
        compensation: 0.0,
      });
      mockPrismaService.workerProfile.update.mockResolvedValue({
        id: 'worker-prof-1',
        incidentsCount: 1,
      });
      mockPrismaService.jobRequest.update.mockResolvedValue({
        ...baseJob,
        status: JobStatus.CANCELADA,
      });

      await service.cancelJob('client-1', 'job-cancel-1', {
        reason: 'Técnico no llegó pasados 35 minutos',
        isWorkerDelay: true,
      });

      expect(mockFinanceService.refundEscrow).toHaveBeenCalledWith(
        'client-1',
        'job-cancel-1',
        false,
        undefined,
        mockPrismaService,
      );
      expect(mockPrismaService.workerProfile.update).toHaveBeenCalledWith(
        expect.objectContaining({
          where: { id: 'worker-prof-1' },
          data: { incidentsCount: { increment: 1 } },
        }),
      );
    });

    it('debe suspender al técnico si acumula 3 o más incidentes de reputación', async () => {
      mockPrismaService.jobRequest.findUnique.mockResolvedValue({
        ...baseJob,
        status: JobStatus.EN_CAMINO,
      });
      mockPrismaService.ledgerEntry.findFirst.mockResolvedValue({ id: 'hold-1' });
      mockFinanceService.refundEscrow.mockResolvedValue({
        totalCustody: 102.0,
        refundAmount: 102.0,
        compensation: 0.0,
      });
      mockPrismaService.workerProfile.update.mockResolvedValue({
        id: 'worker-prof-1',
        incidentsCount: 3,
      });
      mockPrismaService.user.update.mockResolvedValue({ id: 'worker-user-1', status: 'SUSPENDED' });
      mockPrismaService.jobRequest.update.mockResolvedValue({
        ...baseJob,
        status: JobStatus.CANCELADA,
      });

      await service.cancelJob('client-1', 'job-cancel-1', {
        reason: 'Técnico canceló o no se presentó',
        isWorkerDelay: true,
      });

      expect(mockPrismaService.user.update).toHaveBeenCalledWith(
        expect.objectContaining({
          where: { id: 'worker-user-1' },
          data: { status: 'SUSPENDED' },
        }),
      );
    });

    it('debe rechazar cancelación directa si el PIN ya fue validado (EN_EJECUCION en adelante)', async () => {
      mockPrismaService.jobRequest.findUnique.mockResolvedValue({
        ...baseJob,
        status: JobStatus.EN_EJECUCION,
      });

      await expect(
        service.cancelJob('client-1', 'job-cancel-1', {
          reason: 'Quiero cancelar a mitad de trabajo',
        }),
      ).rejects.toThrow(BadRequestException);
    });
  });

  describe('createRating & getJobReceipt (L8 — Calificación, recibo y notificaciones)', () => {
    const completedJob = {
      id: 'job-l8-101',
      title: 'Reparación de cañería en cocina',
      category: 'gasfiteria',
      clientId: 'client-1',
      workerId: 'worker-prof-1',
      budget: 100.0,
      status: JobStatus.COMPLETADA,
      isPinVerified: true,
      beforePhotoUrl: 'https://chamba.pe/photos/before.jpg',
      afterPhotoUrl: 'https://chamba.pe/photos/after.jpg',
      district: 'Santa Victoria, Chiclayo',
      confirmedAt: new Date('2026-11-09T18:00:00Z'),
      client: {
        id: 'client-1',
        fullName: 'Lucía Fernández',
      },
      worker: {
        id: 'worker-prof-1',
        userId: 'worker-user-1',
        user: {
          fullName: 'Jorge Quispe Baldera',
        },
      },
    };

    it('debe permitir al cliente calificar al técnico con 5 estrellas, comentario y propina', async () => {
      mockPrismaService.jobRequest.findUnique.mockResolvedValue(completedJob);
      const createdRating = {
        id: 'rating-1',
        jobRequestId: 'job-l8-101',
        fromUserId: 'client-1',
        toUserId: 'worker-user-1',
        stars: 5,
        comment: 'Excelente servicio, muy puntual y limpio.',
        tipAmount: 10.0,
        createdAt: new Date(),
      };
      mockPrismaService.rating.create.mockResolvedValue(createdRating);
      mockPrismaService.rating.findMany.mockResolvedValue([{ stars: 5 }, { stars: 5 }]);
      mockPrismaService.workerProfile.update.mockResolvedValue({ id: 'worker-prof-1', rating: 5.0 });

      const result = await service.createRating('client-1', 'job-l8-101', {
        stars: 5,
        comment: 'Excelente servicio, muy puntual y limpio.',
        tipAmount: 10.0,
      });

      expect(result.stars).toBe(5);
      expect(result.tipAmount).toBe(10.0);
      expect(mockPrismaService.rating.create).toHaveBeenCalledWith(
        expect.objectContaining({
          data: expect.objectContaining({
            fromUserId: 'client-1',
            toUserId: 'worker-user-1',
            stars: 5,
            tipAmount: 10.0,
          }),
        }),
      );
    });

    it('debe permitir al técnico calificar al cliente de vuelta', async () => {
      mockPrismaService.jobRequest.findUnique.mockResolvedValue(completedJob);
      const createdRating = {
        id: 'rating-2',
        jobRequestId: 'job-l8-101',
        fromUserId: 'worker-user-1',
        toUserId: 'client-1',
        stars: 5,
        comment: 'Excelente cliente, pago oportuno y buen trato.',
        tipAmount: 0,
        createdAt: new Date(),
      };
      mockPrismaService.rating.create.mockResolvedValue(createdRating);
      mockPrismaService.rating.findMany.mockResolvedValue([{ stars: 5 }]);

      const result = await service.createRating('worker-user-1', 'job-l8-101', {
        stars: 5,
        comment: 'Excelente cliente, pago oportuno y buen trato.',
      });

      expect(result.toUserId).toBe('client-1');
      expect(result.stars).toBe(5);
    });

    it('debe rechazar calificar una chamba que no esté en estado COMPLETADA', async () => {
      mockPrismaService.jobRequest.findUnique.mockResolvedValue({
        ...completedJob,
        status: JobStatus.EN_CAMINO,
      });

      await expect(
        service.createRating('client-1', 'job-l8-101', {
          stars: 5,
        }),
      ).rejects.toThrow(BadRequestException);
    });

    it('debe generar el recibo detallado con precio, comisión 8%, tarifa S/ 2 y fotos', async () => {
      mockPrismaService.jobRequest.findUnique.mockResolvedValue(completedJob);
      mockPrismaService.rating.findMany.mockResolvedValue([
        { tipAmount: 10.0 },
      ]);

      const receipt = await service.getJobReceipt('job-l8-101');

      expect(receipt.jobId).toBe('job-l8-101');
      expect(receipt.agreedPrice).toBe(100.0);
      expect(receipt.commission).toBe(8.0); // 8% de 100
      expect(receipt.serviceFee).toBe(2.0); // S/ 2 fijo
      expect(receipt.totalPaidByClient).toBe(112.0); // 100 + 2 + 10 tip
      expect(receipt.totalReceivedByWorker).toBe(102.0); // (100 - 8) + 10 tip
      expect(receipt.beforePhotoUrl).toBe('https://chamba.pe/photos/before.jpg');
      expect(receipt.afterPhotoUrl).toBe('https://chamba.pe/photos/after.jpg');
    });
  });

  describe('Control de acceso y privacidad en jobs y recibo (ALCANCE.md §8 L14)', () => {
    const jobWithSensitiveData = {
      id: 'job-sec-101',
      title: 'Reparación de cerradura principal',
      category: 'cerrajeria',
      clientId: 'client-1',
      workerId: 'worker-prof-1',
      budget: 100.0,
      status: JobStatus.BUSCANDO,
      securityPin: '4821',
      district: 'Chiclayo Centro',
      client: {
        id: 'client-1',
        fullName: 'Lucía Fernández',
        email: 'lucia@chamba.pe',
        phone: '979111222',
        district: 'Chiclayo Centro',
        address: 'Calle San José 456, Int 2B',
      },
      worker: {
        id: 'worker-prof-1',
        user: {
          id: 'worker-user-1',
          fullName: 'Jorge Cerrajero',
          phone: '988333444',
        },
      },
      bids: [],
    };

    describe('findOne - Privacidad y protección de datos', () => {
      it('el cliente ve dirección exacta y teléfono, pero no ve el PIN hasta validarlo y el correo no se expone', async () => {
        mockPrismaService.jobRequest.findUnique.mockResolvedValue(jobWithSensitiveData);

        const res = await service.findOne('job-sec-101', { id: 'client-1', role: 'CLIENT' });

        expect(res.securityPin).toBeNull();
        expect(res.client.address).toBe('Calle San José 456, Int 2B');
        expect(res.client.phone).toBe('979111222');
        expect(res.client.email).toBeUndefined();
      });

      it('un trabajador en búsqueda/negociación ve distrito pero NUNCA ve PIN, dirección exacta ni correo', async () => {
        mockPrismaService.jobRequest.findUnique.mockResolvedValue({
          ...jobWithSensitiveData,
          status: JobStatus.BUSCANDO,
        });

        const res = await service.findOne('job-sec-101', { id: 'worker-user-1', role: 'WORKER' });

        expect(res.securityPin).toBeNull();
        expect(res.client.district).toBe('Chiclayo Centro');
        expect(res.client.address).toBeUndefined();
        expect(res.client.phone).toBeUndefined();
        expect(res.client.email).toBeUndefined();
      });

      it('el trabajador asignado tras el depósito (EN_CAMINO) ve dirección exacta, teléfono y su PIN de llegada', async () => {
        mockPrismaService.jobRequest.findUnique.mockResolvedValue({
          ...jobWithSensitiveData,
          status: JobStatus.EN_CAMINO,
        });

        const res = await service.findOne('job-sec-101', { id: 'worker-user-1', role: 'WORKER' });

        expect(res.securityPin).toBe('4821');
        expect(res.client.address).toBe('Calle San José 456, Int 2B');
        expect(res.client.phone).toBe('979111222');
        expect(res.client.email).toBeUndefined();
      });

      it('personal de soporte ve PIN, dirección, teléfono y correo para auditoría', async () => {
        mockPrismaService.jobRequest.findUnique.mockResolvedValue(jobWithSensitiveData);

        const res = await service.findOne('job-sec-101', { id: 'support-1', role: 'SUPPORT' });

        expect(res.securityPin).toBe('4821');
        expect(res.client.address).toBe('Calle San José 456, Int 2B');
        expect(res.client.phone).toBe('979111222');
        expect(res.client.email).toBe('lucia@chamba.pe');
      });
    });

    describe('createBid - Validación de postulación propia', () => {
      it('debe rechazar con 403 Forbidden si el cliente intenta ofertar en su propia chamba', async () => {
        mockPrismaService.workerProfile.findUnique.mockResolvedValue({
          id: 'worker-prof-self',
          userId: 'client-1',
          user: { fullName: 'Lucía Cliente' },
        });
        mockPrismaService.jobRequest.findUnique.mockResolvedValue(jobWithSensitiveData);

        await expect(
          service.createBid('client-1', 'job-sec-101', {
            amount: 50.0,
            message: 'Me auto-postulo',
          }),
        ).rejects.toThrow(ForbiddenException);
      });
    });

    describe('counterBid - Validación de pertenencia', () => {
      it('debe rechazar con 403 Forbidden si un tercero intenta contraofertar', async () => {
        mockPrismaService.bid.findUnique.mockResolvedValue({
          id: 'bid-1',
          jobRequestId: 'job-sec-101',
          workerId: 'worker-prof-1',
          worker: { userId: 'worker-user-1' },
          jobRequest: { clientId: 'client-1' },
        });

        await expect(
          service.counterBid('intruder-user', 'job-sec-101', 'bid-1', {
            counterAmount: 80.0,
          }),
        ).rejects.toThrow(ForbiddenException);
      });
    });

    describe('Contraoferta con consentimiento del técnico', () => {
      const bid = {
        id: 'bid-1',
        jobRequestId: 'job-1',
        status: 'PENDIENTE',
        workerId: 'wp-1',
        worker: { userId: 'worker-user-1' },
        jobRequest: { clientId: 'client-1', status: JobStatus.NEGOCIANDO },
      };

      it('el técnico no puede usar counterBid para fijar el precio', async () => {
        mockPrismaService.bid.findUnique.mockResolvedValue(bid);

        await expect(
          service.counterBid('worker-user-1', 'job-1', 'bid-1', { counterAmount: 90 }),
        ).rejects.toThrow(ForbiddenException);
      });

      it('el cliente no puede aceptar su propia contraoferta por el técnico', async () => {
        mockPrismaService.bid.findUnique.mockResolvedValue({ ...bid, status: 'CONTRAOFERTA' });

        await expect(
          service.acceptCounterBid('client-1', 'job-1', 'bid-1', 45),
        ).rejects.toThrow(ForbiddenException);
      });

      it('al aceptar el técnico, el monto propuesto pasa a ser el de la oferta', async () => {
        mockPrismaService.bid.findUnique.mockResolvedValue({ ...bid, status: 'CONTRAOFERTA' });
        mockPrismaService.bid.updateMany.mockResolvedValue({ count: 1 });

        await service.acceptCounterBid('worker-user-1', 'job-1', 'bid-1', 45);

        expect(mockPrismaService.bid.updateMany).toHaveBeenCalledWith({
          where: { id: 'bid-1', status: 'CONTRAOFERTA', counterAmount: 45 },
          data: { amount: 45, counterAmount: null, status: 'PENDIENTE' },
        });
      });

      it('rechaza con conflicto si la contraoferta cambió mientras tanto', async () => {
        mockPrismaService.bid.findUnique.mockResolvedValue({ ...bid, status: 'CONTRAOFERTA' });
        mockPrismaService.bid.updateMany.mockResolvedValue({ count: 0 });

        await expect(
          service.acceptCounterBid('worker-user-1', 'job-1', 'bid-1', 45),
        ).rejects.toThrow(ConflictException);
      });
    });

    describe('getJobReceipt - Control de acceso y privacidad', () => {
      const completedJobForReceipt = {
        id: 'job-receipt-1',
        title: 'Chamba culminada',
        category: 'electricidad',
        clientId: 'client-1',
        workerId: 'worker-prof-1',
        budget: 100.0,
        status: JobStatus.COMPLETADA,
        district: 'Chiclayo',
        client: { fullName: 'Lucía Fernández' },
        worker: { user: { id: 'worker-user-1', fullName: 'Jorge Técnico' } },
      };

      it('debe rechazar con 403 si un tercero no autorizado consulta el recibo', async () => {
        mockPrismaService.jobRequest.findUnique.mockResolvedValue(completedJobForReceipt);

        await expect(
          service.getJobReceipt('job-receipt-1', { id: 'stranger-user', role: 'CLIENT' }),
        ).rejects.toThrow(ForbiddenException);
      });

      it('cliente ve desglose de su pago y la comisión del técnico queda oculta', async () => {
        mockPrismaService.jobRequest.findUnique.mockResolvedValue(completedJobForReceipt);
        mockPrismaService.rating.findMany.mockResolvedValue([{ tipAmount: 5.0 }]);

        const receipt = await service.getJobReceipt('job-receipt-1', {
          id: 'client-1',
          role: 'CLIENT',
        });

        expect(receipt.agreedPrice).toBe(100.0);
        expect(receipt.serviceFee).toBe(2.0);
        expect(receipt.totalPaidByClient).toBe(107.0);
        expect(receipt.commission).toBeNull();
        expect(receipt.totalReceivedByWorker).toBeNull();
      });

      it('técnico ve su liquidación y la tarifa cobrada al cliente queda oculta', async () => {
        mockPrismaService.jobRequest.findUnique.mockResolvedValue(completedJobForReceipt);
        mockPrismaService.rating.findMany.mockResolvedValue([{ tipAmount: 5.0 }]);

        const receipt = await service.getJobReceipt('job-receipt-1', {
          id: 'worker-user-1',
          role: 'WORKER',
        });

        expect(receipt.agreedPrice).toBe(100.0);
        expect(receipt.commission).toBe(8.0);
        expect(receipt.totalReceivedByWorker).toBe(97.0);
        expect(receipt.serviceFee).toBeNull();
        expect(receipt.totalPaidByClient).toBeNull();
      });

      it('personal de soporte ve recibo y liquidación completos', async () => {
        mockPrismaService.jobRequest.findUnique.mockResolvedValue(completedJobForReceipt);
        mockPrismaService.rating.findMany.mockResolvedValue([{ tipAmount: 5.0 }]);

        const receipt = await service.getJobReceipt('job-receipt-1', {
          id: 'support-1',
          role: 'SUPPORT',
        });

        expect(receipt.serviceFee).toBe(2.0);
        expect(receipt.commission).toBe(8.0);
        expect(receipt.totalPaidByClient).toBe(107.0);
        expect(receipt.totalReceivedByWorker).toBe(97.0);
      });
    });

    describe('L6: Una sola oferta activa por técnico y retiro (RETIRADA)', () => {
      it('rechaza con 409 Conflict una segunda oferta activa del mismo técnico en la misma chamba', async () => {
        mockPrismaService.workerProfile.findUnique.mockResolvedValue({
          id: 'wp-1',
          userId: 'worker-u1',
          rating: 4.8,
          completedJobs: 12,
          isVerified: true,
          user: { fullName: 'Carlos' },
        });
        mockPrismaService.jobRequest.findUnique.mockResolvedValue({
          id: 'job-l6-1',
          clientId: 'client-u1',
          status: JobStatus.NEGOCIANDO,
        });
        mockPrismaService.bid.findFirst.mockResolvedValue({
          id: 'bid-existente',
          status: 'PENDIENTE',
        });

        await expect(
          service.createBid('worker-u1', 'job-l6-1', { amount: 60 }),
        ).rejects.toThrow(ConflictException);
        expect(mockPrismaService.bid.create).not.toHaveBeenCalled();
      });

      it('permite retirar una oferta activa (RETIRADA) y luego enviar una nueva', async () => {
        mockPrismaService.workerProfile.findUnique.mockResolvedValue({
          id: 'wp-1',
          userId: 'worker-u1',
          rating: 4.8,
          completedJobs: 12,
          isVerified: true,
          user: { fullName: 'Carlos' },
        });
        mockPrismaService.bid.findUnique.mockResolvedValue({
          id: 'bid-1',
          jobRequestId: 'job-l6-1',
          workerId: 'wp-1',
          status: 'PENDIENTE',
        });
        mockPrismaService.bid.update.mockResolvedValue({
          id: 'bid-1',
          status: 'RETIRADA',
        });

        const withdrawn = await service.withdrawBid('worker-u1', 'job-l6-1', 'bid-1');
        expect(withdrawn.status).toBe('RETIRADA');

        // Ahora ya no hay oferta activa y puede volver a ofertar
        mockPrismaService.jobRequest.findUnique.mockResolvedValue({
          id: 'job-l6-1',
          clientId: 'client-u1',
          status: JobStatus.NEGOCIANDO,
        });
        mockPrismaService.bid.findFirst.mockResolvedValue(null);
        mockPrismaService.bid.create.mockResolvedValue({
          id: 'bid-2',
          jobRequestId: 'job-l6-1',
          workerId: 'wp-1',
          amount: 55,
          status: 'PENDIENTE',
          estimatedEtaMinutes: 20,
          createdAt: new Date(),
        });

        const created = await service.createBid('worker-u1', 'job-l6-1', { amount: 55 });
        expect(created.id).toBe('bid-2');
      });

      it('impide que otro técnico retire la oferta ajena', async () => {
        mockPrismaService.workerProfile.findUnique.mockResolvedValue({
          id: 'wp-otro',
          userId: 'worker-u2',
        });
        mockPrismaService.bid.findUnique.mockResolvedValue({
          id: 'bid-1',
          jobRequestId: 'job-l6-1',
          workerId: 'wp-1',
          status: 'PENDIENTE',
        });

        await expect(
          service.withdrawBid('worker-u2', 'job-l6-1', 'bid-1'),
        ).rejects.toThrow(ForbiddenException);
      });
    });

    describe('L7b: Retención exacta, ofertas retiradas y PIN atómico', () => {
      it('acceptBid rechaza una retención previa insuficiente (p. ej. S/ 1 en vez de precio + S/ 2)', async () => {
        mockPrismaService.jobRequest.findUnique.mockResolvedValue({
          id: 'job-l7b-hold',
          clientId: 'client-1',
          status: JobStatus.NEGOCIANDO,
          budget: 80,
          bids: [],
        });
        mockPrismaService.bid.findUnique.mockResolvedValue({
          id: 'bid-1',
          jobRequestId: 'job-l7b-hold',
          workerId: 'wp-1',
          amount: 80,
          counterAmount: null,
          status: 'PENDIENTE',
        });
        mockPrismaService.wallet.findUnique.mockResolvedValue({ id: 'wallet-1', userId: 'client-1' });
        mockPrismaService.ledgerEntry.findFirst
          .mockResolvedValueOnce({ id: 'hold-fake', type: 'HOLD_ESCROW', amount: -1.0 })
          .mockResolvedValueOnce(null); // no REFUND

        await expect(
          service.acceptBid('client-1', 'job-l7b-hold', 'bid-1'),
        ).rejects.toThrow(BadRequestException);
      });

      it('updatePhase(EN_CAMINO) rechaza si el HOLD_ESCROW no coincide con agreedPrice + S/ 2', async () => {
        mockPrismaService.jobRequest.findUnique.mockResolvedValue({
          id: 'job-l7b-camino',
          clientId: 'client-1',
          workerId: 'wp-1',
          status: JobStatus.ACEPTADA,
          agreedPrice: 80,
          budget: 80,
          worker: { id: 'wp-1', userId: 'worker-u1' },
        });
        mockPrismaService.ledgerEntry.findFirst
          .mockResolvedValueOnce({ id: 'hold-1', type: 'HOLD_ESCROW', amount: -1.0 })
          .mockResolvedValueOnce(null);

        await expect(
          service.updatePhase('worker-u1', 'job-l7b-camino', { phase: JobStatus.EN_CAMINO }),
        ).rejects.toThrow(BadRequestException);
      });

      it('acceptBid rechaza aceptar una oferta RETIRADA y no pisa ofertas RETIRADA al rechazar el resto', async () => {
        mockPrismaService.jobRequest.findUnique.mockResolvedValue({
          id: 'job-l7b-ret',
          clientId: 'client-1',
          status: JobStatus.NEGOCIANDO,
          budget: 80,
          bids: [],
        });
        mockPrismaService.bid.findUnique.mockResolvedValue({
          id: 'bid-ret',
          jobRequestId: 'job-l7b-ret',
          workerId: 'wp-1',
          amount: 80,
          status: 'RETIRADA',
        });

        await expect(
          service.acceptBid('client-1', 'job-l7b-ret', 'bid-ret'),
        ).rejects.toThrow(BadRequestException);

        // Ahora acepta una oferta PENDIENTE y verifica que updateMany filtra solo PENDIENTE/CONTRAOFERTA
        mockPrismaService.bid.findUnique.mockResolvedValue({
          id: 'bid-ok',
          jobRequestId: 'job-l7b-ret',
          workerId: 'wp-2',
          amount: 80,
          counterAmount: null,
          status: 'PENDIENTE',
        });
        mockPrismaService.wallet.findUnique.mockResolvedValue({ id: 'wallet-1', userId: 'client-1' });
        mockPrismaService.ledgerEntry.findFirst.mockResolvedValueOnce(null); // no existing hold
        mockPrismaService.$queryRaw
          .mockResolvedValueOnce([]) // FOR UPDATE
          .mockResolvedValueOnce([{ balance: 100 }]);
        mockPrismaService.ledgerEntry.create.mockResolvedValue({ id: 'hold-new' });
        mockPrismaService.bid.update.mockResolvedValue({ id: 'bid-ok', status: 'ACEPTADA' });
        mockPrismaService.bid.updateMany.mockResolvedValue({ count: 1 });
        mockPrismaService.jobRequest.update.mockResolvedValue({
          id: 'job-l7b-ret',
          status: JobStatus.ACEPTADA,
          agreedPrice: 80,
          bids: [],
          worker: { id: 'wp-2', userId: 'worker-u2' },
          client: { id: 'client-1' },
        });

        await service.acceptBid('client-1', 'job-l7b-ret', 'bid-ok');
        expect(mockPrismaService.bid.updateMany).toHaveBeenCalledWith(
          expect.objectContaining({
            where: expect.objectContaining({
              status: { in: ['PENDIENTE', 'CONTRAOFERTA'] },
            }),
          }),
        );
      });

      it('verifyPin usa incremento atómico { increment: 1 } para evitar bypass concurrente', async () => {
        mockPrismaService.jobRequest.findUnique.mockResolvedValue({
          id: 'job-l7b-pin',
          clientId: 'client-1',
          workerId: 'wp-1',
          status: JobStatus.EN_SITIO,
          securityPin: '4829',
          pinAttempts: 3,
          pinLockedUntil: null,
          worker: { id: 'wp-1', userId: 'worker-u1' },
        });
        mockPrismaService.jobRequest.update.mockResolvedValueOnce({ pinAttempts: 4 });

        await expect(
          service.verifyPin('client-1', 'job-l7b-pin', '0000'),
        ).rejects.toThrow(BadRequestException);

        expect(mockPrismaService.jobRequest.update).toHaveBeenCalledWith(
          expect.objectContaining({
            where: { id: 'job-l7b-pin' },
            data: { pinAttempts: { increment: 1 } },
          }),
        );
      });

      it('verifyPin reinicia pinAttempts tras expirar pinLockedUntil', async () => {
        mockPrismaService.jobRequest.findUnique.mockResolvedValue({
          id: 'job-pin-expired',
          clientId: 'client-1',
          workerId: 'wp-1',
          status: JobStatus.EN_SITIO,
          securityPin: '4829',
          pinAttempts: 5,
          pinLockedUntil: new Date(Date.now() - 60 * 1000),
          worker: { id: 'wp-1', userId: 'worker-u1' },
        });
        mockPrismaService.jobRequest.update.mockResolvedValueOnce({ pinAttempts: 1 });

        await expect(
          service.verifyPin('client-1', 'job-pin-expired', '0000'),
        ).rejects.toMatchObject({
          response: expect.objectContaining({
            code: 'PIN_INCORRECTO',
            remainingAttempts: 4,
          }),
        });

        expect(mockPrismaService.jobRequest.update).toHaveBeenCalledWith(
          expect.objectContaining({
            where: { id: 'job-pin-expired' },
            data: { pinAttempts: 1, pinLockedUntil: null },
          }),
        );
      });

      it('updatePhase EN_EJECUCION permite omitir pin si isPinVerified ya es true', async () => {
        mockPrismaService.jobRequest.findUnique.mockResolvedValue({
          id: 'job-pin-already-verified',
          clientId: 'client-1',
          workerId: 'wp-1',
          budget: 80,
          agreedPrice: 80,
          status: JobStatus.EN_SITIO,
          securityPin: '4829',
          isPinVerified: true,
          pinAttempts: 0,
          pinLockedUntil: null,
          worker: { id: 'wp-1', userId: 'worker-u1' },
        });
        mockPrismaService.ledgerEntry.findFirst.mockImplementation(async (args: any) => {
          if (args?.where?.type === 'REFUND_ESCROW') return null;
          return { id: 'hold-1', type: 'HOLD_ESCROW', amount: -82.0 };
        });
        mockPrismaService.jobRequest.update.mockResolvedValue({
          id: 'job-pin-already-verified',
          status: JobStatus.EN_EJECUCION,
          isPinVerified: true,
          beforePhotoUrl: 'https://example.com/before.jpg',
        });

        const result = await service.updatePhase('worker-u1', 'job-pin-already-verified', {
          phase: JobStatus.EN_EJECUCION,
          photoBefore: 'https://example.com/before.jpg',
        });

        expect(result.status).toBe(JobStatus.EN_EJECUCION);
      });
    });

    describe('Regresiones Sección B (Privacidad, Roles y Consistencia Transaccional)', () => {
      it('findAll role=worker interseca query.status con workerFilter y oculta dirección pre-depósito', async () => {
        mockPrismaService.workerProfile.findUnique.mockResolvedValue({
          id: 'wp-1',
          userId: 'worker-u1',
        });
        mockPrismaService.jobRequest.findMany.mockResolvedValue([
          {
            id: 'job-buscando',
            clientId: 'client-1',
            workerId: null,
            status: JobStatus.BUSCANDO,
            securityPin: '9999',
            address: 'Calle Privada 123',
            reference: 'Puerta roja',
          },
        ]);

        const res = await service.findAll('worker-u1', {
          role: 'worker',
          status: JobStatus.BUSCANDO,
        });

        expect(mockPrismaService.jobRequest.findMany).toHaveBeenCalledWith(
          expect.objectContaining({
            where: expect.objectContaining({
              AND: expect.arrayContaining([
                { status: JobStatus.BUSCANDO },
              ]),
            }),
          }),
        );
        expect(res[0].securityPin).toBeNull();
        expect(res[0].address).toBeNull();
        expect(res[0].reference).toBeNull();
      });

      it('findOne rechaza con 403 a terceros no participantes fuera de BUSCANDO/NEGOCIANDO', async () => {
        mockPrismaService.jobRequest.findUnique.mockResolvedValue({
          id: 'job-private',
          clientId: 'client-1',
          workerId: 'wp-1',
          status: JobStatus.EN_CAMINO,
          address: 'Av. Principal 500',
          reference: 'Frente al parque',
          client: { id: 'client-1', fullName: 'Ana', district: 'Chiclayo', address: 'Av. Principal 500', phone: '999', email: 'a@b.pe' },
          worker: { id: 'wp-1', user: { id: 'worker-1', fullName: 'Luis' } },
          bids: [],
        });

        await expect(
          service.findOne('job-private', { id: 'stranger-99', role: 'WORKER' }),
        ).rejects.toThrow(ForbiddenException);
      });

      it('counterBid rechaza monto menor a S/ 20 o oferta en estado no negociable', async () => {
        mockPrismaService.bid.findUnique.mockResolvedValue({
          id: 'bid-1',
          jobRequestId: 'job-1',
          status: 'PENDIENTE',
          workerId: 'wp-1',
          worker: { userId: 'worker-1' },
          jobRequest: { clientId: 'client-1', status: JobStatus.BUSCANDO },
        });

        await expect(
          service.counterBid('client-1', 'job-1', 'bid-1', { counterAmount: 15 }),
        ).rejects.toThrow(BadRequestException);
      });

      it('cancelJob bloquea cancelación directa cuando la chamba está EN_DISPUTA', async () => {
        mockPrismaService.jobRequest.findUnique.mockResolvedValue({
          id: 'job-disp',
          clientId: 'client-1',
          status: JobStatus.EN_DISPUTA,
          worker: { id: 'wp-1', userId: 'worker-1' },
        });

        await expect(
          service.cancelJob('client-1', 'job-disp', { reason: 'Cancelar' }),
        ).rejects.toThrow(BadRequestException);
      });

      it('createRating rechaza calificación duplicada y transfiere propina por FinanceService', async () => {
        mockPrismaService.jobRequest.findUnique.mockResolvedValue({
          id: 'job-rate-1',
          clientId: 'client-1',
          workerId: 'wp-1',
          status: JobStatus.COMPLETADA,
          worker: { id: 'wp-1', userId: 'worker-1', user: { fullName: 'Luis' } },
          client: { id: 'client-1', fullName: 'Ana' },
        });
        mockPrismaService.rating.findFirst.mockResolvedValueOnce({ id: 'existing-rating' });

        await expect(
          service.createRating('client-1', 'job-rate-1', { stars: 5, tipAmount: 10 }),
        ).rejects.toThrow(ConflictException);

        mockPrismaService.rating.findFirst.mockResolvedValueOnce(null);
        mockFinanceService.transferTip.mockResolvedValueOnce({ success: true, tipAmount: 10 });
        mockPrismaService.rating.create.mockResolvedValueOnce({ id: 'rating-ok', stars: 5, tipAmount: 10 });
        mockPrismaService.rating.findMany.mockResolvedValueOnce([{ stars: 5 }]);

        await service.createRating('client-1', 'job-rate-1', { stars: 5, tipAmount: 10 });
        expect(mockFinanceService.transferTip).toHaveBeenCalledWith(
          'client-1',
          'worker-1',
          'job-rate-1',
          10,
          mockPrismaService,
        );
      });
    });
  });

  describe('URLs firmadas de lectura (C3)', () => {
    let signedJobsService: JobsService;
    const mockStorageService = {
      createPresignedReadUrl: vi.fn(async (urlOrKey: string | null | undefined) => {
        if (!urlOrKey || !urlOrKey.trim()) return null;
        const clean = urlOrKey.replace(/^https?:\/\/[^/]+\//, '');
        return `https://signed.r2.test/${clean}?X-Amz-Signature=sig123&X-Amz-Expires=3600`;
      }),
    };

    beforeEach(async () => {
      const { StorageService } = await import('../storage/storage.service.js');
      const module: TestingModule = await Test.createTestingModule({
        providers: [
          JobsService,
          { provide: PrismaService, useValue: mockPrismaService },
          { provide: EventsGateway, useValue: mockEventsGateway },
          { provide: FinanceService, useValue: mockFinanceService },
          { provide: StorageService, useValue: mockStorageService },
        ],
      }).compile();
      signedJobsService = module.get<JobsService>(JobsService);
      mockStorageService.createPresignedReadUrl.mockClear();
      mockEventsGateway.server.emit.mockClear();
    });

    it('findAll firma fotos y notas de voz para el cliente, pero las oculta a un tercero', async () => {
      const storedBefore = 'https://acc.r2.cloudflarestorage.com/chamba-uploads/evidence/before.jpg';
      const storedVoiceOther = 'https://acc.r2.cloudflarestorage.com/chamba-uploads/audio/other.m4a';
      const storedVoiceMine = 'https://acc.r2.cloudflarestorage.com/chamba-uploads/audio/mine.m4a';

      mockPrismaService.jobRequest.findMany.mockResolvedValueOnce([
        {
          id: 'job-c3-1',
          clientId: 'client-1',
          workerId: null,
          status: JobStatus.NEGOCIANDO,
          beforePhotoUrl: storedBefore,
          afterPhotoUrl: null,
          client: { id: 'client-1', fullName: 'Ana', district: 'Miraflores' },
          bids: [
            {
              id: 'bid-other',
              workerId: 'wp-other',
              voiceNoteUrl: storedVoiceOther,
              worker: { id: 'wp-other', user: { id: 'worker-other', fullName: 'Pedro' } },
            },
            {
              id: 'bid-mine',
              workerId: 'wp-mine',
              voiceNoteUrl: storedVoiceMine,
              worker: { id: 'wp-mine', user: { id: 'worker-mine', fullName: 'Luis' } },
            },
          ],
        },
      ]);

      const clientRes = await signedJobsService.findAll('client-1', { role: 'client' });
      expect(clientRes[0].beforePhotoUrl).not.toBe(storedBefore);
      expect(clientRes[0].beforePhotoUrl).toContain('X-Amz-Signature=');
      expect(clientRes[0].bids[0].voiceNoteUrl).toContain('X-Amz-Signature=');

      mockPrismaService.workerProfile.findUnique.mockResolvedValueOnce({ id: 'wp-mine', userId: 'worker-mine' });
      mockPrismaService.jobRequest.findMany.mockResolvedValueOnce([
        {
          id: 'job-c3-1',
          clientId: 'client-1',
          workerId: null,
          status: JobStatus.NEGOCIANDO,
          beforePhotoUrl: storedBefore,
          afterPhotoUrl: null,
          client: { id: 'client-1', fullName: 'Ana', district: 'Miraflores' },
          bids: [
            {
              id: 'bid-other',
              workerId: 'wp-other',
              voiceNoteUrl: storedVoiceOther,
              worker: { id: 'wp-other', user: { id: 'worker-other', fullName: 'Pedro' } },
            },
            {
              id: 'bid-mine',
              workerId: 'wp-mine',
              voiceNoteUrl: storedVoiceMine,
              worker: { id: 'wp-mine', user: { id: 'worker-mine', fullName: 'Luis' } },
            },
          ],
        },
      ]);

      const thirdPartyRes = await signedJobsService.findAll('worker-mine', { role: 'worker' });
      expect(thirdPartyRes[0].beforePhotoUrl).toBeNull();
      expect(thirdPartyRes[0].bids[0].voiceNoteUrl).toBeNull();
      expect(thirdPartyRes[0].bids[1].voiceNoteUrl).toContain('X-Amz-Signature=');
    });

    it('findOne firma fotos para las partes y las oculta a un tercero en BUSCANDO', async () => {
      const storedBefore = 'https://pub-old.r2.dev/evidence/old-before.jpg';
      mockPrismaService.jobRequest.findUnique.mockResolvedValue({
        id: 'job-c3-2',
        clientId: 'client-1',
        workerId: null,
        status: JobStatus.BUSCANDO,
        beforePhotoUrl: storedBefore,
        afterPhotoUrl: null,
        client: { id: 'client-1', fullName: 'Ana', district: 'Surco', address: 'Av. 1', phone: '999', email: 'a@b.pe' },
        worker: null,
        bids: [],
      });

      const clientRes = await signedJobsService.findOne('job-c3-2', { id: 'client-1', role: 'CLIENT' });
      expect(clientRes.beforePhotoUrl).not.toBe(storedBefore);
      expect(clientRes.beforePhotoUrl).toContain('X-Amz-Signature=');

      const outsiderRes = await signedJobsService.findOne('job-c3-2', { id: 'stranger-1', role: 'WORKER' });
      expect(outsiderRes.beforePhotoUrl).toBeNull();
    });

    it('updatePhase guarda la URL original en BD pero devuelve y emite por socket URLs firmadas', async () => {
      const rawBefore = 'https://acc.r2.cloudflarestorage.com/chamba-uploads/evidence/before-phase.jpg';
      mockPrismaService.jobRequest.findUnique.mockResolvedValueOnce({
        id: 'job-c3-3',
        clientId: 'client-1',
        workerId: 'wp-1',
        status: JobStatus.EN_SITIO,
        isPinVerified: true,
        securityPin: '1234',
        worker: { id: 'wp-1', userId: 'worker-1' },
        client: { id: 'client-1' },
        bids: [],
      });
      mockPrismaService.jobRequest.update.mockResolvedValueOnce({
        id: 'job-c3-3',
        clientId: 'client-1',
        workerId: 'wp-1',
        status: JobStatus.EN_EJECUCION,
        isPinVerified: true,
        beforePhotoUrl: rawBefore,
        afterPhotoUrl: null,
        bids: [],
        worker: { id: 'wp-1', userId: 'worker-1' },
        client: { id: 'client-1' },
      });

      const res = await signedJobsService.updatePhase('worker-1', 'job-c3-3', {
        phase: JobStatus.EN_EJECUCION,
        photoBefore: rawBefore,
      });

      expect(mockPrismaService.jobRequest.update).toHaveBeenCalledWith(
        expect.objectContaining({
          data: expect.objectContaining({ beforePhotoUrl: rawBefore }),
        }),
      );
      expect(res.beforePhotoUrl).toContain('X-Amz-Signature=');
      expect(mockEventsGateway.server.emit).toHaveBeenCalledWith(
        'jobPhaseUpdated',
        expect.objectContaining({
          beforePhotoUrl: expect.stringContaining('X-Amz-Signature='),
        }),
      );
    });

    it('getJobReceipt devuelve beforePhotoUrl y afterPhotoUrl firmadas', async () => {
      mockPrismaService.jobRequest.findUnique.mockResolvedValueOnce({
        id: 'job-c3-4',
        clientId: 'client-1',
        workerId: 'wp-1',
        title: 'Gasfitería',
        category: 'Gasfitería',
        budget: 100,
        district: 'Lince',
        beforePhotoUrl: 'evidence/b.jpg',
        afterPhotoUrl: 'evidence/a.jpg',
        confirmedAt: new Date(),
        updatedAt: new Date(),
        client: { id: 'client-1', fullName: 'Ana' },
        worker: { id: 'wp-1', user: { id: 'worker-1', fullName: 'Luis' } },
      });
      mockPrismaService.rating.findMany.mockResolvedValueOnce([]);

      const receipt = await signedJobsService.getJobReceipt('job-c3-4', { id: 'client-1', role: 'CLIENT' });
      expect(receipt.beforePhotoUrl).toContain('X-Amz-Signature=');
      expect(receipt.afterPhotoUrl).toContain('X-Amz-Signature=');
    });
  });
});
