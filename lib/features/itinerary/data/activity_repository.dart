import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/services.dart';

import '../domain/day_out_models.dart';

abstract class ActivityRepository {
  /// Things to do in the user's city (by city name, e.g. "Bengaluru").
  Future<List<Activity>> activitiesIn(String? city);
}

const sampleActivitiesAsset = 'assets/data/activities_bengaluru.json';

List<Activity> parseActivities(String json) {
  final list = (jsonDecode(json) as Map<String, dynamic>)['activities'] as List<dynamic>;
  return [for (final raw in list) Activity.fromMap((raw as Map<String, dynamic>)['id'] as String, raw)];
}

/// Demo mode: the bundled samples, whatever city the user picked.
class AssetActivityRepository implements ActivityRepository {
  AssetActivityRepository({AssetBundle? bundle}) : _bundle = bundle ?? rootBundle;

  final AssetBundle _bundle;
  List<Activity>? _cache;

  @override
  Future<List<Activity>> activitiesIn(String? city) async =>
      _cache ??= parseActivities(await _bundle.loadString(sampleActivitiesAsset));
}

class FirestoreActivityRepository implements ActivityRepository {
  FirestoreActivityRepository({FirebaseFirestore? db}) : _db = db ?? FirebaseFirestore.instance;

  final FirebaseFirestore _db;

  @override
  Future<List<Activity>> activitiesIn(String? city) async {
    if (city == null || city.isEmpty) return const [];
    final snap = await _db.collection('activities').where('city', isEqualTo: city).get();
    return [for (final d in snap.docs) Activity.fromMap(d.id, d.data())];
  }
}
