import 'dart:math' as math;

/// A person's Moon placement, computed once at signup on the server.
/// Mirrors functions/kundli_engine/ashtakoota.py `MoonProfile`.
class MoonProfile {
  const MoonProfile({
    required this.rashi,
    required this.nakshatra,
    required this.pada,
    required this.degreeInSign,
  });

  /// 0..11 (0 = Mesha / Aries).
  final int rashi;

  /// 0..26 (0 = Ashwini).
  final int nakshatra;

  /// 1..4.
  final int pada;

  /// 0..30, sidereal. Needed for the Dhanu / Makara Vashya half-sign split.
  final double degreeInSign;

  /// One pada is 1/108 of the zodiac and 9 padas make a rashi exactly, so
  /// rashi, nakshatra and pada are all derived from one integer and can never
  /// disagree at a boundary.
  factory MoonProfile.fromLongitude(double siderealMoonLongitude) {
    final lon = siderealMoonLongitude % 360.0;
    final padaIndex = math.min((lon * 108.0 / 360.0).floor(), 107);
    final rashi = padaIndex ~/ 9;
    return MoonProfile(
      rashi: rashi,
      nakshatra: padaIndex ~/ 4,
      pada: padaIndex % 4 + 1,
      degreeInSign: lon - rashi * 30.0,
    );
  }

  factory MoonProfile.fromJson(Map<String, dynamic> json) => MoonProfile(
        rashi: json['rashi'] as int,
        nakshatra: json['nakshatra'] as int,
        pada: json['pada'] as int,
        degreeInSign: (json['degreeInSign'] as num).toDouble(),
      );

  Map<String, dynamic> toJson() => {
        'rashi': rashi,
        'nakshatra': nakshatra,
        'pada': pada,
        'degreeInSign': degreeInSign,
      };
}
