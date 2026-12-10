import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/router.dart';
import '../../../app/theme/app_colors.dart';
import '../../../shared/widgets/decor.dart';
import '../../../shared/widgets/empty_state.dart';
import '../../auth/application/auth_providers.dart';
import '../../matches/application/feed_providers.dart';
import '../../matches/domain/feed_models.dart';
import '../application/planner_providers.dart';
import '../domain/date_plan.dart';
import 'widgets/date_card.dart';
import 'widgets/venue_card.dart';

/// Plan tab: places ranked for you and a match, plus your dates.
/// Opened from a chat as /plan?with={pairId}.
class PlannerScreen extends ConsumerStatefulWidget {
  const PlannerScreen({super.key});

  @override
  ConsumerState<PlannerScreen> createState() => _PlannerScreenState();
}

class _PlannerScreenState extends ConsumerState<PlannerScreen> {
  int _tab = 0; // 0 = find a place, 1 = my dates
  String? _picked;

  @override
  Widget build(BuildContext context) {
    final pairs = (ref.watch(pairsProvider).valueOrNull ?? const <MatchPair>[]).where((p) => !p.closed).toList();
    final fromChat = GoRouterState.of(context).uri.queryParameters['with'];
    final selectedId = _picked ?? fromChat ?? (pairs.isEmpty ? null : pairs.first.id);
    final selected = pairs.where((p) => p.id == selectedId).firstOrNull;
    final me = ref.watch(authStateProvider).valueOrNull?.uid ?? '';
    final now = DateTime.now();
    final dates = ref.watch(myDatesProvider).valueOrNull ?? const <DatePlan>[];
    final upcoming = dates.where((d) => d.isUpcoming(now)).toList()..sort((a, b) => a.slot.compareTo(b.slot));

    return Scaffold(
      body: StarlitBackdrop(
        seed: 13,
        child: SafeArea(
        child: CustomScrollView(
          slivers: [
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(Gap.page, 20, Gap.page, 8),
              sliver: SliverToBoxAdapter(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    ScreenHeader(
                      eyebrow: 'Date planner',
                      title: selected == null ? 'Plan a date' : 'Planning a date with ${selected.otherName}',
                    ),
                    const SizedBox(height: 16),
                    SegmentedButton<int>(
                      segments: [
                        const ButtonSegment(value: 0, icon: Icon(Icons.local_cafe_outlined), label: Text('Find a place')),
                        ButtonSegment(
                          value: 1,
                          icon: const Icon(Icons.event_outlined),
                          label: Text(upcoming.isEmpty ? 'My dates' : 'My dates (${upcoming.length})'),
                        ),
                      ],
                      selected: {_tab},
                      onSelectionChanged: (s) => setState(() => _tab = s.first),
                    ),
                  ],
                ),
              ),
            ),
            if (_tab == 0) ..._findAPlace(context, pairs, selected) else ..._myDates(context, dates, me, now),
          ],
        ),
        ),
      ),
    );
  }

  List<Widget> _findAPlace(BuildContext context, List<MatchPair> pairs, MatchPair? selected) {
    if (pairs.isEmpty) {
      return const [
        SliverFillRemaining(
          hasScrollBody: false,
          child: EmptyState(
            icon: Icons.local_cafe_outlined,
            title: 'Match with someone first',
            message: "Once you match, we'll suggest cafes and restaurants you'll both love.",
          ),
        ),
      ];
    }
    final ranked = selected == null ? null : ref.watch(rankedVenuesProvider(selected.id));
    return [
      SliverToBoxAdapter(
        child: SizedBox(
          height: 52,
          child: ListView.separated(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            scrollDirection: Axis.horizontal,
            itemCount: pairs.length,
            separatorBuilder: (context, index) => const SizedBox(width: 8),
            itemBuilder: (context, i) => ChoiceChip(
              key: ValueKey('plan-with-${pairs[i].id}'),
              label: Text(pairs[i].otherName),
              selected: pairs[i].id == selected?.id,
              onSelected: (_) => setState(() => _picked = pairs[i].id),
            ),
          ),
        ),
      ),
      if (ranked == null)
        const SliverToBoxAdapter()
      else
        ...ranked.when<List<Widget>>(
          loading: () => [const SliverFillRemaining(child: Center(child: CircularProgressIndicator()))],
          error: (e, _) => [const SliverFillRemaining(child: Center(child: Text("Couldn't load places.")))],
          data: (list) => list.isEmpty
              ? [
                  const SliverFillRemaining(
                    hasScrollBody: false,
                    child: EmptyState(
                      icon: Icons.location_city_outlined,
                      title: 'No places here yet',
                      message: "We're starting in Bengaluru. More cities soon.",
                    ),
                  ),
                ]
              : [
                  SliverPadding(
                    padding: const EdgeInsets.fromLTRB(20, 8, 20, 4),
                    sliver: SliverToBoxAdapter(
                      child: Text(
                        "Places you'll both love",
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                    ),
                  ),
                  if (!selected!.dayOutUnlocked)
                    SliverPadding(
                      padding: const EdgeInsets.fromLTRB(20, 0, 20, 0),
                      sliver: SliverToBoxAdapter(
                        child: Row(
                          key: const Key('first-date-note'),
                          children: [
                            const Icon(Icons.shield_outlined, size: 16, color: AppColors.forest),
                            const SizedBox(width: 6),
                            Expanded(
                              child: Text(
                                'First dates are always at busy, public places, for everyone\'s peace of mind.',
                                style: Theme.of(context).textTheme.bodySmall,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  SliverPadding(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                    sliver: SliverList.separated(
                      itemCount: list.length,
                      separatorBuilder: (context, index) => const SizedBox(height: 12),
                      itemBuilder: (context, i) => VenueCard(
                        ranked: list[i],
                        onTap: () => context.push('/plan/venue/${list[i].venue.id}?with=${selected!.id}'),
                      ),
                    ),
                  ),
                ],
        ),
    ];
  }

  List<Widget> _myDates(BuildContext context, List<DatePlan> dates, String me, DateTime now) {
    if (dates.isEmpty) {
      return const [
        SliverFillRemaining(
          hasScrollBody: false,
          child: EmptyState(
            icon: Icons.event_outlined,
            title: 'No dates yet',
            message: 'Invite a match to a place and it shows up here.',
          ),
        ),
      ];
    }
    final upcoming = dates.where((d) => d.isUpcoming(now)).toList()..sort((a, b) => a.slot.compareTo(b.slot));
    final past = dates.where((d) => !d.isUpcoming(now)).toList();
    Widget section(String title, List<DatePlan> items) => SliverPadding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
          sliver: SliverList.list(
            children: [
              Padding(
                padding: const EdgeInsets.only(left: 4, bottom: 4),
                child: Text(title, style: Theme.of(context).textTheme.titleMedium),
              ),
              for (final d in items)
                InkWell(
                  borderRadius: BorderRadius.circular(18),
                  onTap: () => context.push(Routes.chat(d.pairId)),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Padding(
                        padding: const EdgeInsets.only(left: 4, top: 6),
                        child: Text('with ${d.otherName(me)}', style: Theme.of(context).textTheme.labelLarge),
                      ),
                      DateCard(dateId: d.id, me: me, compact: true),
                    ],
                  ),
                ),
            ],
          ),
        );
    return [
      if (upcoming.isNotEmpty) section('Upcoming', upcoming),
      if (past.isNotEmpty) section('Past', past),
    ];
  }
}
