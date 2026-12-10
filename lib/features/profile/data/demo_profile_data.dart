import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/widgets.dart';

import '../domain/profile_repository.dart';
import '../domain/user_profile.dart';

/// In-memory profile store used until Firebase is configured, and in tests.
class DemoProfileRepository implements ProfileRepository {
  DemoProfileRepository({UserProfile? seed, BirthDetails? seedBirth, String? seedUid}) {
    if (seed != null) _profiles[seed.uid] = seed;
    final uid = seedUid ?? seed?.uid;
    if (seedBirth != null && uid != null) _births[uid] = seedBirth;
  }

  final _profiles = <String, UserProfile>{};
  final _births = <String, BirthDetails>{};
  final _changes = StreamController<String>.broadcast();

  int saveCount = 0;

  @override
  Stream<UserProfile?> watchProfile(String uid) async* {
    yield _profiles[uid];
    yield* _changes.stream.where((changed) => changed == uid).map((_) => _profiles[uid]);
  }

  @override
  Future<UserProfile?> getProfile(String uid) async => _profiles[uid];

  @override
  Future<void> saveProfile(UserProfile profile) async {
    saveCount++;
    _profiles[profile.uid] = profile;
    _changes.add(profile.uid);
  }

  @override
  Future<BirthDetails?> getBirth(String uid) async => _births[uid];

  @override
  Future<void> saveBirth(String uid, BirthDetails birth) async {
    _births[uid] = birth;
  }

  /// What delete_birth_data does on the server (Phase 9).
  void deleteBirth(String uid) {
    _births.remove(uid);
    final p = _profiles[uid];
    if (p != null) {
      _profiles[uid] = UserProfile.fromMap(uid, {...p.toMap(), 'kundliReady': false, 'verified': p.verified});
      _changes.add(uid);
    }
  }

  /// What an approved selfie review does on the server.
  void markVerified(String uid) {
    final p = _profiles[uid];
    if (p == null) return;
    _profiles[uid] = UserProfile.fromMap(uid, {...p.toMap(), 'kundliReady': p.kundliReady, 'verified': true});
    _changes.add(uid);
  }

  /// What delete_my_account does on the server.
  void deleteUser(String uid) {
    _profiles.remove(uid);
    _births.remove(uid);
    _changes.add(uid);
  }

  /// Demo mode has no server, so there is no moon sign to show.
  @override
  Stream<StarsSummary?> watchStars(String uid) => Stream.value(null);
}

/// Pretends to call calc_kundli. Records calls so tests can assert on them.
class DemoKundliService implements KundliService {
  final calls = <BirthDetails>[];
  bool failNext = false;

  @override
  Future<bool> calculate(BirthDetails birth) async {
    if (failNext) {
      failNext = false;
      throw const KundliFailure('Could not reach the stars right now. Please try again.');
    }
    calls.add(birth);
    return birth.timeUnknown;
  }
}

/// Keeps photos in memory and serves them with MemoryImage.
class DemoPhotoStorage implements PhotoStorage {
  final _photos = <String, Uint8List>{};
  var _next = 0;

  @override
  Future<String> upload(String uid, Uint8List bytes, {required String contentType}) async {
    final url = 'memory://$uid/${_next++}';
    _photos[url] = bytes;
    return url;
  }

  @override
  Future<void> delete(String url) async {
    _photos.remove(url);
  }

  @override
  ImageProvider imageFor(String url) {
    final bytes = _photos[url];
    if (bytes != null) return MemoryImage(bytes);
    return NetworkImage(url);
  }
}
