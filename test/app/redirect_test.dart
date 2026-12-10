import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:starlit/app/router.dart';
import 'package:starlit/features/auth/domain/auth_repository.dart';
import 'package:starlit/features/profile/domain/user_profile.dart';

void main() {
  const user = AppUser(uid: 'u1');
  const loading = AsyncLoading<UserProfile?>();
  const noProfile = AsyncData<UserProfile?>(null);
  const draft = AsyncData<UserProfile?>(UserProfile(uid: 'u1', onboardingStep: 2));
  const done = AsyncData<UserProfile?>(UserProfile(uid: 'u1', onboardingComplete: true));

  test('auth still loading -> splash', () {
    expect(appRedirect(const AsyncLoading(), noProfile, Routes.matches), Routes.splash);
    expect(appRedirect(const AsyncLoading(), noProfile, Routes.splash), isNull);
  });

  test('signed out -> login, from anywhere', () {
    const out = AsyncData<AppUser?>(null);
    for (final loc in [Routes.splash, Routes.matches, Routes.onboarding, Routes.editProfile]) {
      expect(appRedirect(out, noProfile, loc), Routes.login, reason: loc);
    }
    expect(appRedirect(out, noProfile, Routes.login), isNull);
  });

  test('signed in, profile loading -> splash', () {
    expect(appRedirect(const AsyncData(user), loading, Routes.login), Routes.splash);
  });

  test('signed in without finished onboarding -> onboarding', () {
    expect(appRedirect(const AsyncData(user), noProfile, Routes.login), Routes.onboarding);
    expect(appRedirect(const AsyncData(user), draft, Routes.matches), Routes.onboarding);
    expect(appRedirect(const AsyncData(user), draft, Routes.onboarding), isNull);
  });

  test('onboarded -> app; never back to login or onboarding', () {
    expect(appRedirect(const AsyncData(user), done, Routes.login), Routes.matches);
    expect(appRedirect(const AsyncData(user), done, Routes.onboarding), Routes.matches);
    expect(appRedirect(const AsyncData(user), done, Routes.splash), Routes.matches);
    expect(appRedirect(const AsyncData(user), done, Routes.profile), isNull);
    expect(appRedirect(const AsyncData(user), done, Routes.editProfile), isNull);
  });

  test('too-old build -> update screen, from anywhere; back to normal once updated (Phase 10)', () {
    for (final loc in [Routes.splash, Routes.login, Routes.matches, Routes.onboarding]) {
      expect(appRedirect(const AsyncData(user), done, loc, mustUpdate: true), Routes.update, reason: loc);
    }
    expect(appRedirect(const AsyncData(user), done, Routes.update, mustUpdate: true), isNull);
    expect(appRedirect(const AsyncData(user), done, Routes.update), Routes.splash);
  });

  test('legal pages open signed out', () {
    expect(appRedirect(const AsyncData<AppUser?>(null), noProfile, '/legal/privacy'), isNull);
  });
}
