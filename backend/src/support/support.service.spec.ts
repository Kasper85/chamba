import { Test, TestingModule } from '@nestjs/testing';
import { ForbiddenException, NotFoundException } from '@nestjs/common';
import { Reflector } from '@nestjs/core';
import { ConfigService } from '@nestjs/config';
import { TicketStatus } from '@prisma/client';
import { SupportService } from './support.service.js';
import { SupportController } from './support.controller.js';
import { PrismaService } from '../prisma/prisma.service.js';
import { RolesGuard } from '../auth/guards/roles.guard.js';

describe('SupportService & SupportController (V8)', () => {
  let service: SupportService;

  const mockPrisma = {
    jobRequest: { findUnique: vi.fn() },
    supportTicket: {
      create: vi.fn(),
      findMany: vi.fn(),
      findUnique: vi.fn(),
      update: vi.fn(),
    },
    dispute: { findMany: vi.fn() },
  };

  beforeEach(async () => {
    vi.clearAllMocks();
    const module: TestingModule = await Test.createTestingModule({
      providers: [
        SupportService,
        { provide: PrismaService, useValue: mockPrisma },
      ],
    }).compile();

    service = module.get<SupportService>(SupportService);
  });

  it('crea un ticket de soporte en estado ABIERTO para el usuario autenticado', async () => {
    mockPrisma.supportTicket.create.mockResolvedValue({
      id: 't-1',
      userId: 'u-1',
      subject: 'Ayuda con servicio',
      message: 'No encuentro al técnico',
      status: TicketStatus.ABIERTO,
    });

    const res = await service.createTicket('u-1', {
      subject: ' Ayuda con servicio ',
      message: ' No encuentro al técnico ',
    });

    expect(mockPrisma.supportTicket.create).toHaveBeenCalledWith(
      expect.objectContaining({
        data: expect.objectContaining({
          userId: 'u-1',
          subject: 'Ayuda con servicio',
          message: 'No encuentro al técnico',
          status: TicketStatus.ABIERTO,
        }),
      }),
    );
    expect(res.status).toBe(TicketStatus.ABIERTO);
  });

  it('lanza NotFoundException al actualizar un ticket inexistente', async () => {
    mockPrisma.supportTicket.findUnique.mockResolvedValue(null);
    await expect(
      service.updateTicketStatus('missing', TicketStatus.CERRADO),
    ).rejects.toThrow(NotFoundException);
  });

  it('RolesGuard bloquea con 403 a usuario sin rol SUPPORT/ADMIN en endpoints de soporte', () => {
    const guard = new RolesGuard(
      new Reflector(),
      { get: () => '' } as unknown as ConfigService,
    );
    const ctx = {
      getHandler: () => SupportController.prototype.getAllTickets,
      getClass: () => SupportController,
      switchToHttp: () => ({
        getRequest: () => ({
          user: { id: 'u-1', email: 'cliente@example.com', role: 'CLIENT' },
        }),
      }),
    } as any;

    expect(() => guard.canActivate(ctx)).toThrow(ForbiddenException);
  });

  it('RolesGuard permite acceso por SUPPORT_EMAILS en endpoints de soporte', () => {
    const guard = new RolesGuard(
      new Reflector(),
      {
        get: (key: string) =>
          key === 'SUPPORT_EMAILS' ? 'qa.soporte@example.com' : '',
      } as unknown as ConfigService,
    );
    const ctx = {
      getHandler: () => SupportController.prototype.getAllTickets,
      getClass: () => SupportController,
      switchToHttp: () => ({
        getRequest: () => ({
          user: { id: 'u-sup', email: 'qa.soporte@example.com', role: 'CLIENT' },
        }),
      }),
    } as any;

    expect(guard.canActivate(ctx)).toBe(true);
  });

  it('getDisputesSummary cuenta pendientes y vencidas (>48h)', async () => {
    const now = Date.now();
    const threeDaysAgo = new Date(now - 72 * 60 * 60 * 1000);
    const oneHourAgo = new Date(now - 1 * 60 * 60 * 1000);

    mockPrisma.dispute.findMany.mockResolvedValue([
      { id: 'd1', status: 'ABIERTA', createdAt: threeDaysAgo },
      { id: 'd2', status: 'EN_REVISION', createdAt: oneHourAgo },
      { id: 'd3', status: 'RESUELTA_CLIENTE', createdAt: threeDaysAgo },
    ]);

    const summary = await (service as any).getDisputesSummary();
    expect(summary).toEqual({ pendingCount: 2, overdueCount: 1 });
  });
});
