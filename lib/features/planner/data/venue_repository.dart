import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/services.dart';

import '../domain/venue.dart';

abstract class VenueRepository {
  /// Venues in the user's city (by city name, e.g. "Bengaluru").
  Future<List<Venue>> venuesIn(String? city);

  Future<Venue?> byId(String id);
}

const sampleVenuesAsset = 'assets/data/venues_bengaluru.json';

List<Venue> parseVenues(String json) {
  final list = (jsonDecode(json) as Map<String, dynamic>)['venues'] as List<dynamic>;
  return [
    for (final raw in list)
      Venue.fromMap((raw as Map<String, dynamic>)['id'] as String, raw),
  ];
}

/// Demo mode: the bundled sample venues, whatever city the user picked.
class AssetVenueRepository implements VenueRepository {
  AssetVenueRepository({AssetBundle? bundle}) : _bundle = bundle ?? rootBundle;

  final AssetBundle _bundle;
  List<Venue>? _cache;

  Future<List<Venue>> _all() async => _cache ??= parseVenues(await _bundle.loadString(sampleVenuesAsset));

  @override
  Future<List<Venue>> venuesIn(String? city) => _all();

  @override
  Future<Venue?> byId(String id) async => (await _all()).where((v) => v.id == id).firstOrNull;
}

class FirestoreVenueRepository implements VenueRepository {
  FirestoreVenueRepository({FirebaseFirestore? db}) : _db = db ?? FirebaseFirestore.instance;

  final FirebaseFirestore _db;

  @override
  Future<List<Venue>> venuesIn(String? city) async {
    if (city == null || city.isEmpty) return const [];
    final snap = await _db.collection('venues').where('city', isEqualTo: city).get();
    return [for (final d in snap.docs) Venue.fromMap(d.id, d.data())];
  }

  @override
  Future<Venue?> byId(String id) async {
    final snap = await _db.collection('venues').doc(id).get();
    final data = snap.data();
    return data == null ? null : Venue.fromMap(snap.id, data);
  }
}
