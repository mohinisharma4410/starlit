import 'package:flutter/material.dart';

import '../../../../app/theme/app_colors.dart';

/// The small "selfie verified" tick shown next to a name.
class VerifiedBadge extends StatelessWidget {
  const VerifiedBadge({super.key, this.size = 18, this.color = AppColors.forest});
  final double size;
  final Color color;

  @override
  Widget build(BuildContext context) => Tooltip(
        message: 'Verified: their selfie matches their photos',
        child: Semantics(
          label: 'Verified',
          child: Icon(Icons.verified_rounded, key: const Key('verified-badge'), size: size, color: color),
        ),
      );
}
