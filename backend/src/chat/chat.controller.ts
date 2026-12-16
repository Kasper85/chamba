import {
  Body,
  Controller,
  Get,
  Param,
  Post,
  UseGuards,
} from '@nestjs/common';
import { ApiBearerAuth, ApiOperation, ApiTags } from '@nestjs/swagger';
import { CurrentUser } from '../auth/decorators/current-user.decorator.js';
import { JwtAuthGuard } from '../auth/guards/jwt-auth.guard.js';
import { ChatService } from './chat.service.js';
import {
  CreateChatMessageDto,
  RespondCounterOfferDto,
} from './dto/create-chat-message.dto.js';

interface AuthenticatedUser {
  id: string;
  email?: string;
  role: string;
}

@ApiTags('Chat (Mensajería Persistente)')
@ApiBearerAuth()
@UseGuards(JwtAuthGuard)
@Controller('jobs/:jobId/messages')
export class ChatController {
  constructor(private readonly chatService: ChatService) {}

  @Get()
  @ApiOperation({ summary: 'Obtener historial de chat de una chamba' })
  getMessages(
    @CurrentUser() user: AuthenticatedUser,
    @Param('jobId') jobId: string,
  ) {
    return this.chatService.getMessages(user.id, user.role, jobId, user.email);
  }

  @Post()
  @ApiOperation({ summary: 'Enviar mensaje o contraoferta persistente en chat' })
  createMessage(
    @CurrentUser() user: AuthenticatedUser,
    @Param('jobId') jobId: string,
    @Body() dto: CreateChatMessageDto,
  ) {
    return this.chatService.createMessage(user.id, user.role, jobId, dto, user.email);
  }

  @Post(':messageId/respond')
  @ApiOperation({ summary: 'Aceptar o rechazar una contraoferta en chat' })
  respondCounterOffer(
    @CurrentUser() user: AuthenticatedUser,
    @Param('jobId') jobId: string,
    @Param('messageId') messageId: string,
    @Body() dto: RespondCounterOfferDto,
  ) {
    return this.chatService.respondToCounterOffer(
      user.id,
      user.role,
      jobId,
      messageId,
      dto.accept,
      user.email,
    );
  }
}
