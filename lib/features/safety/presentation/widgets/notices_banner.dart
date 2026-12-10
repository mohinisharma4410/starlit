import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../app/theme/app_colors.dart';
import '../../application/safety_providers.dart';

/// The newest message from Starlit (photo removed, verified, a warning) until dismissed.
class NoticesBanner extends ConsumerWidget {
  const NoticesBanner({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final dismissed = ref.watch(dismissedNoticesProvider);
    final notice = (ref.watch(noticesProvider).valueOrNull ?? const [])
        .where((n) => !dismissed.contains(n.key))
        .firstOrNull;
    if (notice == null) return const SizedBox.shrink();
    final icon = switch (notice.kind) {
      'verification' => Icons.verified_rounded,
      'photo_removed' => Icons.hide_image_outlined,
      _ => Icons.info_outline_rounded,
    };
    return Container(
      key: const Key('notice-banner'),
      margin: const EdgeInsets.fromLTRB(16, 8, 16, 0),
      padding: const EdgeInsets.fromLTRB(14, 10, 4, 10),
      decoration: BoxDecoration(color: AppColors.blush, borderRadius: BorderRadius.circular(14)),
      child: Row(
        children: [
          Icon(icon, color: AppColors.rose, size: 20),
          const SizedBox(width: 10),
          Expanded(child: Text(notice.text)),
          IconButton(
            tooltip: 'Dismiss',
            icon: const Icon(Icons.close_rounded, size: 18),
            onPressed: () => ref.read(dismissedNoticesProvider.notifier).state = {...dismissed, notice.key},
          ),
        ],
      ),
    );
  }
}
