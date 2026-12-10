import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/router.dart';
import '../../../app/theme/app_colors.dart';
import '../../../shared/widgets/decor.dart';
import '../../../shared/widgets/match_ring.dart';
import '../../profile/application/profile_providers.dart';
import '../domain/feed_models.dart';

Future<void> showItsAMatch(BuildContext context, FeedCandidate them) {
  return Navigator.of(context, rootNavigator: true).push(
    PageRouteBuilder<void>(
      opaque: false,
      barrierDismissible: false,
      transitionDuration: const Duration(milliseconds: 320),
      pageBuilder: (context, animation, secondary) => FadeTransition(
        opacity: animation,
        child: ItsAMatchScreen(them: them),
      ),
    ),
  );
}

/// The match reveal (Phase 10): the two faces glide together, the ring pops in
/// and fills, then the words and buttons rise in. One gentle buzz.
class ItsAMatchScreen extends ConsumerStatefulWidget {
  const ItsAMatchScreen({super.key, required this.them});
  final FeedCandidate them;

  @override
  ConsumerState<ItsAMatchScreen> createState() => _ItsAMatchScreenState();
}

class _ItsAMatchScreenState extends ConsumerState<ItsAMatchScreen> with SingleTickerProviderStateMixin {
  late final _reveal = AnimationController(vsync: this, duration: const Duration(milliseconds: 1100));

  Animation<double> _phase(double from, double to, [Curve curve = Curves.easeOutCubic]) =>
      CurvedAnimation(parent: _reveal, curve: Interval(from, to, curve: curve));

  late final _faces = _phase(0, 0.55);
  late final _ring = _phase(0.35, 0.8, Curves.elasticOut);
  late final _words = _phase(0.55, 1);

  @override
  void initState() {
    super.initState();
    HapticFeedback.mediumImpact();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_reveal.isAnimating || _reveal.isCompleted) return;
    if (MediaQuery.disableAnimationsOf(context)) {
      _reveal.value = 1;
    } else {
      _reveal.forward();
    }
  }

  @override
  void dispose() {
    _reveal.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final them = widget.them;
    final theme = Theme.of(context);
    final me = ref.watch(currentProfileProvider).valueOrNull;
    final images = ref.watch(photoStorageProvider);

    Widget face(String seed, String name, String? photo) => Container(
          padding: const EdgeInsets.all(4),
          decoration: BoxDecoration(
            color: AppColors.cream,
            shape: BoxShape.circle,
            boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.25), blurRadius: 24, offset: const Offset(0, 10))],
          ),
          child: PersonAvatar(seed: seed, name: name, image: photo == null ? null : images.imageFor(photo), radius: 52),
        );

    Widget rise(Widget child) => FadeTransition(
          opacity: _words,
          child: SlideTransition(
            position: Tween(begin: const Offset(0, 0.3), end: Offset.zero).animate(_words),
            child: child,
          ),
        );

    final myPhoto = (me?.photos.isNotEmpty ?? false) ? me!.photos.first : null;
    final theirPhoto = them.photos.isNotEmpty ? them.photos.first : null;

    // A star moment: the garden turns to night sky.
    return Scaffold(
      backgroundColor: AppColors.nightSky,
      body: DecoratedBox(
        decoration: const BoxDecoration(gradient: AppColors.sky),
        child: Stack(
          children: [
            const Positioned.fill(child: SparkleField(seed: 31, count: 34, color: AppColors.cream, opacity: 0.6)),
            Align(
              alignment: const Alignment(0, -0.15),
              child: Container(
                width: 360,
                height: 360,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: RadialGradient(colors: [AppColors.petal.withValues(alpha: 0.35), AppColors.petal.withValues(alpha: 0)]),
                ),
              ),
            ),
            SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            children: [
              const Spacer(),
              FadeTransition(
                opacity: _faces,
                child: Text("It's a match ✨",
                    key: const Key('its-a-match'), style: theme.textTheme.displayMedium?.copyWith(color: AppColors.cream)),
              ),
              const SizedBox(height: 8),
              rise(Text(
                'You and ${them.name} both said yes.',
                textAlign: TextAlign.center,
                style: theme.textTheme.bodyLarge?.copyWith(color: AppColors.sage),
              )),
              const SizedBox(height: 32),
              SizedBox(
                height: 124,
                width: 300,
                child: AnimatedBuilder(
                  animation: _reveal,
                  builder: (context, _) {
                    final apart = (1 - _faces.value) * 70; // the faces start further apart and glide in
                    return Stack(
                      alignment: Alignment.center,
                      children: [
                        Positioned(
                          left: 40 - apart,
                          child: Opacity(opacity: _faces.value, child: face(me?.uid ?? 'me', me?.name ?? 'You', myPhoto)),
                        ),
                        Positioned(
                          right: 40 - apart,
                          child: Opacity(opacity: _faces.value, child: face(them.uid, them.name, theirPhoto)),
                        ),
                        Transform.scale(
                          scale: _ring.value,
                          child: Container(
                            padding: const EdgeInsets.all(6),
                            decoration: const BoxDecoration(color: AppColors.cream, shape: BoxShape.circle),
                            child: MatchRing(percent: them.percent, size: 64),
                          ),
                        ),
                      ],
                    );
                  },
                ),
              ),
              const SizedBox(height: 24),
              rise(PillTag(text: '${them.emoji}  ${them.tag}', background: AppColors.blush, foreground: AppColors.ink)),
              const SizedBox(height: 6),
              const SizedBox(height: 4),
              rise(Text(them.line,
                  textAlign: TextAlign.center, style: theme.textTheme.titleLarge?.copyWith(color: AppColors.cream, height: 1.3))),
              const Spacer(),
              FilledButton.icon(
                key: const Key('say-hi'),
                style: FilledButton.styleFrom(
                  minimumSize: const Size.fromHeight(56),
                  backgroundColor: AppColors.blush,
                  foregroundColor: AppColors.ink,
                ),
                onPressed: () {
                  final router = GoRouter.of(context);
                  Navigator.of(context).pop();
                  router.go(Routes.chats);
                },
                icon: const Icon(Icons.chat_bubble_rounded),
                label: Text('Say hi to ${them.name}'),
              ),
              const SizedBox(height: 10),
              TextButton(
                key: const Key('keep-looking'),
                onPressed: () => Navigator.of(context).pop(),
                child: const Text('Keep looking', style: TextStyle(color: AppColors.blush)),
              ),
            ],
          ),
        ),
      ),
          ],
        ),
      ),
    );
  }
}
