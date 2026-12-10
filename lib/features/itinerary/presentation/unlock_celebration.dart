import 'package:flutter/material.dart';

import '../../../app/theme/app_colors.dart';
import '../../matches/domain/feed_models.dart';

/// Pair ids that went from locked to unlocked between two snapshots.
/// Pairs that weren't in [before] don't count, so loading the app with an
/// already-unlocked pair doesn't replay the celebration.
List<MatchPair> newlyUnlocked(List<MatchPair>? before, List<MatchPair> after) {
  if (before == null) return const [];
  final wasLocked = {for (final p in before) if (!p.dayOutUnlocked) p.id};
  return [for (final p in after) if (p.dayOutUnlocked && wasLocked.contains(p.id)) p];
}

/// Returns true if the user tapped "See Day Out".
Future<bool> showUnlockCelebration(BuildContext context, MatchPair pair) async {
  final go = await showDialog<bool>(
    context: context,
    builder: (context) => _UnlockDialog(pair: pair),
  );
  return go ?? false;
}

class _UnlockDialog extends StatelessWidget {
  const _UnlockDialog({required this.pair});
  final MatchPair pair;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final reduceMotion = MediaQuery.of(context).disableAnimations;
    return AlertDialog(
      key: const Key('unlock-celebration'),
      contentPadding: const EdgeInsets.fromLTRB(24, 28, 24, 8),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TweenAnimationBuilder<double>(
            tween: Tween(begin: reduceMotion ? 1 : 0, end: 1),
            duration: const Duration(milliseconds: 900),
            curve: Curves.elasticOut,
            builder: (context, t, child) => Transform.scale(scale: t, child: child),
            child: Stack(
              alignment: Alignment.center,
              children: [
                Container(
                  width: 112,
                  height: 112,
                  decoration: const BoxDecoration(color: AppColors.blush, shape: BoxShape.circle),
                ),
                const Text('🗺️', style: TextStyle(fontSize: 52)),
                const Positioned(top: 4, right: 6, child: Text('💕', style: TextStyle(fontSize: 22))),
                const Positioned(bottom: 8, left: 4, child: Text('✨', style: TextStyle(fontSize: 20))),
              ],
            ),
          ),
          const SizedBox(height: 18),
          Text('Day Out unlocked', style: theme.textTheme.headlineSmall, textAlign: TextAlign.center),
          const SizedBox(height: 6),
          Text(
            'You and ${pair.otherName} both said you met. Time to plan a whole day together.',
            style: theme.textTheme.bodyMedium,
            textAlign: TextAlign.center,
          ),
        ],
      ),
      actionsAlignment: MainAxisAlignment.center,
      actions: [
        TextButton(onPressed: () => Navigator.of(context).pop(false), child: const Text('Later')),
        FilledButton(
          key: const Key('see-day-out'),
          onPressed: () => Navigator.of(context).pop(true),
          child: const Text('See Day Out'),
        ),
      ],
    );
  }
}
