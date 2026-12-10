import 'ashtakoota.dart';

/// What users actually see. Never "guna", "dosha", "Nadi" or "18/36".
/// Mirrors functions/kundli_engine/vibe.py.
/// TODO(phase-2): load copy from Remote Config so it can change without a release.
const kootaFriendlyNames = {
  Koota.varna: 'Shared values',
  Koota.vashya: 'Natural pull',
  Koota.tara: 'Luck together',
  Koota.yoni: 'Physical chemistry',
  Koota.maitri: 'Mind connection',
  Koota.gana: 'Temperament match',
  Koota.bhakoot: 'Emotional bond',
  Koota.nadi: 'Long-term harmony',
};

const kootaHighlightLines = {
  Koota.varna: 'You value the same things',
  Koota.vashya: "There's a natural pull between you",
  Koota.tara: 'Luck is on your side',
  Koota.yoni: 'The chemistry is real',
  Koota.maitri: 'Your mind connection is rare',
  Koota.gana: 'Your temperaments just fit',
  Koota.bhakoot: 'Your emotional bond runs deep',
  Koota.nadi: 'Built for the long run',
};

class VibeBand {
  const VibeBand(this.minScore, this.tag, this.emoji, this.line);
  final double minScore;
  final String tag;
  final String emoji;
  final String line;
}

/// Checked top-down.
const vibeBands = [
  VibeBand(28, 'Written in the stars', '✨', 'Your energies just click.'),
  VibeBand(21, 'Beautiful vibe', '💫', 'You two balance each other out.'),
  VibeBand(18, 'Sparks with potential', '🔥', 'Worth a coffee to find out.'),
  VibeBand(0, 'Unexpected pair', '🌙', 'Opposites can attract.'),
];

class VibeBar {
  const VibeBar(this.label, this.fill);
  final String label;

  /// 0..1
  final double fill;
}

class MatchVibe {
  const MatchVibe({
    required this.percent,
    required this.band,
    required this.highlights,
    required this.breakdown,
  });

  final int percent;
  final VibeBand band;
  final List<String> highlights;
  final List<VibeBar> breakdown;

  String get tag => band.tag;
  String get emoji => band.emoji;
  String get line => band.line;

  factory MatchVibe.from(AshtakootaResult result) {
    final percent = (result.total / 36.0 * 100).round(); // half-up, same as Python
    final band = vibeBands.firstWhere((b) => result.total >= b.minScore);
    // Top 2 kootas by how full they are; the heavier koota wins ties.
    final ranked = [...result.kootas]..sort((x, y) {
        final byFill = (y.score / y.max).compareTo(x.score / x.max);
        return byFill != 0 ? byFill : y.max.compareTo(x.max);
      });
    final highlights = [
      for (final k in ranked.take(2))
        if (k.score > 0) kootaHighlightLines[k.koota]!,
    ];
    final breakdown = [
      for (final k in result.kootas) VibeBar(kootaFriendlyNames[k.koota]!, k.score / k.max),
    ];
    return MatchVibe(percent: percent, band: band, highlights: highlights, breakdown: breakdown);
  }
}
