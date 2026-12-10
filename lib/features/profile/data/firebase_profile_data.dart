import 'dart:typed_data';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter/widgets.dart';

import '../domain/profile_repository.dart';
import '../domain/user_profile.dart';

class FirestoreProfileRepository implements ProfileRepository {
  FirestoreProfileRepository({FirebaseFirestore? db, FirebaseFunctions? functions})
      : _db = db ?? FirebaseFirestore.instance,
        _functions = functions ?? FirebaseFunctions.instanceFor(region: 'asia-south1');

  final FirebaseFirestore _db;
  final FirebaseFunctions _functions;

  DocumentReference<Map<String, dynamic>> _user(String uid) => _db.collection('users').doc(uid);
  DocumentReference<Map<String, dynamic>> _private(String uid, String doc) =>
      _user(uid).collection('private').doc(doc);

  @override
  Stream<UserProfile?> watchProfile(String uid) => _user(uid).snapshots().map((s) {
        final data = s.data();
        return data == null ? null : UserProfile.fromMap(uid, data);
      });

  @override
  Future<UserProfile?> getProfile(String uid) async {
    final data = (await _user(uid).get()).data();
    return data == null ? null : UserProfile.fromMap(uid, data);
  }

  @override
  Future<void> saveProfile(UserProfile profile) async {
    final ref = _user(profile.uid);
    final exists = (await ref.get()).exists;
    await ref.set({
      ...profile.toMap(),
      'updatedAt': FieldValue.serverTimestamp(),
      if (!exists) 'createdAt': FieldValue.serverTimestamp(),
    }, SetOptions(merge: true));
  }

  // Birth details are encrypted on the server (Phase 9): the app never reads or
  // writes users/{uid}/private/birth directly, only through these two functions.
  @override
  Future<BirthDetails?> getBirth(String uid) async {
    try {
      final result = await _functions.httpsCallable('get_my_birth').call<Object?>();
      final data = result.data;
      final birth = data is Map<Object?, Object?> ? data['birth'] : null;
      return birth is Map<Object?, Object?> ? BirthDetails.fromMap(Map<String, dynamic>.from(birth)) : null;
    } on FirebaseFunctionsException {
      return null;
    }
  }

  @override
  Future<void> saveBirth(String uid, BirthDetails birth) async {
    try {
      await _functions.httpsCallable('save_birth').call<Object?>(birth.toMap());
    } on FirebaseFunctionsException catch (e) {
      throw KundliFailure(e.code == 'invalid-argument'
          ? (e.message ?? 'Please check your birth details.')
          : 'Could not save your birth details. Please try again.');
    }
  }

  @override
  Stream<StarsSummary?> watchStars(String uid) =>
      _private(uid, 'stars').snapshots().map((s) => StarsSummary.fromMap(s.data()));
}

class FirebaseKundliService implements KundliService {
  FirebaseKundliService({FirebaseFunctions? functions})
      : _functions = functions ?? FirebaseFunctions.instanceFor(region: 'asia-south1');

  final FirebaseFunctions _functions;

  @override
  Future<bool> calculate(BirthDetails birth) async {
    try {
      final result = await _functions.httpsCallable('calc_kundli').call<Object?>(birth.toKundliRequest());
      final data = result.data;
      if (data is Map<Object?, Object?>) return data['birthTimeApprox'] == true;
      return birth.timeUnknown;
    } on FirebaseFunctionsException catch (e) {
      throw KundliFailure(e.code == 'invalid-argument'
          ? 'Please check your birth details: ${e.message ?? ''}'
          : 'Could not reach the stars right now. Please try again.');
    }
  }
}

class FirebasePhotoStorage implements PhotoStorage {
  FirebasePhotoStorage({FirebaseStorage? storage}) : _storage = storage ?? FirebaseStorage.instance;

  final FirebaseStorage _storage;

  @override
  Future<String> upload(String uid, Uint8List bytes, {required String contentType}) async {
    final ext = contentType == 'image/png' ? 'png' : 'jpg';
    final ref = _storage.ref('users/$uid/photos/${DateTime.now().millisecondsSinceEpoch}.$ext');
    await ref.putData(bytes, SettableMetadata(contentType: contentType));
    return ref.getDownloadURL();
  }

  @override
  Future<void> delete(String url) async {
    try {
      await _storage.refFromURL(url).delete();
    } on FirebaseException {
      // Already gone; nothing to do.
    }
  }

  /// Disk-cached (Phase 10): photos load once, then come from the phone even
  /// after a restart. Stored at most 1080 px wide to keep the cache small.
  @override
  ImageProvider imageFor(String url) => CachedNetworkImageProvider(url, maxWidth: 1080);
}
