import 'package:flutter/material.dart';

import '../../app/theme/app_colors.dart';

/// Circular match-% badge. Fills up and counts to [percent] the first time it
/// appears (Phase 10), unless the phone asks for reduced motion.
class MatchRing extends StatelessWidget {
  const MatchRing({super.key, required this.percent, this.size = 64, this.animate = true});

  final int percent;
  final double size;
  final bool animate;

  static const duration = Duration(milliseconds: 900);

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final still = !animate || MediaQuery.disableAnimationsOf(context);
    return Semantics(
      label: '$percent percent match',
      excludeSemantics: true,
      child: SizedBox.square(
        dimension: size,
        child: TweenAnimationBuilder<double>(
          tween: Tween(begin: still ? percent.toDouble() : 0, end: percent.toDouble()),
          duration: still ? Duration.zero : duration,
          curve: Curves.easeOutCubic,
          builder: (context, value, _) => Stack(
            alignment: Alignment.center,
            children: [
              SizedBox.square(
                dimension: size,
                child: CircularProgressIndicator(
                  value: value / 100,
                  strokeWidth: size * 0.09,
                  strokeCap: StrokeCap.round,
                  backgroundColor: isDark ? AppColors.nightCard : AppColors.sage.withValues(alpha: 0.45),
                  valueColor: const AlwaysStoppedAnimation(AppColors.sageDeep),
                ),
              ),
              Text(
                '${value.round()}%',
                style: theme.textTheme.titleMedium?.copyWith(
                  fontFamily: 'Fraunces',
                  fontWeight: FontWeight.w700,
                  fontSize: size * 0.26,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
