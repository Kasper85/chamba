import { Injectable, NotFoundException, Optional } from '@nestjs/common';
import { PrismaService } from '../prisma/prisma.service.js';
import { StorageService } from '../storage/storage.service.js';
import { UpsertWorkerProfileDto } from './dto/upsert-worker-profile.dto.js';
import { CreatePortfolioItemDto } from './dto/portfolio-item.dto.js';

@Injectable()
export class WorkerProfileService {
  constructor(
    private prisma: PrismaService,
    @Optional() private readonly storageService?: StorageService,
  ) {}

  private async signMediaUrl(url: string | null | undefined): Promise<string | null> {
    if (!url) return null;
    if (!this.storageService) return url;
    return this.storageService.createPresignedReadUrl(url);
  }

  private async signPortfolioItems<T extends { beforeImageUrl: string; afterImageUrl: string }>(
    items: T[],
  ): Promise<T[]> {
    return Promise.all(
      items.map(async (item) => ({
        ...item,
        beforeImageUrl: (await this.signMediaUrl(item.beforeImageUrl)) ?? item.beforeImageUrl,
        afterImageUrl: (await this.signMediaUrl(item.afterImageUrl)) ?? item.afterImageUrl,
      })),
    );
  }

  async findMyProfile(userId: string) {
    const profile = await this.prisma.workerProfile.findUnique({
      where: { userId },
      omit: { dni: false },
      include: {
        user: {
          select: {
            id: true,
            fullName: true,
            email: true,
            phone: true,
            district: true,
            address: true,
          },
        },
      },
    });

    if (!profile) {
      throw new NotFoundException('El usuario aún no tiene un perfil de trabajador configurado');
    }

    return profile;
  }

  async upsertMyProfile(userId: string, dto: UpsertWorkerProfileDto) {
    return this.prisma.workerProfile.upsert({
      where: { userId },
      update: {
        bio: dto.bio.trim(),
        district: dto.district?.trim(),
        specialty: dto.specialty.trim(),
        ...(dto.dni !== undefined ? { dni: dto.dni.trim() } : {}),
        ...(dto.isAvailable !== undefined ? { isAvailable: dto.isAvailable } : {}),
      },
      create: {
        userId,
        bio: dto.bio.trim(),
        district: dto.district?.trim(),
        specialty: dto.specialty.trim(),
        dni: dto.dni?.trim(),
        isAvailable: dto.isAvailable ?? true,
        rating: 0,
      },
      omit: { dni: false },
      include: {
        user: {
          select: {
            id: true,
            fullName: true,
            email: true,
            phone: true,
            district: true,
            address: true,
          },
        },
      },
    });
  }

  async updateAvailability(userId: string, isAvailable: boolean) {
    return this.prisma.workerProfile.upsert({
      where: { userId },
      update: { isAvailable },
      create: {
        userId,
        isAvailable,
        bio: 'Técnico especialista',
        specialty: 'Servicios Generales',
      },
      select: {
        id: true,
        userId: true,
        isAvailable: true,
      },
    });
  }

  async getMyPortfolio(userId: string) {
    const profile = await this.prisma.workerProfile.findUnique({
      where: { userId },
    });
    if (!profile) return [];

    const items = await this.prisma.portfolioItem.findMany({
      where: { workerProfileId: profile.id },
      orderBy: { createdAt: 'desc' },
    });
    return this.signPortfolioItems(items);
  }

  async getPortfolioByWorkerId(workerProfileId: string) {
    const items = await this.prisma.portfolioItem.findMany({
      where: {
        OR: [
          { workerProfileId },
          { workerProfile: { userId: workerProfileId } },
        ],
      },
      orderBy: { createdAt: 'desc' },
    });
    return this.signPortfolioItems(items);
  }

  async addPortfolioItem(userId: string, dto: CreatePortfolioItemDto) {
    const profile = await this.prisma.workerProfile.upsert({
      where: { userId },
      update: {},
      create: {
        userId,
        bio: 'Técnico especialista en CHAMBA Perú',
        specialty: dto.category ?? 'Servicios Generales',
      },
    });

    const created = await this.prisma.portfolioItem.create({
      data: {
        workerProfileId: profile.id,
        title: dto.title.trim(),
        description: dto.description?.trim(),
        beforeImageUrl: dto.beforeImageUrl,
        afterImageUrl: dto.afterImageUrl,
        category: dto.category?.trim(),
      },
    });
    const [signed] = await this.signPortfolioItems([created]);
    return signed;
  }

  async removePortfolioItem(userId: string, itemId: string) {
    const profile = await this.prisma.workerProfile.findUnique({
      where: { userId },
    });
    if (!profile) {
      throw new NotFoundException('Perfil de trabajador no encontrado');
    }

    const item = await this.prisma.portfolioItem.findUnique({
      where: { id: itemId },
    });
    if (!item || item.workerProfileId !== profile.id) {
      throw new NotFoundException('Caso de portafolio no encontrado');
    }

    await this.prisma.portfolioItem.delete({ where: { id: itemId } });
    return { success: true };
  }

  async getMyReviews(userId: string, limit?: number, offset?: number) {
    return this.getReviewsForUserId(userId, limit, offset);
  }

  async getReviewsByWorkerId(workerProfileId: string, limit?: number, offset?: number) {
    const profile = await this.prisma.workerProfile.findFirst({
      where: {
        OR: [{ id: workerProfileId }, { userId: workerProfileId }],
      },
      select: { userId: true },
    });
    return this.getReviewsForUserId(profile?.userId ?? workerProfileId, limit, offset);
  }

  private formatReviewerName(fullName?: string | null): string {
    const trimmed = fullName?.trim() ?? '';
    if (!trimmed || trimmed.includes('@') || /\d{6,}/.test(trimmed)) {
      return 'Cliente';
    }
    const parts = trimmed.split(/\s+/).filter(Boolean);
    if (parts.length === 0) return 'Cliente';
    if (parts.length === 1) return parts[0];
    return `${parts[0]} ${parts[1].charAt(0).toUpperCase()}.`;
  }

  private async getReviewsForUserId(userId: string, limit = 50, offset = 0) {
    const safeLimit = Number.isFinite(limit)
      ? Math.min(Math.max(Math.trunc(limit), 1), 100)
      : 50;
    const safeOffset = Number.isFinite(offset)
      ? Math.max(Math.trunc(offset), 0)
      : 0;

    const where = {
      toUserId: userId,
      jobRequest: {
        worker: { userId },
        clientId: { not: userId },
      },
    };

    const [total, agg, ratings] = await Promise.all([
      this.prisma.rating.count({ where }),
      this.prisma.rating.aggregate({
        where,
        _avg: { stars: true },
      }),
      this.prisma.rating.findMany({
        where,
        orderBy: { createdAt: 'desc' },
        skip: safeOffset,
        take: safeLimit,
      }),
    ]);

    const average =
      total > 0 && agg._avg.stars != null
        ? Number(agg._avg.stars.toFixed(1))
        : 0;

    if (ratings.length === 0) {
      return { total, average, items: [] };
    }

    const authorIds = [...new Set(ratings.map((r) => r.fromUserId))];
    const authors = await this.prisma.user.findMany({
      where: { id: { in: authorIds } },
      select: { id: true, fullName: true },
    });
    const authorMap = new Map(authors.map((a) => [a.id, a.fullName]));

    const items = ratings.map((r) => ({
      id: r.id,
      clientName: this.formatReviewerName(authorMap.get(r.fromUserId)),
      rating: r.stars,
      comment: r.comment?.trim() ?? '',
      createdAt: r.createdAt.toISOString(),
    }));

    return { total, average, items };
  }
}
