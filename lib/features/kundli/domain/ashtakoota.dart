import 'ashtakoota_tables.dart';
import 'moon_profile.dart';

/// The eight kootas, in traditional order, with their maximum points.
enum Koota {
  varna(1),
  vashya(2),
  tara(3),
  yoni(4),
  maitri(5),
  gana(6),
  bhakoot(7),
  nadi(8);

  const Koota(this.max);
  final double max;
}

class KootaScore {
  const KootaScore(this.koota, this.score);
  final Koota koota;
  final double score;
  double get max => koota.max;
}

class AshtakootaResult {
  const AshtakootaResult({required this.total, required this.kootas});
  final double total;
  final List<KootaScore> kootas;

  double scoreOf(Koota k) => kootas.firstWhere((s) => s.koota == k).score;
}

/// Ashtakoota (Guna Milan) scoring. Pure table lookups, no astronomy.
/// Mirrors functions/kundli_engine/ashtakoota.py.
abstract final class Ashtakoota {
  /// Inclusive count from one index to another (1..n).
  static int _count(int from, int to, int n) => (to - from) % n + 1;

  static double varna(MoonProfile groom, MoonProfile bride) =>
      varnaRankByRashi[groom.rashi] >= varnaRankByRashi[bride.rashi] ? 1.0 : 0.0;

  static double vashya(MoonProfile groom, MoonProfile bride) {
    final g = vashyaGroup(groom.rashi, groom.degreeInSign);
    final b = vashyaGroup(bride.rashi, bride.degreeInSign);
    return vashyaTable[b][g];
  }

  static double tara(MoonProfile groom, MoonProfile bride) {
    var score = 0.0;
    if (!taraBadRemainders.contains(_count(bride.nakshatra, groom.nakshatra, 27) % 9)) score += 1.5;
    if (!taraBadRemainders.contains(_count(groom.nakshatra, bride.nakshatra, 27) % 9)) score += 1.5;
    return score;
  }

  static double yoni(MoonProfile groom, MoonProfile bride) =>
      yoniTable[yoniByNakshatra[groom.nakshatra]][yoniByNakshatra[bride.nakshatra]].toDouble();

  static double maitri(MoonProfile groom, MoonProfile bride) {
    final lg = rashiLord[groom.rashi];
    final lb = rashiLord[bride.rashi];
    if (lg == lb) return 5.0;
    final pair = {friendship[lg][lb], friendship[lb][lg]};
    if (pair.length == 1) {
      switch (pair.first) {
        case 'F':
          return 5.0;
        case 'N':
          return 3.0;
        default:
          return 0.0; // both enemies
      }
    }
    if (pair.contains('F') && pair.contains('N')) return 4.0;
    if (pair.contains('F') && pair.contains('E')) return 1.0;
    return 0.5; // neutral + enemy
  }

  static double gana(MoonProfile groom, MoonProfile bride) =>
      ganaTable[ganaByNakshatra[bride.nakshatra]][ganaByNakshatra[groom.nakshatra]].toDouble();

  static double bhakoot(MoonProfile groom, MoonProfile bride) =>
      bhakootBadCounts.contains(_count(bride.rashi, groom.rashi, 12)) ? 0.0 : 7.0;

  static double nadi(MoonProfile groom, MoonProfile bride) =>
      nadiByNakshatra[groom.nakshatra] == nadiByNakshatra[bride.nakshatra] ? 0.0 : 8.0;

  static double _scoreFor(Koota k, MoonProfile groom, MoonProfile bride) => switch (k) {
        Koota.varna => varna(groom, bride),
        Koota.vashya => vashya(groom, bride),
        Koota.tara => tara(groom, bride),
        Koota.yoni => yoni(groom, bride),
        Koota.maitri => maitri(groom, bride),
        Koota.gana => gana(groom, bride),
        Koota.bhakoot => bhakoot(groom, bride),
        Koota.nadi => nadi(groom, bride),
      };

  /// Traditional orientation: groom vs bride.
  static AshtakootaResult score({required MoonProfile groom, required MoonProfile bride}) {
    final kootas = [for (final k in Koota.values) KootaScore(k, _scoreFor(k, groom, bride))];
    return AshtakootaResult(total: _sum(kootas), kootas: kootas);
  }

  /// Score any pair of app users.
  ///
  /// Varna, Vashya and Gana are direction-sensitive. For a man + woman we use
  /// the traditional orientation; for every other pairing we average both
  /// orientations so neither person is arbitrarily "the groom".
  static AshtakootaResult match(MoonProfile a, MoonProfile b, {String? aGender, String? bGender}) {
    if (aGender == 'man' && bGender == 'woman') return score(groom: a, bride: b);
    if (aGender == 'woman' && bGender == 'man') return score(groom: b, bride: a);
    final r1 = score(groom: a, bride: b);
    final r2 = score(groom: b, bride: a);
    final kootas = [
      for (var i = 0; i < r1.kootas.length; i++)
        KootaScore(r1.kootas[i].koota, (r1.kootas[i].score + r2.kootas[i].score) / 2.0),
    ];
    return AshtakootaResult(total: _sum(kootas), kootas: kootas);
  }

  static double _sum(List<KootaScore> kootas) {
    var total = 0.0;
    for (final k in kootas) {
      total += k.score;
    }
    return total;
  }
}
