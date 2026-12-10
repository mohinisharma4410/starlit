import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/theme/app_colors.dart';
import '../../../core/app_info.dart';
import '../../safety/presentation/share_date.dart' show launchExternalProvider;
import '../application/beta_providers.dart';
import '../domain/beta_models.dart';

/// Shown instead of the app when this build is below `config/app.minBuild`.
class UpdateRequiredScreen extends ConsumerWidget {
  const UpdateRequiredScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final config = ref.watch(appConfigProvider).valueOrNull ?? const AppConfig();
    final url = config.storeUrl(platformName);
    return Scaffold(
      key: const Key('update-required'),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(28),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Icon(Icons.auto_awesome, size: 48, color: AppColors.sageDeep),
              const SizedBox(height: 16),
              Text('Time for a quick update', textAlign: TextAlign.center, style: theme.textTheme.headlineSmall),
              const SizedBox(height: 8),
              Text(
                config.message.isNotEmpty
                    ? config.message
                    : 'This version of Starlit is too old to keep working. The new one only takes a minute.',
                textAlign: TextAlign.center,
                style: theme.textTheme.bodyLarge,
              ),
              const SizedBox(height: 24),
              if (url.isNotEmpty)
                FilledButton(
                  key: const Key('update-now'),
                  onPressed: () => ref.read(launchExternalProvider)(Uri.parse(url)),
                  child: const Text('Update Starlit'),
                ),
              const SizedBox(height: 12),
              Text('You have version $appVersion ($appBuild).', textAlign: TextAlign.center, style: theme.textTheme.bodySmall),
            ],
          ),
        ),
      ),
    );
  }
}

/// A gentle "new version" strip when a newer build exists (not required yet).
class UpdateBanner extends ConsumerWidget {
  const UpdateBanner({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (ref.watch(updateStatusProvider) != UpdateStatus.available || ref.watch(updateBannerClosedProvider)) {
      return const SizedBox.shrink();
    }
    final config = ref.watch(appConfigProvider).valueOrNull ?? const AppConfig();
    final url = config.storeUrl(platformName);
    return Material(
      key: const Key('update-banner'),
      color: AppColors.blush,
      child: SafeArea(
        bottom: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 4, 4),
          child: Row(
            children: [
              const Icon(Icons.system_update_alt_rounded, size: 18, color: AppColors.rose),
              const SizedBox(width: 8),
              Expanded(
                child: Text(config.message.isEmpty ? 'A new version of Starlit is ready.' : config.message,
                    style: const TextStyle(color: AppColors.ink)),
              ),
              if (url.isNotEmpty)
                TextButton(
                  onPressed: () => ref.read(launchExternalProvider)(Uri.parse(url)),
                  child: const Text('Update'),
                ),
              IconButton(
                tooltip: 'Later',
                icon: const Icon(Icons.close_rounded, size: 18),
                onPressed: () => ref.read(updateBannerClosedProvider.notifier).state = true,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
