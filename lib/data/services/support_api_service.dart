import 'api_client.dart';

class SupportApiService {
  final ApiClient _apiClient;

  SupportApiService({ApiClient? apiClient})
      : _apiClient = apiClient ?? ApiClient();

  Future<Map<String, dynamic>> createTicket(
    String token, {
    required String subject,
    required String message,
    String? jobRequestId,
  }) async {
    final res = await _apiClient.post(
      '/api/v1/support/tickets',
      token: token,
      body: {
        'subject': subject.trim(),
        'message': message.trim(),
        if (jobRequestId != null && jobRequestId.trim().isNotEmpty)
          'jobRequestId': jobRequestId.trim(),
      },
    );
    return Map<String, dynamic>.from(res.data as Map);
  }

  Future<List<Map<String, dynamic>>> getMyTickets(String token) async {
    final res = await _apiClient.get(
      '/api/v1/support/tickets/me',
      token: token,
    );
    final list = res.data as List<dynamic>? ?? const [];
    return list.map((e) => Map<String, dynamic>.from(e as Map)).toList();
  }

  Future<List<Map<String, dynamic>>> getAllTickets(String token) async {
    final res = await _apiClient.get(
      '/api/v1/support/tickets',
      token: token,
    );
    final list = res.data as List<dynamic>? ?? const [];
    return list.map((e) => Map<String, dynamic>.from(e as Map)).toList();
  }

  Future<Map<String, dynamic>> updateTicketStatus(
    String token,
    String ticketId,
    String status,
  ) async {
    final res = await _apiClient.patch(
      '/api/v1/support/tickets/$ticketId/status',
      token: token,
      body: {'status': status},
    );
    return Map<String, dynamic>.from(res.data as Map);
  }

  Future<Map<String, dynamic>> getDisputesSummary(String token) async {
    final res = await _apiClient.get(
      '/api/v1/support/disputes/summary',
      token: token,
    );
    if (res.data is Map) {
      return Map<String, dynamic>.from(res.data as Map);
    }
    return const {'pendingCount': 0, 'overdueCount': 0};
  }

  Future<List<Map<String, dynamic>>> getAllDisputes(String token) async {
    final res = await _apiClient.get(
      '/api/v1/support/disputes',
      token: token,
    );
    final list = res.data as List<dynamic>? ?? const [];
    return list.map((e) => Map<String, dynamic>.from(e as Map)).toList();
  }

  Future<Map<String, dynamic>> resolveDispute(
    String token,
    String disputeId, {
    required String verdict,
    required String notes,
    int? workerSplitPercent,
  }) async {
    final res = await _apiClient.post(
      '/api/v1/disputes/$disputeId/resolve',
      token: token,
      body: {
        'verdict': verdict,
        'notes': notes.trim(),
        'workerSplitPercent': ?workerSplitPercent,
      },
    );
    return Map<String, dynamic>.from(res.data as Map);
  }
}
