import 'package:flutter/material.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_typography.dart';
import '../../core/widgets/chamba_card.dart';
import '../../core/widgets/chamba_button.dart';
import '../../data/models/wallet_summary.dart';
import '../../data/services/api_client.dart';
import '../state/app_state.dart';

class WorkerWalletScreen extends StatefulWidget {
  final AppState appState;

  const WorkerWalletScreen({
    super.key,
    required this.appState,
  });

  @override
  State<WorkerWalletScreen> createState() => _WorkerWalletScreenState();
}

class _WorkerWalletScreenState extends State<WorkerWalletScreen> {
  int? _hoveredDayIndex;

  @override
  void initState() {
    super.initState();
    widget.appState.addListener(_onStateChange);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        widget.appState.fetchWallet();
      }
    });
  }

  void _onStateChange() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    widget.appState.removeListener(_onStateChange);
    super.dispose();
  }

  String _formatDate(DateTime dt) {
    final now = DateTime.now();
    final diff = now.difference(dt);
    if (diff.inMinutes < 60) {
      return 'Hace ${diff.inMinutes} min';
    } else if (diff.inHours < 24 && dt.day == now.day) {
      return 'Hoy, ${dt.hour.toString().padLeft(2, '0')}:${dt.minute.toString().padLeft(2, '0')}';
    } else if (diff.inDays < 2) {
      return 'Ayer, ${dt.hour.toString().padLeft(2, '0')}:${dt.minute.toString().padLeft(2, '0')}';
    } else {
      return '${dt.day}/${dt.month}/${dt.year}';
    }
  }

  void _showWithdrawModal() {
    final available = widget.appState.walletSummary?.availableBalance ?? 0.0;
    final phone = widget.appState.authState.currentUser?.phone ?? '';
    final cleanPhone = phone.replaceAll(RegExp(r'\D'), '');
    final initialPhone = cleanPhone.startsWith('51') && cleanPhone.length == 11
        ? cleanPhone.substring(2)
        : (cleanPhone.length == 9 && cleanPhone.startsWith('9') ? cleanPhone : '');

    final amountCtrl = TextEditingController(
      text: available >= 1 ? available.floor().toString() : '',
    );
    final phoneCtrl = TextEditingController(text: initialPhone);
    final idempotencyKey = 'wd-${DateTime.now().microsecondsSinceEpoch}';
    bool isSubmitting = false;
    String? errorMsg;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (modalCtx, setModalState) {
            return Padding(
              padding: EdgeInsets.only(
                bottom: MediaQuery.of(modalCtx).viewInsets.bottom,
              ),
              child: Container(
                padding: const EdgeInsets.all(24),
                decoration: const BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
                ),
                child: SafeArea(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Center(
                        child: Container(
                          width: 44,
                          height: 4,
                          decoration: BoxDecoration(
                            color: const Color(0x33202D33),
                            borderRadius: BorderRadius.circular(2),
                          ),
                        ),
                      ),
                      const SizedBox(height: 18),
                      Text(
                        'Solicitar Retiro',
                        style: AppTypography.headlineSm.copyWith(
                          fontWeight: FontWeight.w800,
                          color: AppColors.primary,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Disponible en Libro Mayor: S/ ${available.toStringAsFixed(2)}',
                        style: AppTypography.labelSm.copyWith(color: AppColors.muted),
                      ),
                      const SizedBox(height: 16),
                      TextField(
                        controller: amountCtrl,
                        keyboardType: const TextInputType.numberWithOptions(decimal: true),
                        decoration: const InputDecoration(
                          labelText: 'Monto a retirar (S/)',
                          prefixText: 'S/ ',
                        ),
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        controller: phoneCtrl,
                        keyboardType: TextInputType.phone,
                        maxLength: 9,
                        decoration: const InputDecoration(
                          labelText: 'Número Yape / Plin (9 dígitos)',
                          hintText: '999888777',
                          counterText: '',
                        ),
                      ),
                      if (errorMsg != null) ...[
                        const SizedBox(height: 10),
                        Text(
                          errorMsg!,
                          style: AppTypography.labelSm.copyWith(color: AppColors.error),
                        ),
                      ],
                      const SizedBox(height: 16),
                      ChambaButton(
                        label: isSubmitting ? 'Registrando...' : 'Registrar solicitud de retiro',
                        leadingIcon: Icons.account_balance_wallet_outlined,
                        backgroundColor: AppColors.workerAccent,
                        isLoading: isSubmitting,
                        onPressed: isSubmitting
                            ? null
                            : () async {
                                final parsed = double.tryParse(amountCtrl.text.trim().replaceAll(',', '.'));
                                final dest = phoneCtrl.text.trim();
                                if (parsed == null || parsed < 1) {
                                  setModalState(() => errorMsg = 'Ingresa un monto válido (mínimo S/ 1.00).');
                                  return;
                                }
                                if (parsed > available) {
                                  setModalState(() => errorMsg = 'No puedes retirar más de tu saldo disponible (S/ ${available.toStringAsFixed(2)}).');
                                  return;
                                }
                                if (!RegExp(r'^9\d{8}$').hasMatch(dest)) {
                                  setModalState(() => errorMsg = 'Ingresa un número Yape/Plin válido de 9 dígitos (ej. 999888777).');
                                  return;
                                }

                                setModalState(() {
                                  isSubmitting = true;
                                  errorMsg = null;
                                });

                                try {
                                  await widget.appState.withdrawWallet(
                                    amount: parsed,
                                    destination: dest,
                                    idempotencyKey: idempotencyKey,
                                  );
                                  if (!mounted) return;
                                  if (modalCtx.mounted) {
                                    Navigator.of(modalCtx).pop();
                                  }
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    const SnackBar(
                                      content: Text('Solicitud de retiro registrada'),
                                      backgroundColor: Color(0xFF0F766E),
                                      behavior: SnackBarBehavior.floating,
                                    ),
                                  );
                                } on ApiException catch (e) {
                                  setModalState(() {
                                    isSubmitting = false;
                                    errorMsg = e.message;
                                  });
                                } catch (e) {
                                  setModalState(() {
                                    isSubmitting = false;
                                    errorMsg = e.toString().replaceFirst('Exception: ', '');
                                  });
                                }
                              },
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final wallet = widget.appState.walletSummary;
    final useMocks = widget.appState.authState.useMockData;
    final isReal = wallet != null;

    if (!useMocks && !isReal) {
      return Scaffold(
        backgroundColor: AppColors.canvas,
        appBar: AppBar(
          backgroundColor: Colors.white,
          elevation: 0,
          title: Text(
            'Mi Billetera',
            style: AppTypography.headlineSm.copyWith(
              fontWeight: FontWeight.w800,
              color: AppColors.primary,
            ),
          ),
        ),
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24.0),
            child: widget.appState.isLoadingWallet
                ? const Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      CircularProgressIndicator(color: AppColors.workerAccent),
                      SizedBox(height: 14),
                      Text('Cargando saldos reales del Libro Mayor...'),
                    ],
                  )
                : Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(
                        Icons.account_balance_wallet_outlined,
                        size: 48,
                        color: AppColors.muted,
                      ),
                      const SizedBox(height: 12),
                      Text(
                        widget.appState.walletError ??
                            'No se pudo cargar tu billetera en este momento.',
                        textAlign: TextAlign.center,
                        style: AppTypography.bodyMd.copyWith(color: AppColors.muted),
                      ),
                      const SizedBox(height: 16),
                      ChambaButton(
                        label: 'Reintentar',
                        onPressed: () => widget.appState.fetchWallet(),
                      ),
                    ],
                  ),
          ),
        ),
      );
    }

    final availableBal = wallet?.availableBalance ?? 0.0;
    final escrowBal = wallet?.inEscrowBalance ?? 0.0;

    final weeklyItems = wallet != null
        ? wallet.calculateWeeklyEarnings()
        : const [
            DailyEarning(day: 'Lun', amount: 0.0),
            DailyEarning(day: 'Mar', amount: 0.0),
            DailyEarning(day: 'Mié', amount: 0.0),
            DailyEarning(day: 'Jue', amount: 0.0),
            DailyEarning(day: 'Vie', amount: 0.0),
            DailyEarning(day: 'Sáb', amount: 0.0),
            DailyEarning(day: 'Dom', amount: 0.0),
          ];

    final totalWeekly = wallet?.totalWeeklyEarnings ?? 0.0;

    final double maxAmount = weeklyItems.fold<double>(1.0, (m, e) => e.amount > m ? e.amount : m);

    return Scaffold(
      backgroundColor: AppColors.canvas,
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        title: Text(
          'Mi Billetera',
          style: AppTypography.headlineSm.copyWith(
            fontWeight: FontWeight.w800,
            color: AppColors.primary,
          ),
        ),
        actions: [
          Container(
            margin: const EdgeInsets.only(right: 16),
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            decoration: BoxDecoration(
              color: const Color(0xFFDCFCE7),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: const Color(0xFF16A34A),
              ),
            ),
            alignment: Alignment.center,
            child: const Text(
              'LEDGER',
              style: TextStyle(
                color: Color(0xFF15803D),
                fontWeight: FontWeight.w800,
                fontSize: 11,
              ),
            ),
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: () async => widget.appState.fetchWallet(),
        color: AppColors.workerAccent,
        child: SingleChildScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.all(16.0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Notice banner
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: const Color(0xFFF0FDF4),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: const Color(0xFFBBF7D0),
                  ),
                ),
                child: Row(
                  children: [
                    const Icon(
                      Icons.verified_outlined,
                      color: Color(0xFF16A34A),
                      size: 20,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        'Billetera respaldada en tiempo real por el Libro Mayor inmutable.',
                        style: AppTypography.labelSm.copyWith(
                          color: const Color(0xFF166534),
                          fontSize: 11.5,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),

              // Main Balances Card
              ChambaCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(
                      alignment: WrapAlignment.spaceBetween,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      spacing: 8,
                      runSpacing: 4,
                      children: [
                        Text(
                          'Estado de Cuenta',
                          style: AppTypography.labelSm.copyWith(
                            color: AppColors.muted,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                          decoration: BoxDecoration(
                            color: AppColors.tertiary.withValues(alpha: 0.12),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Text(
                            'Semana Actual',
                            style: AppTypography.labelSm.copyWith(
                              color: AppColors.tertiary,
                              fontWeight: FontWeight.w700,
                              fontSize: 10,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    LayoutBuilder(
                      builder: (context, boxConstraints) {
                        final isNarrow = boxConstraints.maxWidth < 280;

                        final disponibleBox = Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: const Color(0xFFF0FDF4),
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(color: const Color(0xFFBBF7D0)),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                children: [
                                  Expanded(
                                    child: Text(
                                      'Disponible',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: AppTypography.labelSm.copyWith(
                                        color: const Color(0xFF166534),
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 4),
                                  const Icon(Icons.arrow_downward_rounded, size: 14, color: Color(0xFF16A34A)),
                                ],
                              ),
                              const SizedBox(height: 4),
                              Text(
                                'S/. ${availableBal.toStringAsFixed(2)}',
                                style: AppTypography.headlineSm.copyWith(
                                  fontWeight: FontWeight.w900,
                                  color: const Color(0xFF14532D),
                                  fontSize: 20,
                                ),
                              ),
                              const SizedBox(height: 8),
                              ConstrainedBox(
                                constraints: const BoxConstraints(minHeight: 32),
                                child: SizedBox(
                                  width: double.infinity,
                                  child: ElevatedButton(
                                    style: ElevatedButton.styleFrom(
                                      backgroundColor: const Color(0xFF16A34A),
                                      foregroundColor: Colors.white,
                                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                                      elevation: 0,
                                    ),
                                    onPressed: _showWithdrawModal,
                                    child: const Text(
                                      'Retirar',
                                      textAlign: TextAlign.center,
                                      style: TextStyle(fontWeight: FontWeight.w800, fontSize: 11),
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        );

                        final escrowBox = Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: const Color(0xFFEFF6FF),
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(color: const Color(0xFFBFDBFE)),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                children: [
                                  Expanded(
                                    child: Text(
                                      'En Custodia (Escrow)',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: AppTypography.labelSm.copyWith(
                                        color: const Color(0xFF1E40AF),
                                        fontWeight: FontWeight.w700,
                                        fontSize: 11,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 4),
                                  const Icon(Icons.lock_clock_rounded, size: 14, color: Color(0xFF2563EB)),
                                ],
                              ),
                              const SizedBox(height: 4),
                              Text(
                                'S/. ${escrowBal.toStringAsFixed(2)}',
                                style: AppTypography.headlineSm.copyWith(
                                  fontWeight: FontWeight.w900,
                                  color: const Color(0xFF1E3A8A),
                                  fontSize: 20,
                                ),
                              ),
                              const SizedBox(height: 8),
                              Container(
                                width: double.infinity,
                                height: 32,
                                padding: const EdgeInsets.symmetric(horizontal: 6),
                                decoration: BoxDecoration(
                                  color: Colors.white.withValues(alpha: 0.8),
                                  borderRadius: BorderRadius.circular(8),
                                  border: Border.all(color: const Color(0xFFDBEAFE)),
                                ),
                                alignment: Alignment.center,
                                child: Text(
                                  isReal
                                      ? '${wallet.recentTransactions.where((t) => t.type == 'HOLD_ESCROW').length} retenciones activas'
                                      : '2 obras en proceso',
                                  style: AppTypography.labelSm.copyWith(
                                    color: const Color(0xFF1E40AF),
                                    fontWeight: FontWeight.w600,
                                    fontSize: 11,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        );
                        if (isNarrow) {
                          return Column(
                            children: [
                              disponibleBox,
                              const SizedBox(height: 10),
                              escrowBox,
                            ],
                          );
                        }

                        return Row(
                          children: [
                            Expanded(child: disponibleBox),
                            const SizedBox(width: 10),
                            Expanded(child: escrowBox),
                          ],
                        );
                      },
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),

              // Weekly Earnings Bar Chart Card (Derivado de recentTransactions reales)
              ChambaCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(
                      alignment: WrapAlignment.spaceBetween,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      spacing: 6,
                      runSpacing: 4,
                      children: [
                        Text(
                          'Ingresos Semanales: S/. ${totalWeekly.toStringAsFixed(2)}',
                          style: AppTypography.bodyLgMedium.copyWith(
                            fontWeight: FontWeight.w800,
                            fontSize: 13.5,
                            color: AppColors.neutral,
                          ),
                        ),
                        if (_hoveredDayIndex != null && _hoveredDayIndex! < weeklyItems.length)
                          Text(
                            '${weeklyItems[_hoveredDayIndex!].day}: S/. ${weeklyItems[_hoveredDayIndex!].amount.toStringAsFixed(2)}',
                            style: AppTypography.labelSm.copyWith(
                              color: AppColors.workerAccent,
                              fontWeight: FontWeight.w800,
                            ),
                          )
                        else
                          Text(
                            isReal ? 'Últimos 7 días (Ledger)' : 'Sábado top día ⭐',
                            style: AppTypography.labelSm.copyWith(color: AppColors.muted, fontSize: 11),
                          ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 12),
                      decoration: BoxDecoration(
                        color: AppColors.surfaceContainerLow,
                        borderRadius: BorderRadius.circular(16),
                      ),
                      child: LayoutBuilder(
                        builder: (context, chartConstraints) {
                          return SingleChildScrollView(
                            scrollDirection: Axis.horizontal,
                            physics: chartConstraints.maxWidth < 280
                                ? const AlwaysScrollableScrollPhysics()
                                : const NeverScrollableScrollPhysics(),
                            child: ConstrainedBox(
                              constraints: BoxConstraints(minWidth: chartConstraints.maxWidth),
                              child: Row(
                                mainAxisAlignment: MainAxisAlignment.spaceAround,
                                crossAxisAlignment: CrossAxisAlignment.end,
                                children: List.generate(weeklyItems.length, (index) {
                                  final item = weeklyItems[index];
                                  final double amount = item.amount;
                                  final String day = item.day;
                                  final bool isBest = item.isBest;
                                  final barHeight = maxAmount > 0
                                      ? (amount / maxAmount) * 85.0
                                      : 4.0;

                                  return GestureDetector(
                                    onTap: () {
                                      setState(() => _hoveredDayIndex = index);
                                    },
                                    child: Column(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Text(
                                          'S/.${amount.toStringAsFixed(0)}',
                                          style: TextStyle(
                                            fontSize: 9,
                                            fontWeight: isBest ? FontWeight.w800 : FontWeight.w600,
                                            color: isBest ? AppColors.secondary : AppColors.muted,
                                          ),
                                        ),
                                        const SizedBox(height: 4),
                                        Container(
                                          width: 24,
                                          height: barHeight < 4.0 ? 4.0 : barHeight,
                                          decoration: BoxDecoration(
                                            gradient: LinearGradient(
                                              colors: isBest
                                                  ? [AppColors.secondary, const Color(0xFFEA580C)]
                                                  : [AppColors.workerAccent, const Color(0xFF0F766E)],
                                              begin: Alignment.topCenter,
                                              end: Alignment.bottomCenter,
                                            ),
                                            borderRadius: const BorderRadius.vertical(top: Radius.circular(6)),
                                            boxShadow: isBest
                                                ? [
                                                    BoxShadow(
                                                      color: AppColors.secondary.withValues(alpha: 0.35),
                                                      blurRadius: 6,
                                                      offset: const Offset(0, -2),
                                                    ),
                                                  ]
                                                : null,
                                          ),
                                        ),
                                        const SizedBox(height: 6),
                                        Text(
                                          day,
                                          style: TextStyle(
                                            fontSize: 11,
                                            fontWeight: isBest ? FontWeight.w800 : FontWeight.w600,
                                            color: isBest ? AppColors.secondary : AppColors.neutral,
                                          ),
                                        ),
                                      ],
                                    ),
                                  );
                                }),
                              ),
                            ),
                          );
                        },
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),

              // History of Movements (Real Ledger Entries)
              ChambaCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(
                      alignment: WrapAlignment.spaceBetween,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      spacing: 8,
                      runSpacing: 4,
                      children: [
                        Text(
                          'Historial de Movimientos',
                          style: AppTypography.bodyLgMedium.copyWith(
                            fontWeight: FontWeight.w800,
                            color: AppColors.primary,
                          ),
                        ),
                        Text(
                          'Libro Mayor Inmutable',
                          style: AppTypography.labelSm.copyWith(color: AppColors.muted),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    if (wallet == null || wallet.recentTransactions.isEmpty)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 24.0),
                        child: Center(
                          child: Column(
                            children: [
                              const Icon(Icons.receipt_long_outlined, size: 36, color: AppColors.muted),
                              const SizedBox(height: 8),
                              Text(
                                'Aún sin movimientos registrados',
                                style: AppTypography.bodyLgMedium.copyWith(color: AppColors.muted),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                'Las liberaciones de Escrow aparecerán aquí automáticamente.',
                                style: AppTypography.labelSm.copyWith(color: AppColors.muted),
                              ),
                            ],
                          ),
                        ),
                      )
                    else if (isReal)
                      ...wallet.recentTransactions.map((tx) {
                        final isIncome = tx.isIncome;
                        String title;
                        IconData iconData;
                        Color circleBg;
                        Color iconColor;

                        switch (tx.type) {
                          case 'RELEASE_ESCROW':
                            title = 'Liberación de garantía';
                            iconData = Icons.check_circle_outline;
                            circleBg = const Color(0xFFDCFCE7);
                            iconColor = const Color(0xFF16A34A);
                            break;
                          case 'HOLD_ESCROW':
                            title = 'Depósito en garantía';
                            iconData = Icons.lock_clock_outlined;
                            circleBg = const Color(0xFFDBEAFE);
                            iconColor = const Color(0xFF2563EB);
                            break;
                          case 'COMMISSION':
                            title = 'Comisión de plataforma (8%)';
                            iconData = Icons.percent_rounded;
                            circleBg = const Color(0xFFFEF3C7);
                            iconColor = const Color(0xFFD97706);
                            break;
                          case 'SERVICE_FEE':
                            title = 'Tarifa de servicio';
                            iconData = Icons.receipt_outlined;
                            circleBg = const Color(0xFFFEF3C7);
                            iconColor = const Color(0xFFD97706);
                            break;
                          case 'COMPENSATION':
                            title = 'Compensación por cancelación';
                            iconData = Icons.add_moderator_outlined;
                            circleBg = const Color(0xFFDCFCE7);
                            iconColor = const Color(0xFF16A34A);
                            break;
                          case 'REFUND_ESCROW':
                            title = 'Reembolso de garantía';
                            iconData = Icons.replay_circle_filled_outlined;
                            circleBg = const Color(0xFFEDE9FE);
                            iconColor = const Color(0xFF7C3AED);
                            break;
                          case 'DEPOSIT':
                            title = 'Recarga / Depósito';
                            iconData = Icons.account_balance_wallet_outlined;
                            circleBg = const Color(0xFFDCFCE7);
                            iconColor = const Color(0xFF16A34A);
                            break;
                          case 'WITHDRAW':
                            title = 'Solicitud de retiro';
                            iconData = Icons.outbound_outlined;
                            circleBg = const Color(0xFFFEF3C7);
                            iconColor = const Color(0xFFD97706);
                            break;
                          default:
                            title = 'Movimiento (${tx.type})';
                            iconData = isIncome ? Icons.check_circle_outline : Icons.receipt_long_outlined;
                            circleBg = isIncome ? const Color(0xFFDCFCE7) : const Color(0xFFF1F5F9);
                            iconColor = isIncome ? const Color(0xFF16A34A) : const Color(0xFF64748B);
                        }

                        return Padding(
                          padding: const EdgeInsets.only(bottom: 12.0),
                          child: Row(
                            children: [
                              Container(
                                padding: const EdgeInsets.all(6),
                                decoration: BoxDecoration(
                                  color: circleBg,
                                  shape: BoxShape.circle,
                                ),
                                child: Icon(
                                  iconData,
                                  size: 16,
                                  color: iconColor,
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      title,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: AppTypography.labelLg.copyWith(
                                        fontWeight: FontWeight.w700,
                                        fontSize: 12,
                                      ),
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      '${tx.description ?? "Operación de Ledger"} • ${_formatDate(tx.createdAt)}',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: AppTypography.labelSm.copyWith(
                                        color: AppColors.muted,
                                        fontSize: 10,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 6),
                              Column(
                                crossAxisAlignment: CrossAxisAlignment.end,
                                children: [
                                  Text(
                                    '${isIncome ? "+" : ""}S/. ${tx.amount.abs().toStringAsFixed(2)}',
                                    style: AppTypography.bodyLgMedium.copyWith(
                                      fontWeight: FontWeight.w800,
                                      color: isIncome ? const Color(0xFF16A34A) : const Color(0xFF1E40AF),
                                      fontSize: 12,
                                    ),
                                  ),
                                  Text(
                                    tx.type == 'WITHDRAW'
                                        ? 'Registrada'
                                        : (isIncome ? 'Acreditado' : 'En Custodia'),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: 9,
                                      fontWeight: FontWeight.w600,
                                      color: isIncome ? const Color(0xFF16A34A) : const Color(0xFF2563EB),
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        );
                      }),
                  ],
                ),
              ),
              const SizedBox(height: 24),
            ],
          ),
        ),
      ),
    );
  }
}
