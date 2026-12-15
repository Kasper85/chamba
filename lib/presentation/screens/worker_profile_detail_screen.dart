import 'package:flutter/material.dart';
import '../../core/config/app_config.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_typography.dart';
import '../../core/widgets/chamba_button.dart';
import '../../core/widgets/chamba_card.dart';
import '../../core/widgets/chamba_badge.dart';
import '../../core/widgets/before_after_slider.dart';
import '../../data/models/worker_profile.dart';
import '../../data/services/api_client.dart';
import '../../data/services/profile_api_service.dart';
import '../state/app_state.dart';
import '../widgets/worker_reviews_section.dart';

class WorkerProfileDetailScreen extends StatefulWidget {
  final WorkerProfile worker;
  final AppState? appState;

  const WorkerProfileDetailScreen({
    super.key,
    required this.worker,
    this.appState,
  });

  @override
  State<WorkerProfileDetailScreen> createState() =>
      _WorkerProfileDetailScreenState();
}

class _WorkerProfileDetailScreenState extends State<WorkerProfileDetailScreen> {
  late List<BeforeAfterCase> _portfolioCases;
  late List<WorkerReview> _reviews;
  int _totalReviews = 0;
  bool _isLoadingPortfolio = false;
  bool _isLoadingReviews = false;
  bool _isLoadingMoreReviews = false;
  String? _reviewsError;
  String? _resolvedReviewsWorkerId;

  WorkerProfile get worker => widget.worker;

  @override
  void initState() {
    super.initState();
    _portfolioCases = List<BeforeAfterCase>.from(widget.worker.portfolioCases);
    _reviews = List<WorkerReview>.from(widget.worker.reviews);
    _totalReviews = _reviews.length;
    _resolvedReviewsWorkerId = worker.id;
    _loadRemoteData();
  }

  Future<void> _loadRemoteData() async {
    if (AppConfig.useMockData || widget.appState == null) return;
    final profileApi = widget.appState!.profileApi;
    final token = widget.appState!.authToken;

    setState(() {
      _isLoadingPortfolio = true;
      _isLoadingReviews = true;
      _reviewsError = null;
    });
    await Future.wait([
      _fetchPortfolio(profileApi, token),
      _fetchReviews(profileApi, token),
    ]);
  }

  Future<void> _fetchPortfolio(
    ProfileApiService profileApi,
    String? token,
  ) async {
    try {
      var items = await profileApi.getWorkerPortfolio(
        workerProfileId: worker.id,
        token: token,
      );
      if (items.isEmpty && worker.userId != null && worker.userId!.isNotEmpty) {
        items = await profileApi.getWorkerPortfolio(
          workerProfileId: worker.userId!,
          token: token,
        );
      }
      if (!mounted || items.isEmpty) return;
      setState(() {
        _portfolioCases = items.map((item) {
          return BeforeAfterCase(
            id: item['id']?.toString() ?? '',
            title: item['title']?.toString() ?? 'Obra realizada',
            category: item['category']?.toString() ?? 'Servicios Generales',
            beforeDescription:
                item['description']?.toString() ?? 'Estado inicial',
            afterDescription: 'Trabajo culminado y entregado',
            beforeImageUrl: item['beforeImageUrl']?.toString() ?? '',
            afterImageUrl: item['afterImageUrl']?.toString() ?? '',
          );
        }).toList();
      });
    } catch (_) {
      // Mantiene datos actuales si falla red
    } finally {
      if (mounted) setState(() => _isLoadingPortfolio = false);
    }
  }

  Future<void> _fetchReviews(
    ProfileApiService profileApi,
    String? token,
  ) async {
    setState(() {
      _isLoadingReviews = true;
      _reviewsError = null;
    });
    try {
      var targetId = worker.id;
      var page = await profileApi.getWorkerReviews(
        workerProfileId: targetId,
        token: token,
        limit: 5,
        offset: 0,
      );
      if (page.items.isEmpty &&
          worker.userId != null &&
          worker.userId!.isNotEmpty) {
        targetId = worker.userId!;
        page = await profileApi.getWorkerReviews(
          workerProfileId: targetId,
          token: token,
          limit: 5,
          offset: 0,
        );
      }
      if (!mounted) return;
      setState(() {
        _resolvedReviewsWorkerId = targetId;
        _reviews = WorkerReviewsSection.parseReviews(page.items);
        _totalReviews = page.total;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _reviewsError = 'No se pudieron cargar las reseñas.';
      });
    } finally {
      if (mounted) setState(() => _isLoadingReviews = false);
    }
  }

  Future<void> _loadAllReviews() async {
    if (AppConfig.useMockData || _isLoadingMoreReviews) return;
    final profileApi = widget.appState?.profileApi ??
        ProfileApiService(apiClient: ApiClient());
    final token = widget.appState?.authToken;
    final targetId = _resolvedReviewsWorkerId ?? worker.id;

    setState(() {
      _isLoadingMoreReviews = true;
      _reviewsError = null;
    });
    try {
      final accumulated = List<WorkerReview>.from(_reviews);
      while (accumulated.length < _totalReviews) {
        final page = await profileApi.getWorkerReviews(
          workerProfileId: targetId,
          token: token,
          limit: 50,
          offset: accumulated.length,
        );
        if (page.items.isEmpty) break;
        accumulated.addAll(WorkerReviewsSection.parseReviews(page.items));
        if (page.total > _totalReviews) {
          _totalReviews = page.total;
        }
      }
      if (!mounted) return;
      setState(() {
        _reviews = accumulated;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _reviewsError = 'No se pudieron cargar todas las reseñas.';
      });
    } finally {
      if (mounted) setState(() => _isLoadingMoreReviews = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.canvas,
      appBar: AppBar(
        title: const Text('Perfil del Especialista'),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: () => Navigator.of(context).pop(),
        ),
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 20.0, vertical: 16.0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Hero card
              ChambaCard(
                child: Column(
                  children: [
                    Stack(
                      alignment: Alignment.bottomRight,
                      children: [
                        CircleAvatar(
                          radius: 44,
                          backgroundColor: AppColors.primary,
                          child: Text(
                            worker.avatarInitials,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 28,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                        if (worker.isVerified)
                          Container(
                            padding: const EdgeInsets.all(4),
                            decoration: const BoxDecoration(
                              color: AppColors.tertiary,
                              shape: BoxShape.circle,
                            ),
                            child: const Icon(Icons.check, size: 16, color: Colors.white),
                          ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Flexible(
                          child: Text(
                            worker.name,
                            textAlign: TextAlign.center,
                            style: AppTypography.headlineSm.copyWith(
                              fontWeight: FontWeight.w800,
                              color: AppColors.neutral,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      worker.distanceKm != null
                          ? '${worker.district} • ${worker.distanceKm!.toStringAsFixed(1)} km de ti'
                          : worker.district,
                      style: AppTypography.bodyMd.copyWith(color: AppColors.muted),
                    ),
                    if (!worker.isRealBackendWorker) ...[
                      const SizedBox(height: 10),
                      TrustShieldBadgesRow(
                        isIdVerified: worker.isIdVerified,
                        hasCleanRecord: worker.hasCleanRecord,
                        offersWarranty: worker.offersWarranty,
                      ),
                    ],
                    const SizedBox(height: 18),
                    const Divider(height: 1, color: Color(0x14202D33)),
                    const SizedBox(height: 18),
                    // Stats metrics row
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceAround,
                      children: [
                        _buildStat('Calificación', '${worker.rating} ⭐'),
                        _buildStat('Chambas', '${worker.completedJobs}'),
                        if (!worker.isRealBackendWorker && worker.experienceYears > 0)
                          _buildStat('Experiencia', '${worker.experienceYears} años')
                        else if (worker.isRealBackendWorker && worker.distanceKm != null)
                          _buildStat('Distancia', '${worker.distanceKm!.toStringAsFixed(1)} km')
                        else
                          _buildStat('Estado', 'Disponible'),
                      ],
                    ),
                  ],
                ),
              ),

              const SizedBox(height: 20),

              // Bio
              ChambaCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Acerca del Especialista',
                      style: AppTypography.headlineSm.copyWith(
                        fontSize: 17,
                        fontWeight: FontWeight.w700,
                        color: AppColors.primary,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      worker.bio,
                      style: AppTypography.bodyMd.copyWith(
                        color: AppColors.neutral,
                        height: 1.45,
                      ),
                    ),
                    const SizedBox(height: 16),
                    Text(
                      'Oficios y Especialidades',
                      style: AppTypography.labelLg.copyWith(color: AppColors.primary),
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: worker.skills.map((skill) {
                        return Container(
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                          decoration: BoxDecoration(
                            color: AppColors.surfaceContainer,
                            borderRadius: BorderRadius.circular(20),
                            border: Border.all(color: const Color(0x1F173B4D)),
                          ),
                          child: Text(
                            skill,
                            style: AppTypography.labelSm.copyWith(
                              color: AppColors.primary,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        );
                      }).toList(),
                    ),
                  ],
                ),
              ),

              const SizedBox(height: 20),

              // Coverage & Rates
              ChambaCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Tarifa Referencial y Cobertura',
                      style: AppTypography.headlineSm.copyWith(
                        fontSize: 17,
                        fontWeight: FontWeight.w700,
                        color: AppColors.primary,
                      ),
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        const Icon(Icons.monetization_on_outlined, size: 20, color: AppColors.secondary),
                        const SizedBox(width: 10),
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              worker.isRealBackendWorker || worker.baseRate == 0.0
                                  ? 'Tarifa a convenir'
                                  : 'S/. ${worker.baseRate.toStringAsFixed(0)} / visita o base',
                              style: AppTypography.bodyLgMedium.copyWith(
                                fontWeight: FontWeight.w700,
                                color: AppColors.neutral,
                              ),
                            ),
                            Text(
                              worker.isRealBackendWorker
                                  ? 'A convenir según magnitud del trabajo mediante ofertas'
                                  : 'Negociable según magnitud del trabajo',
                              style: AppTypography.labelSm.copyWith(color: AppColors.muted),
                            ),
                          ],
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    Row(
                      children: [
                        const Icon(Icons.radar_outlined, size: 20, color: AppColors.tertiary),
                        const SizedBox(width: 10),
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Zona de servicio: ${worker.district}',
                              style: AppTypography.bodyLgMedium.copyWith(
                                fontWeight: FontWeight.w700,
                                color: AppColors.neutral,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ],
                ),
              ),

              const SizedBox(height: 20),

              // Before & After Interactive Portfolio Gallery
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Casos Resueltos (Antes y Después)',
                          style: AppTypography.headlineSm.copyWith(
                            fontWeight: FontWeight.w800,
                            color: AppColors.primary,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          'Desliza la barra ◀ ▶ para comparar la avería vs. el resultado',
                          style: AppTypography.labelSm.copyWith(color: AppColors.muted),
                        ),
                      ],
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                    decoration: BoxDecoration(
                      color: AppColors.primary.withValues(alpha: 0.08),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: AppColors.primary.withValues(alpha: 0.2)),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.compare_arrows_rounded, size: 16, color: AppColors.primary),
                        const SizedBox(width: 4),
                        Text(
                          '${_portfolioCases.length} obras',
                          style: AppTypography.labelSm.copyWith(
                            color: AppColors.primary,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),

              if (_isLoadingPortfolio)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 20),
                  child: Center(child: CircularProgressIndicator()),
                )
              else if (_portfolioCases.isEmpty)
                ChambaCard(
                  child: Center(
                    child: Padding(
                      padding: const EdgeInsets.all(20.0),
                      child: Column(
                        children: [
                          Icon(Icons.photo_library_outlined, size: 40, color: AppColors.muted),
                          const SizedBox(height: 8),
                          Text(
                            'Este especialista aún no ha subido casos comparativos antes/después.',
                            style: AppTypography.bodyMd.copyWith(color: AppColors.muted),
                            textAlign: TextAlign.center,
                          ),
                        ],
                      ),
                    ),
                  ),
                )
              else
                ..._portfolioCases.map((caseItem) {
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 18.0),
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
                                  style: AppTypography.bodyLgMedium.copyWith(
                                    fontWeight: FontWeight.w800,
                                    color: AppColors.neutral,
                                  ),
                                ),
                              ),
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                decoration: BoxDecoration(
                                  color: AppColors.surfaceContainer,
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: Text(
                                  caseItem.category,
                                  style: AppTypography.labelSm.copyWith(
                                    fontWeight: FontWeight.w700,
                                    color: AppColors.primary,
                                    fontSize: 11,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 4),
                          Row(
                            children: [
                              const Icon(Icons.timer_outlined, size: 14, color: AppColors.muted),
                              const SizedBox(width: 4),
                              Text(
                                '${caseItem.timeSpent} • Presupuesto aprox: S/. ${caseItem.cost.toStringAsFixed(0)}',
                                style: AppTypography.labelSm.copyWith(color: AppColors.muted),
                              ),
                            ],
                          ),
                          const SizedBox(height: 12),
                          BeforeAfterSlider(
                            caseData: caseItem,
                            beforeChild: caseItem.beforeImageUrl.startsWith('http')
                                ? Image.network(
                                    caseItem.beforeImageUrl,
                                    fit: BoxFit.cover,
                                    width: double.infinity,
                                    height: 240,
                                  )
                                : null,
                            afterChild: caseItem.afterImageUrl.startsWith('http')
                                ? Image.network(
                                    caseItem.afterImageUrl,
                                    fit: BoxFit.cover,
                                    width: double.infinity,
                                    height: 240,
                                  )
                                : null,
                          ),
                        ],
                      ),
                    ),
                  );
                }),

              const SizedBox(height: 16),

              // Reviews
              WorkerReviewsSection(
                reviews: _reviews,
                totalCount: _totalReviews,
                isLoading: _isLoadingReviews,
                isLoadingMore: _isLoadingMoreReviews,
                errorMessage: _reviewsError,
                onRetry: () {
                  final profileApi = widget.appState?.profileApi ??
                      ProfileApiService(apiClient: ApiClient());
                  final token = widget.appState?.authToken;
                  if (_reviews.isEmpty) {
                    _fetchReviews(profileApi, token);
                  } else {
                    _loadAllReviews();
                  }
                },
                onLoadAll: _loadAllReviews,
              ),

              const SizedBox(height: 24),

              ChambaButton(
                label: 'Cerrar y Regresar',
                onPressed: () => Navigator.of(context).pop(),
              ),
              const SizedBox(height: 12),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildStat(String label, String value) {
    return Column(
      children: [
        Text(
          value,
          style: AppTypography.headlineSm.copyWith(
            fontWeight: FontWeight.w800,
            color: AppColors.primary,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          label,
          style: AppTypography.labelSm.copyWith(color: AppColors.muted),
        ),
      ],
    );
  }
}
