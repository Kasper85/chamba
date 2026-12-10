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
}
