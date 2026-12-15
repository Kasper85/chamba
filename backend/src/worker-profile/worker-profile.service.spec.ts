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
      count: vi.fn(),
      aggregate: vi.fn(),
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
    it('debe devolver { total, average, items } con nombre "Ana T.", sin datos inventados ni contacto, y paginado', async () => {
      mockPrismaService.workerProfile.findFirst.mockResolvedValue({
        userId: 'worker-user-1',
      });
      mockPrismaService.rating.count.mockResolvedValue(12);
      mockPrismaService.rating.aggregate.mockResolvedValue({
        _avg: { stars: 4.5 },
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
        {
          id: 'rat-2',
          fromUserId: 'client-2',
          toUserId: 'worker-user-1',
          stars: 4,
          comment: null,
          createdAt: new Date('2026-12-14T10:00:00Z'),
        },
        {
          id: 'rat-3',
          fromUserId: 'client-3',
          toUserId: 'worker-user-1',
          stars: 4,
          comment: '   ',
          createdAt: new Date('2026-12-13T10:00:00Z'),
        },
      ]);
      mockPrismaService.user.findMany.mockResolvedValue([
        { id: 'client-1', fullName: 'Ana Torres' },
        { id: 'client-2', fullName: 'Luis' },
        { id: 'client-3', fullName: '' },
      ]);

      const result = await service.getReviewsByWorkerId('wp-1', 3, 5);

      expect(mockPrismaService.rating.count).toHaveBeenCalledWith({
        where: {
          toUserId: 'worker-user-1',
          jobRequest: {
            worker: { userId: 'worker-user-1' },
            clientId: { not: 'worker-user-1' },
          },
        },
      });
      expect(mockPrismaService.rating.findMany).toHaveBeenCalledWith({
        where: {
          toUserId: 'worker-user-1',
          jobRequest: {
            worker: { userId: 'worker-user-1' },
            clientId: { not: 'worker-user-1' },
          },
        },
        orderBy: { createdAt: 'desc' },
        skip: 5,
        take: 3,
      });
      expect(mockPrismaService.user.findMany).toHaveBeenCalledWith({
        where: { id: { in: ['client-1', 'client-2', 'client-3'] } },
        select: { id: true, fullName: true },
      });

      expect(result).toEqual({
        total: 12,
        average: 4.5,
        items: [
          {
            id: 'rat-1',
            clientName: 'Ana T.',
            rating: 5,
            comment: 'Excelente trabajo',
            createdAt: '2026-12-15T10:00:00.000Z',
          },
          {
            id: 'rat-2',
            clientName: 'Luis',
            rating: 4,
            comment: '',
            createdAt: '2026-12-14T10:00:00.000Z',
          },
          {
            id: 'rat-3',
            clientName: 'Cliente',
            rating: 4,
            comment: '',
            createdAt: '2026-12-13T10:00:00.000Z',
          },
        ],
      });
    });

    it('debe devolver { total: 0, average: 0, items: [] } cuando no hay reseñas', async () => {
      mockPrismaService.workerProfile.findFirst.mockResolvedValue({
        userId: 'worker-user-1',
      });
      mockPrismaService.rating.count.mockResolvedValue(0);
      mockPrismaService.rating.aggregate.mockResolvedValue({
        _avg: { stars: null },
      });
      mockPrismaService.rating.findMany.mockResolvedValue([]);

      const result = await service.getReviewsByWorkerId('wp-1');

      expect(result).toEqual({
        total: 0,
        average: 0,
        items: [],
      });
    });
  });

  describe('Portafolio con URLs firmadas (C3)', () => {
    it('getPortfolioByWorkerId y getMyPortfolio devuelven beforeImageUrl y afterImageUrl firmadas', async () => {
      const { StorageService } = await import('../storage/storage.service.js');
      const mockStorageService = {
        createPresignedReadUrl: vi.fn(async (urlOrKey: string | null | undefined) => {
          if (!urlOrKey || !urlOrKey.trim()) return null;
          const clean = urlOrKey.replace(/^https?:\/\/[^/]+\//, '');
          return `https://signed.r2.test/${clean}?X-Amz-Signature=sig123&X-Amz-Expires=3600`;
        }),
      };

      const prismaWithPortfolio = {
        ...mockPrismaService,
        portfolioItem: {
          findMany: vi.fn(),
        },
      };

      const mod: TestingModule = await Test.createTestingModule({
        providers: [
          WorkerProfileService,
          { provide: PrismaService, useValue: prismaWithPortfolio },
          { provide: StorageService, useValue: mockStorageService },
        ],
      }).compile();

      const svc = mod.get<WorkerProfileService>(WorkerProfileService);

      prismaWithPortfolio.portfolioItem.findMany.mockResolvedValueOnce([
        {
          id: 'item-1',
          workerProfileId: 'wp-1',
          title: 'Reparación',
          beforeImageUrl: 'https://acc.r2.cloudflarestorage.com/chamba-uploads/portfolio/b1.jpg',
          afterImageUrl: 'https://acc.r2.cloudflarestorage.com/chamba-uploads/portfolio/a1.jpg',
        },
      ]);

      const pubRes = await svc.getPortfolioByWorkerId('wp-1');
      expect(pubRes[0].beforeImageUrl).toContain('X-Amz-Signature=');
      expect(pubRes[0].afterImageUrl).toContain('X-Amz-Signature=');

      mockPrismaService.workerProfile.findUnique.mockResolvedValueOnce({ id: 'wp-1', userId: 'u-1' });
      prismaWithPortfolio.portfolioItem.findMany.mockResolvedValueOnce([
        {
          id: 'item-1',
          workerProfileId: 'wp-1',
          title: 'Reparación',
          beforeImageUrl: 'portfolio/b1.jpg',
          afterImageUrl: 'portfolio/a1.jpg',
        },
      ]);

      const myRes = await svc.getMyPortfolio('u-1');
      expect(myRes[0].beforeImageUrl).toContain('X-Amz-Signature=');
      expect(myRes[0].afterImageUrl).toContain('X-Amz-Signature=');
    });
  });
});

