import { Injectable, NotFoundException } from '@nestjs/common';
import { PrismaService } from '../prisma/prisma.service.js';
import { UpsertWorkerProfileDto } from './dto/upsert-worker-profile.dto.js';
import { CreatePortfolioItemDto } from './dto/portfolio-item.dto.js';

@Injectable()
export class WorkerProfileService {
  constructor(private prisma: PrismaService) {}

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

    return this.prisma.portfolioItem.findMany({
      where: { workerProfileId: profile.id },
      orderBy: { createdAt: 'desc' },
    });
  }

  async getPortfolioByWorkerId(workerProfileId: string) {
    return this.prisma.portfolioItem.findMany({
      where: {
        OR: [
          { workerProfileId },
          { workerProfile: { userId: workerProfileId } },
        ],
      },
      orderBy: { createdAt: 'desc' },
    });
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

    return this.prisma.portfolioItem.create({
      data: {
        workerProfileId: profile.id,
        title: dto.title.trim(),
        description: dto.description?.trim(),
        beforeImageUrl: dto.beforeImageUrl,
        afterImageUrl: dto.afterImageUrl,
        category: dto.category?.trim(),
      },
    });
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

  async getMyReviews(userId: string) {
    return this.getReviewsForUserId(userId);
  }

  async getReviewsByWorkerId(workerProfileId: string) {
    const profile = await this.prisma.workerProfile.findFirst({
      where: {
        OR: [{ id: workerProfileId }, { userId: workerProfileId }],
      },
      select: { userId: true },
    });
    return this.getReviewsForUserId(profile?.userId ?? workerProfileId);
  }

  private async getReviewsForUserId(userId: string) {
    const ratings = await this.prisma.rating.findMany({
      where: { toUserId: userId },
      orderBy: { createdAt: 'desc' },
      take: 50,
    });
    if (ratings.length === 0) return [];

    const authorIds = [...new Set(ratings.map((r) => r.fromUserId))];
    const authors = await this.prisma.user.findMany({
      where: { id: { in: authorIds } },
      select: { id: true, fullName: true },
    });
    const authorMap = new Map(authors.map((a) => [a.id, a.fullName]));

    return ratings.map((r) => ({
      id: r.id,
      clientName: authorMap.get(r.fromUserId) ?? 'Cliente Verificado',
      rating: r.stars,
      comment: r.comment?.trim() || 'Servicio calificado con estrellas.',
      createdAt: r.createdAt.toISOString(),
    }));
  }
}
