import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/router.dart';
import '../../../app/theme/app_colors.dart';
import '../../../shared/widgets/decor.dart';
import '../../auth/application/auth_providers.dart';
import '../../matches/application/feed_providers.dart';
import '../../matches/domain/feed_models.dart';
import '../../planner/application/planner_providers.dart';
import '../domain/day_out_progress.dart';

/// Day Out: locked until both people confirm their first date happened
/// (Phase 6). Each unlocked match opens their shared plan (Phase 7).
class DayOutScreen extends ConsumerWidget {
  const DayOutScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final me = ref.watch(authStateProvider).valueOrNull?.uid ?? 'me';
    final pairs = ref.watch(pairsProvider).valueOrNull ?? const <MatchPair>[];
    final dates = ref.watch(myDatesProvider).valueOrNull ?? const [];
    final unlocked = pairs.where((p) => p.dayOutUnlocked).toList();

    return Scaffold(
      body: StarlitBackdrop(
        seed: 23,
        child: SafeArea(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(Gap.page, 20, Gap.page, 12),
                child: ScreenHeader(
                  eyebrow: unlocked.isEmpty ? 'Unlocks after you meet' : 'A whole day for two',
                  title: 'Day Out',
                ),
              ),
              Expanded(
                child: unlocked.isEmpty
                    ? _Locked(progress: dayOutProgress(pairs, dates, me, DateTime.now()))
                    : _Unlocked(pairs: unlocked),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Locked extends StatelessWidget {
  const _Locked({required this.progress});
  final DayOutProgress progress;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final name = progress.pair?.otherName;
    return SingleChildScrollView(
      key: const Key('day-out-locked'),
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Stack(
            alignment: Alignment.center,
            children: [
              ImageFiltered(
                imageFilter: ImageFilter.blur(sigmaX: 6, sigmaY: 6),
                child: const ExcludeSemantics(child: _PreviewTimeline()),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
                decoration: BoxDecoration(
                  color: scheme.surface.withValues(alpha: 0.92),
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: scheme.outlineVariant),
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.lock_outline_rounded, color: AppColors.rose),
                    const SizedBox(height: 6),
                    Text('Unlocks after your first date', style: theme.textTheme.titleMedium),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 20),
          Text(
            'Brunch, a slow walk, a sunset spot and dinner, all in one plan you build together. '
            'It opens once you both say you met.',
            style: theme.textTheme.bodyMedium,
          ),
          const SizedBox(height: 16),
          Text(name == null ? 'Your path to Day Out' : 'You and $name', style: theme.textTheme.titleMedium),
          const SizedBox(height: 8),
          for (var i = 0; i < dayOutSteps.length; i++)
            _Step(
              key: Key('day-out-step-$i'),
              label: dayOutSteps[i],
              done: i < progress.stepsDone,
              current: i == progress.stepsDone,
            ),
        ],
      ),
    );
  }
}

class _Step extends StatelessWidget {
  const _Step({super.key, required this.label, required this.done, required this.current});
  final String label;
  final bool done;
  final bool current;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: [
          Icon(
            done ? Icons.check_circle_rounded : (current ? Icons.radio_button_checked : Icons.radio_button_unchecked),
            color: done || current ? AppColors.sageDeep : theme.colorScheme.outline,
            semanticLabel: done ? 'Done' : (current ? 'Next' : 'Not yet'),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              label,
              style: theme.textTheme.bodyLarge?.copyWith(
                fontWeight: current ? FontWeight.w600 : null,
                color: done ? theme.colorScheme.onSurfaceVariant : null,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// A sample day, shown blurred behind the lock and clear once unlocked.
class _PreviewTimeline extends StatelessWidget {
  const _PreviewTimeline();

  static const _stops = [
    ('11:00', '☕', 'Slow brunch'),
    ('13:30', '🌳', 'Walk in the park'),
    ('17:30', '🌇', 'Sunset spot'),
    ('20:00', '🍝', 'Dinner for two'),
  ];

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.blush.withValues(alpha: 0.7),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Column(
        children: [
          for (final (time, emoji, label) in _stops)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Row(
                children: [
                  SizedBox(width: 52, child: Text(time, style: theme.textTheme.labelLarge)),
                  Text(emoji, style: const TextStyle(fontSize: 22)),
                  const SizedBox(width: 12),
                  Text(label, style: theme.textTheme.bodyLarge?.copyWith(color: AppColors.ink)),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class _Unlocked extends StatelessWidget {
  const _Unlocked({required this.pairs});
  final List<MatchPair> pairs;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SingleChildScrollView(
      key: const Key('day-out-unlocked'),
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Unlocked ✨', style: theme.textTheme.headlineSmall),
          const SizedBox(height: 4),
          Text('You met, so now you can plan a whole day together.', style: theme.textTheme.bodyMedium),
          const SizedBox(height: 16),
          for (final p in pairs)
            Card(
              key: Key('day-out-pair-${p.id}'),
              margin: const EdgeInsets.only(bottom: 12),
              child: ListTile(
                contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                leading: const CircleAvatar(
                  backgroundColor: AppColors.sage,
                  child: Icon(Icons.map_rounded, color: AppColors.forest),
                ),
                title: Text('Day Out with ${p.otherName}'),
                subtitle: const Text('Plan a whole day together, and change it together.'),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: () => context.push(Routes.dayOutPlan(p.id)),
              ),
            ),
        ],
      ),
    );
  }
}
