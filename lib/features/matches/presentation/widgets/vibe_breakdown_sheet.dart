import 'package:flutter/material.dart';

import '../../../../app/theme/app_colors.dart';
import '../../../../shared/widgets/match_ring.dart';
import '../../domain/feed_models.dart';

/// "Why you match", in friendly words only. No koota names or points.
Future<void> showVibeBreakdownSheet(BuildContext context, FeedCandidate candidate) {
  return showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (context) => _VibeBreakdown(candidate: candidate),
  );
}

class _VibeBreakdown extends StatelessWidget {
  const _VibeBreakdown({required this.candidate});
  final FeedCandidate candidate;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final c = candidate;
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                MatchRing(percent: c.percent, size: 72),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('You & ${c.name}', style: theme.textTheme.titleLarge),
                      const SizedBox(height: 4),
                      Text('${c.emoji}  ${c.tag}', style: theme.textTheme.bodyLarge),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 24),
            for (final bar in c.breakdown) ...[
              Row(
                children: [
                  Expanded(child: Text(bar.label, style: theme.textTheme.bodyMedium)),
                  Text(_word(bar.fill), style: theme.textTheme.labelMedium?.copyWith(color: scheme.onSurfaceVariant)),
                ],
              ),
              const SizedBox(height: 6),
              ClipRRect(
                borderRadius: BorderRadius.circular(99),
                child: LinearProgressIndicator(
                  value: bar.fill,
                  minHeight: 8,
                  backgroundColor: scheme.brightness == Brightness.dark
                      ? AppColors.nightCard
                      : AppColors.sage.withValues(alpha: 0.35),
                  valueColor: const AlwaysStoppedAnimation(AppColors.sageDeep),
                ),
              ),
              const SizedBox(height: 14),
            ],
          ],
        ),
      ),
    );
  }

  static String _word(double fill) {
    if (fill >= 0.99) return 'Perfect';
    if (fill >= 0.7) return 'Strong';
    if (fill >= 0.4) return 'Good';
    if (fill > 0) return 'Growing';
    return 'Room to grow';
  }
}
