import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/providers.dart';
import '../../auth/application/auth_providers.dart';
import '../../matches/data/demo_profiles.dart';
import '../../planner/application/planner_providers.dart';
import '../../profile/application/profile_providers.dart';
import '../../profile/domain/profile_repository.dart';
import '../../profile/domain/user_profile.dart';
import '../data/shop_data.dart';
import '../domain/shop_models.dart';

final shopRepositoryProvider = Provider<ShopRepository>((ref) {
  return ref.watch(firebaseReadyProvider) ? FirestoreShopRepository() : AssetShopRepository();
});

final catalogueProvider = FutureProvider<List<ShopItem>>((ref) => ref.watch(shopRepositoryProvider).catalogue());

/// The match's favourites, allergies and diet, from their public profile.
/// Demo people have no profile document, so their demo data is used instead.
Future<GiftRecipient> loadGiftRecipient(ProfileRepository profiles, String uid) async {
  UserProfile? profile;
  try {
    profile = await profiles.getProfile(uid);
  } catch (_) {
    profile = null;
  }
  if (profile != null) return GiftRecipient.fromProfile(profile);
  final demo = demoPeople.where((d) => d.id == uid).firstOrNull;
  if (demo != null) return GiftRecipient(flowers: demo.flowers, chocolates: demo.chocolates);
  return const GiftRecipient();
}

final giftRecipientProvider = FutureProvider.autoDispose.family<GiftRecipient, String>((ref, uid) {
  return loadGiftRecipient(ref.watch(profileRepositoryProvider), uid);
});

final ordersRepositoryProvider = Provider<OrdersRepository>((ref) {
  if (ref.watch(firebaseReadyProvider)) return FirebaseOrdersRepository();
  final dates = ref.watch(datesRepositoryProvider);
  final shop = ref.watch(shopRepositoryProvider);
  final profiles = ref.watch(profileRepositoryProvider);
  return DemoOrdersRepository(
    myUid: () => ref.read(authStateProvider).valueOrNull?.uid ?? 'me',
    dateById: (id) => dates.watchDate(id).first,
    recipientOf: (uid) => loadGiftRecipient(profiles, uid),
    catalogue: shop.catalogue,
  );
});

/// The signed-in user's own surprise for a date.
final mySurpriseProvider = StreamProvider.autoDispose.family<Surprise?, String>((ref, dateId) {
  final user = ref.watch(authStateProvider).valueOrNull;
  if (user == null) return Stream.value(null);
  return ref.watch(ordersRepositoryProvider).watch(user.uid, dateId);
});
