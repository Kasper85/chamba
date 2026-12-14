import 'api_client.dart';
import '../models/wallet_summary.dart';

class FinanceApiService {
  final ApiClient apiClient;

  FinanceApiService({required this.apiClient});

  /// Consulta el balance de la billetera y el historial inmutable de Ledger del usuario
  Future<WalletSummary> getWallet({required String token}) async {
    final response = await apiClient.get(
      '/api/v1/finance/wallet',
      token: token,
    );

    if (response.isSuccess && response.data != null) {
      final json = response.data as Map<String, dynamic>;
      return WalletSummary.fromJson(json);
    }

    final errorMsg = response.data is Map ? (response.data['message']?.toString() ?? 'Error al obtener resumen de billetera') : 'Error al obtener resumen de billetera';
    throw ApiException(
      errorMsg,
      response.statusCode,
      response.data,
    );
  }

  /// Carga saldo propio en la billetera del usuario autenticado (V2).
  Future<double> topupWallet({
    required String token,
    required double amount,
  }) async {
    final response = await apiClient.post(
      '/api/v1/finance/topup',
      body: {'amount': amount},
      token: token,
    );

    if (response.isSuccess && response.data is Map) {
      final newBalance = response.data['newBalance'];
      if (newBalance is num) return newBalance.toDouble();
      return amount;
    }

    final errorMsg = response.data is Map
        ? (response.data['message']?.toString() ?? 'No se pudo cargar el saldo')
        : 'No se pudo cargar el saldo';
    throw ApiException(
      errorMsg,
      response.statusCode,
      response.data,
    );
  }

  /// Registra una solicitud real de retiro a Yape/Plin (V3).
  Future<double> withdrawWallet({
    required String token,
    required double amount,
    required String destination,
    required String idempotencyKey,
  }) async {
    final response = await apiClient.post(
      '/api/v1/finance/withdraw',
      body: {
        'amount': amount,
        'destination': destination,
        'idempotencyKey': idempotencyKey,
      },
      token: token,
    );

    if (response.isSuccess && response.data is Map) {
      final newBalance = response.data['newBalance'];
      if (newBalance is num) return newBalance.toDouble();
      return 0.0;
    }

    final errorMsg = response.data is Map
        ? (response.data['message']?.toString() ??
            'No se pudo registrar la solicitud de retiro')
        : 'No se pudo registrar la solicitud de retiro';
    throw ApiException(
      errorMsg,
      response.statusCode,
      response.data,
    );
  }
}
