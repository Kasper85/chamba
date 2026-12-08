import 'package:flutter/material.dart';
import '../../data/models/app_notification.dart';
import '../../data/models/job_request.dart';
import '../../data/models/wallet_summary.dart';
import '../../data/services/api_client.dart';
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

  Future<bool> holdEscrowFunds({
    required String? token,
    required String jobId,
    required double amount,
    required List<JobRequest> jobs,
  }) async {
    final jobIndex = jobs.indexWhere((j) => j.id == jobId);
    if (jobIndex == -1) return false;

    if (token != null && token.isNotEmpty) {
      try {
        await _financeApi.holdEscrow(
          token: token,
          jobRequestId: jobId,
          amount: amount,
          description: 'Retención de garantía para servicio #$jobId',
        );
        fetchWallet(token: token);
      } on ApiException catch (e) {
        if (e.statusCode != 409) {
          rethrow;
        }
      }
    }

    final job = jobs[jobIndex];
    jobs[jobIndex] = job.copyWith(
      escrowStatus: EscrowStatus.heldInEscrow,
      budget: amount,
    );
    notifyListeners();
    return true;
  }

  Future<bool> releaseEscrowFunds({
    required String? token,
    required String jobId,
    required String workerUserId,
    required double amount,
    required List<JobRequest> jobs,
    required void Function(AppNotification) onNotification,
  }) async {
    final jobIndex = jobs.indexWhere((j) => j.id == jobId);
    if (jobIndex == -1) return false;

    if (token != null && token.isNotEmpty) {
      try {
        await _financeApi.releaseEscrow(
          token: token,
          jobRequestId: jobId,
          workerUserId: workerUserId,
          amount: amount,
        );
        fetchWallet(token: token);
      } on ApiException catch (e) {
        if (e.statusCode != 409) {
          rethrow;
        }
      }
    }

    final job = jobs[jobIndex];
    jobs[jobIndex] = job.copyWith(
      escrowStatus: EscrowStatus.released,
      status: JobStatus.completed,
      isPaid: true,
    );

    onNotification(
      AppNotification(
        id: 'notif-${DateTime.now().millisecondsSinceEpoch}',
        title: '🎉 ¡Pago Liberado al Especialista!',
        body:
            'Se transfirieron S/. ${amount.toStringAsFixed(0)} a ${job.workerName ?? "el especialista"}. ¡Garantía Chamba activa!',
        timestamp: DateTime.now(),
        relatedJobId: jobId,
        icon: Icons.monetization_on_rounded,
      ),
    );

    notifyListeners();
    return true;
  }

  Future<bool> refundEscrowFunds({
    required String? token,
    required String jobId,
    required List<JobRequest> jobs,
    required void Function(AppNotification) onNotification,
    bool isWorkerOnTheWay = false,
    String? workerUserId,
  }) async {
    final jobIndex = jobs.indexWhere((j) => j.id == jobId);
    if (jobIndex == -1) return false;

    if (token != null && token.isNotEmpty) {
      try {
        await _financeApi.refundEscrow(
          token: token,
          jobRequestId: jobId,
          isWorkerOnTheWay: isWorkerOnTheWay,
          workerUserId: workerUserId,
        );
        fetchWallet(token: token);
      } on ApiException catch (e) {
        if (e.statusCode != 409) {
          rethrow;
        }
      }
    }

    final job = jobs[jobIndex];
    jobs[jobIndex] = job.copyWith(
      escrowStatus: EscrowStatus.refunded,
      status: JobStatus.cancelled,
    );

    onNotification(
      AppNotification(
        id: 'notif-${DateTime.now().millisecondsSinceEpoch}',
        title: '↩️ Garantía Reembolsada',
        body:
            'Se reembolsaron los fondos en custodia de la solicitud #${job.title}.',
        timestamp: DateTime.now(),
        relatedJobId: jobId,
        icon: Icons.replay_circle_filled_rounded,
      ),
    );

    notifyListeners();
    return true;
  }
}
