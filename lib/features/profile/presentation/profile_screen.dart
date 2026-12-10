import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/providers.dart';
import '../../../app/router.dart';
import '../../../app/theme/app_colors.dart';
import '../../../core/app_info.dart';
import '../../../shared/widgets/decor.dart';
import '../../beta/presentation/feedback_sheet.dart';
import '../../notifications/notifications_providers.dart';
import '../../onboarding/data/city_search.dart';
import '../../safety/presentation/widgets/notices_banner.dart';
import '../../safety/presentation/widgets/verified_badge.dart';
import '../application/profile_providers.dart';
import '../domain/profile_options.dart';
import '../domain/user_profile.dart';

class ProfileScreen extends ConsumerWidget {
  const ProfileScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final profile = ref.watch(currentProfileProvider).valueOrNull;
    if (profile == null) return const Scaffold(body: Center(child: CircularProgressIndicator()));

    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final images = ref.watch(photoStorageProvider);
    final firebaseReady = ref.watch(firebaseReadyProvider);

    return Scaffold(
      body: StarlitBackdrop(
        seed: 9,
        child: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(Gap.page, 24, Gap.page, 32),
          children: [
            Center(
              child: PersonAvatar(
                seed: profile.uid,
                name: profile.name,
                image: profile.photos.isEmpty ? null : images.imageFor(profile.photos.first),
                radius: 58,
                ring: true,
              ),
            ),
            const SizedBox(height: 14),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Flexible(
                  child: Text(
                    profile.age == null ? profile.name : '${profile.name}, ${profile.age}',
                    textAlign: TextAlign.center,
                    style: theme.textTheme.headlineLarge,
                  ),
                ),
                if (profile.verified) ...[const SizedBox(width: 8), const VerifiedBadge(size: 24)],
              ],
            ),
            if (profile.city != null) ...[
              const SizedBox(height: 4),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.place_outlined, size: 16, color: scheme.onSurfaceVariant),
                  const SizedBox(width: 4),
                  Text(
                    profile.city!.label,
                    style: theme.textTheme.bodyMedium?.copyWith(color: scheme.onSurfaceVariant),
                  ),
                ],
              ),
            ],
            const NoticesBanner(),
            const SizedBox(height: 16),
            Wrap(
              alignment: WrapAlignment.center,
              spacing: 8,
              runSpacing: 8,
              children: [
                FilledButton.tonalIcon(
                  key: const Key('edit-profile'),
                  style: FilledButton.styleFrom(backgroundColor: AppColors.sage, foregroundColor: AppColors.ink),
                  onPressed: () => context.push(Routes.editProfile),
                  icon: const Icon(Icons.edit_outlined),
                  label: const Text('Edit profile'),
                ),
                if (!profile.verified)
                  OutlinedButton.icon(
                    key: const Key('get-verified'),
                    onPressed: () => context.push(Routes.verify),
                    icon: const Icon(Icons.verified_outlined),
                    label: const Text('Get verified'),
                  ),
              ],
            ),
            const SizedBox(height: 20),
            _StarsCard(profile: profile, firebaseReady: firebaseReady),
            if (profile.bio.isNotEmpty) ...[
              const SizedBox(height: 20),
              SoftCard(
                padding: const EdgeInsets.fromLTRB(18, 16, 18, 16),
                radius: 22,
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('“', style: theme.textTheme.displaySmall?.copyWith(color: AppColors.petal, height: 0.9)),
                    const SizedBox(width: 6),
                    Expanded(child: Text(profile.bio, style: theme.textTheme.bodyLarge)),
                  ],
                ),
              ),
            ],
            _Summary(
              title: 'Food & taste',
              items: [
                labelFor(ProfileOptions.diets, profile.food.diet),
                labelFor(ProfileOptions.drinks, profile.food.drink),
                for (final c in profile.food.cuisines) labelFor(ProfileOptions.cuisines, c),
              ],
            ),
            _Summary(
              title: 'Date style',
              items: [
                labelFor(ProfileOptions.budgets, profile.date.budget),
                for (final v in profile.date.vibes) labelFor(ProfileOptions.vibes, v),
              ],
            ),
            _Summary(
              title: 'The little things',
              items: [
                for (final f in profile.littleThings.flowers) labelFor(ProfileOptions.flowers, f),
                for (final c in profile.littleThings.chocolates) labelFor(ProfileOptions.chocolates, c),
                for (final h in profile.littleThings.hobbies) labelFor(ProfileOptions.hobbies, h),
              ],
            ),
            const SizedBox(height: 26),
            SoftCard(
              padding: const EdgeInsets.symmetric(vertical: 6),
              radius: 24,
              child: Column(
                children: [
                  _SettingsTile(
                    key: const Key('privacy-safety'),
                    icon: Icons.shield_outlined,
                    tint: AppColors.sageMist,
                    title: 'Privacy & safety',
                    subtitle: 'Blocked people, trusted contact, your data',
                    onTap: () => context.push(Routes.privacySafety),
                  ),
                  const Divider(indent: 70, endIndent: 16),
                  _SettingsTile(
                    key: const Key('send-feedback-tile'),
                    icon: Icons.rate_review_outlined,
                    tint: AppColors.blush,
                    title: 'Send feedback',
                    subtitle: 'A bug, an idea, or something you love',
                    onTap: () => showFeedbackSheet(context, screen: 'profile'),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 20),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Chip(
                  avatar: Icon(firebaseReady ? Icons.cloud_done_outlined : Icons.science_outlined, size: 18),
                  label: Text(firebaseReady ? 'Firebase connected' : 'Demo mode'),
                ),
                TextButton.icon(
                  key: const Key('sign-out'),
                  onPressed: () => ref.read(signOutProvider)(),
                  icon: const Icon(Icons.logout_rounded),
                  label: const Text('Sign out'),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Text(citiesAttribution, style: theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant)),
            const SizedBox(height: 4),
            Text('Starlit $appVersion ($appBuild)',
                key: const Key('app-version'), style: theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant)),
          ],
        ),
        ),
      ),
    );
  }
}

class _StarsCard extends ConsumerWidget {
  const _StarsCard({required this.profile, required this.firebaseReady});
  final UserProfile profile;
  final bool firebaseReady;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final stars = ref.watch(starsProvider).valueOrNull;

    final String line;
    String? note;
    if (stars != null) {
      line = 'Moon in ${stars.moonSign} · ${stars.nakshatra} star';
      if (stars.birthTimeApprox) note = 'Based on an approximate birth time.';
    } else if (!firebaseReady) {
      line = 'Your stars appear here once Firebase is connected.';
    } else {
      line = 'Reading your stars…';
    }

    // The one dark "night sky" card in the app: your chart is a star moment.
    return ClipRRect(
      borderRadius: BorderRadius.circular(Radii.card),
      child: DecoratedBox(
        decoration: const BoxDecoration(gradient: AppColors.sky),
        child: Stack(
          children: [
            const Positioned.fill(child: SparkleField(seed: 21, count: 26, color: AppColors.cream, opacity: 0.55)),
            Positioned(
              right: -30,
              top: -30,
              child: Opacity(opacity: 0.9, child: StarEmblem(size: 130, onNight: true, fill: stars == null ? 0.35 : 0.82)),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 20, 20, 20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Eyebrow('Your stars', color: AppColors.blush),
                  const SizedBox(height: 12),
                  Padding(
                    padding: const EdgeInsets.only(right: 96),
                    child: Text(
                      line,
                      style: theme.textTheme.headlineSmall?.copyWith(color: AppColors.cream),
                    ),
                  ),
                  if (note != null) ...[
                    const SizedBox(height: 6),
                    Text(note, style: theme.textTheme.bodySmall?.copyWith(color: AppColors.sage)),
                  ],
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      const Icon(Icons.lock_rounded, size: 14, color: AppColors.sage),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          'Private to you. Others only see your match %.',
                          style: theme.textTheme.bodySmall?.copyWith(color: AppColors.sage),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Summary extends StatelessWidget {
  const _Summary({required this.title, required this.items});
  final String title;
  final List<String> items;

  @override
  Widget build(BuildContext context) {
    final shown = items.where((i) => i.isNotEmpty).toList();
    if (shown.isEmpty) return const SizedBox.shrink();
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(top: 22),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: theme.textTheme.titleLarge?.copyWith(fontSize: 18)),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final i in shown) PillTag(text: i, background: AppColors.paper.withValues(alpha: 0.9)),
            ],
          ),
        ],
      ),
    );
  }
}

class _SettingsTile extends StatelessWidget {
  const _SettingsTile({
    super.key,
    required this.icon,
    required this.tint,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  final IconData icon;
  final Color tint;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => ListTile(
        onTap: onTap,
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 2),
        leading: Container(
          width: 40,
          height: 40,
          decoration: BoxDecoration(color: tint, borderRadius: BorderRadius.circular(13)),
          child: Icon(icon, size: 20, color: AppColors.forest),
        ),
        title: Text(title),
        subtitle: Text(subtitle),
        trailing: const Icon(Icons.chevron_right_rounded),
      );
}
