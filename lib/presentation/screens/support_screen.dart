import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../core/config/app_config.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_typography.dart';
import '../../core/utils/phone_launcher.dart';
import '../../core/widgets/chamba_button.dart';
import '../../data/services/api_client.dart';
import '../../data/services/support_api_service.dart';
import '../state/app_state.dart';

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
      bool supportAccess = false;
      try {
        await _supportApi.getAllTickets(token);
        supportAccess = true;
      } catch (_) {
        supportAccess = false;
      }
      if (!mounted) return;
      setState(() {
        _myTickets = tickets;
        _hasSupportAccess = supportAccess;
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
                    const Expanded(
                      child: Text(
                        'Tienes permisos de Soporte. Puedes gestionar tickets y disputas.',
                        style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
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

  @override
  void initState() {
    super.initState();
    _loadPanel();
  }

  Future<void> _loadPanel() async {
    final token = widget.appState.authToken;
    if (token == null) return;
    setState(() {
      _isLoading = true;
      _error = null;
    });
    try {
      final tickets = await widget.supportApi.getAllTickets(token);
      final disputes = await widget.supportApi.getAllDisputes(token);
      if (!mounted) return;
      setState(() {
        _tickets = tickets;
        _disputes = disputes;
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

  Future<void> _resolveDispute(String disputeId, String verdict) async {
    final token = widget.appState.authToken;
    if (token == null) return;
    try {
      await widget.supportApi.resolveDispute(
        token,
        disputeId,
        verdict: verdict,
        notes: 'Resuelto desde Panel de Soporte',
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Disputa resuelta correctamente.'),
          backgroundColor: AppColors.tertiary,
        ),
      );
      await _loadPanel();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Error resolviendo disputa: $e')),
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
                      Text(
                        'Disputas (${_disputes.length})',
                        style: AppTypography.headlineSm.copyWith(
                          fontWeight: FontWeight.w800,
                          color: AppColors.primary,
                        ),
                      ),
                      const SizedBox(height: 8),
                      ..._disputes.map((d) {
                        final id = d['id']?.toString() ?? '';
                        final status = d['status']?.toString() ?? '';
                        final job = d['jobRequest'] as Map?;
                        return Card(
                          margin: const EdgeInsets.only(bottom: 10),
                          child: Padding(
                            padding: const EdgeInsets.all(12),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  job?['title']?.toString() ?? 'Disputa',
                                  style: const TextStyle(fontWeight: FontWeight.bold),
                                ),
                                Text(
                                  'Estado: $status • S/ ${job?['budget'] ?? '-'}',
                                  style: const TextStyle(fontSize: 12, color: AppColors.muted),
                                ),
                                const SizedBox(height: 6),
                                Text(d['reason']?.toString() ?? ''),
                                if (status == 'ABIERTA' || status == 'EN_REVISION') ...[
                                  const SizedBox(height: 8),
                                  Wrap(
                                    spacing: 8,
                                    children: [
                                      OutlinedButton(
                                        onPressed: () => _resolveDispute(id, 'REFUND_CLIENT'),
                                        child: const Text('Reembolsar Cliente'),
                                      ),
                                      ElevatedButton(
                                        onPressed: () => _resolveDispute(id, 'RELEASE_WORKER'),
                                        child: const Text('Liberar Técnico'),
                                      ),
                                    ],
                                  ),
                                ],
                              ],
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
