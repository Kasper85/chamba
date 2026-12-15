import 'package:flutter/material.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_typography.dart';
import '../../core/utils/phone_launcher.dart';
import '../../data/models/job_request.dart';
import '../../data/models/chat_message.dart';
import '../state/app_state.dart';
import 'job_tracking_screen.dart';

class ChatScreen extends StatefulWidget {
  final AppState appState;
  final JobRequest job;

  const ChatScreen({
    super.key,
    required this.appState,
    required this.job,
  });

  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen> {
  final _scrollController = ScrollController();
  final _messageController = TextEditingController();

  @override
  void initState() {
    super.initState();
    widget.appState.addListener(_onStateChange);
    widget.appState.joinJobRoom(widget.job.id);
    widget.appState.fetchChatMessages(widget.job.id);
    WidgetsBinding.instance.addPostFrameCallback((_) => _scrollToBottom());
  }

  void _onStateChange() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _scrollController.dispose();
    _messageController.dispose();
    widget.appState.removeListener(_onStateChange);
    super.dispose();
  }

  void _sendMessage() {
    final text = _messageController.text.trim();
    if (text.isEmpty) return;
    _messageController.clear();
    widget.appState.sendChatMessage(
      jobId: widget.job.id,
      text: text,
    );
    WidgetsBinding.instance.addPostFrameCallback((_) => _scrollToBottom(animate: true));
  }

  void _scrollToBottom({bool animate = false}) {
    if (!_scrollController.hasClients) return;
    if (animate) {
      _scrollController.animateTo(
        _scrollController.position.maxScrollExtent,
        duration: const Duration(milliseconds: 250),
        curve: Curves.easeOut,
      );
    } else {
      _scrollController.jumpTo(_scrollController.position.maxScrollExtent);
    }
  }

  @override
  Widget build(BuildContext context) {
    final messages = widget.appState.messagesForJob(widget.job.id);
    final isClient = widget.appState.isClient;
    final currentJob = widget.appState.jobs.firstWhere(
      (j) => j.id == widget.job.id,
      orElse: () => widget.job,
    );

    final partnerName = isClient
        ? (currentJob.workerName ?? 'Sin técnico asignado')
        : currentJob.clientName;

    return Scaffold(
      backgroundColor: AppColors.canvas,
      appBar: AppBar(
        titleSpacing: 0,
        title: Row(
          children: [
            CircleAvatar(
              radius: 18,
              backgroundColor: AppColors.primary,
              child: Text(
                partnerName.isNotEmpty ? partnerName[0] : 'T',
                style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    partnerName,
                    style: AppTypography.bodyLgMedium.copyWith(
                      fontWeight: FontWeight.w700,
                      color: AppColors.primary,
                    ),
                  ),
                  Row(
                    children: [
                      Container(
                        width: 8,
                        height: 8,
                        decoration: const BoxDecoration(
                          color: AppColors.tertiary,
                          shape: BoxShape.circle,
                        ),
                      ),
                      const SizedBox(width: 4),
                      Text(
                        'En línea • Chiclayo',
                        style: AppTypography.labelSm.copyWith(color: AppColors.muted),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
        actions: [
          if (currentJob.workerId != null &&
              ((isClient ? currentJob.workerPhone : currentJob.clientPhone)
                      ?.trim()
                      .isNotEmpty ??
                  false))
            IconButton(
              icon: const Icon(Icons.phone_outlined, color: AppColors.primary),
              onPressed: () async {
                final messenger = ScaffoldMessenger.of(context);
                final phone = isClient
                    ? currentJob.workerPhone
                    : currentJob.clientPhone;
                final launched = await launchPhoneDialer(phone);
                if (!launched && mounted) {
                  messenger.showSnackBar(
                    const SnackBar(
                      content: Text('No se pudo abrir el marcador telefónico.'),
                    ),
                  );
                }
              },
            ),
          IconButton(
            icon: const Icon(Icons.info_outline, color: AppColors.primary),
            onPressed: () {
              Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (_) => JobTrackingScreen(
                    appState: widget.appState,
                    job: currentJob,
                  ),
                ),
              );
            },
          ),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            // Top sticky negotiation bar showing reactive agreed budget
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              color: AppColors.surfaceContainerLow,
              child: Row(
                children: [
                  const Icon(Icons.handshake_rounded, size: 22, color: AppColors.secondary),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Presupuesto acordado',
                          style: AppTypography.labelSm.copyWith(color: AppColors.muted),
                        ),
                        Text(
                          'S/. ${currentJob.budget.toStringAsFixed(0)}',
                          style: AppTypography.labelLg.copyWith(
                            color: AppColors.secondary,
                            fontWeight: FontWeight.w800,
                            fontSize: 17,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),

            // Messages list
            Expanded(
              child: messages.isEmpty
                  ? Center(
                      child: Text(
                        'Envía un mensaje para coordinar el servicio.',
                        style: AppTypography.bodyMd.copyWith(color: AppColors.muted),
                      ),
                    )
                  : ListView.builder(
                      controller: _scrollController,
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                      itemCount: messages.length,
                      itemBuilder: (context, index) {
                        final msg = messages[index];
                        final isMe = isClient ? !msg.isFromWorker : msg.isFromWorker;
                        return _buildMessageBubble(msg, isMe, currentJob);
                      },
                    ),
            ),

            // Bottom Input bar — Chat real solo texto (V5)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: const BoxDecoration(
                color: AppColors.card,
                border: Border(
                  top: BorderSide(color: Color(0x14202D33), width: 1),
                ),
              ),
              child: (currentJob.status == JobStatus.completed ||
                      currentJob.status == JobStatus.cancelled ||
                      currentJob.status == JobStatus.refunded)
                  ? Padding(
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          const Icon(Icons.archive_outlined, size: 16, color: AppColors.muted),
                          const SizedBox(width: 6),
                          Text(
                            'Chat archivado · Esta chamba ha finalizado.',
                            style: AppTypography.labelSm.copyWith(color: AppColors.muted),
                          ),
                        ],
                      ),
                    )
                  : currentJob.workerId == null
                  ? Padding(
                      padding: const EdgeInsets.symmetric(vertical: 6),
                      child: Text(
                        'El chat se habilita cuando aceptas una oferta.',
                        style: AppTypography.labelSm.copyWith(color: AppColors.muted),
                        textAlign: TextAlign.center,
                      ),
                    )
                  : Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: _messageController,
                            textInputAction: TextInputAction.send,
                            onSubmitted: (_) => _sendMessage(),
                            decoration: InputDecoration(
                              hintText: 'Escribe un mensaje...',
                              hintStyle: AppTypography.bodyMd.copyWith(color: AppColors.muted),
                              contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                              filled: true,
                              fillColor: AppColors.canvas,
                              border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(24),
                                borderSide: BorderSide.none,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        IconButton.filled(
                          style: IconButton.styleFrom(backgroundColor: AppColors.primary),
                          onPressed: _sendMessage,
                          icon: const Icon(Icons.send_rounded, color: Colors.white, size: 20),
                          tooltip: 'Enviar',
                        ),
                      ],
                    ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildMessageBubble(ChatMessage msg, bool isMe, JobRequest currentJob) {
    final isSystem = msg.senderId == 'system';

    if (isSystem) {
      return Center(
        child: Container(
          margin: const EdgeInsets.symmetric(vertical: 8),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
          decoration: BoxDecoration(
            color: AppColors.tertiary.withValues(alpha: 0.12),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: AppColors.tertiary.withValues(alpha: 0.3)),
          ),
          child: Text(
            msg.text,
            style: AppTypography.labelSm.copyWith(
              color: AppColors.tertiary,
              fontWeight: FontWeight.w700,
            ),
            textAlign: TextAlign.center,
          ),
        ),
      );
    }

    // Normal text message bubble
    return Align(
      alignment: isMe ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        margin: const EdgeInsets.only(bottom: 12),
        constraints: BoxConstraints(
          maxWidth: MediaQuery.of(context).size.width * 0.78,
        ),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: isMe ? AppColors.primary : AppColors.card,
          borderRadius: BorderRadius.only(
            topLeft: const Radius.circular(16),
            topRight: const Radius.circular(16),
            bottomLeft: Radius.circular(isMe ? 16 : 4),
            bottomRight: Radius.circular(isMe ? 4 : 16),
          ),
          border: isMe ? null : Border.all(color: const Color(0x14202D33)),
          boxShadow: const [
            BoxShadow(
              color: Color(0x08173B4D),
              blurRadius: 4,
              offset: Offset(0, 2),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: isMe ? CrossAxisAlignment.end : CrossAxisAlignment.start,
          children: [
            Text(
              msg.text,
              style: AppTypography.bodyMd.copyWith(
                color: isMe ? Colors.white : AppColors.neutral,
                height: 1.35,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              '${msg.timestamp.toLocal().hour.toString().padLeft(2, '0')}:${msg.timestamp.toLocal().minute.toString().padLeft(2, '0')}',
              style: AppTypography.labelSm.copyWith(
                fontSize: 10,
                color: isMe ? Colors.white70 : AppColors.muted,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
