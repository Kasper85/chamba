import { Test, TestingModule } from '@nestjs/testing';
import { BadRequestException, ForbiddenException } from '@nestjs/common';
import { ChatService } from './chat.service.js';
import { PrismaService } from '../prisma/prisma.service.js';
import { EventsGateway } from '../events/events.gateway.js';

describe('ChatService (Unit Tests)', () => {
  let service: ChatService;
  const mockEmit = vi.fn();
  const mockPrisma = {
    jobRequest: {
      findUnique: vi.fn(),
      update: vi.fn(),
    },
    user: {
      findUnique: vi.fn(),
    },
    chatMessage: {
      findMany: vi.fn(),
      create: vi.fn(),
      findUnique: vi.fn(),
      update: vi.fn(),
    },
  };
  const mockEventsGateway = {
    server: {
      to: vi.fn().mockReturnValue({ emit: mockEmit }),
    },
  };

  beforeEach(async () => {
    vi.clearAllMocks();
    const module: TestingModule = await Test.createTestingModule({
      providers: [
        ChatService,
        { provide: PrismaService, useValue: mockPrisma },
        { provide: EventsGateway, useValue: mockEventsGateway },
      ],
    }).compile();

    service = module.get<ChatService>(ChatService);
  });

  it('permite al cliente enviar un mensaje persistente y lo emite por Socket.IO', async () => {
    mockPrisma.jobRequest.findUnique.mockResolvedValue({
      id: 'job-1',
      clientId: 'client-1',
      worker: null,
      bids: [],
    });
    mockPrisma.user.findUnique.mockResolvedValue({
      id: 'client-1',
      fullName: 'José Torres',
    });
    mockPrisma.chatMessage.create.mockResolvedValue({
      id: 'msg-1',
      jobRequestId: 'job-1',
      senderId: 'client-1',
      senderName: 'José Torres',
      isFromWorker: false,
      text: 'Hola, ya te espero',
      isCounterOffer: false,
    });

    const res = await service.createMessage('client-1', 'CLIENT', 'job-1', {
      text: 'Hola, ya te espero',
    });

    expect(res.id).toBe('msg-1');
    expect(mockEventsGateway.server.to).toHaveBeenCalledWith('job:job-1');
    expect(mockEmit).toHaveBeenCalledWith('chatMessageReceived', res);
  });

  it('bloquea con 403 a terceros ajenos a la chamba', async () => {
    mockPrisma.jobRequest.findUnique.mockResolvedValue({
      id: 'job-1',
      clientId: 'client-1',
      worker: { userId: 'worker-1' },
      bids: [],
    });

    await expect(
      service.getMessages('intruder-99', 'CLIENT', 'job-1'),
    ).rejects.toThrow(ForbiddenException);
  });

  it('rechaza contraofertas dentro del chat (solo texto, V5)', async () => {
    mockPrisma.jobRequest.findUnique.mockResolvedValue({
      id: 'job-1',
      clientId: 'client-1',
      worker: { userId: 'worker-1' },
      bids: [],
    });
    mockPrisma.user.findUnique.mockResolvedValue({
      id: 'worker-1',
      fullName: 'Técnico 1',
    });

    await expect(
      service.createMessage('worker-1', 'WORKER', 'job-1', {
        text: 'Propongo S/ 75',
        isCounterOffer: true,
        offerAmount: 75,
      }),
    ).rejects.toThrow(BadRequestException);
    expect(mockPrisma.chatMessage.create).not.toHaveBeenCalled();
  });

  it('bloquea con 403 a un postor no asignado a la chamba', async () => {
    mockPrisma.jobRequest.findUnique.mockResolvedValue({
      id: 'job-1',
      clientId: 'client-1',
      worker: { userId: 'worker-1' },
      bids: [{ worker: { userId: 'bidder-2' } }],
    });

    await expect(
      service.getMessages('bidder-2', 'CLIENT', 'job-1'),
    ).rejects.toThrow(ForbiddenException);
  });
});
