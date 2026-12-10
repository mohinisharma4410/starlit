import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../app/theme/app_colors.dart';
import '../../../../shared/widgets/decor.dart';
import '../../../../shared/widgets/match_ring.dart';
import '../../../profile/application/profile_providers.dart';
import '../../../profile/domain/profile_options.dart';
import '../../../safety/presentation/widgets/verified_badge.dart';
import '../../domain/feed_models.dart';

/// One person in the feed: photo, match %, vibe, what you share, like / pass.
class MatchCard extends ConsumerWidget {
  const MatchCard({
    super.key,
    required this.candidate,
    required this.onLike,
    required this.onPass,
    this.onSafety,
    this.onTap,
    this.busy = false,
  });

  final FeedCandidate candidate;
  final VoidCallback onLike;
  final VoidCallback onPass;
  final VoidCallback? onTap;

  /// Opens "Report or block".
  final VoidCallback? onSafety;
  final bool busy;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final c = candidate;
    final shared = _sharedLabels(c.shared);
    final photo = c.photos.isEmpty ? null : ref.watch(photoStorageProvider).imageFor(c.photos.first);

    return SoftCard(
      padding: EdgeInsets.zero,
      radius: 30,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // The portrait: their photo, or their aura. Name and match on top of it.
          GestureDetector(
            onTap: onTap,
            child: AspectRatio(
              aspectRatio: 1,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  if (photo == null)
                    AuraPortrait(seed: c.uid, name: c.name)
                  else
                    Image(
                      image: photo,
                      fit: BoxFit.cover,
                      errorBuilder: (context, error, stack) => AuraPortrait(seed: c.uid, name: c.name),
                    ),
                  const DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [Color(0x00000000), Color(0x00000000), Color(0xB31F2D24)],
                        stops: [0, 0.5, 1],
                      ),
                    ),
                  ),
                  Positioned(
                    top: 14,
                    left: 14,
                    child: PillTag(
                      text: c.city.isEmpty ? '${c.distanceKm} km away' : '${c.city} · ${c.distanceKm} km away',
                      icon: Icons.near_me_rounded,
                      background: AppColors.paper.withValues(alpha: 0.88),
                      dense: true,
                    ),
                  ),
                  if (onSafety != null)
                    Positioned(
                      top: 6,
                      right: 6,
                      child: IconButton(
                        key: Key('card-safety-${c.uid}'),
                        tooltip: 'Report or block',
                        style: IconButton.styleFrom(backgroundColor: AppColors.paper.withValues(alpha: 0.88)),
                        icon: const Icon(Icons.more_horiz_rounded, color: AppColors.ink),
                        onPressed: onSafety,
                      ),
                    ),
                  Positioned(
                    left: 18,
                    right: 18,
                    bottom: 16,
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Row(
                                children: [
                                  Flexible(
                                    child: Text(
                                      c.age == null ? c.name : '${c.name}, ${c.age}',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: theme.textTheme.headlineMedium?.copyWith(color: Colors.white),
                                    ),
                                  ),
                                  if (c.verified) ...[
                                    const SizedBox(width: 6),
                                    const VerifiedBadge(size: 22, color: AppColors.blush),
                                  ],
                                ],
                              ),
                              const SizedBox(height: 8),
                              PillTag(
                                text: '${c.emoji}  ${c.tag}',
                                background: AppColors.blush.withValues(alpha: 0.95),
                                foreground: AppColors.ink,
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 10),
                        Container(
                          padding: const EdgeInsets.all(5),
                          decoration: BoxDecoration(
                            color: AppColors.paper,
                            shape: BoxShape.circle,
                            boxShadow: [BoxShadow(color: AppColors.shadow(0.25), blurRadius: 16, offset: const Offset(0, 6))],
                          ),
                          child: MatchRing(percent: c.percent, size: 62),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 18, 20, 4),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Padding(padding: EdgeInsets.only(top: 4), child: Sparkle(size: 14)),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        c.line,
                        style: theme.textTheme.titleLarge?.copyWith(fontSize: 18, height: 1.3, fontWeight: FontWeight.w600),
                      ),
                    ),
                  ],
                ),
                if (c.highlights.isNotEmpty || shared.isNotEmpty) ...[
                  const SizedBox(height: 14),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final h in c.highlights)
                        PillTag(text: h, background: AppColors.sageMist, icon: Icons.auto_awesome_rounded, dense: true),
                      for (final s in shared)
                        PillTag(text: s, background: AppColors.blush, foreground: AppColors.rose, icon: Icons.favorite_rounded, dense: true),
                    ],
                  ),
                ],
                if (c.bio.isNotEmpty) ...[
                  const SizedBox(height: 14),
                  Text('“${c.bio}”', style: theme.textTheme.bodyLarge?.copyWith(color: scheme.onSurfaceVariant)),
                ],
                if (onTap != null)
                  Align(
                    alignment: Alignment.centerLeft,
                    child: TextButton.icon(
                      style: TextButton.styleFrom(padding: const EdgeInsets.symmetric(horizontal: 0, vertical: 8)),
                      onPressed: onTap,
                      icon: const Icon(Icons.insights_rounded, size: 18),
                      label: const Text('Why your stars align'),
                    ),
                  ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 18),
            child: Row(
              children: [
                IconButton.outlined(
                  key: Key('pass-${c.uid}'),
                  tooltip: 'Pass',
                  onPressed: busy ? null : onPass,
                  style: IconButton.styleFrom(
                    fixedSize: const Size(56, 56),
                    side: BorderSide(color: scheme.outline),
                    foregroundColor: scheme.onSurfaceVariant,
                  ),
                  icon: const Icon(Icons.close_rounded, size: 26),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: FilledButton.icon(
                    key: Key('like-${c.uid}'),
                    onPressed: busy ? null : onLike,
                    style: FilledButton.styleFrom(
                      backgroundColor: AppColors.rose,
                      foregroundColor: Colors.white,
                      minimumSize: const Size.fromHeight(56),
                    ),
                    icon: const Icon(Icons.favorite_rounded),
                    label: Text('Like ${c.name}', maxLines: 1, overflow: TextOverflow.ellipsis),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// "You both love Italian" style chips, max 3.
  static List<String> _sharedLabels(SharedInterests s) {
    final out = <String>[
      for (final id in s.cuisines) 'You both love ${labelFor(ProfileOptions.cuisines, id)}',
      for (final id in s.vibes) 'Both into ${labelFor(ProfileOptions.vibes, id).toLowerCase()}',
      for (final id in s.hobbies) 'Both into ${labelFor(ProfileOptions.hobbies, id).toLowerCase()}',
    ];
    return out.take(3).toList();
  }
}
