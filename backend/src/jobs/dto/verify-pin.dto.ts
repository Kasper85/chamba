import { ApiProperty } from '@nestjs/swagger';
import { IsNotEmpty, IsString, Length } from 'class-validator';

export class VerifyPinDto {
  @ApiProperty({ example: '4821', description: 'PIN de seguridad de 4 dígitos entregado por el cliente' })
  @IsString()
  @IsNotEmpty({ message: 'El PIN es obligatorio' })
  @Length(4, 4, { message: 'El PIN debe tener exactamente 4 dígitos' })
  pin: string;
}
