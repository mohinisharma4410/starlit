import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../../app/theme/app_colors.dart';
import '../../domain/day_out_models.dart';

/// A simple drawn map of the day: numbered stops joined in order, laid out by
/// their real positions (north up). No map tiles or API key needed; "Open in
/// Google Maps" gives the street-level route. Stops you added yourself have no
/// location and are left off.
class RouteMap extends StatelessWidget {
  const RouteMap({super.key, required this.stops});

  final List<PlanStop> stops;

  @override
  Widget build(BuildContext context) {
    final numbered = [
      for (var i = 0; i < stops.length; i++)
        if (stops[i].hasPoint) (i + 1, stops[i]),
    ];
    final scheme = Theme.of(context).colorScheme;
    return Semantics(
      label: 'Map of the day with ${numbered.length} stops',
      child: AspectRatio(
        aspectRatio: 1.1,
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: AppColors.sage.withValues(alpha: 0.25),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: scheme.outlineVariant),
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(20),
            child: CustomPaint(
              key: const Key('route-map'),
              painter: _RoutePainter(
                numbered,
                line: AppColors.rose,
                dot: AppColors.forest,
                label: Colors.white,
                text: scheme.onSurface,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _RoutePainter extends CustomPainter {
  _RoutePainter(this.points, {required this.line, required this.dot, required this.label, required this.text});

  final List<(int, PlanStop)> points;
  final Color line;
  final Color dot;
  final Color label;
  final Color text;

  @override
  void paint(Canvas canvas, Size size) {
    if (points.isEmpty) return;
    var minLat = double.infinity, maxLat = -double.infinity, minLon = double.infinity, maxLon = -double.infinity;
    for (final (_, s) in points) {
      minLat = math.min(minLat, s.lat!);
      maxLat = math.max(maxLat, s.lat!);
      minLon = math.min(minLon, s.lon!);
      maxLon = math.max(maxLon, s.lon!);
    }
    // Keep the shape true: one scale for both axes (longitude shrinks with latitude).
    final midLat = (minLat + maxLat) / 2;
    final xSpan = math.max((maxLon - minLon) * math.cos(midLat * math.pi / 180), 0.005);
    final ySpan = math.max(maxLat - minLat, 0.005);
    const pad = 36.0;
    final scale = math.min((size.width - 2 * pad) / xSpan, (size.height - 2 * pad) / ySpan);
    final cx = size.width / 2, cy = size.height / 2;
    final midLon = (minLon + maxLon) / 2;
    Offset at(PlanStop s) => Offset(
          cx + (s.lon! - midLon) * math.cos(midLat * math.pi / 180) * scale,
          cy - (s.lat! - midLat) * scale,
        );

    final path = Path();
    for (var i = 0; i < points.length; i++) {
      final o = at(points[i].$2);
      if (i == 0) {
        path.moveTo(o.dx, o.dy);
      } else {
        path.lineTo(o.dx, o.dy);
      }
    }
    canvas.drawPath(
      path,
      Paint()
        ..color = line
        ..strokeWidth = 3
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );

    for (final (n, s) in points) {
      final o = at(s);
      canvas.drawCircle(o, 14, Paint()..color = dot);
      _text(canvas, '$n', o, label, 13, FontWeight.w700);
      _text(canvas, s.name, o + const Offset(0, 24), text, 11, FontWeight.w500, maxWidth: 120);
    }
  }

  void _text(Canvas canvas, String s, Offset centre, Color color, double size, FontWeight weight, {double? maxWidth}) {
    final tp = TextPainter(
      text: TextSpan(text: s, style: TextStyle(color: color, fontSize: size, fontWeight: weight)),
      textDirection: TextDirection.ltr,
      textAlign: TextAlign.center,
      maxLines: 1,
      ellipsis: '…',
    )..layout(maxWidth: maxWidth ?? 40);
    tp.paint(canvas, centre - Offset(tp.width / 2, tp.height / 2));
  }

  @override
  bool shouldRepaint(_RoutePainter old) => old.points != points || old.line != line || old.text != text;
}
