import {
  BadRequestException,
  ConflictException,
  Injectable,
  NotFoundException,
  Optional,
  UnauthorizedException,
} from '@nestjs/common';
import { ConfigService } from '@nestjs/config';
import { JobStatus } from '@prisma/client';
import * as bcrypt from 'bcrypt';
import { PrismaService } from '../prisma/prisma.service.js';
import { isSupportUser } from '../auth/utils/support-user.util.js';
import { ChangePasswordDto, UpdateUserDto } from './dto/update-user.dto.js';
import {
  CreateSavedAddressDto,
  CreateSavedPaymentMethodDto,
} from './dto/profile-extras.dto.js';

@Injectable()
export class UsersService {
  constructor(
    private prisma: PrismaService,
    @Optional() private readonly configService?: ConfigService,
  ) {}

  async findMe(userId: string) {
    const user = await this.prisma.user.findUnique({
      where: { id: userId },
      include: { workerProfile: { omit: { dni: false } } },
    });

    if (!user) {
      throw new NotFoundException('Usuario no encontrado');
    }

    const { passwordHash: _, ...safeUser } = user;
    return {
      ...safeUser,
      isSupport: isSupportUser(safeUser, this.configService),
    };
  }

  async updateMe(userId: string, updateDto: UpdateUserDto) {
    const user = await this.prisma.user.update({
      where: { id: userId },
      data: {
        ...(updateDto.fullName ? { fullName: updateDto.fullName.trim() } : {}),
        ...(updateDto.phone !== undefined ? { phone: updateDto.phone?.trim() } : {}),
        ...(updateDto.district !== undefined ? { district: updateDto.district?.trim() } : {}),
        ...(updateDto.address !== undefined ? { address: updateDto.address?.trim() } : {}),
      },
      include: { workerProfile: { omit: { dni: false } } },
    });

    const { passwordHash: _, ...safeUser } = user;
    return {
      ...safeUser,
      isSupport: isSupportUser(safeUser, this.configService),
    };
  }

  async changePassword(userId: string, dto: ChangePasswordDto) {
    if (/\s/.test(dto.newPassword)) {
      throw new BadRequestException('La nueva contraseña no puede contener espacios');
    }

    const user = await this.prisma.user.findUnique({ where: { id: userId } });
    if (!user) {
      throw new NotFoundException('Usuario no encontrado');
    }

    const isValid = await bcrypt.compare(dto.currentPassword, user.passwordHash);
    if (!isValid) {
      throw new UnauthorizedException('La contraseña actual es incorrecta');
    }

    const nextHash = await bcrypt.hash(dto.newPassword, 10);
    await this.prisma.user.update({
      where: { id: userId },
      data: { passwordHash: nextHash },
    });

    return {
      success: true,
      message: 'Contraseña actualizada correctamente',
    };
  }

  // --- Saved Addresses CRUD ---
  async listAddresses(userId: string) {
    return this.prisma.savedAddress.findMany({
      where: { userId },
      orderBy: [{ isDefault: 'desc' }, { createdAt: 'desc' }],
    });
  }

  async createAddress(userId: string, dto: CreateSavedAddressDto) {
    if (dto.isDefault) {
      await this.prisma.savedAddress.updateMany({
        where: { userId },
        data: { isDefault: false },
      });
    }
    return this.prisma.savedAddress.create({
      data: {
        userId,
        label: dto.label.trim(),
        address: dto.address.trim(),
        district: dto.district.trim(),
        reference: dto.reference?.trim(),
        latitude: dto.latitude,
        longitude: dto.longitude,
        isDefault: dto.isDefault ?? false,
      },
    });
  }

  async setDefaultAddress(userId: string, addressId: string) {
    const existing = await this.prisma.savedAddress.findUnique({
      where: { id: addressId },
    });
    if (!existing || existing.userId !== userId) {
      throw new NotFoundException('Dirección no encontrada');
    }
    await this.prisma.savedAddress.updateMany({
      where: { userId },
      data: { isDefault: false },
    });
    return this.prisma.savedAddress.update({
      where: { id: addressId },
      data: { isDefault: true },
    });
  }

  async deleteAddress(userId: string, addressId: string) {
    const existing = await this.prisma.savedAddress.findUnique({
      where: { id: addressId },
    });
    if (!existing || existing.userId !== userId) {
      throw new NotFoundException('Dirección no encontrada');
    }
    await this.prisma.savedAddress.delete({ where: { id: addressId } });
    return { success: true };
  }

  // --- Saved Payment Methods CRUD ---
  async listPaymentMethods(userId: string) {
    return this.prisma.savedPaymentMethod.findMany({
      where: { userId },
      orderBy: [{ isDefault: 'desc' }, { createdAt: 'desc' }],
    });
  }

  async createPaymentMethod(userId: string, dto: CreateSavedPaymentMethodDto) {
    if (dto.isDefault) {
      await this.prisma.savedPaymentMethod.updateMany({
        where: { userId },
        data: { isDefault: false },
      });
    }
    return this.prisma.savedPaymentMethod.create({
      data: {
        userId,
        type: dto.type.trim().toUpperCase(),
        label: dto.label.trim(),
        last4: dto.last4?.trim(),
        isDefault: dto.isDefault ?? false,
      },
    });
  }

  async setDefaultPaymentMethod(userId: string, methodId: string) {
    const existing = await this.prisma.savedPaymentMethod.findUnique({
      where: { id: methodId },
    });
    if (!existing || existing.userId !== userId) {
      throw new NotFoundException('Método de pago no encontrado');
    }
    await this.prisma.savedPaymentMethod.updateMany({
      where: { userId },
      data: { isDefault: false },
    });
    return this.prisma.savedPaymentMethod.update({
      where: { id: methodId },
      data: { isDefault: true },
    });
  }

  async deletePaymentMethod(userId: string, methodId: string) {
    const existing = await this.prisma.savedPaymentMethod.findUnique({
      where: { id: methodId },
    });
    if (!existing || existing.userId !== userId) {
      throw new NotFoundException('Método de pago no encontrado');
    }
    await this.prisma.savedPaymentMethod.delete({ where: { id: methodId } });
    return { success: true };
  }

  async deleteMe(userId: string) {
    const user = await this.prisma.user.findUnique({
      where: { id: userId },
      include: { workerProfile: { select: { id: true } } },
    });
    if (!user) {
      throw new NotFoundException('Usuario no encontrado');
    }

    const activeStatuses: JobStatus[] = [
      JobStatus.ACEPTADA,
      JobStatus.EN_CAMINO,
      JobStatus.EN_SITIO,
      JobStatus.EN_EJECUCION,
      JobStatus.POR_CONFIRMAR,
      JobStatus.EN_DISPUTA,
    ];

    const activeJob = await this.prisma.jobRequest.findFirst({
      where: {
        status: { in: activeStatuses },
        OR: [
          { clientId: userId },
          ...(user.workerProfile
            ? [{ workerId: user.workerProfile.id }]
            : []),
        ],
      },
      select: { id: true, status: true },
    });

    if (activeJob) {
      throw new ConflictException(
        'No puedes eliminar tu cuenta mientras tengas una chamba activa o en disputa.',
      );
    }

    await this.prisma.user.delete({ where: { id: userId } });
    return {
      success: true,
      message: 'Cuenta eliminada correctamente',
    };
  }
}
