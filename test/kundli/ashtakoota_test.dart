import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:starlit/features/kundli/domain/ashtakoota.dart';
import 'package:starlit/features/kundli/domain/match_vibe.dart';
import 'package:starlit/features/kundli/domain/moon_profile.dart';

/// Compares the Dart engine with the Python reference, value by value.
/// Regenerate the fixtures with: python tools/kundli_spike/generate_fixtures.py
void main() {
  final data = jsonDecode(File('test/fixtures/ashtakoota_vectors.json').readAsStringSync())
      as Map<String, dynamic>;
  final cases = (data['cases'] as List<dynamic>).cast<Map<String, dynamic>>();
  final longitudes = (data['fromLongitude'] as List<dynamic>).cast<Map<String, dynamic>>();

  test('MoonProfile.fromLongitude matches Python for ${longitudes.length} longitudes', () {
    for (final v in longitudes) {
      final p = MoonProfile.fromLongitude((v['longitude'] as num).toDouble());
      final at = 'longitude ${v['longitude']}';
      expect(p.rashi, v['rashi'], reason: at);
      expect(p.nakshatra, v['nakshatra'], reason: at);
      expect(p.pada, v['pada'], reason: at);
      expect(p.degreeInSign, closeTo((v['degreeInSign'] as num).toDouble(), 1e-5), reason: at);
    }
  });

  test('every koota, total, % and vibe match Python for ${cases.length} pairs', () {
    for (var i = 0; i < cases.length; i++) {
      final c = cases[i];
      final a = MoonProfile.fromJson(c['a'] as Map<String, dynamic>);
      final b = MoonProfile.fromJson(c['b'] as Map<String, dynamic>);
      final result = Ashtakoota.match(a, b, aGender: c['aGender'] as String, bGender: c['bGender'] as String);
      final expected = c['kootas'] as Map<String, dynamic>;
      for (final k in result.kootas) {
        expect(k.score, (expected[k.koota.name] as num).toDouble(), reason: 'case $i ${k.koota.name}');
      }
      expect(result.total, (c['total'] as num).toDouble(), reason: 'case $i total');

      final vibe = MatchVibe.from(result);
      expect(vibe.percent, c['percent'], reason: 'case $i percent');
      expect(vibe.tag, c['tag'], reason: 'case $i tag');
      expect(vibe.highlights, (c['highlights'] as List<dynamic>).cast<String>(), reason: 'case $i highlights');
    }
  });

  test('published Astrotalk example: Chitra groom + Shravana bride = 17.5', () {
    const span = 360 / 27;
    final groom = MoonProfile.fromLongitude(13 * span + 0.5 * span / 4);
    final bride = MoonProfile.fromLongitude(21 * span + 2.5 * span / 4);
    final r = Ashtakoota.score(groom: groom, bride: bride);
    expect(r.scoreOf(Koota.vashya), 0.5);
    expect(r.scoreOf(Koota.yoni), 1);
    expect(r.scoreOf(Koota.maitri), 4);
    expect(r.total, 17.5);
    expect(MatchVibe.from(r).percent, 49);
  });

  test('users never see astrology jargon', () {
    final r = Ashtakoota.score(groom: MoonProfile.fromLongitude(10), bride: MoonProfile.fromLongitude(200));
    final v = MatchVibe.from(r);
    final visible = [v.tag, v.line, ...v.highlights, ...v.breakdown.map((b) => b.label)].join(' ').toLowerCase();
    for (final word in ['guna', 'dosha', 'nadi', 'koota', 'manglik', '/36']) {
      expect(visible.contains(word), isFalse, reason: word);
    }
  });
}
