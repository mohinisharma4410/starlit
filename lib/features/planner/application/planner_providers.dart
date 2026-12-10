import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/providers.dart';
import '../../auth/application/auth_providers.dart';
import '../../chat/application/chat_providers.dart';
import '../../chat/data/demo_chat_repository.dart';
import '../../matches/data/demo_pairs.dart';
import '../../matches/data/demo_profiles.dart';
import '../../profile/application/profile_providers.dart';
import '../../profile/domain/profile_repository.dart';
import '../../profile/domain/user_profile.dart';
import '../../safety/application/safety_providers.dart';
import '../data/demo_dates_repository.dart';
import '../data/firebase_dates_repository.dart';
import '../data/venue_repository.dart';
import '../domain/date_plan.dart';
import '../domain/venue.dart';
import '../domain/venue_scoring.dart';

final venueRepositoryProvider = Provider<VenueRepository>((ref) {
  return ref.watch(firebaseReadyProvider) ? FirestoreVenueRepository() : AssetVenueRepository();
});

final datesRepositoryProvider = Provider<DatesRepository>((ref) {
  if (ref.watch(firebaseReadyProvider)) return FirebaseDatesRepository();
  final chat = ref.watch(chatRepositoryProvider);
  final venues = ref.watch(venueRepositoryProvider);
  return DemoDatesRepository(
    chat: chat is DemoChatRepository ? chat : DemoChatRepository(DemoPairs()),
    venueById: venues.byId,
    myUid: () => ref.read(authStateProvider).valueOrNull?.uid ?? 'me',
  );
});

/// Venues in the signed-in user's city.
final venuesProvider = FutureProvider<List<Venue>>((ref) async {
  final profile = await ref.watch(currentProfileProvider.future);
  return ref.watch(venueRepositoryProvider).venuesIn(profile?.city?.name);
});

final venueByIdProvider = FutureProvider.autoDispose.family<Venue?, String>((ref, id) {
  return ref.watch(venueRepositoryProvider).byId(id);
});

final myTasteProvider = Provider<Taste>((ref) {
  final p = ref.watch(currentProfileProvider).valueOrNull;
  return p == null ? const Taste() : Taste.fromProfile(p);
});

/// The match's tastes from their public profile. In demo mode the sample
/// people have no profile document, so their demo data is used instead.
///
/// Reads the repository directly rather than awaiting otherProfileProvider:
/// that provider is autoDispose and is also held by the empty chat screen, so
/// leaving the chat could dispose it mid-await and leave this loading forever.
final otherTasteProvider = FutureProvider.autoDispose.family<Taste, String>((ref, uid) {
  return loadTaste(ref.watch(profileRepositoryProvider), uid);
});

/// [uid]'s tastes from their profile, or the demo person's sample tastes.
Future<Taste> loadTaste(ProfileRepository repo, String uid) async {
  UserProfile? profile;
  try {
    profile = await repo.getProfile(uid);
  } catch (_) {
    profile = null; // not readable (or not a real user): fall back below
  }
  if (profile != null) return Taste.fromProfile(profile);
  final demo = demoPeople.where((d) => d.id == uid).firstOrNull;
  if (demo != null) {
    return Taste(
        cuisines: demo.cuisines, vibes: demo.vibes, hobbies: demo.hobbies, budget: '1000_2500', lat: 12.9716, lon: 77.5946);
  }
  return const Taste();
}

/// Venues ranked for the two people in [pairId].
final rankedVenuesProvider = FutureProvider.autoDispose.family<List<RankedVenue>, String>((ref, pairId) async {
  final pair = ref.watch(pairByIdProvider(pairId));
  if (pair == null) return const [];
  final me = ref.watch(myTasteProvider);
  final venues = await ref.watch(venuesProvider.future);
  final them = await ref.watch(otherTasteProvider(pair.otherUid).future);
  // Phase 9: until they've met, only places that can host a first date.
  final partnerOnly = ref.watch(firstDatePartnerOnlyProvider).valueOrNull ?? false;
  final allowed = pair.dayOutUnlocked ? venues : venues.where((v) => firstDateAllowed(v, partnerOnly: partnerOnly)).toList();
  return rankVenues(allowed, me, them);
});

final myDatesProvider = StreamProvider<List<DatePlan>>((ref) {
  final user = ref.watch(authStateProvider).valueOrNull;
  if (user == null) return Stream.value(const []);
  return ref.watch(datesRepositoryProvider).watchMyDates(user.uid);
});

final dateProvider = StreamProvider.autoDispose.family<DatePlan?, String>((ref, dateId) {
  return ref.watch(datesRepositoryProvider).watchDate(dateId);
});
