import {
  Body,
  Controller,
  Get,
  Param,
  Patch,
  Post,
  UseGuards,
} from '@nestjs/common';
import { ApiBearerAuth, ApiOperation, ApiTags } from '@nestjs/swagger';
import { JwtAuthGuard } from '../auth/guards/jwt-auth.guard.js';
import { RolesGuard } from '../auth/guards/roles.guard.js';
import { Roles } from '../auth/decorators/roles.decorator.js';
import { CurrentUser } from '../auth/decorators/current-user.decorator.js';
import { SupportService } from './support.service.js';
import { CreateTicketDto } from './dto/create-ticket.dto.js';
import { UpdateTicketStatusDto } from './dto/update-ticket-status.dto.js';

@ApiTags('Support')
@Controller('support')
@UseGuards(JwtAuthGuard)
@ApiBearerAuth()
export class SupportController {
  constructor(private readonly supportService: SupportService) {}

  @Post('tickets')
  @ApiOperation({ summary: 'Crear un ticket de soporte' })
  createTicket(
    @CurrentUser() user: { id: string },
    @Body() dto: CreateTicketDto,
  ) {
    return this.supportService.createTicket(user.id, dto);
  }

  @Get('tickets/me')
  @ApiOperation({ summary: 'Listar mis tickets de soporte' })
  getMyTickets(@CurrentUser() user: { id: string }) {
    return this.supportService.getMyTickets(user.id);
  }

  @Get('tickets')
  @UseGuards(RolesGuard)
  @Roles('SUPPORT', 'ADMIN')
  @ApiOperation({ summary: 'Listar todos los tickets (solo Soporte/Admin)' })
  getAllTickets() {
    return this.supportService.getAllTickets();
  }

  @Patch('tickets/:id/status')
  @UseGuards(RolesGuard)
  @Roles('SUPPORT', 'ADMIN')
  @ApiOperation({ summary: 'Actualizar estado de un ticket (solo Soporte/Admin)' })
  updateTicketStatus(
    @Param('id') id: string,
    @Body() dto: UpdateTicketStatusDto,
  ) {
    return this.supportService.updateTicketStatus(id, dto.status);
  }

  @Get('disputes/summary')
  @UseGuards(RolesGuard)
  @Roles('SUPPORT', 'ADMIN')
  @ApiOperation({ summary: 'Resumen de disputas pendientes y vencidas (>48h) para soporte' })
  getDisputesSummary() {
    return this.supportService.getDisputesSummary();
  }

  @Get('disputes')
  @UseGuards(RolesGuard)
  @Roles('SUPPORT', 'ADMIN')
  @ApiOperation({ summary: 'Listar disputas para panel de soporte (solo Soporte/Admin)' })
  getAllDisputes() {
    return this.supportService.getAllDisputes();
  }
}
