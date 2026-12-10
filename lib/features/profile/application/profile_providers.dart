import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/providers.dart';
import '../../auth/application/auth_providers.dart';
import '../data/demo_profile_data.dart';
import '../data/firebase_profile_data.dart';
import '../domain/profile_repository.dart';
import '../domain/user_profile.dart';

final profileRepositoryProvider = Provider<ProfileRepository>((ref) {
  return ref.watch(firebaseReadyProvider) ? FirestoreProfileRepository() : DemoProfileRepository();
});

final kundliServiceProvider = Provider<KundliService>((ref) {
  return ref.watch(firebaseReadyProvider) ? FirebaseKundliService() : DemoKundliService();
});

final photoStorageProvider = Provider<PhotoStorage>((ref) {
  return ref.watch(firebaseReadyProvider) ? FirebasePhotoStorage() : DemoPhotoStorage();
});

/// Real profiles need 2 photos. Demo mode allows 0 so the flow can be tried
/// on an emulator without a photo library.
final minPhotosProvider = Provider<int>((ref) => ref.watch(firebaseReadyProvider) ? 2 : 0);

/// Signed-in user's profile; null when signed out or not created yet.
final currentProfileProvider = StreamProvider<UserProfile?>((ref) {
  final user = ref.watch(authStateProvider).valueOrNull;
  if (user == null) return Stream.value(null);
  return ref.watch(profileRepositoryProvider).watchProfile(user.uid);
});

final starsProvider = StreamProvider<StarsSummary?>((ref) {
  final user = ref.watch(authStateProvider).valueOrNull;
  if (user == null) return Stream.value(null);
  return ref.watch(profileRepositoryProvider).watchStars(user.uid);
});

final profileServiceProvider = Provider<ProfileService>((ref) {
  return ProfileService(
    ref.watch(profileRepositoryProvider),
    ref.watch(kundliServiceProvider),
    ref.watch(photoStorageProvider),
  );
});

/// Saving logic shared by onboarding and "edit profile".
class ProfileService {
  ProfileService(this.repo, this.kundli, this.photos);

  final ProfileRepository repo;
  final KundliService kundli;
  final PhotoStorage photos;

  Future<String> uploadPhoto(String uid, Uint8List bytes, String contentType) =>
      photos.upload(uid, bytes, contentType: contentType);

  Future<void> deletePhoto(String url) => photos.delete(url);

  Future<void> saveProfile(UserProfile profile) => repo.saveProfile(profile);

  /// Stores birth details privately and, when [calculate] is true, asks the
  /// server to (re)compute the kundli. Returns the profile with age updated.
  Future<UserProfile> saveBirth(UserProfile profile, BirthDetails birth, {required bool calculate}) async {
    await repo.saveBirth(profile.uid, birth);
    if (calculate) await kundli.calculate(birth);
    return birth.date == null ? profile : profile.copyWith(age: ageOn(birth.date!, DateTime.now()));
  }
}
