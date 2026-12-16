import {
  BadRequestException,
  Injectable,
  ConflictException,
  Logger,
  Optional,
  UnauthorizedException,
  InternalServerErrorException,
} from '@nestjs/common';
import { ConfigService } from '@nestjs/config';
import { JwtService } from '@nestjs/jwt';
import * as bcrypt from 'bcrypt';
import * as crypto from 'node:crypto';
import { PrismaService } from '../prisma/prisma.service.js';
import { RegisterDto } from './dto/register.dto.js';
import { LoginDto } from './dto/login.dto.js';
import { GoogleLoginDto, ResetPasswordDto, VerifyEmailDto } from './dto/auth-extras.dto.js';
import { isSupportUser } from './utils/support-user.util.js';

@Injectable()
export class AuthService {
  private readonly logger = new Logger(AuthService.name);
  private readonly otpAttempts = new Map<string, { count: number; lockedUntil: number }>();

  constructor(
    private prisma: PrismaService,
    private jwtService: JwtService,
    @Optional() private readonly configService?: ConfigService,
  ) {}

  async register(registerDto: RegisterDto) {
    const existing = await this.prisma.user.findUnique({
      where: { email: registerDto.email.toLowerCase().trim() },
    });

    if (existing) {
      throw new ConflictException('El correo electrónico ya se encuentra registrado');
    }

    const saltRounds = 10;
    const passwordHash = await bcrypt.hash(registerDto.password, saltRounds);

    try {
      const user = await this.prisma.user.create({
        data: {
          fullName: registerDto.fullName.trim(),
          email: registerDto.email.toLowerCase().trim(),
          passwordHash,
          phone: registerDto.phone?.trim(),
          district: registerDto.district?.trim(),
          address: registerDto.address?.trim(),
        },
        include: { workerProfile: { omit: { dni: false } } },
      });

      const { passwordHash: _, ...safeUser } = user;
      const accessToken = this.generateToken(safeUser.id, safeUser.email);

      return {
        message: 'Usuario registrado exitosamente',
        user: { ...safeUser, isSupport: isSupportUser(safeUser, this.configService) },
        accessToken,
      };
    } catch {
      throw new InternalServerErrorException('Error al crear la cuenta de usuario');
    }
  }

  async login(loginDto: LoginDto) {
    const email = loginDto.email.toLowerCase().trim();
    const user = await this.prisma.user.findUnique({
      where: { email },
      include: { workerProfile: { omit: { dni: false } } },
    });

    if (!user) {
      throw new UnauthorizedException('Credenciales inválidas');
    }

    if (user.status !== 'ACTIVE') {
      throw new UnauthorizedException('Esta cuenta está inactiva o suspendida');
    }

    const isPasswordValid = await bcrypt.compare(loginDto.password, user.passwordHash);
    if (!isPasswordValid) {
      throw new UnauthorizedException('Credenciales inválidas');
    }

    const { passwordHash: _, ...safeUser } = user;
    const accessToken = this.generateToken(safeUser.id, safeUser.email);

    return {
      message: 'Inicio de sesión exitoso',
      user: { ...safeUser, isSupport: isSupportUser(safeUser, this.configService) },
      accessToken,
    };
  }

  private generateToken(userId: string, email: string): string {
    const payload = { sub: userId, email };
    return this.jwtService.sign(payload);
  }

  private hashOtp(code: string): string {
    return crypto.createHash('sha256').update(code.trim()).digest('hex');
  }

  async requestOtp(rawEmail: string, purpose: 'RESET_PASSWORD' | 'VERIFY_ACCOUNT') {
    const email = rawEmail.toLowerCase().trim();
    const user = await this.prisma.user.findUnique({ where: { email } });
    if (!user) {
      // No revelar existencia de cuentas en recuperación
      return {
        message: 'Si el correo existe, enviamos un código de verificación.',
        deliveryMode: process.env.SMTP_HOST ? 'smtp' : 'dev_fallback',
      };
    }

    const code = String(crypto.randomInt(100000, 999999));
    await this.prisma.otpCode.create({
      data: {
        email,
        codeHash: this.hashOtp(code),
        purpose,
        expiresAt: new Date(Date.now() + 15 * 60 * 1000),
      },
    });

    if (process.env.SMTP_HOST) {
      this.logger.log(`OTP (${purpose}) generado para ${email} (SMTP configurado).`);
    } else if (process.env.NODE_ENV !== 'production') {
      this.logger.warn(`[DEV OTP ${purpose}] ${email} -> código: ${code}`);
    }

    return {
      message: 'Código OTP generado y enviado.',
      deliveryMode: process.env.SMTP_HOST ? 'smtp' : 'dev_fallback',
      ...(process.env.NODE_ENV !== 'production' ? { devCode: code } : {}),
    };
  }

  private async verifyAndConsumeOtp(
    rawEmail: string,
    code: string,
    purpose: 'RESET_PASSWORD' | 'VERIFY_ACCOUNT',
  ) {
    const email = rawEmail.toLowerCase().trim();
    const attemptKey = `${purpose}:${email}`;
    const nowMs = Date.now();
    const current = this.otpAttempts.get(attemptKey);
    if (current && current.lockedUntil > nowMs) {
      throw new BadRequestException(
        'Demasiados intentos fallidos de OTP. Espera 5 minutos para volver a intentar.',
      );
    }

    const record = await this.prisma.otpCode.findFirst({
      where: {
        email,
        purpose,
        consumedAt: null,
        expiresAt: { gt: new Date() },
      },
      orderBy: { createdAt: 'desc' },
    });

    if (!record || record.codeHash !== this.hashOtp(code)) {
      const nextCount = (current && current.lockedUntil <= nowMs ? 0 : current?.count ?? 0) + 1;
      if (nextCount >= 5) {
        this.otpAttempts.set(attemptKey, {
          count: nextCount,
          lockedUntil: nowMs + 5 * 60 * 1000,
        });
        if (record) {
          await this.prisma.otpCode.update({
            where: { id: record.id },
            data: { consumedAt: new Date() },
          });
        }
        throw new BadRequestException(
          'Superaste los 5 intentos fallidos de OTP. Solicita un código nuevo en 5 minutos.',
        );
      }
      this.otpAttempts.set(attemptKey, { count: nextCount, lockedUntil: 0 });
      throw new BadRequestException('Código OTP inválido o expirado');
    }

    this.otpAttempts.delete(attemptKey);
    await this.prisma.otpCode.update({
      where: { id: record.id },
      data: { consumedAt: new Date() },
    });
  }

  async resetPassword(dto: ResetPasswordDto) {
    await this.verifyAndConsumeOtp(dto.email, dto.code, 'RESET_PASSWORD');
    const passwordHash = await bcrypt.hash(dto.newPassword, 10);
    await this.prisma.user.update({
      where: { email: dto.email.toLowerCase().trim() },
      data: { passwordHash },
    });
    return { message: 'Contraseña actualizada exitosamente' };
  }

  async verifyEmail(dto: VerifyEmailDto) {
    await this.verifyAndConsumeOtp(dto.email, dto.code, 'VERIFY_ACCOUNT');
    await this.prisma.user.update({
      where: { email: dto.email.toLowerCase().trim() },
      data: { emailVerified: true },
    });
    return { message: 'Correo verificado exitosamente', emailVerified: true };
  }

  async googleLogin(dto: GoogleLoginDto) {
    const res = await fetch(
      `https://oauth2.googleapis.com/tokeninfo?id_token=${encodeURIComponent(dto.idToken)}`,
    );
    if (!res.ok) {
      throw new UnauthorizedException('Token de Google inválido o expirado');
    }

    const payload = (await res.json()) as {
      sub?: string;
      email?: string;
      name?: string;
      aud?: string;
    };

    const expectedAud = process.env.GOOGLE_CLIENT_ID?.trim();
    if (process.env.NODE_ENV === 'production' && !expectedAud) {
      throw new UnauthorizedException('Inicio de sesión con Google no configurado en el servidor');
    }
    if (expectedAud && payload.aud !== expectedAud) {
      throw new UnauthorizedException('Token de Google no corresponde a esta aplicación');
    }
    if (!payload.email || !payload.sub) {
      throw new UnauthorizedException('Token de Google incompleto');
    }

    const email = payload.email.toLowerCase().trim();
    let user = await this.prisma.user.findUnique({
      where: { email },
      include: { workerProfile: { omit: { dni: false } } },
    });

    if (!user) {
      const randomPasswordHash = await bcrypt.hash(crypto.randomBytes(24).toString('hex'), 10);
      user = await this.prisma.user.create({
        data: {
          email,
          fullName: payload.name?.trim() || email.split('@')[0],
          passwordHash: randomPasswordHash,
          googleId: payload.sub,
          emailVerified: true,
          district: dto.district?.trim() || 'Chiclayo',
        },
        include: { workerProfile: { omit: { dni: false } } },
      });
    } else {
      if (user.status !== 'ACTIVE') {
        throw new UnauthorizedException('Esta cuenta se encuentra suspendida o inactiva');
      }
      if (!user.googleId) {
        user = await this.prisma.user.update({
          where: { id: user.id },
          data: { googleId: payload.sub, emailVerified: true },
          include: { workerProfile: { omit: { dni: false } } },
        });
      }
    }

    const { passwordHash: _, ...safeUser } = user;
    const accessToken = this.generateToken(safeUser.id, safeUser.email);
    return {
      message: 'Inicio de sesión con Google exitoso',
      user: { ...safeUser, isSupport: isSupportUser(safeUser, this.configService) },
      accessToken,
    };
  }
}
