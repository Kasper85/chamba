import 'package:flutter/material.dart';
import '../../core/config/app_config.dart';
import '../../data/mock/mock_data.dart';
import '../../data/models/app_notification.dart';
import '../../data/models/chat_message.dart';
import '../../data/models/job_request.dart';
import '../../data/services/chat_api_service.dart';

/// Estado de mensajería en chat, contraofertas en chat y notificaciones.
class ChatState extends ChangeNotifier {
  final ChatApiService? _chatApi;
  final bool _useMockData;
  late final List<ChatMessage> _chatMessages;
  final List<AppNotification> _notifications = [];

  ChatState({
    this._chatApi,
    bool? useMockData,
  }) : _useMockData = useMockData ?? AppConfig.useMockData {
    _chatMessages =
        _useMockData ? List.from(MockData.initialChatMessages) : [];
    if (_useMockData) {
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
  }

  Future<void> fetchMessages({
    required String jobId,
    required String? token,
  }) async {
    if (_useMockData || _chatApi == null || token == null) return;
    try {
      final remote = await _chatApi.getMessages(jobId: jobId, token: token);
      _chatMessages.removeWhere((m) => m.jobId == jobId);
      _chatMessages.addAll(remote);
      notifyListeners();
    } catch (_) {}
  }

  void handleIncomingChatMessage(Map<String, dynamic> data) {
    final msg = ChatApiService.fromBackendJson(data);
    if (msg.id.isEmpty) return;
    final idx = _chatMessages.indexWhere((m) => m.id == msg.id);
    if (idx >= 0) {
      _chatMessages[idx] = msg;
    } else {
      _chatMessages.add(msg);
    }
    notifyListeners();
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
    String? token,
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

    if (!_useMockData && _chatApi != null && token != null) {
      _chatApi
          .sendMessage(jobId: jobId, text: text, token: token)
          .then((persisted) {
        final idx = _chatMessages.indexWhere((m) => m.id == message.id);
        if (idx >= 0) {
          _chatMessages[idx] = persisted;
          notifyListeners();
        }
      }, onError: (_) {});
    }
  }

  void sendInChatCounterOffer({
    required String jobId,
    required double amount,
    required bool isFromWorker,
    required String senderId,
    required String senderName,
    String? token,
  }) {
    final text = 'Propuesta directa en chat: S/. ${amount.toStringAsFixed(0)}';
    final message = ChatMessage(
      id: 'msg-${DateTime.now().millisecondsSinceEpoch}',
      jobId: jobId,
      senderId: senderId,
      senderName: senderName,
      isFromWorker: isFromWorker,
      text: text,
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

    if (!_useMockData && _chatApi != null && token != null) {
      _chatApi
          .sendMessage(
        jobId: jobId,
        text: text,
        token: token,
        isCounterOffer: true,
        offerAmount: amount,
      )
          .then((persisted) {
        final idx = _chatMessages.indexWhere((m) => m.id == message.id);
        if (idx >= 0) {
          _chatMessages[idx] = persisted;
          notifyListeners();
        }
      }, onError: (_) {});
    }
  }

  void acceptInChatCounterOffer({
    required String messageId,
    required String jobId,
    required List<JobRequest> jobs,
    String? token,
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

    if (!_useMockData && _chatApi != null && token != null) {
      _chatApi
          .respondCounterOffer(
            jobId: jobId,
            messageId: messageId,
            accept: true,
            token: token,
          )
          .then((_) {}, onError: (_) {});
    }
  }

  void rejectInChatCounterOffer({
    required String messageId,
    required String jobId,
    required bool isFromWorker,
    required String senderId,
    required String senderName,
    String? token,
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

    if (!_useMockData && _chatApi != null && token != null) {
      _chatApi
          .respondCounterOffer(
            jobId: jobId,
            messageId: messageId,
            accept: false,
            token: token,
          )
          .then((_) {}, onError: (_) {});
    }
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
