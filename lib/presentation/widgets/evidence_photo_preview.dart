import 'package:flutter/material.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_typography.dart';

/// Muestra una foto de evidencia real desde URL (o respaldo limpio en tests).
class EvidencePhotoPreview extends StatelessWidget {
  final String? url;
  final double? height;
  final double? width;
  final double borderRadius;
  final String fallbackLabel;

  const EvidencePhotoPreview({
    super.key,
    required this.url,
    this.height,
    this.width,
    this.borderRadius = 8,
    this.fallbackLabel = 'Foto registrada',
  });

  bool get _isNetworkUrl {
    final v = url?.trim() ?? '';
    return v.startsWith('http://') || v.startsWith('https://');
  }

  @override
  Widget build(BuildContext context) {
    if (!_isNetworkUrl) {
      return Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const Icon(Icons.image_outlined, size: 28, color: AppColors.tertiary),
          const SizedBox(height: 4),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 6),
            child: Text(
              url ?? fallbackLabel,
              style: AppTypography.labelSm.copyWith(
                fontSize: 10,
                color: AppColors.neutral,
                fontWeight: FontWeight.w600,
              ),
              textAlign: TextAlign.center,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      );
    }

    return ClipRRect(
      borderRadius: BorderRadius.circular(borderRadius),
      child: Image.network(
        url!.trim(),
        height: height,
        width: width ?? double.infinity,
        fit: BoxFit.cover,
        errorBuilder: (_, _, _) => Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(Icons.broken_image_outlined, size: 24, color: AppColors.muted),
              const SizedBox(height: 2),
              Text(
                'No se pudo cargar',
                style: AppTypography.labelSm.copyWith(fontSize: 10, color: AppColors.muted),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
