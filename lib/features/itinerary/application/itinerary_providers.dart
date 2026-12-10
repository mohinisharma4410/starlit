import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/providers.dart';
import '../../auth/application/auth_providers.dart';
import '../../chat/application/chat_providers.dart';
import '../../chat/data/demo_chat_repository.dart';
import '../../matches/data/demo_pairs.dart';
import '../../planner/application/planner_providers.dart';
import '../../profile/application/profile_providers.dart';
import '../data/activity_repository.dart';
import '../data/day_out_repository.dart';
import '../domain/day_out_models.dart';

final activityRepositoryProvider = Provider<ActivityRepository>((ref) {
  return ref.watch(firebaseReadyProvider) ? FirestoreActivityRepository() : AssetActivityRepository();
});

/// Things to do in the signed-in user's city.
final activitiesProvider = FutureProvider<List<Activity>>((ref) async {
  final profile = await ref.watch(currentProfileProvider.future);
  return ref.watch(activityRepositoryProvider).activitiesIn(profile?.city?.name);
});

String _myUid(Ref ref) => ref.read(authStateProvider).valueOrNull?.uid ?? 'me';

final dayOutRepositoryProvider = Provider<DayOutRepository>((ref) {
  if (ref.watch(firebaseReadyProvider)) return FirebaseDayOutRepository(myUid: () => _myUid(ref));
  final chat = ref.watch(chatRepositoryProvider);
  final profiles = ref.watch(profileRepositoryProvider);
  return DemoDayOutRepository(
    chat: chat is DemoChatRepository ? chat : DemoChatRepository(DemoPairs()),
    myUid: () => _myUid(ref),
    myName: () => ref.read(currentProfileProvider).valueOrNull?.name ?? 'You',
    myTaste: () => ref.read(myTasteProvider),
    otherTaste: (uid) => loadTaste(profiles, uid),
    venues: () => ref.read(venuesProvider.future),
    activities: () => ref.read(activitiesProvider.future),
  );
});

/// The pair's shared plan, live (null until someone makes one).
final dayOutPlanProvider = StreamProvider.autoDispose.family<DayOutPlan?, String>((ref, pairId) {
  return ref.watch(dayOutRepositoryProvider).watch(pairId);
});
