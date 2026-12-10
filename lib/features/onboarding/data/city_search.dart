import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../profile/domain/user_profile.dart';

/// One row of assets/data/cities.json (GeoNames, CC BY 4.0).
/// Built by tools/data/build_cities.py.
class CityEntry {
  CityEntry(this.place, this.population, [List<String> aliases = const []])
      : keys = [_fold(place.name), for (final a in aliases) _fold(a)];

  final Place place;
  final int population;

  /// Lower-case ASCII name first, then old names (Bangalore, Bombay...).
  final List<String> keys;
}

const citiesAsset = 'assets/data/cities.json';
const citiesAttribution = 'City data © GeoNames (geonames.org), CC BY 4.0';

CityEntry _row(List<dynamic> r) => CityEntry(
      Place(
        name: r[0] as String,
        region: r[1] as String,
        countryCode: r[2] as String,
        lat: (r[3] as num).toDouble(),
        lon: (r[4] as num).toDouble(),
        tz: r[5] as String,
      ),
      (r[6] as num).toInt(),
      r.length > 7 ? (r[7] as List<dynamic>).cast<String>() : const [],
    );

List<CityEntry> parseCities(String json) {
  final rows = (jsonDecode(json) as Map<String, dynamic>)['cities'] as List<dynamic>;
  return [for (final r in rows) _row(r as List<dynamic>)];
}

String _fold(String s) => s.toLowerCase().replaceAll(RegExp(r'[^a-z0-9 ]'), '').trim();

int? _matchRank(CityEntry c, String q) {
  int? best;
  for (final k in c.keys) {
    final int? r;
    if (k.startsWith(q)) {
      r = 0;
    } else if (k.contains(' $q')) {
      r = 1;
    } else if (q.length >= 3 && k.contains(q)) {
      r = 2;
    } else {
      r = null;
    }
    if (r != null && (best == null || r < best)) best = r;
  }
  return best;
}

/// Ranks: name starts with the query > a word starts with it > contains it.
/// India comes before the rest of the world, then bigger places first.
/// "kalka, him" also filters by state/country.
List<Place> searchCities(List<CityEntry> all, String query, {int limit = 20}) {
  final parts = query.split(',');
  final q = _fold(parts.first);
  final regionQ = parts.length > 1 ? _fold(parts.sublist(1).join(' ')) : '';
  if (q.isEmpty) return const [];

  final scored = <(int, CityEntry)>[];
  for (final c in all) {
    final rank = _matchRank(c, q);
    if (rank == null) continue;
    if (regionQ.isNotEmpty && !_fold(c.place.region).startsWith(regionQ)) continue;
    scored.add((rank * 2 + (c.place.countryCode == 'IN' ? 0 : 1), c));
  }
  scored.sort((a, b) {
    final byRank = a.$1.compareTo(b.$1);
    return byRank != 0 ? byRank : b.$2.population.compareTo(a.$2.population);
  });
  return [for (final s in scored.take(limit)) s.$2.place];
}

final citiesProvider = FutureProvider<List<CityEntry>>((ref) async {
  final json = await rootBundle.loadString(citiesAsset);
  return compute(parseCities, json);
});
