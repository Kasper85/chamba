import { Test, TestingModule } from '@nestjs/testing';
import { WorkerProfileService } from './worker-profile.service.js';
import { PrismaService } from '../prisma/prisma.service.js';

describe('WorkerProfileService (Loop L9 - Persistencia disponibilidad §8 L9)', () => {
  let service: WorkerProfileService;

  const mockPrismaService = {
    workerProfile: {
      findUnique: vi.fn(),
      findFirst: vi.fn(),
      upsert: vi.fn(),
    },
    rating: {
      findMany: vi.fn(),
    },
    user: {
      findMany: vi.fn(),
    },
  };

  beforeEach(async () => {
    vi.clearAllMocks();

    const module: TestingModule = await Test.createTestingModule({
      providers: [
        WorkerProfileService,
        {
          provide: PrismaService,
          useValue: mockPrismaService,
        },
      ],
    }).compile();

    service = module.get<WorkerProfileService>(WorkerProfileService);
  });

  describe('updateAvailability', () => {
    it('debe persistir el cambio de disponibilidad del chambeador en base de datos', async () => {
      mockPrismaService.workerProfile.upsert.mockResolvedValue({
        id: 'wp-1',
        userId: 'worker-user-1',
        isAvailable: false,
      });

      const result = await service.updateAvailability('worker-user-1', false);

      expect(mockPrismaService.workerProfile.upsert).toHaveBeenCalledWith({
        where: { userId: 'worker-user-1' },
        update: { isAvailable: false },
        create: {
          userId: 'worker-user-1',
          isAvailable: false,
          bio: 'Técnico especialista',
          specialty: 'Servicios Generales',
        },
        select: {
          id: true,
          userId: true,
          isAvailable: true,
        },
      });
      expect(result.isAvailable).toBe(false);
    });
  });

  describe('upsertMyProfile', () => {
    it('debe persistir dni declarado cuando se envía en el perfil', async () => {
      mockPrismaService.workerProfile.upsert.mockResolvedValue({
        id: 'wp-1',
        userId: 'worker-user-1',
        dni: '12345678',
      });

      const result = await service.upsertMyProfile('worker-user-1', {
        bio: 'Gasfitero con experiencia',
        specialty: 'Gasfitería',
        district: 'Chiclayo',
        dni: '12345678',
      });

      expect(mockPrismaService.workerProfile.upsert).toHaveBeenCalledWith(
        expect.objectContaining({
          update: expect.objectContaining({ dni: '12345678' }),
          create: expect.objectContaining({ dni: '12345678' }),
        }),
      );
      expect(result.dni).toBe('12345678');
    });
  });

  describe('getReviewsByWorkerId', () => {
    it('debe resolver el userId desde workerProfileId y devolver reseñas con nombre del cliente', async () => {
      mockPrismaService.workerProfile.findFirst.mockResolvedValue({
        userId: 'worker-user-1',
      });
      mockPrismaService.rating.findMany.mockResolvedValue([
        {
          id: 'rat-1',
          fromUserId: 'client-1',
          toUserId: 'worker-user-1',
          stars: 5,
          comment: 'Excelente trabajo',
          createdAt: new Date('2026-12-15T10:00:00Z'),
        },
      ]);
      mockPrismaService.user.findMany.mockResolvedValue([
        { id: 'client-1', fullName: 'Ana Torres' },
      ]);

      const reviews = await service.getReviewsByWorkerId('wp-1');

      expect(reviews).toHaveLength(1);
      expect(reviews[0]).toEqual({
        id: 'rat-1',
        clientName: 'Ana Torres',
        rating: 5,
        comment: 'Excelente trabajo',
        createdAt: '2026-12-15T10:00:00.000Z',
      });
    });
  });
});

