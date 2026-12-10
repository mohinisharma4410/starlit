import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/providers.dart';
import '../../matches/application/feed_providers.dart';
import '../../matches/data/demo_feed_repository.dart';
import '../../matches/domain/feed_models.dart';
import '../../profile/application/profile_providers.dart';
import '../../profile/domain/user_profile.dart';
import '../data/demo_chat_repository.dart';
import '../data/firebase_chat_repository.dart';
import '../domain/chat_models.dart';

final chatRepositoryProvider = Provider<ChatRepository>((ref) {
  if (ref.watch(firebaseReadyProvider)) return FirebaseChatRepository();
  final feed = ref.watch(feedRepositoryProvider);
  // Demo chat shares the demo feed's matches so messages update the list.
  return DemoChatRepository(feed is DemoFeedRepository ? feed.pairs : DemoFeedRepository().pairs);
});

/// Newest first.
/// How many messages of a chat are loaded; grows as you scroll up (Phase 10).
const messagePageSize = 50;
final messageLimitProvider = StateProvider.autoDispose.family<int, String>((ref, pairId) => messagePageSize);

final messagesProvider = StreamProvider.autoDispose.family<List<ChatMessage>, String>((ref, pairId) {
  final limit = ref.watch(messageLimitProvider(pairId));
  return ref.watch(chatRepositoryProvider).watchMessages(pairId, limit: limit);
});

final pairByIdProvider = Provider.autoDispose.family<MatchPair?, String>((ref, pairId) {
  final pairs = ref.watch(pairsProvider).valueOrNull ?? const [];
  return pairs.where((p) => p.id == pairId).firstOrNull;
});

/// Total unread messages, for the Chats tab badge.
final unreadTotalProvider = Provider<int>((ref) {
  final pairs = ref.watch(pairsProvider).valueOrNull ?? const [];
  return pairs.fold(0, (sum, p) => sum + p.unread);
});

/// The other person's public profile (for icebreakers). Null if unavailable.
final otherProfileProvider = FutureProvider.autoDispose.family<UserProfile?, String>((ref, uid) async {
  try {
    return await ref.watch(profileRepositoryProvider).getProfile(uid);
  } catch (_) {
    return null;
  }
});
