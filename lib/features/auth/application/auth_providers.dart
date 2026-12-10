import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/providers.dart';
import '../../demo/demo_showcase.dart';
import '../data/demo_auth_repository.dart';
import '../data/firebase_auth_repository.dart';
import '../domain/auth_repository.dart';

/// Firebase when configured, otherwise in-memory demo auth (OTP 123456).
final authRepositoryProvider = Provider<AuthRepository>((ref) {
  if (ref.watch(firebaseReadyProvider)) return FirebaseAuthRepository();
  return DemoAuthRepository(
    // The demo account (+91 99999 00001) arrives with matches, chats, dates and a Day Out.
    beforeSignIn: (user) async {
      if (user.uid == DemoAuthRepository.showcaseUid) await seedShowcase(ref, user.uid);
    },
  );
});

final authStateProvider = StreamProvider<AppUser?>((ref) {
  return ref.watch(authRepositoryProvider).authStateChanges();
});
