import { ApiProperty } from '@nestjs/swagger';
import { IsNumber, Max, Min } from 'class-validator';

export class TopupWalletDto {
  @ApiProperty({
    example: 100,
    minimum: 1,
    maximum: 500,
    description: 'Monto en Soles a cargar a la billetera propia (máx. S/ 500 por carga)',
  })
  @IsNumber()
  @Min(1, { message: 'El monto mínimo a cargar es S/ 1.00' })
  @Max(500, { message: 'El monto máximo por carga es S/ 500.00' })
  amount: number;
}
