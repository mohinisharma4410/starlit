import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/theme/app_colors.dart';
import '../../../shared/widgets/decor.dart';
import '../../../shared/widgets/photo_grid.dart';
import '../../notifications/notifications_providers.dart';
import '../../profile/application/profile_providers.dart';
import '../application/onboarding_controller.dart';
import '../domain/onboarding_steps.dart';
import 'steps/basics_step.dart';
import 'steps/birth_step.dart';
import 'steps/preference_steps.dart';

class OnboardingScreen extends ConsumerWidget {
  const OnboardingScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(onboardingControllerProvider);
    return Scaffold(
      body: StarlitBackdrop(
        seed: 17,
        child: SafeArea(
        child: async.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (e, _) => Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text('Something went wrong loading your profile.'),
                  const SizedBox(height: 12),
                  FilledButton(
                    onPressed: () => ref.invalidate(onboardingControllerProvider),
                    child: const Text('Try again'),
                  ),
                ],
              ),
            ),
          ),
          data: (state) => _Wizard(state: state),
        ),
        ),
      ),
    );
  }
}

const _stepNames = ['About you', 'Your stars', 'Food', 'Dates', 'Little things', 'Location'];

class _Wizard extends ConsumerWidget {
  const _Wizard({required this.state});
  final OnboardingState state;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final controller = ref.read(onboardingControllerProvider.notifier);
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final step = state.step;
    final total = OnboardingStep.values.length;

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(8, 8, 16, 0),
          child: Row(
            children: [
              IconButton(
                tooltip: step.index == 0 ? 'Sign out' : 'Back',
                icon: Icon(step.index == 0 ? Icons.logout_rounded : Icons.arrow_back_rounded),
                onPressed: state.busy
                    ? null
                    : () {
                        if (step.index == 0) {
                          ref.read(signOutProvider)();
                        } else {
                          controller.back();
                        }
                      },
              ),
              Expanded(
                child: Row(
                  children: [
                    for (var i = 0; i < total; i++) ...[
                      if (i > 0) const SizedBox(width: 5),
                      Expanded(
                        flex: i == step.index ? 3 : 2,
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 300),
                          curve: Curves.easeOutCubic,
                          height: 6,
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(99),
                            color: i < step.index
                                ? AppColors.sageDeep
                                : i == step.index
                                    ? AppColors.rose
                                    : AppColors.blushDeep.withValues(alpha: 0.6),
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: 12),
              Text('${step.index + 1} of $total', style: theme.textTheme.labelLarge),
            ],
          ),
        ),
        Expanded(
          child: SingleChildScrollView(
            key: ValueKey(step),
            padding: const EdgeInsets.fromLTRB(20, 20, 20, 24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Eyebrow('Step ${step.index + 1} · ${_stepNames[step.index]}'),
                const SizedBox(height: 8),
                Text(step.title, style: theme.textTheme.headlineLarge),
                const SizedBox(height: 6),
                Text(
                  step.subtitle,
                  style: theme.textTheme.bodyLarge?.copyWith(color: scheme.onSurfaceVariant),
                ),
                const SizedBox(height: 12),
                _StepBody(state: state),
              ],
            ),
          ),
        ),
        Container(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
          decoration: BoxDecoration(
            color: theme.brightness == Brightness.dark ? scheme.surface : AppColors.paper,
            border: Border(top: BorderSide(color: scheme.outlineVariant)),
            boxShadow: [BoxShadow(color: AppColors.shadow(0.05), blurRadius: 20, offset: const Offset(0, -4))],
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (state.error != null)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: Text(
                    state.error!,
                    key: const Key('onboarding-error'),
                    textAlign: TextAlign.center,
                    style: theme.textTheme.bodyMedium?.copyWith(color: scheme.error),
                  ),
                ),
              FilledButton(
                key: const Key('onboarding-continue'),
                style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)),
                onPressed: state.busy ? null : controller.next,
                child: state.busy
                    ? const SizedBox.square(dimension: 22, child: CircularProgressIndicator(strokeWidth: 2.5))
                    : Text(step.isLast ? 'Find my matches ✨' : 'Continue'),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _StepBody extends ConsumerWidget {
  const _StepBody({required this.state});
  final OnboardingState state;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = ref.read(onboardingControllerProvider.notifier);
    final p = state.profile;
    switch (state.step) {
      case OnboardingStep.basics:
        return BasicsStep(
          profile: p,
          onChanged: (v) => c.updateProfile((_) => v),
          onAddPhoto: () async {
            final photo = await pickPhoto();
            if (photo != null) await c.addPhoto(photo.bytes, photo.contentType);
          },
          onRemovePhoto: c.removePhoto,
          imageFor: ref.watch(photoStorageProvider).imageFor,
          minPhotos: ref.watch(minPhotosProvider),
          photoBusy: state.busy,
        );
      case OnboardingStep.birth:
        return BirthStep(
          birth: state.birth,
          onChanged: (v) => c.updateBirth((_) => v),
          consented: state.consented,
          onConsent: c.setConsent,
        );
      case OnboardingStep.food:
        return FoodStep(food: p.food, onChanged: (v) => c.updateProfile((x) => x.copyWith(food: v)));
      case OnboardingStep.dateStyle:
        return DateStyleStep(prefs: p.date, onChanged: (v) => c.updateProfile((x) => x.copyWith(date: v)));
      case OnboardingStep.littleThings:
        return LittleThingsStep(
          things: p.littleThings,
          onChanged: (v) => c.updateProfile((x) => x.copyWith(littleThings: v)),
        );
      case OnboardingStep.location:
        return LocationStep(profile: p, onChanged: (v) => c.updateProfile((_) => v));
    }
  }
}
