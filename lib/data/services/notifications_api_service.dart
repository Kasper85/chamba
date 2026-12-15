import '../models/app_notification.dart';
import 'api_client.dart';

class NotificationsApiService {
  final ApiClient _apiClient;

  NotificationsApiService({ApiClient? apiClient})
      : _apiClient = apiClient ?? ApiClient();

  Future<List<AppNotification>> getMyNotifications(String token) async {
    final res = await _apiClient.get('/api/v1/notifications', token: token);
    final data = res.data;
    final List<dynamic> items;
    if (data is Map && data['items'] is List) {
      items = data['items'] as List<dynamic>;
    } else if (data is List) {
      items = data;
    } else {
      items = const [];
    }
    return items
        .whereType<Map>()
        .map((e) => AppNotification.fromJson(Map<String, dynamic>.from(e)))
        .toList();
  }

  Future<void> markAsRead(String token, String notificationId) async {
    await _apiClient.patch(
      '/api/v1/notifications/$notificationId/read',
      token: token,
      body: const {},
    );
  }

  Future<void> markAllAsRead(String token) async {
    await _apiClient.post(
      '/api/v1/notifications/read-all',
      token: token,
      body: const {},
    );
  }
}
