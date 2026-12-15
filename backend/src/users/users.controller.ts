import { Body, Controller, Delete, Get, Param, Patch, Post, UseGuards } from '@nestjs/common';
import { ApiBearerAuth, ApiOperation, ApiResponse, ApiTags } from '@nestjs/swagger';
import { UsersService } from './users.service.js';
import { JwtAuthGuard } from '../auth/guards/jwt-auth.guard.js';
import { CurrentUser } from '../auth/decorators/current-user.decorator.js';
import { ChangePasswordDto, UpdateUserDto } from './dto/update-user.dto.js';
import {
  CreateSavedAddressDto,
  CreateSavedPaymentMethodDto,
} from './dto/profile-extras.dto.js';

@ApiTags('Users')
@ApiBearerAuth()
@UseGuards(JwtAuthGuard)
@Controller('users')
export class UsersController {
  constructor(private usersService: UsersService) {}

  @Get('me')
  @ApiOperation({ summary: 'Obtener información del usuario autenticado' })
  @ApiResponse({ status: 200, description: 'Datos del usuario autenticado' })
  @ApiResponse({ status: 401, description: 'No autenticado o token inválido' })
  async getMe(@CurrentUser() user: { id: string }) {
    return this.usersService.findMe(user.id);
  }

  @Patch('me')
  @ApiOperation({ summary: 'Actualizar perfil del usuario autenticado' })
  @ApiResponse({ status: 200, description: 'Perfil de usuario actualizado exitosamente' })
  @ApiResponse({ status: 401, description: 'No autenticado o token inválido' })
  async updateMe(@CurrentUser() user: { id: string }, @Body() updateDto: UpdateUserDto) {
    return this.usersService.updateMe(user.id, updateDto);
  }

  @Patch('me/password')
  @ApiOperation({ summary: 'Cambiar contraseña del usuario autenticado' })
  @ApiResponse({ status: 200, description: 'Contraseña actualizada correctamente' })
  @ApiResponse({ status: 401, description: 'Contraseña actual incorrecta' })
  async changePassword(
    @CurrentUser() user: { id: string },
    @Body() dto: ChangePasswordDto,
  ) {
    return this.usersService.changePassword(user.id, dto);
  }

  @Delete('me')
  @ApiOperation({ summary: 'Eliminar permanentemente la cuenta del usuario autenticado' })
  @ApiResponse({ status: 200, description: 'Cuenta eliminada correctamente' })
  @ApiResponse({ status: 409, description: 'El usuario tiene chambas activas o en disputa' })
  async deleteMe(@CurrentUser() user: { id: string }) {
    return this.usersService.deleteMe(user.id);
  }

  @Get('me/addresses')
  @ApiOperation({ summary: 'Listar direcciones guardadas del usuario' })
  listAddresses(@CurrentUser() user: { id: string }) {
    return this.usersService.listAddresses(user.id);
  }

  @Post('me/addresses')
  @ApiOperation({ summary: 'Guardar una nueva dirección' })
  createAddress(
    @CurrentUser() user: { id: string },
    @Body() dto: CreateSavedAddressDto,
  ) {
    return this.usersService.createAddress(user.id, dto);
  }

  @Patch('me/addresses/:id/default')
  @ApiOperation({ summary: 'Marcar dirección como predeterminada' })
  setDefaultAddress(@CurrentUser() user: { id: string }, @Param('id') id: string) {
    return this.usersService.setDefaultAddress(user.id, id);
  }

  @Delete('me/addresses/:id')
  @ApiOperation({ summary: 'Eliminar dirección guardada' })
  deleteAddress(@CurrentUser() user: { id: string }, @Param('id') id: string) {
    return this.usersService.deleteAddress(user.id, id);
  }

  @Get('me/payment-methods')
  @ApiOperation({ summary: 'Listar métodos de pago guardados' })
  listPaymentMethods(@CurrentUser() user: { id: string }) {
    return this.usersService.listPaymentMethods(user.id);
  }

  @Post('me/payment-methods')
  @ApiOperation({ summary: 'Guardar un método de pago' })
  createPaymentMethod(
    @CurrentUser() user: { id: string },
    @Body() dto: CreateSavedPaymentMethodDto,
  ) {
    return this.usersService.createPaymentMethod(user.id, dto);
  }

  @Patch('me/payment-methods/:id/default')
  @ApiOperation({ summary: 'Marcar método de pago como predeterminado' })
  setDefaultPaymentMethod(@CurrentUser() user: { id: string }, @Param('id') id: string) {
    return this.usersService.setDefaultPaymentMethod(user.id, id);
  }

  @Delete('me/payment-methods/:id')
  @ApiOperation({ summary: 'Eliminar método de pago guardado' })
  deletePaymentMethod(@CurrentUser() user: { id: string }, @Param('id') id: string) {
    return this.usersService.deletePaymentMethod(user.id, id);
  }
}
