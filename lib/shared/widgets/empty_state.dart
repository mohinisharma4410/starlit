import 'package:flutter/material.dart';

import '../../app/theme/app_colors.dart';
import 'decor.dart';

/// A calm, friendly placeholder: a glowing medallion with the icon and a few
/// sparkles, a Fraunces title and a short line.
class EmptyState extends StatelessWidget {
  const EmptyState({
    super.key,
    required this.icon,
    required this.title,
    required this.message,
    this.footer,
  });

  final IconData icon;
  final String title;
  final String message;
  final Widget? footer;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 36, vertical: 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox.square(
              dimension: 150,
              child: Stack(
                alignment: Alignment.center,
                children: [
                  Container(
                    decoration: const BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: RadialGradient(colors: [AppColors.blushDeep, Color(0x00F6E2E9)]),
                    ),
                  ),
                  Container(
                    width: 92,
                    height: 92,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: theme.brightness == Brightness.dark ? AppColors.nightCard : AppColors.paper,
                      border: Border.all(color: AppColors.blushDeep, width: 1.5),
                      boxShadow: [BoxShadow(color: AppColors.shadow(0.08), blurRadius: 18, offset: const Offset(0, 8))],
                    ),
                    child: Icon(icon, size: 38, color: AppColors.forest),
                  ),
                  const Positioned(top: 14, right: 22, child: Sparkle(size: 16)),
                  const Positioned(bottom: 26, left: 18, child: Sparkle(size: 10, color: AppColors.sageDeep)),
                  const Positioned(top: 40, left: 10, child: Sparkle(size: 7, color: AppColors.petal)),
                ],
              ),
            ),
            const SizedBox(height: 18),
            Text(title, textAlign: TextAlign.center, style: theme.textTheme.headlineSmall),
            const SizedBox(height: 8),
            Text(
              message,
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyLarge?.copyWith(color: scheme.onSurfaceVariant),
            ),
            if (footer != null) ...[const SizedBox(height: 24), footer!],
          ],
        ),
      ),
    );
  }
}
