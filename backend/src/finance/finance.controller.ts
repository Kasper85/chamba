import { Body, Controller, Get, HttpCode, HttpStatus, Param, Post, UseGuards } from '@nestjs/common';
import { ApiBearerAuth, ApiOperation, ApiResponse, ApiTags } from '@nestjs/swagger';
import { FinanceService } from './finance.service.js';
import { JwtAuthGuard } from '../auth/guards/jwt-auth.guard.js';
import { RolesGuard } from '../auth/guards/roles.guard.js';
import { Roles } from '../auth/decorators/roles.decorator.js';
import { CurrentUser } from '../auth/decorators/current-user.decorator.js';
import { HoldEscrowDto } from './dto/hold-escrow.dto.js';
import { ReleaseEscrowDto } from './dto/release-escrow.dto.js';
import { RefundEscrowDto } from './dto/refund-escrow.dto.js';
import { DepositWalletDto } from './dto/deposit-wallet.dto.js';
import { TopupWalletDto } from './dto/topup-wallet.dto.js';
import { WithdrawWalletDto } from './dto/withdraw-wallet.dto.js';

@ApiTags('Finance & Escrow (FinTech)')
@Controller('finance')
export class FinanceController {
  constructor(private readonly financeService: FinanceService) {}

  @Get('wallet')
  @UseGuards(JwtAuthGuard)
  @ApiBearerAuth()
  @ApiOperation({
    summary: 'Consultar saldo y Libro Mayor inmutable del usuario autenticado',
    description:
      'Calcula el saldo disponible y saldo en custodia sumando estrictamente las entradas del Ledger inmutable.',
  })
  @ApiResponse({ status: 200, description: 'Resumen financiero de la billetera' })
  async getMyWallet(@CurrentUser() user: { id: string }) {
    return this.financeService.getWalletSummary(user.id);
  }

  @Post('escrow/hold')
  @UseGuards(JwtAuthGuard, RolesGuard)
  @Roles('SUPPORT', 'ADMIN')
  @ApiBearerAuth()
  @ApiOperation({
    summary: 'Retener fondos en Escrow cuando el cliente acepta una propuesta',
    description:
      'Ejecuta una transacción ACID con SELECT FOR UPDATE para retener los fondos de forma segura.',
  })
  @ApiResponse({ status: 201, description: 'Fondos retenidos en custodia exitosamente' })
  @ApiResponse({ status: 400, description: 'Saldo insuficiente en billetera' })
  @ApiResponse({ status: 409, description: 'Ya existe retención activa para este trabajo' })
  async holdEscrow(
    @CurrentUser() user: { id: string },
    @Body() dto: HoldEscrowDto,
  ) {
    return this.financeService.holdFundsInEscrow(
      user.id,
      dto.jobRequestId,
      dto.amount,
      dto.description,
    );
  }

  @Post('escrow/release')
  @HttpCode(HttpStatus.OK)
  @UseGuards(JwtAuthGuard, RolesGuard)
  @Roles('SUPPORT', 'ADMIN')
  @ApiBearerAuth()
  @ApiOperation({
    summary: 'Liberar fondos retenidos en Escrow al técnico tras confirmar culminación del trabajo',
    description:
      'Acredita el pago en la billetera del técnico y cierra el ciclo de custodia de forma transaccional.',
  })
  @ApiResponse({ status: 200, description: 'Fondos liberados exitosamente al técnico' })
  @ApiResponse({ status: 404, description: 'No se encontraron fondos retenidos para esta solicitud' })
  @ApiResponse({ status: 409, description: 'Fondos ya liberados previamente' })
  async releaseEscrow(
    @CurrentUser() user: { id: string },
    @Body() dto: ReleaseEscrowDto,
  ) {
    return this.financeService.releaseEscrow(
      user.id,
      dto.workerUserId,
      dto.jobRequestId,
      dto.amount,
    );
  }

  @Post('escrow/refund')
  @HttpCode(HttpStatus.OK)
  @UseGuards(JwtAuthGuard, RolesGuard)
  @Roles('SUPPORT', 'ADMIN')
  @ApiBearerAuth()
  @ApiOperation({
    summary: 'Reembolsar fondos de Escrow al cliente (con compensación opcional al técnico)',
    description:
      'Reembolsa los fondos en custodia al cliente. Si el técnico ya estaba en camino, se transfiere una compensación del 10% (mín S/. 5, máx S/. 20) al técnico.',
  })
  @ApiResponse({ status: 200, description: 'Fondos de garantía reembolsados exitosamente' })
  @ApiResponse({ status: 404, description: 'No se encontraron fondos retenidos para esta solicitud' })
  @ApiResponse({ status: 409, description: 'Fondos ya liberados o reembolsados previamente' })
  async refundEscrow(
    @CurrentUser() user: { id: string },
    @Body() dto: RefundEscrowDto,
  ) {
    return this.financeService.refundEscrow(
      user.id,
      dto.jobRequestId,
      dto.isWorkerOnTheWay ?? false,
      dto.workerUserId,
    );
  }

  @Post('deposit')
  @UseGuards(JwtAuthGuard, RolesGuard)
  @Roles('SUPPORT', 'ADMIN')
  @ApiBearerAuth()
  @ApiOperation({
    summary: 'Acreditar fondos directamente a la billetera (restringido a SUPPORT/ADMIN)',
  })
  @ApiResponse({ status: 201, description: 'Fondos acreditados en el Libro Mayor' })
  @ApiResponse({ status: 403, description: 'Solo soporte o administrador puede acreditar saldo libre' })
  async deposit(
    @CurrentUser() user: { id: string },
    @Body() dto: DepositWalletDto,
  ) {
    return this.financeService.depositFunds(
      user.id,
      dto.amount,
      dto.description,
      dto.jobRequestId,
    );
  }

  @Post('topup')
  @UseGuards(JwtAuthGuard)
  @ApiBearerAuth()
  @ApiOperation({
    summary: 'Cargar saldo en la billetera propia del usuario autenticado (máx. S/ 500 por carga, tope S/ 2000)',
  })
  @ApiResponse({ status: 201, description: 'Saldo cargado en el Libro Mayor' })
  @ApiResponse({ status: 400, description: 'Monto fuera de rango o supera saldo máximo de S/ 2000' })
  @ApiResponse({ status: 403, description: 'Carga de saldo deshabilitada (DISABLE_SELF_TOPUP=true)' })
  async topup(
    @CurrentUser() user: { id: string },
    @Body() dto: TopupWalletDto,
  ) {
    return this.financeService.topupSelfWallet(user.id, dto.amount);
  }

  @Post('withdraw')
  @UseGuards(JwtAuthGuard)
  @ApiBearerAuth()
  @ApiOperation({
    summary: 'Registrar solicitud de retiro de saldo disponible a Yape/Plin (V3)',
  })
  @ApiResponse({ status: 201, description: 'Solicitud de retiro registrada en el Libro Mayor' })
  @ApiResponse({ status: 400, description: 'Saldo insuficiente o datos inválidos' })
  async withdraw(
    @CurrentUser() user: { id: string },
    @Body() dto: WithdrawWalletDto,
  ) {
    return this.financeService.withdrawFunds(
      user.id,
      dto.amount,
      dto.destination,
      dto.idempotencyKey,
    );
  }

  @Get('audit/jobs/:jobId')
  @UseGuards(JwtAuthGuard)
  @ApiBearerAuth()
  @ApiOperation({
    summary: 'Auditoría financiera y comprobación de invariante del ledger para una chamba (§2, §8 L13)',
    description: 'Devuelve saldos reales de cliente, técnico y tesorería, junto con todos los asientos del Ledger.',
  })
  async getJobFinancialAudit(
    @CurrentUser() user: { id: string; role?: string },
    @Param('jobId') jobId: string,
  ) {
    return this.financeService.getWalletsOverviewForJob(jobId, user);
  }
}
