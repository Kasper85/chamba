import 'package:flutter/material.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_typography.dart';
import '../../data/services/api_client.dart';
import '../state/app_state.dart';

/// Hoja modal reutilizable para cargar Saldo CHAMBA (S/ 50, 100, 200).
Future<bool> showTopupWalletSheet(
  BuildContext context, {
  required AppState appState,
  double? missingAmount,
}) async {
  final result = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (ctx) => _TopupWalletSheetContent(
      appState: appState,
      missingAmount: missingAmount,
    ),
  );
  return result == true;
}

class _TopupWalletSheetContent extends StatefulWidget {
  final AppState appState;
  final double? missingAmount;

  const _TopupWalletSheetContent({
    required this.appState,
    this.missingAmount,
  });

  @override
  State<_TopupWalletSheetContent> createState() =>
      _TopupWalletSheetContentState();
}

class _TopupWalletSheetContentState extends State<_TopupWalletSheetContent> {
  bool _isSubmitting = false;
  String? _error;
  late double _selectedAmount;

  @override
  void initState() {
    super.initState();
    final missing = widget.missingAmount ?? 0;
    _selectedAmount = missing > 0 ? missing.ceilToDouble() : 50.0;
  }

  Future<void> _topup(double amount) async {
    setState(() {
      _isSubmitting = true;
      _error = null;
    });
    try {
      await widget.appState.topupWallet(amount);
      if (!mounted) return;
      Navigator.of(context).pop(true);
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _isSubmitting = false;
        _error = e.message;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isSubmitting = false;
        _error = e.toString().replaceFirst('Exception: ', '');
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final available = widget.appState.walletSummary?.availableBalance ?? 0.0;
    const amounts = [50.0, 100.0, 200.0];

    return Container(
      padding: const EdgeInsets.all(24),
      decoration: const BoxDecoration(
        color: AppColors.canvas,
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      child: SafeArea(
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: AppColors.muted.withValues(alpha: 0.4),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Text(
                'Cargar Saldo CHAMBA',
                style: AppTypography.headlineSm.copyWith(
                  fontWeight: FontWeight.w800,
                  color: AppColors.primary,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                'Saldo actual: S/ ${available.toStringAsFixed(2)} (máximo S/ 2,000.00)',
                style: AppTypography.bodyMd.copyWith(color: AppColors.muted),
              ),
              if (widget.missingAmount != null && widget.missingAmount! > 0) ...[
                const SizedBox(height: 10),
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFEF3C7),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: const Color(0xFFF59E0B)),
                  ),
                  child: Text(
                    'Te faltan S/ ${widget.missingAmount!.toStringAsFixed(2)} para aceptar esta oferta.',
                    style: AppTypography.labelSm.copyWith(
                      color: const Color(0xFF92400E),
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
              const SizedBox(height: 14),
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: const Color(0x1F173B4D)),
                ),
                child: Column(
                  children: [
                    Text(
                      'Escanea este QR con Yape o Plin',
                      style: AppTypography.labelLg.copyWith(
                        color: AppColors.primary,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 10),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(12),
                      child: Image.asset(
                        'assets/images/qr_yape_plin.jpg',
                        width: 170,
                        height: 170,
                        fit: BoxFit.contain,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'Monto a recargar: S/ ${_selectedAmount.toStringAsFixed(2)}',
                      style: AppTypography.bodyMd.copyWith(
                        fontWeight: FontWeight.w800,
                        color: AppColors.secondary,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              Row(
                children: amounts.map((amount) {
                  final isSelected = (_selectedAmount - amount).abs() < 0.01;
                  return Expanded(
                    child: Padding(
                      padding: EdgeInsets.only(
                        right: amount == amounts.last ? 0 : 8,
                      ),
                      child: OutlinedButton(
                        style: OutlinedButton.styleFrom(
                          backgroundColor:
                              isSelected ? AppColors.primary : Colors.white,
                          foregroundColor:
                              isSelected ? Colors.white : AppColors.primary,
                          side: const BorderSide(color: AppColors.primary),
                          padding: const EdgeInsets.symmetric(vertical: 10),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(10),
                          ),
                        ),
                        onPressed: _isSubmitting
                            ? null
                            : () => setState(() => _selectedAmount = amount),
                        child: Text(
                          'S/ ${amount.toStringAsFixed(0)}',
                          style: const TextStyle(
                            fontWeight: FontWeight.w800,
                            fontSize: 14,
                          ),
                        ),
                      ),
                    ),
                  );
                }).toList(),
              ),
              const SizedBox(height: 12),
              Text(
                'El pago no se verifica automáticamente; Soporte puede revisarlo.',
                textAlign: TextAlign.center,
                style: AppTypography.labelSm.copyWith(color: AppColors.muted),
              ),
              const SizedBox(height: 10),
              ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.tertiary,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                onPressed: _isSubmitting ? null : () => _topup(_selectedAmount),
                icon: const Icon(Icons.verified_outlined, size: 20),
                label: const Text(
                  'Ya pagué · Acreditar saldo',
                  style: TextStyle(fontWeight: FontWeight.w800),
                ),
              ),
              if (_isSubmitting) ...[
                const SizedBox(height: 12),
                const Center(child: CircularProgressIndicator()),
              ],
              if (_error != null) ...[
                const SizedBox(height: 12),
                Text(
                  _error!,
                  style: AppTypography.labelSm.copyWith(color: AppColors.error),
                  textAlign: TextAlign.center,
                ),
              ],
              const SizedBox(height: 6),
              TextButton(
                onPressed: _isSubmitting
                    ? null
                    : () => Navigator.of(context).pop(false),
                child: const Text(
                  'Cancelar',
                  style: TextStyle(color: AppColors.muted),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
