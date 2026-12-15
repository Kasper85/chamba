import 'dart:async';
import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/material.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_typography.dart';
import '../../core/widgets/chamba_button.dart';
import '../../core/widgets/chamba_card.dart';
import '../../core/widgets/chamba_badge.dart';
import '../../core/widgets/price_dial_stepper.dart';
import '../../data/models/job_request.dart';
import '../../data/models/bid.dart';
import '../../data/models/worker_profile.dart';
import '../../data/services/api_client.dart';
import '../state/app_state.dart';
import '../widgets/bids/received_bid_card.dart';
import '../widgets/topup_wallet_sheet.dart';
import 'worker_profile_detail_screen.dart';
import 'chat_screen.dart';
import 'job_tracking_screen.dart';

enum BidFilter {
  all,
  bestRated,
  fastest,
  lowestPrice,
}

class ReceivedBidsScreen extends StatefulWidget {
  final AppState appState;
  final JobRequest job;

  const ReceivedBidsScreen({
    super.key,
    required this.appState,
    required this.job,
  });

  @override
  State<ReceivedBidsScreen> createState() => _ReceivedBidsScreenState();
}

class _ReceivedBidsScreenState extends State<ReceivedBidsScreen> {
  late JobRequest _currentJob;
  BidFilter _selectedFilter = BidFilter.all;

  // Voice Note Playback state
  AudioPlayer? _audioPlayer;
  StreamSubscription<void>? _playerCompleteSub;
  StreamSubscription<Duration>? _playerPosSub;
  String? _currentlyPlayingBidId;
  int _playbackSecond = 0;
  Timer? _playbackTimer;

  @override
  void initState() {
    super.initState();
    _currentJob = widget.job;
    widget.appState.addListener(_onStateUpdate);
    widget.appState.joinJobRoom(_currentJob.id);
  }

  void _onStateUpdate() {
    if (mounted) {
      final updated = widget.appState.jobs.firstWhere(
        (j) => j.id == widget.job.id,
        orElse: () => _currentJob,
      );
      setState(() => _currentJob = updated);
    }
  }

  @override
  void dispose() {
    widget.appState.leaveJobRoom(_currentJob.id);
    _playbackTimer?.cancel();
    _playerCompleteSub?.cancel();
    _playerPosSub?.cancel();
    _audioPlayer?.dispose();
    widget.appState.removeListener(_onStateUpdate);
    super.dispose();
  }

  Future<void> _toggleVoicePlayback(Bid bid) async {
    if (_currentlyPlayingBidId == bid.id) {
      _playbackTimer?.cancel();
      await _audioPlayer?.stop();
      if (!mounted) return;
      setState(() {
        _currentlyPlayingBidId = null;
        _playbackSecond = 0;
      });
      return;
    }

    final url = bid.voiceNoteUrl;
    if (url == null || url.isEmpty) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Audio no disponible para reproducción.'),
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }

    _playbackTimer?.cancel();
    _audioPlayer ??= AudioPlayer();
    await _audioPlayer!.stop();
    _playerCompleteSub?.cancel();
    _playerPosSub?.cancel();

    setState(() {
      _currentlyPlayingBidId = bid.id;
      _playbackSecond = 0;
    });

    _playerCompleteSub = _audioPlayer!.onPlayerComplete.listen((_) {
      _playbackTimer?.cancel();
      if (mounted) {
        setState(() {
          _currentlyPlayingBidId = null;
          _playbackSecond = 0;
        });
      }
    });

    _playerPosSub = _audioPlayer!.onPositionChanged.listen((pos) {
      if (!mounted || _currentlyPlayingBidId != bid.id) return;
      final secs = pos.inSeconds;
      if (secs != _playbackSecond) {
        setState(() => _playbackSecond = secs);
      }
    });

    try {
      await _audioPlayer!.play(UrlSource(url));
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _currentlyPlayingBidId = null;
        _playbackSecond = 0;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('No se pudo reproducir la nota de voz.'),
          backgroundColor: AppColors.error,
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  List<Bid> _getSortedBids(List<Bid> bids) {
    final list = bids.where((b) => b.status != BidStatus.withdrawn).toList();
    switch (_selectedFilter) {
      case BidFilter.bestRated:
        list.sort((a, b) => b.workerRating.compareTo(a.workerRating));
        break;
      case BidFilter.fastest:
        list.sort((a, b) => a.etaMinutes.compareTo(b.etaMinutes));
        break;
      case BidFilter.lowestPrice:
        list.sort((a, b) => a.amount.compareTo(b.amount));
        break;
      case BidFilter.all:
        break;
    }
    return list;
  }

  void _showPaymentConfirmationSheet(Bid bid) {
    final agreedPrice = bid.amount;
    const serviceFee = 2.0;
    final totalEscrow = agreedPrice + serviceFee;
    var selectedMethod = 'saldo';

    const methods = <({
      String id,
      String title,
      String subtitle,
      IconData icon,
    })>[
      (
        id: 'saldo',
        title: 'Saldo CHAMBA',
        subtitle: 'Custodia Escrow desde tu billetera',
        icon: Icons.account_balance_wallet_outlined,
      ),
      (
        id: 'yape_plin',
        title: 'Yape / Plin',
        subtitle: 'Recarga rápida y custodia Escrow',
        icon: Icons.qr_code_2,
      ),
      (
        id: 'tarjeta',
        title: 'Tarjeta',
        subtitle: 'Cargo con tarjeta y custodia Escrow',
        icon: Icons.credit_card,
      ),
    ];

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setSheetState) {
            final methodLabel = methods
                .firstWhere((m) => m.id == selectedMethod)
                .title;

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
                      const SizedBox(height: 18),
                      Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.all(8),
                            decoration: BoxDecoration(
                              color: AppColors.primary.withValues(alpha: 0.1),
                              shape: BoxShape.circle,
                            ),
                            child: const Icon(
                              Icons.shield_outlined,
                              color: AppColors.primary,
                              size: 24,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Pago en Garantía (Escrow)',
                                  style: AppTypography.headlineSm.copyWith(
                                    fontWeight: FontWeight.w800,
                                    color: AppColors.primary,
                                    fontSize: 18,
                                  ),
                                ),
                                Text(
                                  'Custodia 100% segura hasta tu conformidad',
                                  style: AppTypography.labelSm
                                      .copyWith(color: AppColors.muted),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 16),

                      Text(
                        '¿Cómo deseas pagar?',
                        style: AppTypography.labelLg.copyWith(
                          color: AppColors.primary,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 8),
                      ...methods.map((method) {
                        final isSelected = selectedMethod == method.id;
                        return Padding(
                          padding: const EdgeInsets.only(bottom: 8),
                          child: InkWell(
                            borderRadius: BorderRadius.circular(12),
                            onTap: () => setSheetState(
                              () => selectedMethod = method.id,
                            ),
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 10,
                              ),
                              decoration: BoxDecoration(
                                color: isSelected
                                    ? AppColors.primary.withValues(alpha: 0.06)
                                    : Colors.white,
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(
                                  color: isSelected
                                      ? AppColors.primary
                                      : const Color(0x1F173B4D),
                                  width: isSelected ? 1.5 : 1,
                                ),
                              ),
                              child: Row(
                                children: [
                                  Icon(
                                    method.icon,
                                    color: isSelected
                                        ? AppColors.primary
                                        : AppColors.muted,
                                    size: 20,
                                  ),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          method.title,
                                          style: AppTypography.bodyMd.copyWith(
                                            fontWeight: FontWeight.w700,
                                            color: AppColors.neutral,
                                          ),
                                        ),
                                        Text(
                                          method.subtitle,
                                          style: AppTypography.labelSm.copyWith(
                                            color: AppColors.muted,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  Icon(
                                    isSelected
                                        ? Icons.radio_button_checked
                                        : Icons.radio_button_off,
                                    color: isSelected
                                        ? AppColors.primary
                                        : AppColors.muted,
                                    size: 20,
                                  ),
                                ],
                              ),
                            ),
                          ),
                        );
                      }),
                      const SizedBox(height: 10),

                      // Card con desglose formal conforme a ALCANCE.md §3
                      Container(
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(color: const Color(0x1F173B4D)),
                        ),
                        child: Column(
                          children: [
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Text(
                                  'Precio de la chamba:',
                                  style: AppTypography.bodyMd
                                      .copyWith(color: AppColors.neutral),
                                ),
                                Text(
                                  'S/ ${agreedPrice.toStringAsFixed(2)}',
                                  style: AppTypography.bodyLgMedium.copyWith(
                                    fontWeight: FontWeight.w700,
                                    color: AppColors.neutral,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 10),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Text(
                                  'Tarifa de servicio CHAMBA:',
                                  style: AppTypography.bodyMd
                                      .copyWith(color: AppColors.muted),
                                ),
                                Text(
                                  'S/ ${serviceFee.toStringAsFixed(2)}',
                                  style: AppTypography.bodyMd.copyWith(
                                    fontWeight: FontWeight.w600,
                                    color: AppColors.muted,
                                  ),
                                ),
                              ],
                            ),
                            const Padding(
                              padding: EdgeInsets.symmetric(vertical: 12),
                              child: Divider(
                                height: 1,
                                color: Color(0x1F173B4D),
                              ),
                            ),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Expanded(
                                  child: Text(
                                    'Total a retener en garantía:',
                                    style: AppTypography.bodyLgMedium.copyWith(
                                      fontWeight: FontWeight.w800,
                                      color: AppColors.primary,
                                    ),
                                  ),
                                ),
                                Text(
                                  'S/ ${totalEscrow.toStringAsFixed(2)}',
                                  style: AppTypography.headlineSm.copyWith(
                                    fontWeight: FontWeight.w900,
                                    color: AppColors.secondary,
                                    fontSize: 20,
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 12),

                      // Banner resumen claro
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 8,
                        ),
                        decoration: BoxDecoration(
                          color: const Color(0xFFEFF6FF),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(
                            color: const Color(0xFFBFDBFE),
                          ),
                        ),
                        child: Row(
                          children: [
                            const Icon(
                              Icons.info_outline,
                              size: 16,
                              color: Color(0xFF1D4ED8),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                'Pago con $methodLabel · S/ ${agreedPrice.toStringAsFixed(0)} + S/ 2 tarifa = S/ ${totalEscrow.toStringAsFixed(0)}',
                                style: AppTypography.labelSm.copyWith(
                                  color: const Color(0xFF1E40AF),
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 20),

                      ChambaButton(
                        label: selectedMethod == 'yape_plin'
                            ? 'Pagar con Yape / Plin S/ ${totalEscrow.toStringAsFixed(2)}'
                            : 'Confirmar y Retener S/ ${totalEscrow.toStringAsFixed(2)}',
                        leadingIcon: selectedMethod == 'yape_plin'
                            ? Icons.qr_code_2
                            : Icons.lock_outline,
                        onPressed: () async {
                          Navigator.of(ctx).pop();
                          final available = widget.appState.walletSummary?.availableBalance ?? 0.0;
                          if ((selectedMethod == 'yape_plin' || selectedMethod == 'tarjeta') &&
                              available < totalEscrow) {
                            final missing = totalEscrow - available;
                            final toppedUp = await showTopupWalletSheet(
                              context,
                              appState: widget.appState,
                              missingAmount: missing,
                            );
                            if (!toppedUp || !mounted) return;
                          }
                          await _executeAcceptAndHold(
                            bid,
                            agreedPrice,
                            totalEscrow,
                          );
                        },
                      ),
                      const SizedBox(height: 8),
                      TextButton(
                        onPressed: () => Navigator.of(ctx).pop(),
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
          },
        );
      },
    );
  }

  Future<void> _executeAcceptAndHold(
    Bid bid,
    double agreedPrice,
    double totalEscrow,
  ) async {
    try {
      await widget.appState.acceptBid(
        jobId: _currentJob.id,
        bidId: bid.id,
      );
    } on ApiException catch (e) {
      if (!mounted) return;
      final isInsufficientBalance = e.data is Map &&
          (e.data['code'] == 'SALDO_INSUFICIENTE' ||
              e.message.toUpperCase().contains('SALDO INSUFICIENTE'));

      if (isInsufficientBalance) {
        final dataMap = e.data as Map;
        final totalReq = (dataMap['totalRequired'] as num?)?.toDouble() ?? totalEscrow;
        final available = (dataMap['available'] as num?)?.toDouble() ?? 0.0;
        final missing = (dataMap['missing'] as num?)?.toDouble() ?? (totalReq - available);

        showDialog(
          context: context,
          builder: (ctx) => AlertDialog(
            title: const Row(
              children: [
                Icon(Icons.account_balance_wallet_outlined, color: AppColors.secondary),
                SizedBox(width: 8),
                Expanded(child: Text('Saldo insuficiente')),
              ],
            ),
            content: Text(
              'Se requiere retener S/ ${totalReq.toStringAsFixed(2)} con Saldo CHAMBA.\n'
              'Tu saldo disponible es S/ ${available.toStringAsFixed(2)}.\n\n'
              'Te faltan S/ ${missing.toStringAsFixed(2)}.',
              style: AppTypography.bodyMd,
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(ctx).pop(),
                child: const Text('Cancelar', style: TextStyle(color: AppColors.muted)),
              ),
              ElevatedButton(
                style: ElevatedButton.styleFrom(backgroundColor: AppColors.primary),
                onPressed: () async {
                  Navigator.of(ctx).pop();
                  final toppedUp = await showTopupWalletSheet(
                    context,
                    appState: widget.appState,
                    missingAmount: missing,
                  );
                  if (toppedUp && mounted) {
                    await _executeAcceptAndHold(bid, agreedPrice, totalEscrow);
                  }
                },
                child: const Text('Cargar saldo', style: TextStyle(color: Colors.white)),
              ),
            ],
          ),
        );
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(e.message),
            backgroundColor: AppColors.error,
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
      return;
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Error al aceptar la oferta: $e'),
          backgroundColor: AppColors.error,
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }

    if (!mounted) return;
    Navigator.of(context).pushReplacement(
      MaterialPageRoute(
        builder: (_) => JobTrackingScreen(
          appState: widget.appState,
          job: widget.appState.activeJob!,
        ),
      ),
    );
  }

  void _showCounterOfferModal(Bid bid) {
    double counterValue = widget.job.budget;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (context, setModalState) {
            return Container(
              padding: const EdgeInsets.all(24),
              decoration: const BoxDecoration(
                color: AppColors.canvas,
                borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
              ),
              child: SafeArea(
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
                    const SizedBox(height: 18),
                    Text(
                      'Contraofertar a ${bid.workerName}',
                      style: AppTypography.headlineSm.copyWith(
                        fontWeight: FontWeight.w800,
                        color: AppColors.primary,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'El técnico ofertó S/. ${bid.amount.toStringAsFixed(0)}. Tu propuesta solo vale si el técnico la acepta.',
                      style: AppTypography.bodyMd.copyWith(color: AppColors.muted),
                    ),
                    const SizedBox(height: 20),
                    PriceDialStepper(
                      currentPrice: counterValue,
                      recommendedPrice: widget.job.budget,
                      minPrice: 20.0,
                      maxPrice: 1500.0,
                      label: 'Tu Contraoferta en Soles',
                      onPriceChanged: (val) {
                        setModalState(() => counterValue = val);
                      },
                    ),
                    const SizedBox(height: 20),
                    ChambaButton(
                      label: 'Enviar Contraoferta S/. ${counterValue.toStringAsFixed(0)}',
                      onPressed: () async {
                        final messenger = ScaffoldMessenger.of(this.context);
                        Navigator.of(ctx).pop();
                        try {
                          await widget.appState.counterBid(
                            jobId: _currentJob.id,
                            bidId: bid.id,
                            counterAmount: counterValue,
                          );
                          messenger.showSnackBar(
                            SnackBar(
                              content: Text(
                                'Contraoferta de S/. ${counterValue.toStringAsFixed(0)} enviada a ${bid.workerName}',
                              ),
                              backgroundColor: AppColors.secondary,
                            ),
                          );
                        } catch (e) {
                          messenger.showSnackBar(
                            SnackBar(
                              content: Text('No se pudo enviar la contraoferta: $e'),
                              backgroundColor: AppColors.error,
                            ),
                          );
                        }
                      },
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  Future<void> _confirmCancelJob() async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('¿Cancelar solicitud?'),
        content: const Text(
          'Esta solicitud dejará de mostrarse a los técnicos y se cancelará.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('No, mantener'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: AppColors.sosRed),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text(
              'Cancelar solicitud',
              style: TextStyle(color: Colors.white),
            ),
          ),
        ],
      ),
    );
    if (confirm != true || !mounted) return;

    final ok = await widget.appState.cancelJob(
      _currentJob.id,
      isWorkerDelay: false,
    );
    if (!mounted) return;
    if (ok) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Solicitud cancelada.')),
      );
      Navigator.of(context).pop();
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('No se pudo cancelar la solicitud en este estado.'),
          backgroundColor: AppColors.error,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final rawBids = _currentJob.bids;
    final sortedBids = _getSortedBids(rawBids);

    return Scaffold(
      backgroundColor: AppColors.canvas,
      appBar: AppBar(
        title: const Text('Ofertas Recibidas'),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: () => Navigator.of(context).pop(),
        ),
        actions: [
          if (_currentJob.status == JobStatus.searching ||
              _currentJob.status == JobStatus.negotiating)
            IconButton(
              icon: const Icon(Icons.cancel_outlined, color: AppColors.sosRed),
              tooltip: 'Cancelar solicitud',
              onPressed: _confirmCancelJob,
            ),
          IconButton(
            icon: const Icon(Icons.chat_bubble_outline),
            onPressed: () {
              Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (_) => ChatScreen(
                    appState: widget.appState,
                    job: _currentJob,
                  ),
                ),
              );
            },
          ),
        ],
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 20.0, vertical: 16.0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Header Request Card
              ChambaCard(
                color: _currentJob.isSos ? const Color(0xFFFFF7F5) : AppColors.primary,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        if (_currentJob.isSos)
                          const ChambaBadge.sos(label: 'URGENCIA SOS')
                        else
                          ChambaBadge.negotiating(label: _currentJob.status.displayLabel),
                        Text(
                          'S/. ${_currentJob.budget.toStringAsFixed(0)}',
                          style: AppTypography.numericBid.copyWith(
                            color: _currentJob.isSos ? AppColors.sosRed : Colors.white,
                            fontSize: 24,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Text(
                      _currentJob.title,
                      style: AppTypography.headlineSm.copyWith(
                        color: _currentJob.isSos ? AppColors.sosRedDark : Colors.white,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '${_currentJob.district} • ${_currentJob.address}',
                      style: AppTypography.labelSm.copyWith(
                        color: _currentJob.isSos ? AppColors.sosRed : Colors.white70,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),

              // Indicador de conexión en tiempo real y etiqueta honesta
              Wrap(
                spacing: 8,
                runSpacing: 6,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(
                      color: widget.appState.isSocketConnected
                          ? const Color(0xFFD1FAE5)
                          : const Color(0xFFFEF3C7),
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(
                        color: widget.appState.isSocketConnected
                            ? const Color(0xFF10B981)
                            : const Color(0xFFF59E0B),
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.circle,
                          size: 8,
                          color: widget.appState.isSocketConnected
                              ? const Color(0xFF047857)
                              : const Color(0xFFB45309),
                        ),
                        const SizedBox(width: 6),
                        Text(
                          widget.appState.isSocketConnected
                              ? 'Ofertas en vivo conectadas'
                              : 'Sin conexión en vivo',
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w700,
                            color: widget.appState.isSocketConnected
                                ? const Color(0xFF047857)
                                : const Color(0xFFB45309),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),

              // FEATURE 2: Quick Filter Chips
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    _buildFilterChip('Todos (${rawBids.length})', BidFilter.all),
                    _buildFilterChip('⭐ Mejor calificados', BidFilter.bestRated),
                    _buildFilterChip('⚡ Más rápidos', BidFilter.fastest),
                    _buildFilterChip('💰 Precio más bajo', BidFilter.lowestPrice),
                  ],
                ),
              ),
              const SizedBox(height: 14),

              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    'Técnicos postulados (${sortedBids.length})',
                    style: AppTypography.headlineSm.copyWith(
                      fontWeight: FontWeight.w800,
                      color: AppColors.neutral,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              Text(
                'Compara precios, tiempo de llegada y escucha sus notas de voz explicativas.',
                style: AppTypography.bodyMd.copyWith(color: AppColors.muted),
              ),
              const SizedBox(height: 16),

              if (sortedBids.isEmpty) ...[
                Container(
                  padding: const EdgeInsets.all(28),
                  decoration: BoxDecoration(
                    color: AppColors.card,
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: const Color(0x14202D33)),
                  ),
                  child: Column(
                    children: [
                      const CircularProgressIndicator(color: AppColors.secondary),
                      const SizedBox(height: 18),
                      Text(
                        'Esperando ofertas de técnicos...',
                        style: AppTypography.bodyLgMedium.copyWith(
                          fontWeight: FontWeight.w700,
                          color: AppColors.primary,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        'Los especialistas en tu zona han sido notificados. Recibirás propuestas con audio en breve.',
                        textAlign: TextAlign.center,
                        style: AppTypography.bodyMd.copyWith(color: AppColors.muted),
                      ),
                    ],
                  ),
                ),
              ] else ...[
                ...sortedBids.map((bid) {
                  final worker = widget.appState.workers.firstWhere(
                    (w) => w.id == bid.workerId,
                    orElse: () => WorkerProfile(
                      id: bid.workerId,
                      name: bid.workerName,
                      avatarInitials: bid.workerAvatar,
                      rating: bid.workerRating,
                      completedJobs: bid.workerCompletedJobs,
                      isVerified: bid.isWorkerVerified,
                      skills: const [],
                      bio: '',
                      baseRate: 0.0,
                      serviceRadiusKm: 10,
                      district: _currentJob.district,
                      phone: '',
                      dni: '',
                      experienceYears: 0,
                      reviews: const [],
                      isIdVerified: false,
                      hasCleanRecord: false,
                      offersWarranty: false,
                      isRealBackendWorker: !widget.appState.authState.useMockData,
                    ),
                  );
                  return ReceivedBidCard(
                    bid: bid,
                    worker: worker,
                    jobBudget: _currentJob.budget,
                    isPlayingVoice: _currentlyPlayingBidId == bid.id,
                    playbackSecond: _playbackSecond,
                    onViewProfile: () {
                      Navigator.of(context).push(
                        MaterialPageRoute(
                          builder: (_) => WorkerProfileDetailScreen(
                            worker: worker,
                            appState: widget.appState,
                          ),
                        ),
                      );
                    },
                    onToggleVoice: () => _toggleVoicePlayback(bid),
                    onAccept: () => _showPaymentConfirmationSheet(bid),
                    onCounterOffer: () => _showCounterOfferModal(bid),
                  );
                }),
              ],
              const SizedBox(height: 20),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildFilterChip(String label, BidFilter filter) {
    final isSelected = _selectedFilter == filter;
    return Padding(
      padding: const EdgeInsets.only(right: 8.0),
      child: ChoiceChip(
        selected: isSelected,
        label: Text(label),
        labelStyle: TextStyle(
          color: isSelected ? Colors.white : AppColors.neutral,
          fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
          fontSize: 12,
        ),
        selectedColor: AppColors.primary,
        backgroundColor: Colors.white,
        showCheckmark: false,
        onSelected: (val) {
          if (val) setState(() => _selectedFilter = filter);
        },
      ),
    );
  }

}
