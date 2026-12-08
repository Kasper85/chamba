import 'package:flutter/material.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_typography.dart';
import '../../../core/widgets/chamba_badge.dart';
import '../../../core/widgets/chamba_card.dart';
import '../../../data/models/job_request.dart';

/// Tarjeta de solicitud activa mostrada en la pantalla de inicio del cliente.
class ClientActiveJobCard extends StatelessWidget {
  final JobRequest job;
  final VoidCallback onTap;

  const ClientActiveJobCard({
    super.key,
    required this.job,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final hasOffers = job.bids.isNotEmpty;
    final isOnTheWayOrActive = job.status == JobStatus.onTheWay ||
        job.status == JobStatus.onSite ||
        job.status == JobStatus.inProgress ||
        job.status == JobStatus.forConfirmation;
    final isSos = job.isSos;

    return Padding(
      padding: const EdgeInsets.only(bottom: 14.0),
      child: Container(
        decoration: isSos
            ? BoxDecoration(
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: AppColors.sosRed, width: 2),
                boxShadow: [
                  BoxShadow(
                    color: AppColors.sosRed.withValues(alpha: 0.20),
                    blurRadius: 10,
                    offset: const Offset(0, 3),
                  ),
                ],
              )
            : null,
        child: ChambaCard(
          onTap: onTap,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Wrap(
                          spacing: 6,
                          runSpacing: 4,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            if (isSos)
                              Container(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 6, vertical: 2),
                                decoration: BoxDecoration(
                                  color: AppColors.sosRedLight,
                                  borderRadius: BorderRadius.circular(6),
                                ),
                                child: Text(
                                  '🚨 SOS PRIORIDAD',
                                  style: AppTypography.labelSm.copyWith(
                                    color: AppColors.sosRed,
                                    fontWeight: FontWeight.w900,
                                    fontSize: 9,
                                  ),
                                ),
                              ),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 6, vertical: 2),
                              decoration: BoxDecoration(
                                color: AppColors.surfaceContainer,
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: Text(
                                job.categoryName.toUpperCase(),
                                style: AppTypography.labelSm.copyWith(
                                  color: AppColors.primary,
                                  fontWeight: FontWeight.w800,
                                  fontSize: 9,
                                ),
                              ),
                            ),
                            Text(
                              '• ${job.district}',
                              style: AppTypography.labelSm
                                  .copyWith(color: AppColors.muted),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        Text(
                          job.title,
                          style: AppTypography.bodyLgMedium.copyWith(
                            fontWeight: FontWeight.w700,
                            color: isSos
                                ? AppColors.sosRedDark
                                : AppColors.neutral,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 10),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Text(
                        'S/. ${job.budget.toStringAsFixed(0)}',
                        style: AppTypography.numericBid.copyWith(
                          color: isSos ? AppColors.sosRed : AppColors.secondary,
                          fontSize: 22,
                        ),
                      ),
                      Text(
                        isSos ? 'Tarifa SOS' : 'Presupuesto',
                        style: AppTypography.labelSm.copyWith(
                          color: isSos ? AppColors.sosRed : AppColors.muted,
                          fontWeight: isSos ? FontWeight.w700 : FontWeight.w500,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
              const SizedBox(height: 12),
              const Divider(height: 1, color: Color(0x14202D33)),
              const SizedBox(height: 12),
              Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 8,
                runSpacing: 6,
                children: [
                  if (hasOffers) ...[
                    ChambaBadge.counterReceived(
                      label: '${job.bids.length} Ofertas recibidas',
                    ),
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          'Revisar ofertas',
                          style: AppTypography.labelMd.copyWith(
                            color: AppColors.secondary,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(width: 4),
                        const Icon(Icons.arrow_forward_ios,
                            size: 12, color: AppColors.secondary),
                      ],
                    ),
                  ] else if (isOnTheWayOrActive) ...[
                    ChambaBadge.confirmed(label: job.status.displayLabel),
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          'Ver seguimiento',
                          style: AppTypography.labelMd.copyWith(
                            color: AppColors.tertiary,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(width: 4),
                        const Icon(Icons.arrow_forward_ios,
                            size: 12, color: AppColors.tertiary),
                      ],
                    ),
                  ] else ...[
                    isSos
                        ? const ChambaBadge.sos(
                            label: '🚨 Alerta SOS Enviada (<30 min)')
                        : const ChambaBadge.negotiating(
                            label: 'Buscando especialistas...'),
                    Text(
                      'Ver detalles',
                      style:
                          AppTypography.labelMd.copyWith(color: AppColors.muted),
                    ),
                  ],
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
