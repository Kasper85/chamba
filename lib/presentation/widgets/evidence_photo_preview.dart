import 'package:flutter/material.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_typography.dart';

/// Muestra una foto de evidencia real desde URL (con reintento y visor ampliado),
/// o un respaldo limpio cuando el valor no es una URL de red.
class EvidencePhotoPreview extends StatefulWidget {
  final String? url;
  final double? height;
  final double? width;
  final double borderRadius;
  final String fallbackLabel;
  final Future<void> Function()? onRetry;
  final bool enableFullScreen;

  const EvidencePhotoPreview({
    super.key,
    required this.url,
    this.height,
    this.width,
    this.borderRadius = 8,
    this.fallbackLabel = 'Foto registrada',
    this.onRetry,
    this.enableFullScreen = true,
  });

  @override
  State<EvidencePhotoPreview> createState() => _EvidencePhotoPreviewState();
}

class _EvidencePhotoPreviewState extends State<EvidencePhotoPreview> {
  int _retryCount = 0;

  bool get _isNetworkUrl {
    final v = widget.url?.trim() ?? '';
    return v.startsWith('http://') || v.startsWith('https://');
  }

  Future<void> _handleRetry(String trimmedUrl) async {
    await NetworkImage(trimmedUrl).evict();
    if (widget.onRetry != null) {
      await widget.onRetry!();
    }
    if (mounted) {
      setState(() => _retryCount++);
    }
  }

  void _openFullScreen(BuildContext context, String trimmedUrl) {
    if (!widget.enableFullScreen) return;
    showDialog<void>(
      context: context,
      barrierColor: Colors.black87,
      builder: (ctx) => _FullScreenPhotoDialog(
        url: trimmedUrl,
        onRetry: widget.onRetry,
      ),
    );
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
              widget.url ?? widget.fallbackLabel,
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

    final trimmedUrl = widget.url!.trim();

    return ClipRRect(
      borderRadius: BorderRadius.circular(widget.borderRadius),
      child: GestureDetector(
        onTap: widget.enableFullScreen ? () => _openFullScreen(context, trimmedUrl) : null,
        child: Image.network(
          trimmedUrl,
          key: ValueKey('${trimmedUrl}_$_retryCount'),
          height: widget.height,
          width: widget.width ?? double.infinity,
          fit: BoxFit.cover,
          errorBuilder: (_, _, _) => Center(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const Icon(Icons.broken_image_outlined, size: 20, color: AppColors.muted),
                    const SizedBox(height: 2),
                    Text(
                      'No se pudo cargar',
                      style: AppTypography.labelSm.copyWith(fontSize: 10, color: AppColors.muted),
                    ),
                    const SizedBox(height: 2),
                    InkWell(
                      onTap: () => _handleRetry(trimmedUrl),
                      borderRadius: BorderRadius.circular(6),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(Icons.refresh, size: 12, color: AppColors.primary),
                            const SizedBox(width: 4),
                            Text(
                              'Reintentar',
                              style: AppTypography.labelSm.copyWith(
                                fontSize: 10,
                                color: AppColors.primary,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _FullScreenPhotoDialog extends StatefulWidget {
  final String url;
  final Future<void> Function()? onRetry;

  const _FullScreenPhotoDialog({
    required this.url,
    this.onRetry,
  });

  @override
  State<_FullScreenPhotoDialog> createState() => _FullScreenPhotoDialogState();
}

class _FullScreenPhotoDialogState extends State<_FullScreenPhotoDialog> {
  int _retryCount = 0;

  Future<void> _handleRetry() async {
    await NetworkImage(widget.url).evict();
    if (widget.onRetry != null) {
      await widget.onRetry!();
    }
    if (mounted) {
      setState(() => _retryCount++);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      backgroundColor: Colors.transparent,
      insetPadding: const EdgeInsets.all(12),
      child: SizedBox.expand(
        child: Stack(
          alignment: Alignment.center,
          children: [
            InteractiveViewer(
            minScale: 0.5,
            maxScale: 4.0,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: Image.network(
                widget.url,
                key: ValueKey('full_${widget.url}_$_retryCount'),
                fit: BoxFit.contain,
                errorBuilder: (_, _, _) => Container(
                  padding: const EdgeInsets.all(24),
                  decoration: BoxDecoration(
                    color: Colors.black87,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.broken_image_outlined, size: 40, color: Colors.white70),
                      const SizedBox(height: 8),
                      const Text(
                        'No se pudo cargar',
                        style: TextStyle(color: Colors.white, fontWeight: FontWeight.w600),
                      ),
                      const SizedBox(height: 12),
                      OutlinedButton.icon(
                        onPressed: _handleRetry,
                        icon: const Icon(Icons.refresh, color: Colors.white, size: 18),
                        label: const Text('Reintentar', style: TextStyle(color: Colors.white)),
                        style: OutlinedButton.styleFrom(
                          side: const BorderSide(color: Colors.white54),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          Positioned(
            top: 8,
            right: 8,
            child: CircleAvatar(
              backgroundColor: Colors.black54,
              child: IconButton(
                icon: const Icon(Icons.close, color: Colors.white),
                tooltip: 'Cerrar',
                onPressed: () => Navigator.of(context).pop(),
              ),
            ),
          ),
        ],
        ),
      ),
    );
  }
}
