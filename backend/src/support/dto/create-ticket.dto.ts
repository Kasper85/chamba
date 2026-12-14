import { IsNotEmpty, IsOptional, IsString, IsUUID, MaxLength } from 'class-validator';
import { ApiProperty, ApiPropertyOptional } from '@nestjs/swagger';

export class CreateTicketDto {
  @ApiProperty({ example: 'Problema con mi pago o servicio' })
  @IsString()
  @IsNotEmpty({ message: 'El asunto es obligatorio' })
  @MaxLength(120)
  subject: string;

  @ApiProperty({ example: 'El técnico no pudo completar el trabajo y necesito ayuda.' })
  @IsString()
  @IsNotEmpty({ message: 'El mensaje es obligatorio' })
  @MaxLength(2000)
  message: string;

  @ApiPropertyOptional({ description: 'ID opcional del trabajo relacionado' })
  @IsOptional()
  @IsUUID()
  jobRequestId?: string;
}
