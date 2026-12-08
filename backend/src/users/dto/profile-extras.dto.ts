import { ApiProperty, ApiPropertyOptional } from '@nestjs/swagger';
import { IsBoolean, IsNotEmpty, IsNumber, IsOptional, IsString } from 'class-validator';

export class CreateSavedAddressDto {
  @ApiProperty({ example: 'Casa' })
  @IsString()
  @IsNotEmpty()
  label: string;

  @ApiProperty({ example: 'Calle Los Pinos 342, Dpto 201' })
  @IsString()
  @IsNotEmpty()
  address: string;

  @ApiProperty({ example: 'Santa Victoria, Chiclayo' })
  @IsString()
  @IsNotEmpty()
  district: string;

  @ApiPropertyOptional({ example: 'Frente al parque principal' })
  @IsString()
  @IsOptional()
  reference?: string;

  @ApiPropertyOptional({ example: -6.7824 })
  @IsNumber()
  @IsOptional()
  latitude?: number;

  @ApiPropertyOptional({ example: -79.8415 })
  @IsNumber()
  @IsOptional()
  longitude?: number;

  @ApiPropertyOptional({ example: true })
  @IsBoolean()
  @IsOptional()
  isDefault?: boolean;
}

export class CreateSavedPaymentMethodDto {
  @ApiProperty({ example: 'YAPE', enum: ['YAPE', 'PLIN', 'TARJETA', 'EFECTIVO'] })
  @IsString()
  @IsNotEmpty()
  type: string;

  @ApiProperty({ example: 'Yape Personal' })
  @IsString()
  @IsNotEmpty()
  label: string;

  @ApiPropertyOptional({ example: '4242' })
  @IsString()
  @IsOptional()
  last4?: string;

  @ApiPropertyOptional({ example: true })
  @IsBoolean()
  @IsOptional()
  isDefault?: boolean;
}
