import 'package:flutter/material.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_typography.dart';
import '../../../core/widgets/chamba_badge.dart';
import '../../../core/widgets/chamba_button.dart';
import '../../../core/widgets/chamba_card.dart';
import '../../../data/models/bid.dart';
import '../../../data/models/worker_profile.dart';

/// Tarjeta modular de una oferta recibida con soporte de nota de voz, tags y negociación.
class ReceivedBidCard extends StatelessWidget {
  final Bid bid;
  final WorkerProfile worker;
  final double? jobBudget;
  final bool isPlayingVoice;
  final int playbackSecond;
  final VoidCallback onViewProfile;
  final VoidCallback onToggleVoice;
  final VoidCallback onAccept;
  final VoidCallback onCounterOffer;

  const ReceivedBidCard({
    super.key,
    required this.bid,
    required this.worker,
    this.jobBudget,
    required this.isPlayingVoice,
    required this.playbackSecond,
    required this.onViewProfile,
    required this.onToggleVoice,
    required this.onAccept,
    required this.onCounterOffer,
  });

  @override
  Widget build(BuildContext context) {
    final hasCounter = bid.counterAmount != null;
    final effectiveAmount = bid.amount;
    const serviceFee = 2.0;
    final totalWithFee = effectiveAmount + serviceFee;
    final matchesBudget = jobBudget != null &&
        !hasCounter &&
        (bid.amount - jobBudget!).abs() < 0.01;
    final totalVoiceDuration =
        bid.voiceDurationSeconds > 0 ? bid.voiceDurationSeconds : 12;

    return Padding(
      padding: const EdgeInsets.only(bottom: 16.0),
      child: ChambaCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                GestureDetector(
                  onTap: onViewProfile,
                  child: CircleAvatar(
                    radius: 26,
                    backgroundColor: AppColors.primary,
                    child: Text(
                      bid.workerAvatar,
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.bold,
                        fontSize: 16,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              bid.workerName,
                              style: AppTypography.bodyLgMedium.copyWith(
                                fontWeight: FontWeight.w800,
                                color: AppColors.neutral,
                              ),
                            ),
                          ),
                          if (bid.isWorkerVerified)
                            const ChambaBadge.verified(label: 'Especialista Registrado'),
                        ],
                      ),
                      const SizedBox(height: 2),
                      Row(
                        children: [
                          const Icon(Icons.star, size: 14, color: Colors.amber),
                          const SizedBox(width: 4),
                          Text(
                            '${bid.workerRating}',
                            style: AppTypography.labelSm.copyWith(
                              fontWeight: FontWeight.w700,
                              color: AppColors.neutral,
                            ),
                          ),
                          Text(
                            ' (${bid.workerCompletedJobs} chambas)',
                            style: AppTypography.labelSm
                                .copyWith(color: AppColors.muted),
                          ),
                          const SizedBox(width: 10),
                          const Icon(Icons.timer_outlined,
                              size: 14, color: AppColors.muted),
                          const SizedBox(width: 4),
                          Text(
                            'Llega en ${bid.etaMinutes} min',
                            style: AppTypography.labelSm.copyWith(
                              color: AppColors.tertiary,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
            if (bid.hasVoiceNote) ...[
              const SizedBox(height: 12),
              _buildVoicePlayer(totalVoiceDuration),
            ] else if (bid.message.isNotEmpty) ...[
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: AppColors.canvas,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: const Color(0x0F202D33)),
                ),
                child: Text(
                  '"${bid.message}"',
                  style: AppTypography.bodyMd.copyWith(
                    fontStyle: FontStyle.italic,
                    color: AppColors.neutral,
                  ),
                ),
              ),
            ],
            if (bid.inclusionTags.isNotEmpty || bid.includesMaterials) ...[
              const SizedBox(height: 10),
              Wrap(
                spacing: 6,
                runSpacing: 4,
                children: [
                  if (bid.includesMaterials &&
                      !bid.inclusionTags.contains('Incluye materiales'))
                    _buildInclusionPill('✓ Incluye materiales',
                        const Color(0xFF047857), const Color(0xFFD1FAE5)),
                  ...bid.inclusionTags.map((tag) {
                    final isMaterial = tag.contains('materiales');
                    final isSpeed =
                        tag.contains('25 min') || tag.contains('rápid');
                    final isFree = tag.contains('gratis');
                    final textColor = isMaterial
                        ? const Color(0xFF047857)
                        : (isSpeed
                            ? const Color(0xFFB45309)
                            : (isFree
                                ? const Color(0xFF1E40AF)
                                : AppColors.primary));
                    final bgColor = isMaterial
                        ? const Color(0xFFD1FAE5)
                        : (isSpeed
                            ? const Color(0xFFFEF3C7)
                            : (isFree
                                ? const Color(0xFFDBEAFE)
                                : AppColors.surfaceContainer));
                    return _buildInclusionPill(tag, textColor, bgColor);
                  }),
                ],
              ),
            ],
            const SizedBox(height: 14),
            const Divider(height: 1, color: Color(0x14202D33)),
            const SizedBox(height: 12),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Flexible(
                  child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Oferta del técnico',
                      style: AppTypography.labelSm
                          .copyWith(color: AppColors.muted),
                    ),
                    const SizedBox(height: 2),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.baseline,
                      textBaseline: TextBaseline.alphabetic,
                      children: [
                        Text(
                          'S/. ',
                          style: AppTypography.labelLg.copyWith(
                            color: AppColors.muted,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        Text(
                          effectiveAmount.toStringAsFixed(effectiveAmount % 1 == 0 ? 0 : 2),
                          style: AppTypography.numericBid.copyWith(
                            color: AppColors.secondary,
                            fontSize: 26,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'S/ ${effectiveAmount.toStringAsFixed(effectiveAmount % 1 == 0 ? 0 : 2)} + S/ 2 = S/ ${totalWithFee.toStringAsFixed(totalWithFee % 1 == 0 ? 0 : 2)}',
                      style: AppTypography.labelSm.copyWith(
                        color: AppColors.muted,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    if (hasCounter) ...[
                      const SizedBox(height: 4),
                      Text(
                        'Propusiste S/ ${bid.counterAmount!.toStringAsFixed(0)} · esperando al técnico',
                        style: AppTypography.labelSm.copyWith(
                          color: AppColors.secondary,
                          fontWeight: FontWeight.w700,
                          fontSize: 10.5,
                        ),
                      ),
                    ],
                    if (matchesBudget) ...[
                      const SizedBox(height: 6),
                      _buildInclusionPill(
                        'Acepta tu precio',
                        const Color(0xFF047857),
                        const Color(0xFFD1FAE5),
                      ),
                    ],
                  ],
                  ),
                ),
                TextButton.icon(
                  icon: const Icon(Icons.person_outline, size: 16),
                  label: const Text('Ver Perfil'),
                  style:
                      TextButton.styleFrom(foregroundColor: AppColors.primary),
                  onPressed: onViewProfile,
                ),
              ],
            ),
            const SizedBox(height: 14),
            LayoutBuilder(
              builder: (context, actionConstraints) {
                final isNarrow = actionConstraints.maxWidth < 280;
                final acceptButton = ChambaButton(
                  label: 'Aceptar S/. ${bid.amount.toStringAsFixed(0)}',
                  leadingIcon: Icons.check,
                  onPressed: onAccept,
                );
                final counterButton = ChambaButton.secondary(
                  label: 'Contraofertar',
                  leadingIcon: Icons.sync_alt,
                  onPressed: onCounterOffer,
                );

                if (isNarrow) {
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      acceptButton,
                      const SizedBox(height: 8),
                      counterButton,
                    ],
                  );
                }

                return Row(
                  children: [
                    Expanded(flex: 5, child: acceptButton),
                    const SizedBox(width: 10),
                    Expanded(flex: 4, child: counterButton),
                  ],
                );
              },
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildVoicePlayer(int totalVoiceDuration) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xFFF0FDF4), Color(0xFFDCFCE7)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFF86EFAC)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              InkWell(
                onTap: onToggleVoice,
                child: Container(
                  padding: const EdgeInsets.all(6),
                  decoration: const BoxDecoration(
                    color: Color(0xFF16A34A),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    isPlayingVoice
                        ? Icons.pause_rounded
                        : Icons.play_arrow_rounded,
                    color: Colors.white,
                    size: 20,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Row(
                          children: [
                            const Icon(Icons.mic,
                                size: 13, color: Color(0xFF16A34A)),
                            const SizedBox(width: 4),
                            Text(
                              'Nota de Voz del Técnico',
                              style: AppTypography.labelSm.copyWith(
                                fontWeight: FontWeight.w800,
                                color: const Color(0xFF15803D),
                                fontSize: 11.5,
                              ),
                            ),
                          ],
                        ),
                        Text(
                          isPlayingVoice
                              ? '0:${playbackSecond.toString().padLeft(2, "0")} / 0:${totalVoiceDuration.toString().padLeft(2, "0")}'
                              : '0:${totalVoiceDuration.toString().padLeft(2, "0")}',
                          style: AppTypography.labelSm.copyWith(
                            color: const Color(0xFF15803D),
                            fontWeight: FontWeight.w700,
                            fontSize: 11,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: List.generate(24, (i) {
                        final isPassed = isPlayingVoice &&
                            (i / 24.0) <= (playbackSecond / totalVoiceDuration);
                        final barHeight = 4.0 + ((i * 7) % 14);
                        return Container(
                          width: 3.5,
                          height: barHeight,
                          decoration: BoxDecoration(
                            color: isPassed
                                ? const Color(0xFF16A34A)
                                : const Color(0xFF86EFAC),
                            borderRadius: BorderRadius.circular(2),
                          ),
                        );
                      }),
                    ),
                  ],
                ),
              ),
            ],
          ),
          if (bid.voiceTranscriptPreview != null) ...[
            const SizedBox(height: 8),
            Text(
              '"${bid.voiceTranscriptPreview}"',
              style: AppTypography.labelSm.copyWith(
                fontStyle: FontStyle.italic,
                color: const Color(0xFF166534),
                fontSize: 11.5,
              ),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildInclusionPill(String label, Color textColor, Color bgColor) {
    final displayLabel = label.startsWith('✓') ? label : '✓ $label';
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        displayLabel,
        style: TextStyle(
          color: textColor,
          fontWeight: FontWeight.w700,
          fontSize: 10.5,
        ),
      ),
    );
  }
}
