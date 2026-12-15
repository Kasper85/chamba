import '../models/chat_message.dart';
import 'api_client.dart';

/// Servicio HTTP para persistencia de mensajes y contraofertas de chat en backend.
class ChatApiService {
  final ApiClient apiClient;

  ChatApiService({required this.apiClient});

  Future<List<ChatMessage>> getMessages({
    required String jobId,
    required String token,
  }) async {
    final response = await apiClient.get(
      '/api/v1/jobs/$jobId/messages',
      token: token,
    );

    if (response.isSuccess && response.data is List) {
      return (response.data as List)
          .whereType<Map<String, dynamic>>()
          .map(_fromJson)
          .toList();
    }
    throw ApiException(
      'Error al cargar mensajes del chat',
      response.statusCode,
      response.data,
    );
  }

  Future<ChatMessage> sendMessage({
    required String jobId,
    required String text,
    required String token,
    bool isCounterOffer = false,
    double? offerAmount,
  }) async {
    final response = await apiClient.post(
      '/api/v1/jobs/$jobId/messages',
      token: token,
      body: {
        'text': text,
        'isCounterOffer': isCounterOffer,
        'offerAmount': ?offerAmount,
      },
    );

    if (response.isSuccess && response.data is Map<String, dynamic>) {
      return _fromJson(response.data as Map<String, dynamic>);
    }
    throw ApiException(
      'Error al enviar mensaje',
      response.statusCode,
      response.data,
    );
  }

  Future<ChatMessage> respondCounterOffer({
    required String jobId,
    required String messageId,
    required bool accept,
    required String token,
  }) async {
    final response = await apiClient.post(
      '/api/v1/jobs/$jobId/messages/$messageId/respond',
      token: token,
      body: {'accept': accept},
    );

    if (response.isSuccess && response.data is Map<String, dynamic>) {
      return _fromJson(response.data as Map<String, dynamic>);
    }
    throw ApiException(
      'Error al responder contraoferta',
      response.statusCode,
      response.data,
    );
  }

  static ChatMessage fromBackendJson(Map<String, dynamic> json) =>
      _fromJson(json);

  static ChatMessage _fromJson(Map<String, dynamic> json) {
    final statusStr = json['counterOfferStatus']?.toString().toUpperCase();
    CounterOfferStatus? counterStatus;
    if (statusStr == 'ACEPTADA') {
      counterStatus = CounterOfferStatus.accepted;
    } else if (statusStr == 'RECHAZADA') {
      counterStatus = CounterOfferStatus.rejected;
    } else if (statusStr == 'PENDIENTE') {
      counterStatus = CounterOfferStatus.pending;
    }

    final amount = (json['offerAmount'] as num?)?.toDouble() ??
        double.tryParse(json['offerAmount']?.toString() ?? '');

    return ChatMessage(
      id: json['id']?.toString() ?? '',
      jobId: json['jobRequestId']?.toString() ?? '',
      senderId: json['senderId']?.toString() ?? '',
      senderName: json['senderName']?.toString() ?? 'Usuario',
      isFromWorker: json['isFromWorker'] == true,
      text: json['text']?.toString() ?? '',
      proposalAmount: amount,
      isCounterOffer: json['isCounterOffer'] == true,
      offerAmount: amount,
      counterOfferStatus: counterStatus,
      timestamp: DateTime.tryParse(json['createdAt']?.toString() ?? '')?.toLocal() ??
          DateTime.now(),
    );
  }
}
