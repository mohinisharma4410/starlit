import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/router.dart';
import '../../../app/theme/app_colors.dart';
import '../../../shared/widgets/decor.dart';
import '../../../shared/widgets/empty_state.dart';
import '../../safety/domain/safety_models.dart';
import '../../safety/presentation/report_sheet.dart';
import '../../profile/application/profile_providers.dart';
import '../application/feed_providers.dart';
import '../domain/feed_models.dart';
import 'its_a_match_screen.dart';
import 'widgets/match_card.dart';
import 'widgets/vibe_breakdown_sheet.dart';

class MatchesScreen extends ConsumerStatefulWidget {
  const MatchesScreen({super.key});

  @override
  ConsumerState<MatchesScreen> createState() => _MatchesScreenState();
}

class _MatchesScreenState extends ConsumerState<MatchesScreen> {
  final _busy = <String>{};
  final _precached = <String>{};

  /// As a card is built: warm the photos of the next few cards, and fetch the
  /// next page before the person reaches the end (Phase 10 pre-fetch).
  void _prefetch(FeedPage page, int index) {
    final upcoming = page.candidates.skip(index + 1).take(3);
    final urls = [for (final c in upcoming) if (c.photos.isNotEmpty) c.photos.first].where(_precached.add).toList();
    final nearEnd = page.hasMore && index >= page.candidates.length - FeedController.prefetchWhenLeft;
    if (urls.isEmpty && !nearEnd) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final images = ref.read(photoStorageProvider);
      for (final url in urls) {
        precacheImage(images.imageFor(url), context, onError: (_, __) {});
      }
      if (nearEnd) ref.read(feedControllerProvider.notifier).loadMore();
    });
  }

  /// Cards on their way out: uid -> direction (1 = like, -1 = pass).
  final _leaving = <String, int>{};
  static const _leaveDuration = Duration(milliseconds: 260);

  Future<void> _swipe(FeedCandidate c, {required bool like}) async {
    if (_busy.contains(c.uid)) return;
    setState(() => _busy.add(c.uid));
    if (like) HapticFeedback.lightImpact();
    if (!MediaQuery.disableAnimationsOf(context)) {
      // The card slides off (right for yes, left for no) before the list closes up.
      setState(() => _leaving[c.uid] = like ? 1 : -1);
      await Future<void>.delayed(_leaveDuration);
      if (!mounted) return;
    }
    try {
      final result = await ref.read(feedControllerProvider.notifier).swipe(c, like: like);
      if (!mounted) return;
      if (result.matched) await showItsAMatch(context, c);
    } on FeedFailure catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    } finally {
      if (mounted) {
        setState(() {
          _busy.remove(c.uid);
          _leaving.remove(c.uid); // back in place if the swipe failed
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final feed = ref.watch(feedControllerProvider);
    final controller = ref.read(feedControllerProvider.notifier);

    final count = feed.valueOrNull?.candidates.length ?? 0;
    return Scaffold(
      body: StarlitBackdrop(
        child: SafeArea(
          bottom: false,
          child: RefreshIndicator(
            onRefresh: controller.refresh,
            color: AppColors.rose,
            child: CustomScrollView(
              physics: const AlwaysScrollableScrollPhysics(),
              slivers: [
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(Gap.page, 20, 12, 16),
                  sliver: SliverToBoxAdapter(
                    child: ScreenHeader(
                      eyebrow: count == 0 ? 'Written in the stars' : '$count ${count == 1 ? 'person' : 'people'} for you',
                      title: 'Your matches',
                      subtitle: 'Sorted by how your stars align',
                      trailing: IconButton.filledTonal(
                        tooltip: 'Refresh',
                        style: IconButton.styleFrom(backgroundColor: AppColors.paper),
                        onPressed: feed.isLoading ? null : controller.refresh,
                        icon: const Icon(Icons.refresh_rounded),
                      ),
                    ),
                  ),
                ),
              ...feed.when<List<Widget>>(
                skipLoadingOnRefresh: true,
                loading: () => [const SliverFillRemaining(child: Center(child: CircularProgressIndicator()))],
                error: (e, _) => [
                  SliverFillRemaining(
                    hasScrollBody: false,
                    child: EmptyState(
                      icon: Icons.cloud_off_outlined,
                      title: "Couldn't load your matches",
                      message: e is FeedFailure ? e.message : 'Check your connection and try again.',
                      footer: FilledButton(onPressed: controller.refresh, child: const Text('Try again')),
                    ),
                  ),
                ],
                data: (page) => _content(page, controller),
              ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _safety(FeedCandidate c) async {
    final done = await showSafetySheet(
      context,
      targetUid: c.uid,
      name: c.name,
      reportContext: const ReportContext(screen: 'feed'),
    );
    if (done) ref.read(feedControllerProvider.notifier).hide(c.uid);
  }

  List<Widget> _content(FeedPage page, FeedController controller) {
    if (page.paused) {
      return [
        const SliverFillRemaining(
          hasScrollBody: false,
          child: EmptyState(
            icon: Icons.shield_outlined,
            title: 'Your profile is paused',
            message: "We're reviewing a report about your profile, as we do for everyone. "
                "You can still chat with your matches. We'll let you know as soon as we're done.",
          ),
        ),
      ];
    }
    if (page.starsPending) {
      return [
        const SliverFillRemaining(
          hasScrollBody: false,
          child: EmptyState(
            icon: Icons.auto_awesome,
            title: 'Reading your stars…',
            message: 'Your matches will appear in a moment. Pull down to refresh.',
          ),
        ),
      ];
    }
    if (page.candidates.isEmpty) {
      return [
        SliverFillRemaining(
          hasScrollBody: false,
          child: EmptyState(
            icon: Icons.nights_stay_outlined,
            title: "You've seen everyone for now",
            message: 'New people join every day. You can also widen your distance or age range.',
            footer: Wrap(
              spacing: 8,
              alignment: WrapAlignment.center,
              children: [
                OutlinedButton(
                  onPressed: () => context.push(Routes.editProfile),
                  child: const Text('Change preferences'),
                ),
                FilledButton(onPressed: controller.refresh, child: const Text('Refresh')),
              ],
            ),
          ),
        ),
      ];
    }
    return [
      SliverPadding(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
        sliver: SliverList.separated(
          itemCount: page.candidates.length,
          separatorBuilder: (context, index) => const SizedBox(height: 14),
          itemBuilder: (context, index) {
            final c = page.candidates[index];
            _prefetch(page, index);
            final leaving = _leaving[c.uid];
            return AnimatedSlide(
              key: ValueKey(c.uid),
              offset: Offset((leaving ?? 0) * 1.2, 0),
              duration: _leaveDuration,
              curve: Curves.easeInCubic,
              child: AnimatedOpacity(
                opacity: leaving == null ? 1 : 0,
                duration: _leaveDuration,
                child: MatchCard(
                  candidate: c,
                  busy: _busy.contains(c.uid),
                  onTap: () => showVibeBreakdownSheet(context, c),
                  onLike: () => _swipe(c, like: true),
                  onPass: () => _swipe(c, like: false),
                  onSafety: () => _safety(c),
                ),
              ),
            );
          },
        ),
      ),
      if (page.hasMore)
        const SliverToBoxAdapter(
          child: Padding(
            padding: EdgeInsets.only(bottom: 32),
            child: Center(child: SizedBox.square(dimension: 24, child: CircularProgressIndicator(strokeWidth: 2))),
          ),
        ),
    ];
  }
}
