import '../models/worker_profile.dart';
import 'api_client.dart';

/// Servicio HTTP para direcciones guardadas, métodos de pago, portafolio y tokens FCM.
class ProfileApiService {
  final ApiClient apiClient;

  ProfileApiService({required this.apiClient});

  // --- Direcciones ---
  Future<List<Map<String, dynamic>>> listAddresses({required String token}) async {
    final res = await apiClient.get('/api/v1/users/me/addresses', token: token);
    if (res.isSuccess && res.data is List) {
      return (res.data as List).whereType<Map<String, dynamic>>().toList();
    }
    return [];
  }

  Future<Map<String, dynamic>> createAddress({
    required String token,
    required String label,
    required String address,
    required String district,
    String? reference,
    double? latitude,
    double? longitude,
    bool isDefault = false,
  }) async {
    final res = await apiClient.post(
      '/api/v1/users/me/addresses',
      token: token,
      body: {
        'label': label,
        'address': address,
        'district': district,
        'reference': ?reference,
        'latitude': ?latitude,
        'longitude': ?longitude,
        'isDefault': isDefault,
      },
    );
    return (res.data as Map<String, dynamic>?) ?? {};
  }

  Future<void> setDefaultAddress({
    required String token,
    required String addressId,
  }) async {
    await apiClient.patch('/api/v1/users/me/addresses/$addressId/default', token: token);
  }

  Future<void> deleteAddress({
    required String token,
    required String addressId,
  }) async {
    await apiClient.delete('/api/v1/users/me/addresses/$addressId', token: token);
  }

  // --- Métodos de Pago ---
  Future<List<Map<String, dynamic>>> listPaymentMethods({
    required String token,
  }) async {
    final res =
        await apiClient.get('/api/v1/users/me/payment-methods', token: token);
    if (res.isSuccess && res.data is List) {
      return (res.data as List).whereType<Map<String, dynamic>>().toList();
    }
    return [];
  }

  Future<Map<String, dynamic>> createPaymentMethod({
    required String token,
    required String type,
    required String label,
    String? last4,
    bool isDefault = false,
  }) async {
    final res = await apiClient.post(
      '/api/v1/users/me/payment-methods',
      token: token,
      body: {
        'type': type,
        'label': label,
        'last4': ?last4,
        'isDefault': isDefault,
      },
    );
    return (res.data as Map<String, dynamic>?) ?? {};
  }

  Future<void> deletePaymentMethod({
    required String token,
    required String methodId,
  }) async {
    await apiClient.delete('/api/v1/users/me/payment-methods/$methodId', token: token);
  }

  // --- Portafolio Antes/Después ---
  Future<List<Map<String, dynamic>>> getMyPortfolio({
    required String token,
  }) async {
    final res = await apiClient.get(
      '/api/v1/worker-profile/me/portfolio',
      token: token,
    );
    if (res.isSuccess && res.data is List) {
      return (res.data as List).whereType<Map<String, dynamic>>().toList();
    }
    return [];
  }

  Future<List<Map<String, dynamic>>> getWorkerPortfolio({
    required String workerProfileId,
    String? token,
  }) async {
    final res = await apiClient.get(
      '/api/v1/worker-profile/$workerProfileId/portfolio',
      token: token,
    );
    if (res.isSuccess && res.data is List) {
      return (res.data as List).whereType<Map<String, dynamic>>().toList();
    }
    return [];
  }

  WorkerReviewsPage _parseReviewsPage(dynamic data) {
    if (data is Map<String, dynamic>) {
      final rawItems = (data['items'] as List?)
              ?.whereType<Map<String, dynamic>>()
              .toList() ??
          <Map<String, dynamic>>[];
      return WorkerReviewsPage(
        total: (data['total'] as num?)?.toInt() ?? rawItems.length,
        average: (data['average'] as num?)?.toDouble() ?? 0.0,
        items: rawItems,
      );
    }
    if (data is List) {
      final rawItems = data.whereType<Map<String, dynamic>>().toList();
      return WorkerReviewsPage(
        total: rawItems.length,
        average: 0.0,
        items: rawItems,
      );
    }
    return const WorkerReviewsPage(total: 0, average: 0.0, items: []);
  }

  Future<WorkerReviewsPage> getMyReviews({
    required String token,
    int limit = 5,
    int offset = 0,
  }) async {
    final res = await apiClient.get(
      '/api/v1/worker-profile/me/reviews?limit=$limit&offset=$offset',
      token: token,
    );
    if (!res.isSuccess) {
      throw Exception('No se pudieron cargar las reseñas (${res.statusCode}).');
    }
    return _parseReviewsPage(res.data);
  }

  Future<WorkerReviewsPage> getWorkerReviews({
    required String workerProfileId,
    String? token,
    int limit = 5,
    int offset = 0,
  }) async {
    final res = await apiClient.get(
      '/api/v1/worker-profile/$workerProfileId/reviews?limit=$limit&offset=$offset',
      token: token,
    );
    if (!res.isSuccess) {
      throw Exception('No se pudieron cargar las reseñas (${res.statusCode}).');
    }
    return _parseReviewsPage(res.data);
  }

  Future<Map<String, dynamic>> addPortfolioItem({
    required String token,
    required String title,
    required String beforeImageUrl,
    required String afterImageUrl,
    String? description,
    String? category,
  }) async {
    final res = await apiClient.post(
      '/api/v1/worker-profile/me/portfolio',
      token: token,
      body: {
        'title': title,
        'beforeImageUrl': beforeImageUrl,
        'afterImageUrl': afterImageUrl,
        'description': ?description,
        'category': ?category,
      },
    );
    return (res.data as Map<String, dynamic>?) ?? {};
  }

  // --- Push FCM Device Token ---
  Future<void> registerDeviceToken({
    required String token,
    required String fcmToken,
    String platform = 'android',
  }) async {
    await apiClient.post(
      '/api/v1/notifications/device-token',
      token: token,
      body: {'token': fcmToken, 'platform': platform},
    );
  }
}
