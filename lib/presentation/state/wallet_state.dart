import 'package:flutter/material.dart';
import '../../data/models/wallet_summary.dart';
import '../../data/services/finance_api_service.dart';

/// Estado financiero del usuario: billetera, libro mayor y custodia Escrow.
class WalletState extends ChangeNotifier {
  final FinanceApiService _financeApi;

  WalletSummary? _walletSummary;
  bool _isLoadingWallet = false;
  String? _walletError;

  WalletState({required this._financeApi});

  WalletSummary? get walletSummary => _walletSummary;
  set walletSummary(WalletSummary? value) {
    _walletSummary = value;
    notifyListeners();
  }

  bool get isLoadingWallet => _isLoadingWallet;
  String? get walletError => _walletError;
  FinanceApiService get financeApi => _financeApi;

  Future<void> fetchWallet({required String? token}) async {
    if (token == null) return;

    _isLoadingWallet = true;
    _walletError = null;
    notifyListeners();

    try {
      final summary = await _financeApi.getWallet(token: token);
      _walletSummary = summary;
    } catch (e) {
      _walletError = e.toString();
    } finally {
      _isLoadingWallet = false;
      notifyListeners();
    }
  }

  /// Carga saldo en la billetera del usuario autenticado y refresca el resumen real.
  Future<double> topupWallet({
    required String? token,
    required double amount,
  }) async {
    if (token == null) {
      throw Exception('Sesión expirada. Inicia sesión nuevamente.');
    }
    final newBalance = await _financeApi.topupWallet(
      token: token,
      amount: amount,
    );
    await fetchWallet(token: token);
    return newBalance;
  }

  /// Registra una solicitud de retiro y refresca el resumen del Libro Mayor.
  Future<double> withdrawWallet({
    required String? token,
    required double amount,
    required String destination,
    required String idempotencyKey,
  }) async {
    if (token == null) {
      throw Exception('Sesión expirada. Inicia sesión nuevamente.');
    }
    final newBalance = await _financeApi.withdrawWallet(
      token: token,
      amount: amount,
      destination: destination,
      idempotencyKey: idempotencyKey,
    );
    await fetchWallet(token: token);
    return newBalance;
  }
}
