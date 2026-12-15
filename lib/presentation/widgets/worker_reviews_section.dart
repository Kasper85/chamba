import 'package:flutter/material.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_typography.dart';
import '../../core/widgets/chamba_card.dart';
import '../../data/models/worker_profile.dart';

class WorkerReviewsSection extends StatefulWidget {
  final List<WorkerReview> reviews;
  final int? totalCount;
  final bool isLoading;
  final bool isLoadingMore;
  final String? errorMessage;
  final VoidCallback? onRetry;
  final Future<void> Function()? onLoadAll;
  final String title;
  final Color accentColor;

  const WorkerReviewsSection({
    super.key,
    required this.reviews,
    this.totalCount,
    this.isLoading = false,
    this.isLoadingMore = false,
    this.errorMessage,
    this.onRetry,
    this.onLoadAll,
    this.title = 'Reseñas de Clientes',
    this.accentColor = AppColors.primary,
  });

  static List<WorkerReview> parseReviews(List<Map<String, dynamic>> raw) {
    return raw.map((item) {
      final createdAt = item['createdAt']?.toString() ?? '';
      final rawName = item['clientName']?.toString().trim() ?? '';
      return WorkerReview(
        id: item['id']?.toString() ?? '',
        clientName: rawName.isEmpty ? 'Cliente' : rawName,
        rating: (item['rating'] as num?)?.toDouble() ?? 5.0,
        comment: item['comment']?.toString().trim() ?? '',
        date: _formatReviewDate(createdAt),
      );
    }).toList();
  }

  static String _formatReviewDate(String rawDate) {
    final parsed = DateTime.tryParse(rawDate);
    if (parsed == null) return rawDate.isEmpty ? 'Reciente' : rawDate;
    final local = parsed.toLocal();
    final day = local.day.toString().padLeft(2, '0');
    final month = local.month.toString().padLeft(2, '0');
    return '$day/$month/${local.year}';
  }

  @override
  State<WorkerReviewsSection> createState() => _WorkerReviewsSectionState();
}

class _WorkerReviewsSectionState extends State<WorkerReviewsSection> {
  static const int _initialLimit = 5;
  bool _showAll = false;

  @override
  Widget build(BuildContext context) {
    final reviews = widget.reviews;
    final total = widget.totalCount ?? reviews.length;
    final hasMore = total > _initialLimit || reviews.length > _initialLimit;
    final visibleReviews =
        _showAll || reviews.length <= _initialLimit
            ? reviews
            : reviews.take(_initialLimit).toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          '${widget.title} ($total)',
          style: AppTypography.headlineSm.copyWith(
            fontWeight: FontWeight.w800,
            color: widget.accentColor,
          ),
        ),
        const SizedBox(height: 12),
        if (widget.isLoading && reviews.isEmpty)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 16),
            child: Center(child: CircularProgressIndicator()),
          )
        else if (widget.errorMessage != null && reviews.isEmpty)
          ChambaCard(
            child: Padding(
              padding: const EdgeInsets.all(16.0),
              child: Column(
                children: [
                  Text(
                    widget.errorMessage!,
                    textAlign: TextAlign.center,
                    style: AppTypography.bodyMd.copyWith(color: AppColors.muted),
                  ),
                  if (widget.onRetry != null) ...[
                    const SizedBox(height: 12),
                    OutlinedButton.icon(
                      onPressed: widget.onRetry,
                      icon: Icon(Icons.refresh, color: widget.accentColor),
                      label: Text(
                        'Reintentar',
                        style: AppTypography.bodyMd.copyWith(
                          fontWeight: FontWeight.w700,
                          color: widget.accentColor,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          )
        else if (reviews.isEmpty)
          ChambaCard(
            child: Center(
              child: Padding(
                padding: const EdgeInsets.all(16.0),
                child: Text(
                  'Aún sin reseñas',
                  style: AppTypography.bodyMd.copyWith(color: AppColors.muted),
                ),
              ),
            ),
          )
        else ...[
          ...visibleReviews.map(_buildReviewCard),
          if (widget.isLoadingMore)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 8),
              child: Center(child: CircularProgressIndicator()),
            ),
          if (widget.errorMessage != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Flexible(
                    child: Text(
                      widget.errorMessage!,
                      style: AppTypography.bodyMd.copyWith(color: AppColors.muted),
                    ),
                  ),
                  if (widget.onRetry != null)
                    TextButton(
                      onPressed: widget.onRetry,
                      child: const Text('Reintentar'),
                    ),
                ],
              ),
            ),
          if (hasMore) ...[
            const SizedBox(height: 4),
            OutlinedButton.icon(
              onPressed: widget.isLoadingMore
                  ? null
                  : () async {
                      if (!_showAll &&
                          reviews.length < total &&
                          widget.onLoadAll != null) {
                        await widget.onLoadAll!();
                      }
                      if (mounted) {
                        setState(() => _showAll = !_showAll);
                      }
                    },
              icon: Icon(
                _showAll ? Icons.expand_less : Icons.expand_more,
                color: widget.accentColor,
              ),
              label: Text(
                _showAll ? 'Ver menos' : 'Ver todas ($total)',
                style: AppTypography.bodyMd.copyWith(
                  fontWeight: FontWeight.w700,
                  color: widget.accentColor,
                ),
              ),
              style: OutlinedButton.styleFrom(
                side: BorderSide(color: widget.accentColor.withValues(alpha: 0.35)),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
                padding: const EdgeInsets.symmetric(vertical: 12),
              ),
            ),
          ],
        ],
      ],
    );
  }

  Widget _buildReviewCard(WorkerReview rev) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12.0),
      child: ChambaCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Text(
                    rev.clientName,
                    style: AppTypography.bodyLgMedium.copyWith(
                      fontWeight: FontWeight.w700,
                      color: AppColors.neutral,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  rev.date,
                  style: AppTypography.labelSm.copyWith(color: AppColors.muted),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Row(
              children: List.generate(
                5,
                (i) => Icon(
                  Icons.star,
                  size: 14,
                  color: i < rev.rating.round() ? Colors.amber : Colors.grey.shade300,
                ),
              ),
            ),
            if (rev.comment.trim().isNotEmpty) ...[
              const SizedBox(height: 8),
              Text(
                rev.comment.trim(),
                style: AppTypography.bodyMd.copyWith(
                  color: AppColors.neutral,
                  height: 1.4,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
