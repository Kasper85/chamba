import 'package:flutter/material.dart';
import '../../data/mock/mock_data.dart';
import '../../data/models/app_notification.dart';
import '../../data/models/chat_message.dart';
import '../../data/models/job_request.dart';

/// Estado de mensajería en chat, contraofertas en chat y notificaciones.
class ChatState extends ChangeNotifier {
  final List<ChatMessage> _chatMessages =
      List.from(MockData.initialChatMessages);
  final List<AppNotification> _notifications = [];

  ChatState() {
    _notifications.addAll([
      AppNotification(
        id: 'notif-1',
        title: '¡Nueva oferta recibida!',
        body:
            'Jorge Quispe ha enviado una propuesta por S/. 75 para tu solicitud de Gasfitería.',
        timestamp: DateTime.now().subtract(const Duration(minutes: 15)),
        relatedJobId: 'job-101',
        icon: Icons.local_offer_rounded,
      ),
      AppNotification(
        id: 'notif-2',
        title: 'Oferta recibida de Manuel S.',
        body:
            'Manuel Santisteban aceptó tu presupuesto de S/. 60. Llega en 40 min.',
        timestamp: DateTime.now().subtract(const Duration(minutes: 25)),
        relatedJobId: 'job-101',
        icon: Icons.handyman_rounded,
      ),
      AppNotification(
        id: 'notif-3',
        title: 'Servicio completado',
        body: 'Tu servicio de Cerrajería fue marcado como completado.',
        timestamp: DateTime.now().subtract(const Duration(days: 2)),
        isRead: true,
        icon: Icons.check_circle_outline,
      ),
    ]);
  }

  List<AppNotification> get notifications => List.unmodifiable(_notifications);
  int get unreadNotificationsCount =>
      _notifications.where((n) => !n.isRead).length;

  void addNotification(AppNotification notification) {
    _notifications.insert(0, notification);
    notifyListeners();
  }

  void addMessage(ChatMessage message) {
    _chatMessages.add(message);
    notifyListeners();
  }

  List<ChatMessage> messagesForJob(String jobId) =>
      _chatMessages.where((m) => m.jobId == jobId).toList();

  List<JobRequest> conversationJobs(List<JobRequest> jobs) {
    final jobIdsWithMessages = _chatMessages.map((m) => m.jobId).toSet();
    return jobs
        .where((j) =>
            jobIdsWithMessages.contains(j.id) || j.status != JobStatus.searching)
        .toList();
  }

  void sendChatMessage({
    required String jobId,
    required String text,
    required bool isFromWorker,
    required String senderId,
    required String senderName,
    double? proposalAmount,
  }) {
    final message = ChatMessage(
      id: 'msg-${DateTime.now().millisecondsSinceEpoch}',
      jobId: jobId,
      senderId: senderId,
      senderName: senderName,
      isFromWorker: isFromWorker,
      text: text,
      proposalAmount: proposalAmount,
      timestamp: DateTime.now(),
    );

    _chatMessages.add(message);
    notifyListeners();
  }

  void sendInChatCounterOffer({
    required String jobId,
    required double amount,
    required bool isFromWorker,
    required String senderId,
    required String senderName,
  }) {
    final message = ChatMessage(
      id: 'msg-${DateTime.now().millisecondsSinceEpoch}',
      jobId: jobId,
      senderId: senderId,
      senderName: senderName,
      isFromWorker: isFromWorker,
      text: 'Propuesta directa en chat: S/. ${amount.toStringAsFixed(0)}',
      proposalAmount: amount,
      isCounterOffer: true,
      offerAmount: amount,
      counterOfferStatus: CounterOfferStatus.pending,
      timestamp: DateTime.now(),
    );

    _chatMessages.add(message);
    _notifications.insert(
      0,
      AppNotification(
        id: 'notif-${DateTime.now().millisecondsSinceEpoch}',
        title: '💬 Nueva Contraoferta en Chat',
        body:
            '$senderName propuso cerrar el servicio por S/. ${amount.toStringAsFixed(0)}.',
        timestamp: DateTime.now(),
        relatedJobId: jobId,
        icon: Icons.handshake_rounded,
      ),
    );

    notifyListeners();
  }

  void acceptInChatCounterOffer({
    required String messageId,
    required String jobId,
    required List<JobRequest> jobs,
  }) {
    final msgIndex = _chatMessages.indexWhere((m) => m.id == messageId);
    if (msgIndex == -1) return;

    final originalMsg = _chatMessages[msgIndex];
    final agreedAmount =
        originalMsg.offerAmount ?? originalMsg.proposalAmount ?? 50.0;

    _chatMessages[msgIndex] = originalMsg.copyWith(
      counterOfferStatus: CounterOfferStatus.accepted,
    );

    final jobIndex = jobs.indexWhere((j) => j.id == jobId);
    if (jobIndex != -1) {
      jobs[jobIndex] = jobs[jobIndex].copyWith(budget: agreedAmount);
    }

    _chatMessages.add(
      ChatMessage(
        id: 'msg-${DateTime.now().millisecondsSinceEpoch}',
        jobId: jobId,
        senderId: 'system',
        senderName: 'Chamba Oficial',
        isFromWorker: false,
        text:
            '🤝 ¡Trato Cerrado! Se ha fijado el precio final en S/. ${agreedAmount.toStringAsFixed(0)}.',
        proposalAmount: agreedAmount,
        timestamp: DateTime.now(),
      ),
    );

    _notifications.insert(
      0,
      AppNotification(
        id: 'notif-${DateTime.now().millisecondsSinceEpoch}',
        title: '🎉 ¡Contraoferta Aceptada!',
        body:
            'El precio del trabajo fue actualizado a S/. ${agreedAmount.toStringAsFixed(0)}.',
        timestamp: DateTime.now(),
        relatedJobId: jobId,
        icon: Icons.check_circle_rounded,
      ),
    );

    notifyListeners();
  }

  void rejectInChatCounterOffer({
    required String messageId,
    required String jobId,
    required bool isFromWorker,
    required String senderId,
    required String senderName,
  }) {
    final msgIndex = _chatMessages.indexWhere((m) => m.id == messageId);
    if (msgIndex == -1) return;

    _chatMessages[msgIndex] = _chatMessages[msgIndex].copyWith(
      counterOfferStatus: CounterOfferStatus.rejected,
    );

    _chatMessages.add(
      ChatMessage(
        id: 'msg-${DateTime.now().millisecondsSinceEpoch}',
        jobId: jobId,
        senderId: senderId,
        senderName: senderName,
        isFromWorker: isFromWorker,
        text:
            'La propuesta de precio no fue aceptada. Puedes enviar otra oferta.',
        timestamp: DateTime.now(),
      ),
    );

    notifyListeners();
  }

  void markAllNotificationsAsRead() {
    for (int i = 0; i < _notifications.length; i++) {
      _notifications[i] = _notifications[i].copyWith(isRead: true);
    }
    notifyListeners();
  }

  void markNotificationAsRead(String id) {
    final index = _notifications.indexWhere((n) => n.id == id);
    if (index != -1) {
      _notifications[index] = _notifications[index].copyWith(isRead: true);
      notifyListeners();
    }
  }
}
