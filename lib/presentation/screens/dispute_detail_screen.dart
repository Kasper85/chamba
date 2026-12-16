import 'package:flutter/material.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_typography.dart';
import '../../core/widgets/chamba_button.dart';
import '../../core/widgets/chamba_card.dart';
import '../../core/widgets/chamba_badge.dart';
import '../../data/models/job_request.dart';
import '../../data/services/disputes_api_service.dart';
import '../state/app_state.dart';

/// Pantalla de seguimiento y mediación de Disputas (ALCANCE.md §5, §8 L7, L13)
/// Cumple la regla dura: "La IA en disputas solo recomienda; nunca mueve dinero sola".
class DisputeDetailScreen extends StatefulWidget {
  final AppState appState;
  final JobRequest job;
  final String? initialReason;

  const DisputeDetailScreen({
    super.key,
    required this.appState,
    required this.job,
    this.initialReason,
  });

  @override
  State<DisputeDetailScreen> createState() => _DisputeDetailScreenState();
}

class _DisputeDetailScreenState extends State<DisputeDetailScreen> {
  late JobRequest _job;
  bool _hasAppealed = false;
  bool _isResolved = false;
  bool _isLoading = false;
  DisputeDetailData? _disputeData;
  final _statementController = TextEditingController();
  final _appealReasonController = TextEditingController();
  final _appealEvidenceController = TextEditingController();

  @override
  void initState() {
    super.initState();
    _job = widget.job;
    _isResolved = _job.status == JobStatus.completed;
    widget.appState.joinJobRoom(_job.id);
    widget.appState.addListener(_onStateChange);
    _loadDisputeData();
  }

  void _onStateChange() {
    if (!mounted) return;
    final updated = widget.appState.jobs.firstWhere(
      (j) => j.id == _job.id,
      orElse: () => _job,
    );
    if (updated.status != _job.status) {
      setState(() {
        _job = updated;
        if (_job.status == JobStatus.completed) {
          _isResolved = true;
        }
      });
      if (_job.status == JobStatus.completed) {
        _loadDisputeData();
      }
    }
  }

  Future<void> _loadDisputeData() async {
    setState(() => _isLoading = true);
    try {
      final data = await widget.appState.getDisputeForJob(_job.id);
      if (data != null && mounted) {
        setState(() {
          _disputeData = data;
          _hasAppealed = data.appealsCount >= 1;
          if (data.isResolved) {
            _isResolved = true;
            _job = _job.copyWith(status: JobStatus.completed);
          }
        });
      }
    } catch (_) {
      // Ignorar error de red y mantener estado local
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  void dispose() {
    widget.appState.leaveJobRoom(_job.id);
    widget.appState.removeListener(_onStateChange);
    _statementController.dispose();
    _appealReasonController.dispose();
    _appealEvidenceController.dispose();
    super.dispose();
  }

  String _verdictLabel(String? verdict) {
    switch (verdict) {
      case 'RELEASE_WORKER':
        return 'Liberar 100% al técnico';
      case 'REFUND_CLIENT':
        return 'Reembolsar 100% al cliente';
      case 'SPLIT':
        return 'Dividir fondos';
      default:
        return 'Pendiente';
    }
  }

  String _formatDate(String? iso) {
    if (iso == null || iso.isEmpty) return 'Fecha no disponible';
    final parsed = DateTime.tryParse(iso)?.toLocal();
    if (parsed == null) return iso;
    final dd = parsed.day.toString().padLeft(2, '0');
    final mm = parsed.month.toString().padLeft(2, '0');
    final hh = parsed.hour.toString().padLeft(2, '0');
    final min = parsed.minute.toString().padLeft(2, '0');
    return '$dd/$mm/${parsed.year} $hh:$min';
  }

  ({double workerNet, double clientRefund, double commission, double serviceFee})
      _calculateBreakdown(String verdict, int splitPercent) {
    final agreedPrice = _disputeData?.evidence?.budget ?? _job.budget;
    if (verdict == 'REFUND_CLIENT') {
      return (
        workerNet: 0.0,
        clientRefund: agreedPrice + 2.0,
        commission: 0.0,
        serviceFee: 0.0,
      );
    }
    if (verdict == 'RELEASE_WORKER') {
      final commission = double.parse((agreedPrice * 0.08).toStringAsFixed(2));
      final workerNet = double.parse((agreedPrice - commission).toStringAsFixed(2));
      return (
        workerNet: workerNet,
        clientRefund: 0.0,
        commission: commission,
        serviceFee: 2.0,
      );
    }
    final pct = splitPercent.clamp(1, 99) / 100.0;
    final workerGross = double.parse((agreedPrice * pct).toStringAsFixed(2));
    final clientRefund = double.parse((agreedPrice - workerGross).toStringAsFixed(2));
    final commission = double.parse((workerGross * 0.08).toStringAsFixed(2));
    final workerNet = double.parse((workerGross - commission).toStringAsFixed(2));
    return (
      workerNet: workerNet,
      clientRefund: clientRefund,
      commission: commission,
      serviceFee: 2.0,
    );
  }

  void _handleResolveBySupport() {
    String selectedVerdict =
        _disputeData?.recommendation?.verdict ?? 'SPLIT';
    int splitPercent = 50;
    final notesController = TextEditingController();
    String? notesError;
    bool isSubmitting = false;

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) {
          final breakdown = _calculateBreakdown(selectedVerdict, splitPercent);
          return AlertDialog(
            title: const Text('Resolver Disputa (Soporte)'),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Elige el veredicto y escribe una nota obligatoria:',
                    style: TextStyle(fontSize: 13),
                  ),
                  const SizedBox(height: 8),
                  RadioGroup<String>(
                    groupValue: selectedVerdict,
                    onChanged: (v) {
                      if (v != null) {
                        setDialogState(() => selectedVerdict = v);
                      }
                    },
                    child: const Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        RadioListTile<String>(
                          dense: true,
                          contentPadding: EdgeInsets.zero,
                          value: 'RELEASE_WORKER',
                          title: Text('Liberar al técnico'),
                        ),
                        RadioListTile<String>(
                          dense: true,
                          contentPadding: EdgeInsets.zero,
                          value: 'REFUND_CLIENT',
                          title: Text('Reembolsar al cliente'),
                        ),
                        RadioListTile<String>(
                          dense: true,
                          contentPadding: EdgeInsets.zero,
                          value: 'SPLIT',
                          title: Text('Dividir (1–99%)'),
                        ),
                      ],
                    ),
                  ),
                  if (selectedVerdict == 'SPLIT') ...[
                    Text(
                      'Porcentaje para el técnico: $splitPercent%',
                      style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
                    ),
                    Slider(
                      value: splitPercent.toDouble(),
                      min: 1,
                      max: 99,
                      divisions: 98,
                      label: '$splitPercent%',
                      onChanged: (val) =>
                          setDialogState(() => splitPercent = val.round()),
                    ),
                  ],
                  const SizedBox(height: 8),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: AppColors.surfaceContainerLow,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      'S/ ${breakdown.workerNet.toStringAsFixed(2)} al técnico, '
                      'S/ ${breakdown.clientRefund.toStringAsFixed(2)} al cliente, '
                      'S/ ${breakdown.commission.toStringAsFixed(2)} comisión'
                      '${breakdown.serviceFee > 0 ? ' (+ S/ ${breakdown.serviceFee.toStringAsFixed(2)} tarifa)' : ''}',
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 12.5,
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: notesController,
                    maxLines: 3,
                    decoration: InputDecoration(
                      labelText: 'Nota de resolución (obligatoria)',
                      hintText: 'Explica el motivo de tu decisión...',
                      border: const OutlineInputBorder(),
                      errorText: notesError,
                    ),
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: isSubmitting ? null : () => Navigator.of(ctx).pop(),
                child: const Text('Cancelar'),
              ),
              ElevatedButton(
                style: ElevatedButton.styleFrom(backgroundColor: AppColors.tertiary),
                onPressed: isSubmitting
                    ? null
                    : () async {
                        final note = notesController.text.trim();
                        if (note.isEmpty) {
                          setDialogState(
                            () => notesError = 'La nota de resolución es obligatoria',
                          );
                          return;
                        }
                        setDialogState(() => isSubmitting = true);
                        try {
                          final disputeId =
                              _disputeData?.id.isNotEmpty == true
                                  ? _disputeData!.id
                                  : _job.id;
                          final resolved = await widget.appState.resolveDispute(
                            disputeId: disputeId,
                            verdict: selectedVerdict,
                            workerSplitPercent:
                                selectedVerdict == 'SPLIT' ? splitPercent : null,
                            notes: note,
                          );
                          if (ctx.mounted) Navigator.of(ctx).pop();
                          if (mounted) {
                            setState(() {
                              if (resolved != null) {
                                _disputeData = resolved;
                              }
                              _isResolved = true;
                              _job = _job.copyWith(status: JobStatus.completed);
                            });
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                content: Text(
                                  'Disputa resuelta por Soporte. Fondos liquidados en libro mayor.',
                                ),
                                backgroundColor: AppColors.tertiary,
                              ),
                            );
                          }
                        } catch (e) {
                          setDialogState(() => isSubmitting = false);
                          if (mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                content: Text('Error al resolver disputa: $e'),
                                backgroundColor: AppColors.sosRed,
                              ),
                            );
                          }
                        }
                      },
                child: const Text(
                  'Confirmar y Liquidar',
                  style: TextStyle(color: Colors.white),
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  void _handleAppeal() {
    if (_hasAppealed) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Solo se permite una única apelación por disputa (§5.6).'),
          backgroundColor: AppColors.sosRed,
        ),
      );
      return;
    }

    String? error;
    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: const Text('Presentar Apelación Única'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text(
                  'Solo se admite una sola apelación si cuentas con nueva evidencia que no haya sido presentada antes.',
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _appealReasonController,
                  decoration: const InputDecoration(labelText: '¿Por qué apelas?'),
                  maxLines: 2,
                ),
                TextField(
                  controller: _appealEvidenceController,
                  decoration: InputDecoration(
                    labelText: 'Nueva evidencia',
                    errorText: error,
                  ),
                  maxLines: 2,
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('Cancelar'),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(backgroundColor: AppColors.primary),
              onPressed: () {
                final reason = _appealReasonController.text.trim();
                final evidence = _appealEvidenceController.text.trim();
                if (reason.isEmpty || evidence.isEmpty) {
                  setDialogState(() => error = 'Completa los dos campos');
                  return;
                }
                Navigator.of(ctx).pop();
                _sendAppeal(reason, evidence);
              },
              child: const Text('Enviar Apelación', style: TextStyle(color: Colors.white)),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _sendAppeal(String reason, String evidence) async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      await widget.appState.appealDispute(
        disputeId: _disputeData?.id ?? '',
        appealReason: reason,
        newEvidence: evidence,
      );
      if (!mounted) return;
      setState(() => _hasAppealed = true);
      messenger.showSnackBar(
        const SnackBar(
          content: Text('Apelación enviada a revisión de soporte.'),
          backgroundColor: AppColors.secondary,
        ),
      );
    } catch (e) {
      messenger.showSnackBar(
        SnackBar(
          content: Text('No se pudo enviar la apelación: $e'),
          backgroundColor: AppColors.sosRed,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.canvas,
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back, color: AppColors.neutral),
          onPressed: () => Navigator.of(context).pop(),
        ),
        title: Text(
          'Mediación y Disputa',
          style: AppTypography.headlineSm.copyWith(
            fontWeight: FontWeight.w800,
            color: AppColors.primary,
          ),
        ),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 16.0),
            child: Center(
              child: ChambaBadge(
                label: _isResolved
                    ? 'Resuelta'
                    : (_disputeData?.status == 'EN_REVISION'
                        ? 'En Revisión'
                        : 'Abierta'),
                type: _isResolved ? ChambaBadgeType.confirmed : ChambaBadgeType.counterReceived,
              ),
            ),
          ),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (_isLoading)
              const LinearProgressIndicator(color: AppColors.secondary, minHeight: 2),

            // Banner de fondos congelados o resuelto
            if (_isResolved) _buildResolvedFundsBanner() else _buildFrozenFundsBanner(),
            const SizedBox(height: 18),

            // Resumen de la solicitud
            _buildJobSummaryCard(),
            const SizedBox(height: 18),

            // Sugerencia automática basada en PIN y fotos
            _buildAiRecommendationCard(),
            const SizedBox(height: 18),

            // Evidencias (PIN y fotos antes/después)
            _buildEvidenceCard(),
            const SizedBox(height: 18),

            // Declaraciones de las partes
            _buildStatementsCard(),
            const SizedBox(height: 18),

            // Estado del ticket de soporte
            _buildSupportStatusCard(),
            const SizedBox(height: 24),

            // Botón de resolución de soporte (SOLO visible para soporte no involucrado y si no está resuelta)
            if (widget.appState.isSupportUser &&
                !_isResolved &&
                widget.appState.currentUser?.id != _job.clientId &&
                widget.appState.currentUser?.id != _job.workerId) ...[
              ChambaButton(
                label: 'Resolver Disputa (Operador de Soporte)',
                leadingIcon: Icons.admin_panel_settings_outlined,
                variant: ChambaButtonVariant.primary,
                onPressed: _handleResolveBySupport,
              ),
              const SizedBox(height: 12),
            ],

            // Botón de apelación si aplica
            if (_job.status == JobStatus.inDispute || _job.status == JobStatus.completed)
              ChambaButton(
                label: _hasAppealed ? 'Apelación en curso' : 'Presentar Apelación Única',
                leadingIcon: Icons.gavel_rounded,
                variant: ChambaButtonVariant.secondary,
                onPressed: _hasAppealed ? null : _handleAppeal,
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildFrozenFundsBanner() {
    // Banner de fondos congelados
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFFFEF2F2),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.sosRed.withValues(alpha: 0.3)),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: AppColors.sosRed.withValues(alpha: 0.12),
              shape: BoxShape.circle,
            ),
            child: const Icon(Icons.lock_clock, color: AppColors.sosRed, size: 26),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Fondos Congelados en Custodia',
                  style: AppTypography.headlineSm.copyWith(
                    fontWeight: FontWeight.w800,
                    fontSize: 15,
                    color: AppColors.sosRed,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  'Los S/ ${_job.budget.toStringAsFixed(2)} depositados no se liberarán ni transferirán hasta que el equipo de soporte resuelva este caso.',
                  style: AppTypography.labelSm.copyWith(color: AppColors.neutral, height: 1.35),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildJobSummaryCard() {
    return ChambaCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            _job.title,
            style: AppTypography.headlineSm.copyWith(
              fontWeight: FontWeight.w800,
              fontSize: 16,
              color: AppColors.primary,
            ),
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              const Icon(Icons.location_on_outlined, size: 16, color: AppColors.muted),
              const SizedBox(width: 4),
              Text(_job.district, style: AppTypography.labelSm.copyWith(color: AppColors.muted)),
              const Spacer(),
              Text(
                'Monto: S/ ${_job.budget.toStringAsFixed(2)}',
                style: AppTypography.labelSm.copyWith(
                  fontWeight: FontWeight.w700,
                  color: AppColors.neutral,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildAiRecommendationCard() {
    final rec = _disputeData?.recommendation;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFFF0FDF4),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.secondary.withValues(alpha: 0.3)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: AppColors.secondary.withValues(alpha: 0.15),
                  shape: BoxShape.circle,
                ),
                child: const Icon(Icons.fact_check_outlined, color: AppColors.secondary, size: 20),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  'Sugerencia automática basada en PIN y fotos. Soporte decide.',
                  style: AppTypography.headlineSm.copyWith(
                    fontWeight: FontWeight.w800,
                    fontSize: 13.5,
                    color: AppColors.secondary,
                  ),
                ),
              ),
            ],
          ),
          const Divider(height: 20),
          if (rec != null) ...[
            Text(
              'Veredicto sugerido: ${_verdictLabel(rec.verdict)} (${(rec.confidence * 100).toStringAsFixed(0)}%)',
              style: AppTypography.bodyMdMedium.copyWith(
                fontWeight: FontWeight.w800,
                color: AppColors.neutral,
              ),
            ),
            if (rec.justification.isNotEmpty) ...[
              const SizedBox(height: 6),
              Text(
                rec.justification,
                style: AppTypography.bodyMd.copyWith(color: AppColors.muted, fontSize: 12.5),
              ),
            ],
          ] else
            Text(
              'Sin sugerencia automática registrada todavía.',
              style: AppTypography.bodyMd.copyWith(color: AppColors.muted, fontSize: 12.5),
            ),
        ],
      ),
    );
  }

  Widget _buildEvidenceCard() {
    final evidence = _disputeData?.evidence;
    final isPinVerified = evidence?.isPinVerified ?? _job.isPinVerified;
    final beforeUrl = evidence?.beforePhotoUrl ?? _job.beforePhotoTag;
    final afterUrl = evidence?.afterPhotoUrl ?? _job.afterPhotoTag;

    return ChambaCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Evidencia del Servicio',
            style: AppTypography.headlineSm.copyWith(
              fontWeight: FontWeight.w800,
              fontSize: 14,
              color: AppColors.neutral,
            ),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Icon(
                isPinVerified ? Icons.verified_outlined : Icons.pin_outlined,
                size: 18,
                color: isPinVerified ? AppColors.tertiary : AppColors.muted,
              ),
              const SizedBox(width: 8),
              Text(
                isPinVerified
                    ? 'PIN presencial validado'
                    : 'PIN presencial no validado',
                style: AppTypography.bodyMd.copyWith(
                  fontWeight: FontWeight.w600,
                  color: isPinVerified ? AppColors.tertiary : AppColors.muted,
                ),
              ),
            ],
          ),
          if ((beforeUrl != null && beforeUrl.isNotEmpty) ||
              (afterUrl != null && afterUrl.isNotEmpty)) ...[
            const SizedBox(height: 12),
            Row(
              children: [
                if (beforeUrl != null && beforeUrl.isNotEmpty)
                  Expanded(
                    child: _buildEvidencePhoto('Foto Antes', beforeUrl),
                  ),
                if (beforeUrl != null &&
                    beforeUrl.isNotEmpty &&
                    afterUrl != null &&
                    afterUrl.isNotEmpty)
                  const SizedBox(width: 10),
                if (afterUrl != null && afterUrl.isNotEmpty)
                  Expanded(
                    child: _buildEvidencePhoto('Foto Después', afterUrl),
                  ),
              ],
            ),
          ] else ...[
            const SizedBox(height: 8),
            Text(
              'Sin fotos de antes/después registradas.',
              style: AppTypography.labelSm.copyWith(color: AppColors.muted),
            ),
          ],
          if (_disputeData?.appealReason != null &&
              _disputeData!.appealReason!.trim().isNotEmpty) ...[
            const SizedBox(height: 12),
            _buildStatementBubble(
              title: 'Apelación registrada',
              statement: _disputeData!.appealReason!,
              icon: Icons.gavel_outlined,
              color: AppColors.secondary,
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildEvidencePhoto(String label, String url) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: AppTypography.labelSm.copyWith(fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 4),
        ClipRRect(
          borderRadius: BorderRadius.circular(8),
          child: Image.network(
            url,
            height: 96,
            width: double.infinity,
            fit: BoxFit.cover,
            errorBuilder: (context, error, stackTrace) => Container(
              height: 96,
              color: AppColors.surfaceContainerLow,
              alignment: Alignment.center,
              child: const Icon(Icons.broken_image_outlined, color: AppColors.muted),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildStatementsCard() {
    final clientStmt = (_disputeData?.clientStatement?.trim().isNotEmpty == true)
        ? _disputeData!.clientStatement!
        : (widget.initialReason?.trim().isNotEmpty == true
            ? widget.initialReason!
            : 'Sin declaración registrada aún.');
    final workerStmt = (_disputeData?.workerStatement?.trim().isNotEmpty == true)
        ? _disputeData!.workerStatement!
        : 'Sin declaración registrada aún.';

    return ChambaCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Declaraciones de las Partes',
            style: AppTypography.headlineSm.copyWith(
              fontWeight: FontWeight.w800,
              fontSize: 14,
              color: AppColors.neutral,
            ),
          ),
          const SizedBox(height: 12),
          _buildStatementBubble(
            title: 'Cliente (${_job.clientName})',
            statement: clientStmt,
            icon: Icons.person_outline,
            color: AppColors.primary,
          ),
          const SizedBox(height: 10),
          _buildStatementBubble(
            title: 'Técnico (${_job.workerName ?? "Especialista"})',
            statement: workerStmt,
            icon: Icons.handyman_outlined,
            color: AppColors.workerAccent,
          ),
        ],
      ),
    );
  }

  Widget _buildStatementBubble({
    required String title,
    required String statement,
    required IconData icon,
    required Color color,
  }) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.surfaceContainerLow,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0x1F202D33)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 16, color: color),
              const SizedBox(width: 6),
              Text(
                title,
                style: AppTypography.labelSm.copyWith(fontWeight: FontWeight.w700, color: color),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(statement, style: AppTypography.bodyMd.copyWith(fontSize: 12.5)),
        ],
      ),
    );
  }

  Widget _buildSupportStatusCard() {
    final resolverDisplay = _disputeData?.resolvedBy?.fullName ??
        _disputeData?.resolvedBy?.email ??
        'Soporte';
    final openedDate = _formatDate(_disputeData?.createdAt ?? _job.createdAt.toIso8601String());
    final refundClient = _disputeData?.audit?.refundClient ??
        _disputeData?.settlement?.refundClient ??
        0.0;
    final amountToWorker = _disputeData?.audit?.amountToWorker ??
        _disputeData?.settlement?.amountToWorker ??
        0.0;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0x1F202D33)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(_isResolved ? Icons.verified_user : Icons.support_agent, size: 22, color: _isResolved ? AppColors.tertiary : AppColors.primary),
              const SizedBox(width: 8),
              Text(
                _isResolved ? 'Caso Resuelto por Soporte' : 'Caso en Revisión de Soporte',
                style: AppTypography.headlineSm.copyWith(
                  fontWeight: FontWeight.w800,
                  fontSize: 14,
                  color: AppColors.neutral,
                ),
              ),
              const Spacer(),
              ChambaBadge(
                label: _isResolved ? 'Cerrado' : 'Pendiente',
                type: _isResolved ? ChambaBadgeType.confirmed : ChambaBadgeType.inProgress,
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            _isResolved
                ? 'Resuelto por $resolverDisplay. '
                    'Cliente recibió S/ ${refundClient.toStringAsFixed(2)} y técnico recibió S/ ${amountToWorker.toStringAsFixed(2)}.'
                    '${_disputeData?.resolutionNotes != null ? '\nNota: ${_disputeData!.resolutionNotes}' : ''}'
                : 'Tu caso está pendiente de revisión de Soporte. Los fondos siguen en custodia.\nFecha de apertura: $openedDate',
            style: AppTypography.bodyMd.copyWith(color: AppColors.muted, fontSize: 12.5),
          ),
        ],
      ),
    );
  }

  Widget _buildResolvedFundsBanner() {
    final settlement = _disputeData?.settlement;
    final audit = _disputeData?.audit;
    final resolver = _disputeData?.resolvedBy;
    final agreedPrice = _job.budget;

    final totalCustody = audit?.totalCustody ?? settlement?.totalCustody ?? (agreedPrice + 2.0);
    final refundClient = audit?.refundClient ?? settlement?.refundClient ?? (agreedPrice * 0.5);
    final amountToWorker = audit?.amountToWorker ?? settlement?.amountToWorker ?? (agreedPrice * 0.5 * 0.92);
    final commission = audit?.commission ?? settlement?.commission ?? (agreedPrice * 0.5 * 0.08);
    final serviceFee = audit?.serviceFee ?? settlement?.serviceFee ?? 2.0;

    final formula = (audit?.invariantFormula.isNotEmpty ?? false)
        ? audit!.invariantFormula
        : '${totalCustody.toStringAsFixed(0)} = ${refundClient.toStringAsFixed(0)} + ${amountToWorker.toStringAsFixed(0)} + ${commission.toStringAsFixed(0)} + ${serviceFee.toStringAsFixed(0)}';

    final resolverDisplay = resolver?.fullName ?? resolver?.email ?? 'Operador de Soporte Oficial';
    final verdictLabel = settlement?.verdict == 'REFUND_CLIENT'
        ? 'Reembolso 100% al Cliente'
        : settlement?.verdict == 'RELEASE_WORKER'
            ? 'Liberación 100% al Especialista'
            : 'División 50% / 50%';

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFFF0FDF4),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.tertiary.withValues(alpha: 0.4)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: AppColors.tertiary.withValues(alpha: 0.15),
                  shape: BoxShape.circle,
                ),
                child: const Icon(Icons.verified, color: AppColors.tertiary, size: 26),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Disputa Resuelta por Soporte Humano',
                      style: AppTypography.headlineSm.copyWith(
                        fontWeight: FontWeight.w800,
                        fontSize: 15,
                        color: AppColors.tertiary,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Operador: $resolverDisplay • Veredicto: $verdictLabel',
                      style: AppTypography.labelSm.copyWith(color: AppColors.neutral, fontWeight: FontWeight.w600),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const Divider(height: 24),
          Text(
            'Liquidación Contable del Escrow (Invariante estricto):',
            style: AppTypography.labelSm.copyWith(fontWeight: FontWeight.w700, color: AppColors.primary),
          ),
          const SizedBox(height: 8),
          _buildReceiptRow('Depósito total en custodia:', 'S/ ${totalCustody.toStringAsFixed(2)}', isBold: true),
          _buildReceiptRow('• Reembolso a cliente:', 'S/ ${refundClient.toStringAsFixed(2)}', textColor: AppColors.primary),
          _buildReceiptRow('• Pago al especialista:', 'S/ ${amountToWorker.toStringAsFixed(2)}', textColor: AppColors.workerAccent),
          _buildReceiptRow('• Comisión plataforma (8%):', 'S/ ${commission.toStringAsFixed(2)}'),
          _buildReceiptRow('• Tarifa fija CHAMBA:', 'S/ ${serviceFee.toStringAsFixed(2)}'),
          const Divider(height: 16),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text('Invariante: $formula', style: AppTypography.labelSm.copyWith(color: AppColors.tertiary, fontWeight: FontWeight.w800)),
              Text('Fondos liquidados', style: AppTypography.labelSm.copyWith(color: AppColors.tertiary, fontWeight: FontWeight.w700)),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildReceiptRow(String label, String value, {bool isBold = false, Color? textColor}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2.0),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label, style: AppTypography.bodyMd.copyWith(fontSize: 12, fontWeight: isBold ? FontWeight.w700 : FontWeight.w400)),
          Text(
            value,
            style: AppTypography.bodyMd.copyWith(
              fontSize: 12,
              fontWeight: isBold ? FontWeight.w800 : FontWeight.w600,
              color: textColor ?? AppColors.neutral,
            ),
          ),
        ],
      ),
    );
  }
}
