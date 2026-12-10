import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:starlit/features/auth/application/auth_providers.dart';
import 'package:starlit/features/auth/data/demo_auth_repository.dart';
import 'package:starlit/features/auth/domain/auth_repository.dart';
import 'package:starlit/features/onboarding/application/onboarding_controller.dart';
import 'package:starlit/features/onboarding/domain/onboarding_steps.dart';
import 'package:starlit/features/profile/application/profile_providers.dart';
import 'package:starlit/features/profile/data/demo_profile_data.dart';
import 'package:starlit/features/profile/domain/user_profile.dart';
import 'package:starlit/features/safety/application/safety_providers.dart';
import 'package:starlit/features/safety/data/demo_safety_repository.dart';

const _place = Place(name: 'Pune', region: 'Maharashtra', countryCode: 'IN', lat: 18.52, lon: 73.86, tz: 'Asia/Kolkata');

void main() {
  late DemoProfileRepository repo;
  late DemoKundliService kundli;
  late ProviderContainer container;

  Future<OnboardingController> start({UserProfile? seed, int minPhotos = 0}) async {
    repo = DemoProfileRepository(seed: seed);
    kundli = DemoKundliService();
    container = ProviderContainer(overrides: [
      authRepositoryProvider.overrideWithValue(DemoAuthRepository(signedInAs: const AppUser(uid: 'u1'))),
      profileRepositoryProvider.overrideWithValue(repo),
      kundliServiceProvider.overrideWithValue(kundli),
      photoStorageProvider.overrideWithValue(DemoPhotoStorage()),
      minPhotosProvider.overrideWithValue(minPhotos),
    ]);
    addTearDown(container.dispose);
    await container.read(authStateProvider.future);
    container.listen(onboardingControllerProvider, (prev, next) {}); // keep the autoDispose provider alive
    await container.read(onboardingControllerProvider.future);
    return container.read(onboardingControllerProvider.notifier);
  }

  OnboardingState state() => container.read(onboardingControllerProvider).requireValue;

  Future<void> fillAndContinueThroughBirth(OnboardingController c) async {
    c.updateProfile((p) => p.copyWith(name: 'Asha', gender: 'woman', interestedIn: ['men']));
    expect(await c.next(), isTrue);
    c.updateBirth((b) => b.copyWith(date: DateTime(1997, 8, 22), hour: 18, minute: 45, place: _place));
    expect(await c.next(), isFalse, reason: 'needs consent first');
    expect(state().error, contains('agree'));
    c.setConsent(true);
    expect(await c.next(), isTrue);
  }

  void fillPreferences(OnboardingController c) {
    c.updateProfile((p) => p.copyWith(food: const FoodPrefs(diet: 'veg', cuisines: ['italian'], drink: 'chai')));
  }

  test('blocks Continue with a friendly message when a step is incomplete', () async {
    final c = await start();
    expect(await c.next(), isFalse);
    expect(state().error, contains('name'));
    expect(state().step, OnboardingStep.basics);
    c.updateProfile((p) => p.copyWith(name: 'Asha'));
    expect(state().error, isNull, reason: 'editing clears the error');
  });

  test('full flow: saves a draft each step, computes the kundli once, completes', () async {
    final c = await start();
    await fillAndContinueThroughBirth(c);

    // Draft saved, birth stored privately, age derived, no kundli call yet.
    expect((await repo.getProfile('u1'))!.onboardingStep, OnboardingStep.food.index);
    expect(await repo.getBirth('u1'), isNotNull);
    expect((await repo.getProfile('u1'))!.age, greaterThanOrEqualTo(29));
    expect(kundli.calls, isEmpty);
    final safety = container.read(safetyRepositoryProvider) as DemoSafetyRepository;
    expect(safety.consentedBirthData, isTrue, reason: 'consent recorded with the birth details');

    fillPreferences(c);
    expect(await c.next(), isTrue);
    c.updateProfile((p) => p.copyWith(date: const DatePrefs(budget: '1000_2500', vibes: ['rooftop'])));
    expect(await c.next(), isTrue);
    c.updateProfile((p) => p.copyWith(
        littleThings: const LittleThings(flowers: ['sunflowers'], chocolates: ['dark'], hobbies: ['reading'])));
    expect(await c.next(), isTrue);
    expect(state().step, OnboardingStep.location);

    c.updateProfile((p) => p.copyWith(city: _place));
    expect(await c.next(), isTrue);

    final saved = (await repo.getProfile('u1'))!;
    expect(saved.onboardingComplete, isTrue);
    expect(saved.name, 'Asha');
    expect(saved.city, _place);
    expect(kundli.calls, hasLength(1));
    expect(kundli.calls.single.place, _place);
  });

  test('if the kundli call fails, onboarding is not completed and can be retried', () async {
    final c = await start(
      seed: const UserProfile(
        uid: 'u1',
        name: 'Asha',
        gender: 'woman',
        interestedIn: ['men'],
        food: FoodPrefs(diet: 'veg', cuisines: ['thai'], drink: 'coffee'),
        date: DatePrefs(budget: 'lt1000', vibes: ['cosy']),
        littleThings: LittleThings(flowers: ['roses'], chocolates: ['milk'], hobbies: ['music']),
        city: _place,
        onboardingStep: 5,
      ),
    );
    expect(state().step, OnboardingStep.location, reason: 'resumes where the user left off');
    c.updateBirth((b) => b.copyWith(date: DateTime(1995, 3, 14), timeUnknown: true, place: _place));

    kundli.failNext = true;
    expect(await c.next(), isFalse);
    expect(state().error, contains('stars'));
    expect((await repo.getProfile('u1'))!.onboardingComplete, isFalse);

    expect(await c.next(), isTrue);
    expect((await repo.getProfile('u1'))!.onboardingComplete, isTrue);
    expect(kundli.calls.single.timeUnknown, isTrue);
  });

  test('photos: uploads, caps at 6 and can be removed', () async {
    final c = await start(minPhotos: 2);
    for (var i = 0; i < 7; i++) {
      await c.addPhoto(Uint8List.fromList([i]), 'image/jpeg');
    }
    expect(state().profile.photos, hasLength(6));
    await c.removePhoto(state().profile.photos.first);
    expect(state().profile.photos, hasLength(5));
  });

  test('back goes to the previous step without losing answers', () async {
    final c = await start();
    await fillAndContinueThroughBirth(c);
    c.back();
    expect(state().step, OnboardingStep.birth);
    expect(state().birth.place, _place);
  });
}
