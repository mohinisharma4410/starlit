import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../auth/application/auth_providers.dart';
import '../../profile/application/profile_providers.dart';
import '../../profile/domain/profile_repository.dart';
import '../../profile/domain/user_profile.dart';
import '../../safety/application/safety_providers.dart';
import '../domain/onboarding_steps.dart';

class OnboardingState {
  const OnboardingState({
    required this.step,
    required this.profile,
    required this.birth,
    this.busy = false,
    this.error,
    this.consented = false,
  });

  final OnboardingStep step;
  final UserProfile profile;
  final BirthDetails birth;
  final bool busy;
  final String? error;

  /// Agreed to the terms, privacy policy and the use of birth details (DPDP Act consent).
  final bool consented;

  OnboardingState copyWith({
    OnboardingStep? step,
    UserProfile? profile,
    BirthDetails? birth,
    bool? busy,
    String? error,
    bool clearError = false,
    bool? consented,
  }) =>
      OnboardingState(
        step: step ?? this.step,
        profile: profile ?? this.profile,
        birth: birth ?? this.birth,
        busy: busy ?? this.busy,
        error: clearError ? null : (error ?? this.error),
        consented: consented ?? this.consented,
      );
}

final onboardingControllerProvider =
    AsyncNotifierProvider.autoDispose<OnboardingController, OnboardingState>(OnboardingController.new);

/// Drives the 6-step wizard. Every "Continue" saves a draft, so people can
/// close the app and pick up where they left off.
class OnboardingController extends AutoDisposeAsyncNotifier<OnboardingState> {
  @override
  Future<OnboardingState> build() async {
    final user = ref.watch(authStateProvider).valueOrNull;
    if (user == null) throw StateError('Onboarding needs a signed-in user');
    final repo = ref.read(profileRepositoryProvider);
    final saved = await repo.getProfile(user.uid);
    final birth = await repo.getBirth(user.uid);
    final profile = saved ?? UserProfile(uid: user.uid, name: user.displayName?.split(' ').first ?? '');
    final stepIndex = profile.onboardingStep.clamp(0, OnboardingStep.values.length - 1);
    return OnboardingState(
      step: OnboardingStep.values[stepIndex],
      profile: profile,
      birth: birth ?? const BirthDetails(),
      consented: birth != null, // they agreed when they first saved it
    );
  }

  OnboardingState get _s => state.requireValue;

  void updateProfile(UserProfile Function(UserProfile p) change) {
    state = AsyncData(_s.copyWith(profile: change(_s.profile), clearError: true));
  }

  void updateBirth(BirthDetails Function(BirthDetails b) change) {
    state = AsyncData(_s.copyWith(birth: change(_s.birth), clearError: true));
  }

  void setConsent(bool agreed) {
    state = AsyncData(_s.copyWith(consented: agreed, clearError: true));
  }

  Future<void> addPhoto(Uint8List bytes, String contentType) async {
    if (_s.profile.photos.length >= 6) return;
    state = AsyncData(_s.copyWith(busy: true, clearError: true));
    try {
      final url = await ref.read(profileServiceProvider).uploadPhoto(_s.profile.uid, bytes, contentType);
      state = AsyncData(_s.copyWith(busy: false, profile: _s.profile.copyWith(photos: [..._s.profile.photos, url])));
    } catch (_) {
      state = AsyncData(_s.copyWith(busy: false, error: 'That photo did not upload. Please try again.'));
    }
  }

  Future<void> removePhoto(String url) async {
    updateProfile((p) => p.copyWith(photos: p.photos.where((u) => u != url).toList()));
    await ref.read(profileServiceProvider).deletePhoto(url);
  }

  void back() {
    if (_s.step.index == 0 || _s.busy) return;
    state = AsyncData(_s.copyWith(step: OnboardingStep.values[_s.step.index - 1], clearError: true));
  }

  /// Validates and saves the current step. On the last step, computes the
  /// kundli and completes onboarding. Returns true when it moved forward.
  Future<bool> next() async {
    final s = _s;
    if (s.busy) return false;
    final problem = validateStep(
      s.step,
      s.profile,
      s.birth,
      minPhotos: ref.read(minPhotosProvider),
      now: DateTime.now(),
    );
    if (problem != null) {
      state = AsyncData(s.copyWith(error: problem));
      return false;
    }
    if (s.step == OnboardingStep.birth && !s.consented) {
      state = AsyncData(s.copyWith(error: 'Please tick the box to agree before continuing.'));
      return false;
    }

    state = AsyncData(s.copyWith(busy: true, clearError: true));
    final service = ref.read(profileServiceProvider);
    // Finishing triggers a redirect away from this screen; stay alive until done.
    final keepAlive = ref.keepAlive();
    try {
      var profile = s.profile;
      if (s.step == OnboardingStep.birth) {
        await ref.read(safetyRepositoryProvider).saveConsents(profile.uid, birthData: true);
        // Saved privately (encrypted on the server); the kundli is computed once at the end.
        profile = await service.saveBirth(profile, s.birth, calculate: false);
      }
      if (s.step.isLast) {
        profile = await service.saveBirth(profile, s.birth, calculate: true);
        profile = profile.copyWith(onboardingStep: s.step.index, onboardingComplete: true);
        await service.saveProfile(profile);
        state = AsyncData(_s.copyWith(profile: profile, busy: false));
        return true;
      }
      final nextStep = OnboardingStep.values[s.step.index + 1];
      profile = profile.copyWith(onboardingStep: nextStep.index);
      await service.saveProfile(profile);
      state = AsyncData(_s.copyWith(step: nextStep, profile: profile, busy: false));
      return true;
    } on KundliFailure catch (e) {
      state = AsyncData(_s.copyWith(busy: false, error: e.message));
      return false;
    } catch (_) {
      state = AsyncData(_s.copyWith(busy: false, error: 'Could not save. Check your connection and try again.'));
      return false;
    } finally {
      keepAlive.close();
    }
  }
}
