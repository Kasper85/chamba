import { ApiPropertyOptional } from '@nestjs/swagger';
import { IsIn, IsOptional } from 'class-validator';

export class AcceptBidDto {
  @ApiPropertyOptional({
    enum: ['YAPE_PLIN_DEMO', 'TARJETA_DEMO'],
    description: 'Método de pago simulado para recarga exacta si el saldo no alcanza',
  })
  @IsOptional()
  @IsIn(['YAPE_PLIN_DEMO', 'TARJETA_DEMO'], {
    message: 'paymentMethod debe ser YAPE_PLIN_DEMO o TARJETA_DEMO',
  })
  paymentMethod?: 'YAPE_PLIN_DEMO' | 'TARJETA_DEMO';
}
