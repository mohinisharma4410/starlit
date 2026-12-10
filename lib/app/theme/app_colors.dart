import 'package:flutter/material.dart';

/// Starlit palette: a moonlit garden.
///
/// The four brand colours are used as-is for surfaces, cards, chips and large
/// accents. Text and small interactive elements use the derived deep tones,
/// because white on #84A282 is only 2.8:1 contrast (WCAG AA needs 4.5:1).
/// "Night" tones are kept for star moments (your chart, a match), where the
/// cream turns into a sky.
abstract final class AppColors {
  // Brand palette
  static const blush = Color(0xFFF6E2E9); // cards, highlights, nav indicator
  static const cream = Color(0xFFFEFAF3); // app background
  static const sage = Color(0xFFB8CFB3); // chips, containers, progress tracks
  static const sageDeep = Color(0xFF84A282); // rings, icons, large accents

  // Derived for depth (same hues, lighter or deeper)
  static const paper = Color(0xFFFFFDF9); // raised cards on cream
  static const blushDeep = Color(0xFFEDC7D4); // selected chips, glow centres
  static const sageMist = Color(0xFFE7EFE3); // quiet sage fills
  static const petal = Color(0xFFD99AB0); // decorative rose, never for text

  // Derived for readable text and buttons
  static const forest = Color(0xFF4F6E4D); // primary buttons (white text 5.7:1)
  static const ink = Color(0xFF2E3A2D); // body text (11.5:1 on cream)
  static const inkMuted = Color(0xFF6B6F68); // secondary text (4.9:1 on cream)
  static const rose = Color(0xFF9C4D6A); // likes, hearts, romantic accents (5.5:1)
  static const line = Color(0xFFE9E3DA); // dividers, hairlines (warm)

  // Star moments: the garden at night
  static const nightSky = Color(0xFF1F2D24);
  static const nightSkyHigh = Color(0xFF34503D);

  // Dark mode
  static const night = Color(0xFF161B16);
  static const nightSurface = Color(0xFF1F261F);
  static const nightCard = Color(0xFF263026);
  static const mist = Color(0xFFE9EDE6); // text on night (13.8:1)

  /// Shadows tinted with the ink, never grey.
  static Color shadow([double a = 0.08]) => ink.withValues(alpha: a);

  static const dusk = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [blush, cream, sageMist],
    stops: [0, 0.55, 1],
  );

  static const sky = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [nightSkyHigh, nightSky],
  );

  static const like = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [Color(0xFFB25F7E), rose],
  );
}

/// Spacing and shape scale, so screens line up.
abstract final class Gap {
  static const xs = 4.0;
  static const sm = 8.0;
  static const md = 12.0;
  static const lg = 16.0;
  static const xl = 24.0;
  static const xxl = 32.0;
  static const page = 20.0; // horizontal page margin
}

abstract final class Radii {
  static const card = 28.0;
  static const tile = 20.0;
  static const field = 18.0;
  static const chip = 999.0;
}
