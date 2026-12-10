import 'dart:typed_data';

import 'package:flutter/widgets.dart';

import 'user_profile.dart';

abstract class ProfileRepository {
  /// Emits null while the user has no profile document yet.
  Stream<UserProfile?> watchProfile(String uid);
  Future<UserProfile?> getProfile(String uid);

  /// Merge-writes the client-owned fields.
  Future<void> saveProfile(UserProfile profile);

  Future<BirthDetails?> getBirth(String uid);
  Future<void> saveBirth(String uid, BirthDetails birth);

  /// Written by the server after calc_kundli. Null until then.
  Stream<StarsSummary?> watchStars(String uid);
}

/// Calls the calc_kundli Cloud Function.
abstract class KundliService {
  /// Returns whether the profile was computed with an approximate birth time.
  Future<bool> calculate(BirthDetails birth);
}

class KundliFailure implements Exception {
  const KundliFailure(this.message);
  final String message;

  @override
  String toString() => message;
}

abstract class PhotoStorage {
  /// Uploads a profile photo and returns its URL.
  Future<String> upload(String uid, Uint8List bytes, {required String contentType});

  Future<void> delete(String url);

  /// How to display a URL returned by [upload].
  ImageProvider imageFor(String url);
}
