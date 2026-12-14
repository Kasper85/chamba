import { ApiProperty, ApiPropertyOptional } from '@nestjs/swagger';
import { IsNotEmpty, IsNumber, IsOptional, IsString, Matches, Min } from 'class-validator';

export class WithdrawWalletDto {
  @ApiProperty({
    example: 50,
    minimum: 1,
    description: 'Monto en Soles a retirar de la billetera disponible',
  })
  @IsNumber()
  @Min(1, { message: 'El monto mínimo de retiro es S/ 1.00' })
  amount: number;

  @ApiProperty({
    example: '999888777',
    description: 'Número celular Yape/Plin de 9 dígitos',
  })
  @IsString()
  @IsNotEmpty({ message: 'El número Yape/Plin es obligatorio' })
  @Matches(/^9\d{8}$/, {
    message: 'Ingresa un número Yape/Plin válido de 9 dígitos (ej. 999888777)',
  })
  destination: string;

  @ApiPropertyOptional({
    description: 'Clave de idempotencia para evitar retiros duplicados ante doble toque',
  })
  @IsOptional()
  @IsString()
  idempotencyKey?: string;
}
