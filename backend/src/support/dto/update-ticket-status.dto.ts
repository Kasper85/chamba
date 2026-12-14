import { IsEnum, IsNotEmpty } from 'class-validator';
import { ApiProperty } from '@nestjs/swagger';
import { TicketStatus } from '@prisma/client';

export class UpdateTicketStatusDto {
  @ApiProperty({ enum: TicketStatus, example: TicketStatus.EN_PROCESO })
  @IsNotEmpty()
  @IsEnum(TicketStatus, { message: 'Estado de ticket inválido' })
  status: TicketStatus;
}
