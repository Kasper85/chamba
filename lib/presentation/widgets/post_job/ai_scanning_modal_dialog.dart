import 'dart:async';
import 'package:flutter/material.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_typography.dart';

/// Modal animado de escaneo visual con láser para el diagnóstico con IA.
class AiScanningModalDialog extends StatefulWidget {
  final String scenarioName;
  final IconData icon;
  final Color accentColor;

  const AiScanningModalDialog({
    super.key,
    required this.scenarioName,
    required this.icon,
    required this.accentColor,
  });

  @override
  State<AiScanningModalDialog> createState() => _AiScanningModalDialogState();
}

class _AiScanningModalDialogState extends State<AiScanningModalDialog>
    with SingleTickerProviderStateMixin {
  late AnimationController _laserController;
  Timer? _stepTimer;
  int _step = 0;

  final List<String> _steps = const [
    '📸 Procesando captura de foto/video...',
    '🔍 Identificando piezas desgastadas y fallas...',
    '💡 Cotizando repuestos en ferreterías de Chiclayo...',
  ];

  @override
  void initState() {
    super.initState();
    _laserController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 700),
    )..repeat(reverse: true);

    _stepTimer = Timer.periodic(const Duration(milliseconds: 500), (t) {
      if (mounted && _step < _steps.length - 1) {
        setState(() => _step++);
      }
    });
  }

  @override
  void dispose() {
    _laserController.dispose();
    _stepTimer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      backgroundColor: Colors.transparent,
      elevation: 0,
      insetPadding: const EdgeInsets.symmetric(horizontal: 24),
      child: Container(
        padding: const EdgeInsets.all(22),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(24),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.25),
              blurRadius: 24,
              offset: const Offset(0, 8),
            ),
          ],
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              height: 160,
              width: double.infinity,
              decoration: BoxDecoration(
                color: const Color(0xFF0F172A),
                borderRadius: BorderRadius.circular(18),
                border: Border.all(
                  color: widget.accentColor.withValues(alpha: 0.6),
                  width: 1.5,
                ),
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(16),
                child: Stack(
                  children: [
                    Center(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(
                            widget.icon,
                            size: 48,
                            color: widget.accentColor.withValues(alpha: 0.85),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            widget.scenarioName,
                            style: const TextStyle(
                              color: Colors.white70,
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                            ),
                            textAlign: TextAlign.center,
                          ),
                        ],
                      ),
                    ),
                    Positioned.fill(
                      child: CustomPaint(
                        painter: _ViewfinderReticlePainter(
                          color: widget.accentColor,
                        ),
                      ),
                    ),
                    AnimatedBuilder(
                      animation: _laserController,
                      builder: (context, _) {
                        return Positioned(
                          top: _laserController.value * 140,
                          left: 0,
                          right: 0,
                          child: Container(
                            height: 3,
                            decoration: BoxDecoration(
                              gradient: LinearGradient(
                                colors: [
                                  Colors.transparent,
                                  widget.accentColor,
                                  Colors.white,
                                  widget.accentColor,
                                  Colors.transparent,
                                ],
                              ),
                              boxShadow: [
                                BoxShadow(
                                  color: widget.accentColor.withValues(alpha: 0.8),
                                  blurRadius: 10,
                                  spreadRadius: 2,
                                ),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 18),
            Text(
              'Escaneo Inteligente Chamba IA',
              style: AppTypography.headlineSm.copyWith(
                fontWeight: FontWeight.w800,
                color: AppColors.primary,
                fontSize: 17,
              ),
            ),
            const SizedBox(height: 6),
            AnimatedSwitcher(
              duration: const Duration(milliseconds: 250),
              child: Text(
                _steps[_step],
                key: ValueKey<int>(_step),
                style: AppTypography.labelSm.copyWith(
                  color: AppColors.muted,
                  fontWeight: FontWeight.w600,
                  fontSize: 12,
                ),
                textAlign: TextAlign.center,
              ),
            ),
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              decoration: BoxDecoration(
                color: widget.accentColor.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.auto_awesome, size: 14, color: widget.accentColor),
                  const SizedBox(width: 6),
                  Text(
                    'Modelo Lambayeque v2.4 (Precisión 98%)',
                    style: TextStyle(
                      color: widget.accentColor,
                      fontWeight: FontWeight.w800,
                      fontSize: 11,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ViewfinderReticlePainter extends CustomPainter {
  final Color color;

  const _ViewfinderReticlePainter({required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = 2.5
      ..style = PaintingStyle.stroke;

    const cornerLength = 16.0;
    const padding = 12.0;

    canvas.drawLine(const Offset(padding, padding + cornerLength),
        const Offset(padding, padding), paint);
    canvas.drawLine(const Offset(padding, padding),
        const Offset(padding + cornerLength, padding), paint);

    canvas.drawLine(Offset(size.width - padding - cornerLength, padding),
        Offset(size.width - padding, padding), paint);
    canvas.drawLine(Offset(size.width - padding, padding),
        Offset(size.width - padding, padding + cornerLength), paint);

    canvas.drawLine(Offset(padding, size.height - padding - cornerLength),
        Offset(padding, size.height - padding), paint);
    canvas.drawLine(Offset(padding, size.height - padding),
        Offset(padding + cornerLength, size.height - padding), paint);

    canvas.drawLine(
        Offset(size.width - padding - cornerLength, size.height - padding),
        Offset(size.width - padding, size.height - padding),
        paint);
    canvas.drawLine(
        Offset(size.width - padding, size.height - padding - cornerLength),
        Offset(size.width - padding, size.height - padding),
        paint);
  }

  @override
  bool shouldRepaint(covariant _ViewfinderReticlePainter oldDelegate) =>
      oldDelegate.color != color;
}
