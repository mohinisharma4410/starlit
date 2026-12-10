import 'package:flutter/material.dart';

import '../../../../app/theme/app_colors.dart';
import '../../../../shared/widgets/decor.dart';
import '../../../profile/domain/profile_options.dart';
import '../../domain/venue.dart';
import '../../domain/venue_scoring.dart';

String rupees(int amount) {
  final s = amount.toString();
  if (s.length <= 3) return '₹$s';
  final last3 = s.substring(s.length - 3);
  var rest = s.substring(0, s.length - 3);
  final groups = <String>[];
  while (rest.length > 2) {
    groups.insert(0, rest.substring(rest.length - 2));
    rest = rest.substring(0, rest.length - 2);
  }
  if (rest.isNotEmpty) groups.insert(0, rest);
  return '₹${groups.join(',')},$last3';
}

String cuisineLine(Venue v) => v.cuisines.map((c) => labelFor(ProfileOptions.cuisines, c)).join(' · ');

/// Emoji and colours for a venue's category banner.
({String emoji, List<Color> colors}) venueMood(String category) => switch (category) {
      'cafe' => (emoji: '☕', colors: const [AppColors.blush, AppColors.cream]),
      'rooftop' => (emoji: '🌇', colors: const [AppColors.blushDeep, AppColors.sageMist]),
      'south_indian' => (emoji: '🥥', colors: const [AppColors.sageMist, AppColors.cream]),
      'italian' => (emoji: '🍝', colors: const [AppColors.blush, AppColors.sageMist]),
      'asian' => (emoji: '🥢', colors: const [AppColors.sage, AppColors.blush]),
      'north_indian' => (emoji: '🍛', colors: const [AppColors.blushDeep, AppColors.cream]),
      'street_food' => (emoji: '🌯', colors: const [AppColors.sageMist, AppColors.blush]),
      'healthy' => (emoji: '🥗', colors: const [AppColors.sage, AppColors.cream]),
      'garden' => (emoji: '🌿', colors: const [AppColors.sage, AppColors.sageMist]),
      'fine_dining' => (emoji: '🍷', colors: const [AppColors.blushDeep, AppColors.blush]),
      'games' => (emoji: '🎳', colors: const [AppColors.sageMist, AppColors.blushDeep]),
      'mexican' => (emoji: '🌮', colors: const [AppColors.blush, AppColors.sage]),
      _ => (emoji: '✨', colors: const [AppColors.blush, AppColors.sageMist]),
    };

class VenueCard extends StatelessWidget {
  const VenueCard({super.key, required this.ranked, required this.onTap});
  final RankedVenue ranked;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final v = ranked.venue;
    final mood = venueMood(v.category);
    return SoftCard(
      key: ValueKey('venue-${v.id}'),
      padding: EdgeInsets.zero,
      radius: 24,
      onTap: onTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            height: 96,
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: mood.colors),
              ),
              child: Stack(
                children: [
                  SparkleField(seed: v.id.hashCode & 0xff, count: 7, color: Colors.white, opacity: 0.8),
                  Positioned(
                    right: 18,
                    top: 8,
                    bottom: 8,
                    child: Center(child: Text(mood.emoji, style: const TextStyle(fontSize: 52))),
                  ),
                  Positioned(
                    left: 14,
                    top: 14,
                    child: PillTag(
                      text: '${ranked.score.fit}% fit',
                      icon: Icons.favorite_rounded,
                      background: AppColors.paper.withValues(alpha: 0.92),
                      foreground: AppColors.rose,
                    ),
                  ),
                  if (v.partner)
                    Positioned(
                      left: 14,
                      bottom: 12,
                      child: PillTag(
                        text: 'Book in Starlit',
                        icon: Icons.event_available_rounded,
                        background: AppColors.forest,
                        foreground: Colors.white,
                        dense: true,
                      ),
                    ),
                ],
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(child: Text(v.name, style: theme.textTheme.titleLarge)),
                    const SizedBox(width: 8),
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.star_rounded, size: 18, color: AppColors.rose),
                        const SizedBox(width: 2),
                        Text(v.rating.toStringAsFixed(1), style: theme.textTheme.labelLarge),
                      ],
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  '${v.area} · ${ranked.score.distanceKm.toStringAsFixed(1)} km · ${rupees(v.costForTwo)} for two',
                  style: theme.textTheme.bodyMedium?.copyWith(color: scheme.onSurfaceVariant),
                ),
                const SizedBox(height: 2),
                Text(cuisineLine(v), style: theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant)),
                if (ranked.reasons.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      for (final r in ranked.reasons) PillTag(text: r, background: AppColors.sageMist, dense: true),
                    ],
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}
