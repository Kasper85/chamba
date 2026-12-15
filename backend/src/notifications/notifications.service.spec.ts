import { Test, TestingModule } from '@nestjs/testing';
import { NotFoundException } from '@nestjs/common';
import { NotificationsService } from './notifications.service.js';
import { PrismaService } from '../prisma/prisma.service.js';
import { EventsGateway } from '../events/events.gateway.js';

describe('NotificationsService (C1)', () => {
  let service: NotificationsService;

  const mockPrisma = {
    notification: {
      findFirst: vi.fn(),
      create: vi.fn(),
      findMany: vi.fn(),
      count: vi.fn(),
      update: vi.fn(),
      updateMany: vi.fn(),
    },
    deviceToken: {
      upsert: vi.fn(),
      deleteMany: vi.fn(),
      findMany: vi.fn(),
    },
  };

  const mockGateway = {
    emitNotificationCreated: vi.fn(),
  };

  beforeEach(async () => {
    vi.clearAllMocks();
    const module: TestingModule = await Test.createTestingModule({
      providers: [
        NotificationsService,
        { provide: PrismaService, useValue: mockPrisma },
        { provide: EventsGateway, useValue: mockGateway },
      ],
    }).compile();

    service = module.get<NotificationsService>(NotificationsService);
  });

  it('crea y emite una notificación por usuario si no existe duplicado reciente', async () => {
    mockPrisma.notification.findFirst.mockResolvedValue(null);
    mockPrisma.notification.create.mockResolvedValue({
      id: 'notif-1',
      userId: 'u-1',
      type: 'NEW_BID',
      title: 'Nueva oferta',
      body: 'S/ 50',
      isRead: false,
    });

    const res = await service.createNotification({
      userId: 'u-1',
      type: 'NEW_BID',
      title: 'Nueva oferta',
      body: 'S/ 50',
      jobRequestId: 'job-1',
    });

    expect(res?.id).toBe('notif-1');
    expect(mockGateway.emitNotificationCreated).toHaveBeenCalledWith('u-1', res);
  });

  it('no duplica una notificación idéntica dentro de la ventana de dedupe', async () => {
    const existing = {
      id: 'notif-existing',
      userId: 'u-1',
      type: 'NEW_BID',
      title: 'Nueva oferta',
      body: 'S/ 50',
      isRead: false,
    };
    mockPrisma.notification.findFirst.mockResolvedValue(existing);

    const res = await service.createNotification({
      userId: 'u-1',
      type: 'NEW_BID',
      title: 'Nueva oferta',
      body: 'S/ 50',
      jobRequestId: 'job-1',
    });

    expect(res).toEqual(existing);
    expect(mockPrisma.notification.create).not.toHaveBeenCalled();
  });

  it('lista solo las notificaciones del usuario autenticado', async () => {
    mockPrisma.notification.findMany.mockResolvedValue([{ id: 'n-1' }]);
    mockPrisma.notification.count.mockResolvedValue(1);

    const res = await service.listMyNotifications('u-1');
    expect(mockPrisma.notification.findMany).toHaveBeenCalledWith({
      where: { userId: 'u-1' },
      orderBy: { createdAt: 'desc' },
      take: 50,
    });
    expect(res.unreadCount).toBe(1);
    expect(res.items).toHaveLength(1);
  });

  it('lanza NotFoundException si otro usuario intenta marcar una notificación ajena', async () => {
    mockPrisma.notification.findFirst.mockResolvedValue(null);
    await expect(service.markAsRead('u-otro', 'n-1')).rejects.toThrow(NotFoundException);
  });

  it('marca todas las notificaciones del usuario como leídas', async () => {
    mockPrisma.notification.updateMany.mockResolvedValue({ count: 3 });
    const res = await service.markAllAsRead('u-1');
    expect(res).toEqual({ success: true, updated: 3 });
  });
});
