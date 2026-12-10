import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/providers.dart';
import '../../auth/application/auth_providers.dart';
import '../../profile/application/profile_providers.dart';
import '../../profile/domain/user_profile.dart';
import '../data/demo_feed_repository.dart';
import '../data/firebase_feed_repository.dart';
import '../domain/feed_models.dart';

final feedRepositoryProvider = Provider<FeedRepository>((ref) {
  return ref.watch(firebaseReadyProvider) ? FirebaseFeedRepository() : DemoFeedRepository();
});

final feedControllerProvider = AsyncNotifierProvider<FeedController, FeedPage>(FeedController.new);

/// The feed for the signed-in user. Reloads when the user or their profile
/// changes (e.g. after editing who they want to see).
class FeedController extends AsyncNotifier<FeedPage> {
  /// Drops someone just reported or blocked from the cards on screen.
  void hide(String uid) {
    final before = state.valueOrNull;
    if (before != null) state = AsyncData(before.without(uid));
  }

  @override
  Future<FeedPage> build() async {
    final profile = await ref.watch(currentProfileProvider.future);
    return _load(profile, ref.watch(feedRepositoryProvider));
  }

  Future<FeedPage> _load(UserProfile? profile, FeedRepository repo) async {
    if (profile == null || !profile.onboardingComplete) {
      return const FeedPage(status: 'ok', candidates: []);
    }
    return repo.loadFeed(profile);
  }

  /// Pull-to-refresh: keeps showing the old list until the new one arrives.
  Future<void> refresh() async {
    state = const AsyncLoading<FeedPage>().copyWithPrevious(state);
    state = await AsyncValue.guard(() async {
      final profile = await ref.read(currentProfileProvider.future);
      return _load(profile, ref.read(feedRepositoryProvider));
    });
  }

  bool _loadingMore = false;

  /// Fetches the next page (Phase 10). Safe to call often: does nothing while
  /// a page is loading or when there are no more people.
  Future<void> loadMore() async {
    final current = state.valueOrNull;
    if (_loadingMore || current == null || !current.hasMore) return;
    _loadingMore = true;
    try {
      final profile = await ref.read(currentProfileProvider.future);
      if (profile == null) return;
      final more = await ref.read(feedRepositoryProvider).loadFeed(profile, after: current.next);
      final latest = state.valueOrNull;
      if (latest != null) state = AsyncData(latest.append(more));
    } catch (_) {
      // Not fatal: the cards already shown still work, and pull-to-refresh retries.
    } finally {
      _loadingMore = false;
    }
  }

  /// When this few cards are left, the next page is fetched in the background.
  static const prefetchWhenLeft = 5;

  /// Removes the person from the feed straight away; puts them back if the
  /// request fails. Throws [FeedFailure] with a user-facing message.
  Future<SwipeResult> swipe(FeedCandidate candidate, {required bool like}) async {
    final before = state.valueOrNull;
    if (before != null) {
      final after = before.without(candidate.uid);
      state = AsyncData(after);
      if (after.candidates.length <= prefetchWhenLeft) unawaited(loadMore());
    }
    try {
      return await ref.read(feedRepositoryProvider).swipe(candidate.uid, like: like);
    } catch (e) {
      if (before != null) state = AsyncData(before);
      if (e is FeedFailure) rethrow;
      throw const FeedFailure('Something went wrong. Please try again.');
    }
  }
}

/// Mutual likes, newest first.
final pairsProvider = StreamProvider<List<MatchPair>>((ref) {
  final user = ref.watch(authStateProvider).valueOrNull;
  if (user == null) return Stream.value(const []);
  return ref.watch(feedRepositoryProvider).watchPairs(user.uid);
});
