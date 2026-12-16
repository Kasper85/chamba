import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../core/config/app_config.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_typography.dart';
import '../../core/utils/phone_launcher.dart';
import '../../core/widgets/chamba_button.dart';
import '../../data/models/job_request.dart';
import '../../data/services/api_client.dart';
import '../../data/services/support_api_service.dart';
import '../state/app_state.dart';
import 'dispute_detail_screen.dart';

class SupportPendingBanner extends StatefulWidget {
  final AppState appState;
  final SupportApiService? supportApi;

  const SupportPendingBanner({
    super.key,
    required this.appState,
    this.supportApi,
  });

  @override
  State<SupportPendingBanner> createState() => _SupportPendingBannerState();
}

class _SupportPendingBannerState extends State<SupportPendingBanner> {
  int? _pendingCount;
  int _overdueCount = 0;

  @override
  void initState() {
    super.initState();
    _loadSummary();
  }

  Future<void> _loadSummary() async {
    if (!widget.appState.isSupportUser) return;
    final token = widget.appState.authToken;
    if (token == null || widget.appState.authState.useMockData) return;
    try {
      final api = widget.supportApi ?? SupportApiService();
      final summary = await api.getDisputesSummary(token);
      if (!mounted) return;
      setState(() {
        _pendingCount = (summary['pendingCount'] as num?)?.toInt() ?? 0;
        _overdueCount = (summary['overdueCount'] as num?)?.toInt() ?? 0;
      });
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.appState.isSupportUser) return const SizedBox.shrink();
    final pending = _pendingCount;
    final hasOverdue = _overdueCount > 0;
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: hasOverdue
            ? const Color(0xFFFEF2F2)
            : AppColors.primary.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: hasOverdue
              ? AppColors.sosRed.withValues(alpha: 0.35)
              : AppColors.primary.withValues(alpha: 0.25),
        ),
      ),
      child: Row(
        children: [
          Icon(
            Icons.admin_panel_settings_outlined,
            color: hasOverdue ? AppColors.sosRed : AppColors.primary,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  pending == null
                      ? 'Cuenta de Soporte activa'
                      : '$pending disputas esperando revisión',
                  style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
                ),
                if (hasOverdue)
                  Text(
                    '$_overdueCount Vencida (>48 h)',
                    style: const TextStyle(
                      color: AppColors.sosRed,
                      fontWeight: FontWeight.w700,
                      fontSize: 12,
                    ),
                  ),
              ],
            ),
          ),
          TextButton(
            onPressed: () {
              Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (_) => SupportPanelScreen(
                    appState: widget.appState,
                    supportApi: widget.supportApi ?? SupportApiService(),
                  ),
                ),
              );
            },
            child: const Text('Panel'),
          ),
        ],
      ),
    );
  }
}

class SupportScreen extends StatefulWidget {
  final AppState appState;
  final SupportApiService? supportApi;

  const SupportScreen({
    super.key,
    required this.appState,
    this.supportApi,
  });

  @override
  State<SupportScreen> createState() => _SupportScreenState();
}

class _SupportScreenState extends State<SupportScreen> {
  final _formKey = GlobalKey<FormState>();
  final _subjectCtrl = TextEditingController();
  final _messageCtrl = TextEditingController();
  late final SupportApiService _supportApi;

  bool _isLoading = false;
  bool _isSubmitting = false;
  bool _hasSupportAccess = false;
  int _pendingDisputesCount = 0;
  int _overdueDisputesCount = 0;
  String? _loadError;
  List<Map<String, dynamic>> _myTickets = [];

  @override
  void initState() {
    super.initState();
    _supportApi = widget.supportApi ?? SupportApiService();
    _loadData();
  }

  @override
  void dispose() {
    _subjectCtrl.dispose();
    _messageCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadData() async {
    final token = widget.appState.authToken;
    if (token == null || widget.appState.authState.useMockData) return;

    setState(() {
      _isLoading = true;
      _loadError = null;
    });

    try {
      final tickets = await _supportApi.getMyTickets(token);
      bool supportAccess = widget.appState.isSupportUser;
      int pendingCount = 0;
      int overdueCount = 0;
      try {
        final summary = await _supportApi.getDisputesSummary(token);
        supportAccess = true;
        pendingCount = (summary['pendingCount'] as num?)?.toInt() ?? 0;
        overdueCount = (summary['overdueCount'] as num?)?.toInt() ?? 0;
      } catch (_) {
        if (!supportAccess) {
          try {
            await _supportApi.getAllTickets(token);
            supportAccess = true;
          } catch (_) {
            supportAccess = false;
          }
        }
      }
      if (!mounted) return;
      setState(() {
        _myTickets = tickets;
        _hasSupportAccess = supportAccess;
        _pendingDisputesCount = pendingCount;
        _overdueDisputesCount = overdueCount;
        _isLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _loadError = e.toString();
      });
    }
  }

  Future<void> _submitTicket() async {
    if (!_formKey.currentState!.validate()) return;
    final token = widget.appState.authToken;
    if (token == null) return;

    setState(() => _isSubmitting = true);
    try {
      await _supportApi.createTicket(
        token,
        subject: _subjectCtrl.text,
        message: _messageCtrl.text,
      );
      if (!mounted) return;
      _subjectCtrl.clear();
      _messageCtrl.clear();
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Ticket enviado. Nuestro equipo te responderá pronto.'),
          backgroundColor: AppColors.tertiary,
          behavior: SnackBarBehavior.floating,
        ),
      );
      await _loadData();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('No se pudo enviar el ticket: $e'),
          backgroundColor: AppColors.error,
          behavior: SnackBarBehavior.floating,
        ),
      );
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final hasPhone = AppConfig.supportPhone.trim().isNotEmpty;
    final hasEmail = AppConfig.supportEmail.trim().isNotEmpty;

    return Scaffold(
      backgroundColor: AppColors.canvas,
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back, color: AppColors.primary),
          onPressed: () => Navigator.of(context).pop(),
        ),
        title: Text(
          'Ayuda y Soporte',
          style: AppTypography.headlineSm.copyWith(
            fontWeight: FontWeight.w800,
            color: AppColors.primary,
          ),
        ),
        actions: [
          if (_hasSupportAccess)
            TextButton.icon(
              onPressed: () {
                Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (_) => SupportPanelScreen(
                      appState: widget.appState,
                      supportApi: _supportApi,
                    ),
                  ),
                );
              },
              icon: const Icon(Icons.admin_panel_settings_outlined, size: 18),
              label: const Text('Panel'),
            ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: _loadData,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            if (_hasSupportAccess) ...[
              Container(
                margin: const EdgeInsets.only(bottom: 16),
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: AppColors.primary.withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: AppColors.primary.withValues(alpha: 0.25),
                  ),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.support_agent, color: AppColors.primary),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        _pendingDisputesCount > 0
                            ? 'Soporte: $_pendingDisputesCount disputas pendientes'
                                '${_overdueDisputesCount > 0 ? ' ($_overdueDisputesCount vencidas >48h)' : ''}.'
                            : 'Tienes permisos de Soporte. Puedes gestionar tickets y disputas.',
                        style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
                      ),
                    ),
                    TextButton(
                      onPressed: () {
                        Navigator.of(context).push(
                          MaterialPageRoute(
                            builder: (_) => SupportPanelScreen(
                              appState: widget.appState,
                              supportApi: _supportApi,
                            ),
                          ),
                        );
                      },
                      child: const Text('Abrir Panel'),
                    ),
                  ],
                ),
              ),
            ],
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: const Color(0x1F173B4D)),
              ),
              child: Form(
                key: _formKey,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      'Crear Ticket de Soporte',
                      style: AppTypography.headlineSm.copyWith(
                        fontWeight: FontWeight.w800,
                        color: AppColors.primary,
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: _subjectCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Asunto',
                        hintText: 'Ej: Problema con un pago o servicio',
                        border: OutlineInputBorder(),
                      ),
                      validator: (v) => (v == null || v.trim().isEmpty)
                          ? 'Ingresa un asunto'
                          : null,
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: _messageCtrl,
                      maxLines: 4,
                      decoration: const InputDecoration(
                        labelText: 'Describe tu consulta',
                        hintText: 'Cuéntanos qué ocurrió para ayudarte...',
                        border: OutlineInputBorder(),
                      ),
                      validator: (v) => (v == null || v.trim().length < 5)
                          ? 'Describe tu consulta (mínimo 5 caracteres)'
                          : null,
                    ),
                    const SizedBox(height: 14),
                    ChambaButton(
                      label: 'Enviar Ticket',
                      isLoading: _isSubmitting,
                      onPressed: _isSubmitting ? null : _submitTicket,
                    ),
                  ],
                ),
              ),
            ),
            if (hasPhone || hasEmail) ...[
              const SizedBox(height: 16),
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: const Color(0x1F173B4D)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Canales Directos',
                      style: AppTypography.headlineSm.copyWith(
                        fontWeight: FontWeight.w800,
                        color: AppColors.primary,
                      ),
                    ),
                    if (hasPhone) ...[
                      const SizedBox(height: 8),
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        leading: const Icon(Icons.phone_outlined, color: AppColors.primary),
                        title: const Text('Teléfono de Soporte'),
                        subtitle: Text(AppConfig.supportPhone),
                        onTap: () => launchPhoneDialer(AppConfig.supportPhone),
                      ),
                    ],
                    if (hasEmail) ...[
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        leading: const Icon(Icons.email_outlined, color: AppColors.primary),
                        title: const Text('Correo de Atención'),
                        subtitle: Text(AppConfig.supportEmail),
                        onTap: () async {
                          final messenger = ScaffoldMessenger.of(context);
                          await Clipboard.setData(
                            ClipboardData(text: AppConfig.supportEmail),
                          );
                          messenger.showSnackBar(
                            const SnackBar(
                              content: Text('Correo copiado al portapapeles.'),
                              behavior: SnackBarBehavior.floating,
                            ),
                          );
                        },
                      ),
                    ],
                  ],
                ),
              ),
            ],
            const SizedBox(height: 20),
            Text(
              'Mis Tickets',
              style: AppTypography.headlineSm.copyWith(
                fontWeight: FontWeight.w800,
                color: AppColors.primary,
              ),
            ),
            const SizedBox(height: 8),
            if (_isLoading)
              const Padding(
                padding: EdgeInsets.all(24),
                child: Center(child: CircularProgressIndicator()),
              )
            else if (_loadError != null)
              Text(
                'No se pudieron cargar tus tickets: $_loadError',
                style: const TextStyle(color: AppColors.error),
              )
            else if (_myTickets.isEmpty)
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Text(
                  'Aún no tienes tickets registrados.',
                  style: AppTypography.bodyMd.copyWith(color: AppColors.muted),
                ),
              )
            else
              ..._myTickets.map((t) {
                final status = t['status']?.toString() ?? 'ABIERTO';
                return Container(
                  margin: const EdgeInsets.only(bottom: 10),
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: const Color(0x1F173B4D)),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              t['subject']?.toString() ?? 'Ticket',
                              style: const TextStyle(
                                fontWeight: FontWeight.w700,
                                fontSize: 14,
                              ),
                            ),
                          ),
                          Chip(
                            label: Text(
                              status,
                              style: const TextStyle(fontSize: 11),
                            ),
                            visualDensity: VisualDensity.compact,
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Text(
                        t['message']?.toString() ?? '',
                        style: AppTypography.bodyMd.copyWith(color: AppColors.muted),
                      ),
                    ],
                  ),
                );
              }),
          ],
        ),
      ),
    );
  }
}

class SupportPanelScreen extends StatefulWidget {
  final AppState appState;
  final SupportApiService supportApi;

  const SupportPanelScreen({
    super.key,
    required this.appState,
    required this.supportApi,
  });

  @override
  State<SupportPanelScreen> createState() => _SupportPanelScreenState();
}

class _SupportPanelScreenState extends State<SupportPanelScreen> {
  bool _isLoading = true;
  String? _error;
  List<Map<String, dynamic>> _tickets = [];
  List<Map<String, dynamic>> _disputes = [];
  int _pendingCount = 0;
  int _overdueCount = 0;

  @override
  void initState() {
    super.initState();
    _loadPanel();
  }

  Future<void> _loadPanel() async {
    final token = widget.appState.authToken ??
        (widget.appState.authState.useMockData ? 'mock-token' : null);
    if (token == null) return;
    setState(() {
      _isLoading = true;
      _error = null;
    });
    try {
      final tickets = await widget.supportApi.getAllTickets(token);
      final disputes = await widget.supportApi.getAllDisputes(token);
      Map<String, dynamic>? summary;
      try {
        summary = await widget.supportApi.getDisputesSummary(token);
      } catch (_) {}

      final computedPending = disputes.where((d) {
        final s = d['status']?.toString() ?? '';
        return s == 'ABIERTA' || s == 'EN_REVISION';
      }).length;
      final computedOverdue = disputes.where(_isDisputeOverdue).length;

      if (!mounted) return;
      setState(() {
        _tickets = tickets;
        _disputes = disputes;
        _pendingCount =
            (summary?['pendingCount'] as num?)?.toInt() ?? computedPending;
        _overdueCount =
            (summary?['overdueCount'] as num?)?.toInt() ?? computedOverdue;
        _isLoading = false;
      });
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _error = e.message;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _error = e.toString();
      });
    }
  }

  bool _isDisputeOverdue(Map<String, dynamic> d) {
    if (d['isOverdue'] == true) return true;
    final status = d['status']?.toString() ?? '';
    if (status != 'ABIERTA' && status != 'EN_REVISION') return false;
    final created = DateTime.tryParse(d['createdAt']?.toString() ?? '');
    if (created == null) return false;
    return DateTime.now().difference(created).inHours >= 48;
  }

  JobRequest _jobFromDisputeMap(Map<String, dynamic> d) {
    final job = d['jobRequest'] as Map? ?? const {};
    final client = job['client'] as Map? ?? const {};
    final worker = job['worker'] as Map? ?? const {};
    final workerUser = worker['user'] as Map? ?? const {};
    final rawStatus = job['status']?.toString() ?? 'EN_DISPUTA';
    final status = rawStatus == 'COMPLETADA'
        ? JobStatus.completed
        : rawStatus == 'CANCELADA'
            ? JobStatus.cancelled
            : JobStatus.inDispute;
    final parsedBudget =
        double.tryParse(job['budget']?.toString() ?? '') ?? 0.0;
    final parsedAgreedPrice = job['agreedPrice'] != null
        ? double.tryParse(job['agreedPrice'].toString())
        : null;
    return JobRequest(
      id: (job['id'] ?? d['jobRequestId'] ?? '').toString(),
      title: job['title']?.toString() ?? 'Disputa',
      categoryId: 'general',
      categoryName: 'Servicio',
      description: d['reason']?.toString() ?? '',
      budget: parsedAgreedPrice ?? parsedBudget,
      district: job['district']?.toString() ?? 'Chiclayo',
      address: '',
      distanceKm: 0.0,
      urgency: 'NORMAL',
      status: status,
      createdAt: DateTime.tryParse(d['createdAt']?.toString() ?? '') ??
          DateTime.now(),
      clientId: client['id']?.toString() ?? '',
      clientName: client['fullName']?.toString() ?? 'Cliente',
      confirmationCode: '',
      workerId: workerUser['id']?.toString(),
      workerName: workerUser['fullName']?.toString(),
      isPinVerified: job['isPinVerified'] == true,
      beforePhotoTag: job['beforePhotoUrl']?.toString(),
      afterPhotoTag: job['afterPhotoUrl']?.toString(),
    );
  }

  Future<void> _changeTicketStatus(String ticketId, String status) async {
    final token = widget.appState.authToken;
    if (token == null) return;
    try {
      await widget.supportApi.updateTicketStatus(token, ticketId, status);
      await _loadPanel();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Error actualizando ticket: $e')),
      );
    }
  }

  Future<void> _openDisputeDetail(Map<String, dynamic> d) async {
    final job = _jobFromDisputeMap(d);
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => DisputeDetailScreen(
          appState: widget.appState,
          job: job,
          initialReason: d['reason']?.toString(),
        ),
      ),
    );
    if (mounted) {
      _loadPanel();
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
          icon: const Icon(Icons.arrow_back, color: AppColors.primary),
          onPressed: () => Navigator.of(context).pop(),
        ),
        title: Text(
          'Panel de Soporte',
          style: AppTypography.headlineSm.copyWith(
            fontWeight: FontWeight.w800,
            color: AppColors.primary,
          ),
        ),
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Text(
                      _error!,
                      style: const TextStyle(color: AppColors.error),
                      textAlign: TextAlign.center,
                    ),
                  ),
                )
              : RefreshIndicator(
                  onRefresh: _loadPanel,
                  child: ListView(
                    padding: const EdgeInsets.all(16),
                    children: [
                      Text(
                        'Tickets (${_tickets.length})',
                        style: AppTypography.headlineSm.copyWith(
                          fontWeight: FontWeight.w800,
                          color: AppColors.primary,
                        ),
                      ),
                      const SizedBox(height: 8),
                      ..._tickets.map((t) {
                        final id = t['id']?.toString() ?? '';
                        final status = t['status']?.toString() ?? 'ABIERTO';
                        final user = t['user'] as Map?;
                        return Card(
                          margin: const EdgeInsets.only(bottom: 10),
                          child: Padding(
                            padding: const EdgeInsets.all(12),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  t['subject']?.toString() ?? 'Sin asunto',
                                  style: const TextStyle(fontWeight: FontWeight.bold),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  '${user?['fullName'] ?? 'Usuario'} (${user?['email'] ?? ''}) • $status',
                                  style: const TextStyle(fontSize: 12, color: AppColors.muted),
                                ),
                                const SizedBox(height: 6),
                                Text(t['message']?.toString() ?? ''),
                                const SizedBox(height: 8),
                                Wrap(
                                  spacing: 8,
                                  children: [
                                    if (status != 'EN_PROCESO')
                                      OutlinedButton(
                                        onPressed: () => _changeTicketStatus(id, 'EN_PROCESO'),
                                        child: const Text('En proceso'),
                                      ),
                                    if (status != 'CERRADO')
                                      ElevatedButton(
                                        onPressed: () => _changeTicketStatus(id, 'CERRADO'),
                                        child: const Text('Cerrar'),
                                      ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        );
                      }),
                      const SizedBox(height: 16),
                      Row(
                        children: [
                          Text(
                            'Disputas (${_disputes.length})',
                            style: AppTypography.headlineSm.copyWith(
                              fontWeight: FontWeight.w800,
                              color: AppColors.primary,
                            ),
                          ),
                          const Spacer(),
                          Text(
                            '$_pendingCount pendientes'
                            '${_overdueCount > 0 ? ' • $_overdueCount vencidas' : ''}',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: _overdueCount > 0
                                  ? AppColors.sosRed
                                  : AppColors.muted,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      ..._disputes.map((d) {
                        final status = d['status']?.toString() ?? '';
                        final job = d['jobRequest'] as Map?;
                        final overdue = _isDisputeOverdue(d);
                        return Card(
                          margin: const EdgeInsets.only(bottom: 10),
                          child: InkWell(
                            borderRadius: BorderRadius.circular(12),
                            onTap: () => _openDisputeDetail(d),
                            child: Padding(
                              padding: const EdgeInsets.all(12),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      Expanded(
                                        child: Text(
                                          job?['title']?.toString() ?? 'Disputa',
                                          style: const TextStyle(fontWeight: FontWeight.bold),
                                        ),
                                      ),
                                      if (overdue)
                                        Container(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 8,
                                            vertical: 2,
                                          ),
                                          decoration: BoxDecoration(
                                            color: const Color(0xFFFEE2E2),
                                            borderRadius: BorderRadius.circular(8),
                                          ),
                                          child: const Text(
                                            'Vencida',
                                            style: TextStyle(
                                              color: AppColors.sosRed,
                                              fontSize: 11,
                                              fontWeight: FontWeight.w800,
                                            ),
                                          ),
                                        ),
                                    ],
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    'Estado: $status • S/ ${job?['budget'] ?? '-'}',
                                    style: const TextStyle(fontSize: 12, color: AppColors.muted),
                                  ),
                                  const SizedBox(height: 6),
                                  Text(d['reason']?.toString() ?? ''),
                                  const SizedBox(height: 6),
                                  const Row(
                                    mainAxisAlignment: MainAxisAlignment.end,
                                    children: [
                                      Text(
                                        'Abrir detalle',
                                        style: TextStyle(
                                          color: AppColors.primary,
                                          fontWeight: FontWeight.w700,
                                          fontSize: 12,
                                        ),
                                      ),
                                      SizedBox(width: 4),
                                      Icon(
                                        Icons.chevron_right,
                                        size: 16,
                                        color: AppColors.primary,
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                          ),
                        );
                      }),
                    ],
                  ),
                ),
    );
  }
}
