import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/providers.dart';
import '../../auth/application/auth_providers.dart';
import '../../matches/application/feed_providers.dart';
import '../../matches/data/demo_feed_repository.dart';
import '../../profile/application/profile_providers.dart';
import '../../profile/data/demo_profile_data.dart';
import '../data/demo_safety_repository.dart';
import '../data/firebase_safety_repository.dart';
import '../domain/safety_models.dart';
import '../domain/safety_repository.dart';

final _uidProvider = Provider<String?>((ref) => ref.watch(authStateProvider.select((a) => a.valueOrNull?.uid)));

final safetyRepositoryProvider = Provider<SafetyRepository>((ref) {
  if (ref.watch(firebaseReadyProvider)) return FirebaseSafetyRepository();
  final feed = ref.watch(feedRepositoryProvider);
  final profiles = ref.watch(profileRepositoryProvider);
  return DemoSafetyRepository(
    uid: ref.watch(_uidProvider) ?? 'me',
    pairs: feed is DemoFeedRepository ? feed.pairs : null,
    profiles: profiles is DemoProfileRepository ? profiles : null,
  );
});

final blockedProvider = StreamProvider.autoDispose<List<BlockedPerson>>((ref) {
  final uid = ref.watch(_uidProvider);
  if (uid == null) return Stream.value(const []);
  return ref.watch(safetyRepositoryProvider).watchBlocked(uid);
});

final verificationProvider = StreamProvider<Verification>((ref) {
  final uid = ref.watch(_uidProvider);
  if (uid == null) return Stream.value(const Verification());
  return ref.watch(safetyRepositoryProvider).watchVerification(uid);
});

final noticesProvider = StreamProvider<List<SafetyNotice>>((ref) {
  final uid = ref.watch(_uidProvider);
  if (uid == null) return Stream.value(const []);
  return ref.watch(safetyRepositoryProvider).watchNotices(uid);
});

/// Notices dismissed on this phone (they stay in "Messages from Starlit").
final dismissedNoticesProvider = StateProvider<Set<String>>((ref) => const {});

final firstDatePartnerOnlyProvider = StreamProvider<bool>((ref) {
  return ref.watch(safetyRepositoryProvider).watchFirstDatePartnerOnly();
});

final trustedContactProvider = FutureProvider.autoDispose<TrustedContact?>((ref) async {
  final uid = ref.watch(_uidProvider);
  if (uid == null) return null;
  return ref.watch(safetyRepositoryProvider).getTrustedContact(uid);
});
