import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../app/theme/app_colors.dart';

/// Starlit's visual signature: four-point sparkles, soft dusk glows, the
/// match-ring emblem and "aura" portraits for people without photos.

// ------------------------------------------------------------------ sparkle

/// A four-point star path centred on [c] with long points of radius [r].
Path sparklePath(Offset c, double r, {double waist = 0.26}) {
  final p = Path();
  for (var i = 0; i < 8; i++) {
    final a = -math.pi / 2 + i * math.pi / 4;
    final rr = i.isEven ? r : r * waist;
    final pt = Offset(c.dx + rr * math.cos(a), c.dy + rr * math.sin(a));
    if (i == 0) {
      p.moveTo(pt.dx, pt.dy);
    } else {
      p.lineTo(pt.dx, pt.dy);
    }
  }
  return p..close();
}

class Sparkle extends StatelessWidget {
  const Sparkle({super.key, this.size = 14, this.color = AppColors.rose});
  final double size;
  final Color color;

  @override
  Widget build(BuildContext context) => SizedBox.square(
        dimension: size,
        child: CustomPaint(painter: _SparklePainter(color)),
      );
}

class _SparklePainter extends CustomPainter {
  const _SparklePainter(this.color);
  final Color color;

  @override
  void paint(Canvas canvas, Size size) =>
      canvas.drawPath(sparklePath(size.center(Offset.zero), size.shortestSide / 2), Paint()..color = color);

  @override
  bool shouldRepaint(_SparklePainter old) => old.color != color;
}

/// A scatter of small sparkles and dots, the same every time for a [seed].
class SparkleField extends StatelessWidget {
  const SparkleField({super.key, this.seed = 7, this.count = 14, this.color = AppColors.petal, this.opacity = 0.55});
  final int seed;
  final int count;
  final Color color;
  final double opacity;

  @override
  Widget build(BuildContext context) => IgnorePointer(
        child: RepaintBoundary(
          child: CustomPaint(
            size: Size.infinite,
            painter: _SparkleFieldPainter(seed, count, color.withValues(alpha: opacity)),
          ),
        ),
      );
}

class _SparkleFieldPainter extends CustomPainter {
  const _SparkleFieldPainter(this.seed, this.count, this.color);
  final int seed;
  final int count;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final rnd = math.Random(seed);
    final paint = Paint()..color = color;
    for (var i = 0; i < count; i++) {
      final c = Offset(rnd.nextDouble() * size.width, rnd.nextDouble() * size.height);
      final big = rnd.nextDouble();
      if (big > 0.62) {
        canvas.drawPath(sparklePath(c, 3.5 + big * 5), paint);
      } else {
        canvas.drawCircle(c, 0.9 + big * 1.6, paint);
      }
    }
  }

  @override
  bool shouldRepaint(_SparkleFieldPainter old) => old.seed != seed || old.count != count || old.color != color;
}

// --------------------------------------------------------------- backdrops

/// The app's background: cream paper with a blush glow up top, a sage glow
/// lower down, and a few sparkles. Put it behind a screen's content.
class StarlitBackdrop extends StatelessWidget {
  const StarlitBackdrop({super.key, required this.child, this.seed = 3, this.sparkles = true});
  final Widget child;
  final int seed;
  final bool sparkles;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Stack(
      children: [
        Positioned.fill(
          child: IgnorePointer(
            child: DecoratedBox(
              decoration: BoxDecoration(color: dark ? AppColors.night : AppColors.cream),
              child: Stack(
                children: [
                  _Glow(alignment: const Alignment(-1.1, -1.05), color: dark ? const Color(0xFF3A2630) : AppColors.blushDeep, size: 420),
                  _Glow(alignment: const Alignment(1.25, -0.35), color: dark ? AppColors.nightCard : AppColors.blush, size: 320),
                  _Glow(alignment: const Alignment(1.1, 1.15), color: dark ? AppColors.nightSkyHigh : AppColors.sageMist, size: 460),
                  if (sparkles) SparkleField(seed: seed, count: 12, opacity: dark ? 0.25 : 0.45),
                ],
              ),
            ),
          ),
        ),
        child,
      ],
    );
  }
}

class _Glow extends StatelessWidget {
  const _Glow({required this.alignment, required this.color, required this.size});
  final Alignment alignment;
  final Color color;
  final double size;

  @override
  Widget build(BuildContext context) => Align(
        alignment: alignment,
        child: Container(
          width: size,
          height: size,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            gradient: RadialGradient(colors: [color.withValues(alpha: 0.85), color.withValues(alpha: 0)]),
          ),
        ),
      );
}

// ------------------------------------------------------------------- emblem

/// The Starlit mark: a mostly-filled match ring around a rose sparkle.
class StarEmblem extends StatelessWidget {
  const StarEmblem({super.key, this.size = 96, this.fill = 0.82, this.onNight = false});
  final double size;
  final double fill;
  final bool onNight;

  @override
  Widget build(BuildContext context) => SizedBox.square(
        dimension: size,
        child: CustomPaint(painter: _EmblemPainter(fill, onNight)),
      );
}

class _EmblemPainter extends CustomPainter {
  const _EmblemPainter(this.fill, this.onNight);
  final double fill;
  final bool onNight;

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.shortestSide;
    final c = size.center(Offset.zero);
    final w = s * 0.085;
    final rect = Rect.fromCircle(center: c, radius: s / 2 - w / 2);
    final track = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = w
      ..color = onNight ? Colors.white.withValues(alpha: 0.18) : AppColors.sage;
    final arc = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = w
      ..strokeCap = StrokeCap.round
      ..color = onNight ? AppColors.sage : AppColors.sageDeep;
    canvas.drawArc(rect, 0, math.pi * 2, false, track);
    canvas.drawArc(rect, -math.pi / 2, math.pi * 2 * fill, false, arc);
    final star = Paint()..color = onNight ? AppColors.blush : AppColors.rose;
    canvas.drawPath(sparklePath(c, s * 0.24, waist: 0.28), star);
    canvas.drawPath(sparklePath(c + Offset(s * 0.17, -s * 0.17), s * 0.06, waist: 0.32), star);
  }

  @override
  bool shouldRepaint(_EmblemPainter old) => old.fill != fill || old.onNight != onNight;
}

// ----------------------------------------------------------------- portraits

/// Colour moods for aura portraits, all from the palette.
const _auras = [
  [AppColors.blushDeep, AppColors.blush, AppColors.cream],
  [AppColors.sage, AppColors.sageMist, AppColors.blush],
  [AppColors.petal, AppColors.blushDeep, AppColors.sageMist],
  [AppColors.sageDeep, AppColors.sage, AppColors.cream],
  [AppColors.blush, AppColors.cream, AppColors.sage],
];

int _hash(String s) => s.codeUnits.fold(17, (h, c) => (h * 31 + c) & 0x7fffffff);

/// Someone without photos: a soft gradient "aura" with their initial, unique
/// per person (same seed, same aura).
class AuraPortrait extends StatelessWidget {
  const AuraPortrait({super.key, required this.seed, required this.name, this.initialSize});
  final String seed;
  final String name;

  /// Defaults to a third of the shorter side.
  final double? initialSize;

  @override
  Widget build(BuildContext context) {
    final h = _hash(seed);
    final colors = _auras[h % _auras.length];
    final angle = (h % 360) * math.pi / 180;
    return LayoutBuilder(builder: (context, box) {
      final side = box.biggest.shortestSide.isFinite ? box.biggest.shortestSide : 120.0;
      return DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment(math.cos(angle), math.sin(angle)),
            end: Alignment(-math.cos(angle), -math.sin(angle)),
            colors: colors,
          ),
        ),
        child: Stack(
          fit: StackFit.expand,
          children: [
            Align(
              alignment: Alignment(((h >> 3) % 100) / 50 - 1, ((h >> 7) % 100) / 70 - 0.9),
              child: Container(
                width: side * 0.9,
                height: side * 0.9,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: RadialGradient(colors: [Colors.white.withValues(alpha: 0.55), Colors.white.withValues(alpha: 0)]),
                ),
              ),
            ),
            if (side > 80) SparkleField(seed: h % 97, count: side > 200 ? 10 : 5, color: Colors.white, opacity: 0.7),
            Center(
              child: Text(
                name.isEmpty ? '?' : name.characters.first.toUpperCase(),
                style: TextStyle(
                  fontFamily: 'Fraunces',
                  fontWeight: FontWeight.w700,
                  fontSize: initialSize ?? side * 0.36,
                  height: 1,
                  color: AppColors.ink.withValues(alpha: 0.82),
                ),
              ),
            ),
          ],
        ),
      );
    });
  }
}

/// A round face: their photo, or their aura. Optional gradient ring
/// ("new match" / "verified" emphasis).
class PersonAvatar extends StatelessWidget {
  const PersonAvatar({
    super.key,
    required this.seed,
    required this.name,
    this.image,
    this.radius = 26,
    this.ring = false,
  });

  final String seed;
  final String name;
  final ImageProvider? image;
  final double radius;
  final bool ring;

  @override
  Widget build(BuildContext context) {
    final face = ClipOval(
      child: SizedBox.square(
        dimension: radius * 2,
        child: image == null
            ? AuraPortrait(seed: seed, name: name, initialSize: radius * 0.85)
            : Image(
                image: image!,
                fit: BoxFit.cover,
                errorBuilder: (context, error, stack) => AuraPortrait(seed: seed, name: name, initialSize: radius * 0.85),
              ),
      ),
    );
    if (!ring) return face;
    return Container(
      padding: const EdgeInsets.all(2.5),
      decoration: const BoxDecoration(
        shape: BoxShape.circle,
        gradient: SweepGradient(colors: [AppColors.rose, AppColors.petal, AppColors.sageDeep, AppColors.rose]),
      ),
      child: Container(
        padding: const EdgeInsets.all(2.5),
        decoration: BoxDecoration(shape: BoxShape.circle, color: Theme.of(context).colorScheme.surface),
        child: face,
      ),
    );
  }
}

// ------------------------------------------------------------------ layout

/// Top of a tab: a small sparkle eyebrow, a big Fraunces title, a line under it.
class ScreenHeader extends StatelessWidget {
  const ScreenHeader({super.key, required this.title, this.eyebrow, this.subtitle, this.trailing});
  final String title;
  final String? eyebrow;
  final String? subtitle;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (eyebrow != null) ...[
                Eyebrow(eyebrow!),
                const SizedBox(height: 6),
              ],
              Text(title, style: theme.textTheme.headlineLarge),
              if (subtitle != null) ...[
                const SizedBox(height: 6),
                Text(subtitle!, style: theme.textTheme.bodyMedium?.copyWith(color: scheme.onSurfaceVariant)),
              ],
            ],
          ),
        ),
        if (trailing != null) trailing!,
      ],
    );
  }
}

/// SMALL CAPS LABEL with a sparkle, for section and screen eyebrows.
class Eyebrow extends StatelessWidget {
  const Eyebrow(this.text, {super.key, this.color});
  final String text;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final c = color ?? AppColors.rose;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Sparkle(size: 11, color: c),
        const SizedBox(width: 6),
        Flexible(
          child: Text(
            text.toUpperCase(),
            style: Theme.of(context).textTheme.labelSmall?.copyWith(color: c, letterSpacing: 1.6, fontWeight: FontWeight.w700),
          ),
        ),
      ],
    );
  }
}

/// A raised paper card: warm white, hairline edge, soft ink-tinted shadow.
class SoftCard extends StatelessWidget {
  const SoftCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(Gap.lg),
    this.onTap,
    this.color,
    this.gradient,
    this.radius = Radii.card,
    this.border = true,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final VoidCallback? onTap;
  final Color? color;
  final Gradient? gradient;
  final double radius;
  final bool border;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final shape = BorderRadius.circular(radius);
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: shape,
        boxShadow: dark
            ? null
            : [
                BoxShadow(color: AppColors.shadow(0.05), blurRadius: 2, offset: const Offset(0, 1)),
                BoxShadow(color: AppColors.shadow(0.07), blurRadius: 24, offset: const Offset(0, 10)),
              ],
      ),
      child: Material(
        color: gradient == null ? (color ?? (dark ? AppColors.nightCard : AppColors.paper)) : Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: shape,
          side: border ? BorderSide(color: Theme.of(context).colorScheme.outlineVariant) : BorderSide.none,
        ),
        clipBehavior: Clip.antiAlias,
        child: Ink(
          decoration: gradient == null ? null : BoxDecoration(gradient: gradient),
          child: InkWell(onTap: onTap, child: Padding(padding: padding, child: child)),
        ),
      ),
    );
  }
}

/// Rounded label pill (tags like "📍 3 km", "Veg friendly").
class PillTag extends StatelessWidget {
  const PillTag({super.key, required this.text, this.icon, this.background, this.foreground, this.dense = false});
  final String text;
  final IconData? icon;
  final Color? background;
  final Color? foreground;
  final bool dense;

  @override
  Widget build(BuildContext context) {
    final fg = foreground ?? AppColors.ink;
    return Container(
      padding: EdgeInsets.symmetric(horizontal: dense ? 9 : 12, vertical: dense ? 4 : 6),
      decoration: BoxDecoration(color: background ?? AppColors.blush, borderRadius: BorderRadius.circular(Radii.chip)),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[Icon(icon, size: dense ? 13 : 15, color: fg), const SizedBox(width: 5)],
          Flexible(
            child: Text(
              text,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.labelMedium?.copyWith(color: fg, fontWeight: FontWeight.w600),
            ),
          ),
        ],
      ),
    );
  }
}
