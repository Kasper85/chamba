import { Body, Controller, Delete, Param, Post, UseGuards } from '@nestjs/common';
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

@ApiTags('Notifications (FCM Push)')
@ApiBearerAuth()
@UseGuards(JwtAuthGuard)
@Controller('notifications')
export class NotificationsController {
  constructor(private readonly notificationsService: NotificationsService) {}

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
