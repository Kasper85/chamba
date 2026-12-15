import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import '../../core/config/app_config.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_typography.dart';
import '../../core/widgets/chamba_card.dart';
import '../../core/widgets/chamba_button.dart';
import '../../core/widgets/before_after_slider.dart';
import '../../data/models/worker_profile.dart';
import '../state/app_state.dart';

class WorkerPortfolioScreen extends StatefulWidget {
  final AppState appState;

  const WorkerPortfolioScreen({
    super.key,
    required this.appState,
  });

  @override
  State<WorkerPortfolioScreen> createState() => _WorkerPortfolioScreenState();
}

class _WorkerPortfolioScreenState extends State<WorkerPortfolioScreen> {
  final ImagePicker _picker = ImagePicker();
  bool _isUploading = false;
  bool _isLoadingPortfolio = false;
  List<BeforeAfterCase> _remoteCases = [];

  @override
  void initState() {
    super.initState();
    _loadPortfolio();
  }

  Future<void> _loadPortfolio() async {
    final token = widget.appState.authToken;
    if (AppConfig.useMockData || token == null) return;
    setState(() => _isLoadingPortfolio = true);
    try {
      final items = await widget.appState.profileApi.getMyPortfolio(token: token);
      if (!mounted) return;
      setState(() {
        _remoteCases = items.map((item) {
          return BeforeAfterCase(
            id: item['id']?.toString() ?? '',
            title: item['title']?.toString() ?? 'Obra realizada',
            category: item['category']?.toString() ?? 'Servicios Generales',
            beforeDescription: item['description']?.toString() ?? 'Estado inicial',
            afterDescription: 'Trabajo culminado y entregado',
            beforeImageUrl: item['beforeImageUrl']?.toString() ?? '',
            afterImageUrl: item['afterImageUrl']?.toString() ?? '',
          );
        }).toList();
      });
    } catch (_) {
      // Mantiene lista actual si falla red
    } finally {
      if (mounted) setState(() => _isLoadingPortfolio = false);
    }
  }

  Future<Uint8List?> _pickPhotoBytes(ImageSource source) async {
    XFile? file = await _picker.pickImage(source: source, imageQuality: 80);
    if (file == null) {
      try {
        final lost = await _picker.retrieveLostData();
        if (!lost.isEmpty && lost.file != null) file = lost.file;
      } catch (_) {}
    }
    if (file == null) return null;
    return file.readAsBytes();
  }

  Future<void> _uploadPortfolioProject(
    BuildContext sheetCtx, {
    required String title,
    required String description,
    required Uint8List beforeBytes,
    required Uint8List afterBytes,
  }) async {
    final token = widget.appState.authToken;
    if (token == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Inicia sesión para subir fotos a tu portafolio.'),
          backgroundColor: AppColors.error,
        ),
      );
      return;
    }

    if (sheetCtx.mounted) Navigator.of(sheetCtx).pop();
    setState(() => _isUploading = true);

    try {
      final ts = DateTime.now().millisecondsSinceEpoch;
      final beforeUrl = await widget.appState.storageApi.uploadBytes(
        bytes: beforeBytes,
        filename: 'portfolio_before_$ts.jpg',
        folder: 'portfolio',
        token: token,
      );
      final afterUrl = await widget.appState.storageApi.uploadBytes(
        bytes: afterBytes,
        filename: 'portfolio_after_$ts.jpg',
        folder: 'portfolio',
        token: token,
      );

      await widget.appState.profileApi.addPortfolioItem(
        token: token,
        title: title.trim().isNotEmpty ? title.trim() : 'Trabajo completado en Chiclayo',
        description: description.trim().isEmpty ? null : description.trim(),
        beforeImageUrl: beforeUrl,
        afterImageUrl: afterUrl,
        category: widget.appState.currentWorkerProfile.skills.isNotEmpty
            ? widget.appState.currentWorkerProfile.skills.first
            : 'Servicios Generales',
      );

      await _loadPortfolio();

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('📸 Obra subida y guardada en tu portafolio.'),
            backgroundColor: AppColors.workerAccent,
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Error al subir al portafolio: $e'),
            backgroundColor: AppColors.error,
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isUploading = false);
    }
  }

  void _showAddProjectDialog() {
    final titleController = TextEditingController(text: 'Trabajo en Chiclayo');
    final descController = TextEditingController();
    Uint8List? beforeBytes;
    Uint8List? afterBytes;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setModalState) {
            return Padding(
              padding: EdgeInsets.only(bottom: MediaQuery.of(ctx).viewInsets.bottom),
              child: Container(
                padding: const EdgeInsets.all(24),
                decoration: const BoxDecoration(
                  color: Colors.white,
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
                            width: 44,
                            height: 4,
                            decoration: BoxDecoration(
                              color: const Color(0x33202D33),
                              borderRadius: BorderRadius.circular(2),
                            ),
                          ),
                        ),
                        const SizedBox(height: 16),
                        Text(
                          'Nueva Obra al Portafolio',
                          style: AppTypography.headlineSm.copyWith(
                            fontWeight: FontWeight.w800,
                            color: AppColors.primary,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          'Elige foto del Antes y/o Después para mostrar tu trabajo.',
                          style: AppTypography.labelSm.copyWith(color: AppColors.muted),
                        ),
                        const SizedBox(height: 14),
                        TextField(
                          controller: titleController,
                          decoration: const InputDecoration(
                            labelText: 'Título de la obra',
                            hintText: 'Ej. Instalación de tablero eléctrico',
                          ),
                        ),
                        const SizedBox(height: 10),
                        TextField(
                          controller: descController,
                          decoration: const InputDecoration(
                            labelText: 'Descripción breve (opcional)',
                            hintText: 'Ej. Cambio de llaves térmicas en Santa Victoria',
                          ),
                        ),
                        const SizedBox(height: 14),
                        Row(
                          children: [
                            Expanded(
                              child: OutlinedButton.icon(
                                onPressed: () async {
                                  final bytes = await _pickPhotoBytes(ImageSource.gallery);
                                  if (bytes != null) {
                                    setModalState(() => beforeBytes = bytes);
                                  }
                                },
                                icon: Icon(
                                  beforeBytes != null ? Icons.check_circle : Icons.photo_library_outlined,
                                  color: beforeBytes != null ? AppColors.tertiary : AppColors.primary,
                                ),
                                label: Text(beforeBytes != null ? 'Antes ✓' : 'Foto Antes (Galería)'),
                              ),
                            ),
                            const SizedBox(width: 8),
                            IconButton.outlined(
                              tooltip: 'Tomar foto Antes con cámara',
                              onPressed: () async {
                                final bytes = await _pickPhotoBytes(ImageSource.camera);
                                if (bytes != null) {
                                  setModalState(() => beforeBytes = bytes);
                                }
                              },
                              icon: const Icon(Icons.camera_alt_outlined),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        Row(
                          children: [
                            Expanded(
                              child: OutlinedButton.icon(
                                onPressed: () async {
                                  final bytes = await _pickPhotoBytes(ImageSource.gallery);
                                  if (bytes != null) {
                                    setModalState(() => afterBytes = bytes);
                                  }
                                },
                                icon: Icon(
                                  afterBytes != null ? Icons.check_circle : Icons.photo_library_outlined,
                                  color: afterBytes != null ? AppColors.tertiary : AppColors.primary,
                                ),
                                label: Text(afterBytes != null ? 'Después ✓' : 'Foto Después (Opcional)'),
                              ),
                            ),
                            const SizedBox(width: 8),
                            IconButton.outlined(
                              tooltip: 'Tomar foto Después con cámara',
                              onPressed: () async {
                                final bytes = await _pickPhotoBytes(ImageSource.camera);
                                if (bytes != null) {
                                  setModalState(() => afterBytes = bytes);
                                }
                              },
                              icon: const Icon(Icons.camera_alt_outlined),
                            ),
                          ],
                        ),
                        const SizedBox(height: 18),
                        ChambaButton(
                          label: _isUploading ? 'Subiendo...' : 'Subir al Portafolio',
                          leadingIcon: Icons.cloud_upload_outlined,
                          backgroundColor: AppColors.workerAccent,
                          onPressed: (_isUploading || (beforeBytes == null && afterBytes == null))
                              ? null
                              : () {
                                  final first = beforeBytes ?? afterBytes!;
                                  final second = afterBytes ?? beforeBytes!;
                                  _uploadPortfolioProject(
                                    ctx,
                                    title: titleController.text,
                                    description: descController.text,
                                    beforeBytes: first,
                                    afterBytes: second,
                                  );
                                },
                        ),
                      ],
                    ),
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
    final profile = widget.appState.currentWorkerProfile;
    final cases = (!AppConfig.useMockData && widget.appState.authToken != null)
        ? _remoteCases
        : profile.portfolioCases;

    return Scaffold(
      backgroundColor: AppColors.canvas,
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        title: Text(
          'Mi Portafolio',
          style: AppTypography.headlineSm.copyWith(
            fontWeight: FontWeight.w800,
            color: AppColors.primary,
          ),
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.add_photo_alternate_outlined, color: AppColors.workerAccent),
            tooltip: 'Agregar obra',
            onPressed: _showAddProjectDialog,
          ),
        ],
      ),
      body: (_isLoadingPortfolio || _isUploading)
          ? const Center(child: CircularProgressIndicator())
          : cases.isEmpty
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(32.0),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      padding: const EdgeInsets.all(20),
                      decoration: BoxDecoration(
                        color: AppColors.surfaceContainer,
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(Icons.photo_library_outlined, size: 48, color: AppColors.muted),
                    ),
                    const SizedBox(height: 16),
                    Text(
                      'Aún no tienes obras en tu portafolio',
                      style: AppTypography.headlineSm.copyWith(
                        fontWeight: FontWeight.w800,
                        color: AppColors.primary,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'Sube fotos del antes y después de tus servicios para inspirar confianza a los clientes de Chiclayo.',
                      textAlign: TextAlign.center,
                      style: AppTypography.bodyMd.copyWith(color: AppColors.muted),
                    ),
                    const SizedBox(height: 20),
                    ChambaButton.pill(
                      label: 'Subir Primera Obra',
                      leadingIcon: Icons.add_a_photo_outlined,
                      onPressed: _showAddProjectDialog,
                    ),
                  ],
                ),
              ),
            )
          : ListView.builder(
              padding: const EdgeInsets.all(16.0),
              itemCount: cases.length + 1,
              itemBuilder: (context, index) {
                if (index == 0) {
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 14.0),
                    child: Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: const Color(0x1F202D33)),
                        boxShadow: const [
                          BoxShadow(
                            color: Color(0x0A000000),
                            blurRadius: 6,
                            offset: Offset(0, 2),
                          ),
                        ],
                      ),
                      child: Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.all(8),
                            decoration: BoxDecoration(
                              color: AppColors.workerAccent.withValues(alpha: 0.12),
                              shape: BoxShape.circle,
                            ),
                            child: const Icon(
                              Icons.compare_arrows_rounded,
                              color: AppColors.workerAccent,
                              size: 22,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Comparador Antes / Después',
                                  style: AppTypography.bodyLgMedium.copyWith(
                                    fontWeight: FontWeight.w800,
                                    color: AppColors.primary,
                                    fontSize: 14,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  'Desliza el control central para comparar el estado inicial y la solución entregada.',
                                  style: AppTypography.labelSm.copyWith(
                                    color: AppColors.muted,
                                    fontSize: 11,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                            decoration: BoxDecoration(
                              color: AppColors.workerSurfaceContainer,
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Text(
                              '${cases.length} obras',
                              style: AppTypography.labelSm.copyWith(
                                color: AppColors.workerPrimary,
                                fontWeight: FontWeight.w800,
                                fontSize: 11,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                }

                final caseItem = cases[index - 1];
                return Padding(
                  padding: const EdgeInsets.only(bottom: 16.0),
                  child: ChambaCard(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Expanded(
                              child: Text(
                                caseItem.title,
                                style: AppTypography.headlineSm.copyWith(
                                  fontSize: 15,
                                  fontWeight: FontWeight.w800,
                                  color: AppColors.primary,
                                ),
                              ),
                            ),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                              decoration: BoxDecoration(
                                color: AppColors.workerAccent.withValues(alpha: 0.12),
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Text(
                                caseItem.category,
                                style: AppTypography.labelSm.copyWith(
                                  color: AppColors.workerAccent,
                                  fontWeight: FontWeight.w700,
                                  fontSize: 11,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),

                        // Interactive Before/After slider
                        BeforeAfterSlider(
                          caseData: caseItem,
                          height: 220,
                          beforeChild: caseItem.beforeImageUrl.startsWith('http')
                              ? Image.network(
                                  caseItem.beforeImageUrl,
                                  fit: BoxFit.cover,
                                  width: double.infinity,
                                  height: 220,
                                )
                              : null,
                          afterChild: caseItem.afterImageUrl.startsWith('http')
                              ? Image.network(
                                  caseItem.afterImageUrl,
                                  fit: BoxFit.cover,
                                  width: double.infinity,
                                  height: 220,
                                )
                              : null,
                        ),
                        const SizedBox(height: 12),

                        // Descriptions
                        Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: AppColors.surfaceContainerLow,
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                    decoration: BoxDecoration(
                                      color: const Color(0xFFFEE2E2),
                                      borderRadius: BorderRadius.circular(4),
                                    ),
                                    child: const Text(
                                      'ANTES',
                                      style: TextStyle(
                                        fontSize: 9,
                                        fontWeight: FontWeight.w800,
                                        color: Color(0xFFB91C1C),
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Text(
                                      caseItem.beforeDescription,
                                      style: AppTypography.labelSm.copyWith(
                                        color: AppColors.neutral,
                                        fontSize: 11.5,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 8),
                              const Divider(height: 1, color: Color(0x1F202D33)),
                              const SizedBox(height: 8),
                              Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                    decoration: BoxDecoration(
                                      color: const Color(0xFFDCFCE7),
                                      borderRadius: BorderRadius.circular(4),
                                    ),
                                    child: const Text(
                                      'DESPUÉS',
                                      style: TextStyle(
                                        fontSize: 9,
                                        fontWeight: FontWeight.w800,
                                        color: Color(0xFF15803D),
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Text(
                                      caseItem.afterDescription,
                                      style: AppTypography.labelSm.copyWith(
                                        color: AppColors.neutral,
                                        fontSize: 11.5,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 10),

                        // Metadata info (time, cost)
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Row(
                              children: [
                                const Icon(Icons.timer_outlined, size: 15, color: AppColors.muted),
                                const SizedBox(width: 4),
                                Text(
                                  'Tiempo: ${caseItem.timeSpent}',
                                  style: AppTypography.labelSm.copyWith(
                                    color: AppColors.muted,
                                    fontSize: 11,
                                  ),
                                ),
                              ],
                            ),
                            Row(
                              children: [
                                const Icon(Icons.payments_outlined, size: 15, color: AppColors.muted),
                                const SizedBox(width: 4),
                                Text(
                                  'Tarifa: S/. ${caseItem.cost.toStringAsFixed(0)}',
                                  style: AppTypography.labelSm.copyWith(
                                    color: AppColors.secondary,
                                    fontWeight: FontWeight.w800,
                                    fontSize: 11,
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
    );
  }
}
