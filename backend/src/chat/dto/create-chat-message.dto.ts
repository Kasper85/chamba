import { ApiProperty, ApiPropertyOptional } from '@nestjs/swagger';
import {
  IsBoolean,
  IsNotEmpty,
  IsNumber,
  IsOptional,
  IsString,
  Min,
} from 'class-validator';

export class CreateChatMessageDto {
  @ApiProperty({ example: 'Hola, ¿a qué hora llegas?' })
  @IsString()
  @IsNotEmpty()
  text: string;

  @ApiPropertyOptional({ example: false })
  @IsBoolean()
  @IsOptional()
  isCounterOffer?: boolean;

  @ApiPropertyOptional({ example: 65.0 })
  @IsNumber()
  @Min(20.0)
  @IsOptional()
  offerAmount?: number;
}

export class RespondCounterOfferDto {
  @ApiProperty({ example: true })
  @IsBoolean()
  accept: boolean;
}
