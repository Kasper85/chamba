import { Body, Controller, Delete, Get, Param, Patch, Post, UseGuards } from '@nestjs/common';
import { ApiBearerAuth, ApiOperation, ApiProperty, ApiPropertyOptional, ApiTags } from '@nestjs/swagger';
import { IsNotEmpty, IsOptional, IsString } from 'class-validator';
import { CurrentUser } from '../auth/decorators/current-user.decorator.js';
import { JwtAuthGuard } from '../auth/guards/jwt-auth.guard.js';
import { NotificationsService } from './notifications.service.js';

class RegisterDeviceTokenDto {
  @ApiProperty({ example: 'fcm-device-token-xyz' })
  @IsString()
  @IsNotEmpty()
  token: string;

  @ApiPropertyOptional({ example: 'android' })
  @IsString()
  @IsOptional()
  platform?: string;
}

@ApiTags('Notifications')
@ApiBearerAuth()
@UseGuards(JwtAuthGuard)
@Controller('notifications')
export class NotificationsController {
  constructor(private readonly notificationsService: NotificationsService) {}

  @Get()
  @ApiOperation({ summary: 'Listar notificaciones del usuario autenticado' })
  listMyNotifications(@CurrentUser() user: { id: string }) {
    return this.notificationsService.listMyNotifications(user.id);
  }

  @Post('read-all')
  @ApiOperation({ summary: 'Marcar todas las notificaciones del usuario como leídas' })
  markAllAsRead(@CurrentUser() user: { id: string }) {
    return this.notificationsService.markAllAsRead(user.id);
  }

  @Patch(':id/read')
  @ApiOperation({ summary: 'Marcar una notificación propia como leída' })
  markAsRead(
    @CurrentUser() user: { id: string },
    @Param('id') id: string,
  ) {
    return this.notificationsService.markAsRead(user.id, id);
  }

  @Post('device-token')
  @ApiOperation({ summary: 'Registrar token FCM del dispositivo para notificaciones push' })
  registerToken(
    @CurrentUser() user: { id: string },
    @Body() dto: RegisterDeviceTokenDto,
  ) {
    return this.notificationsService.registerDeviceToken(
      user.id,
      dto.token,
      dto.platform ?? 'android',
    );
  }

  @Delete('device-token/:token')
  @ApiOperation({ summary: 'Eliminar token FCM al cerrar sesión' })
  unregisterToken(
    @CurrentUser() user: { id: string },
    @Param('token') token: string,
  ) {
    return this.notificationsService.unregisterDeviceToken(user.id, token);
  }
}
