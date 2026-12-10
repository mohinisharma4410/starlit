import 'dart:typed_data';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_storage/firebase_storage.dart';

import '../../../core/firestore_convert.dart';
import '../domain/safety_models.dart';
import '../domain/safety_repository.dart';

class FirebaseSafetyRepository implements SafetyRepository {
  FirebaseSafetyRepository({FirebaseFirestore? db, FirebaseFunctions? functions, FirebaseStorage? storage})
      : _db = db ?? FirebaseFirestore.instance,
        _functions = functions ?? FirebaseFunctions.instanceFor(region: 'asia-south1'),
        _storage = storage ?? FirebaseStorage.instance;

  final FirebaseFirestore _db;
  final FirebaseFunctions _functions;
  final FirebaseStorage _storage;

  Future<Map<String, dynamic>> _call(String name, [Map<String, Object?>? data]) async {
    try {
      final callable = _functions.httpsCallable(name, options: HttpsCallableOptions(timeout: const Duration(minutes: 5)));
      final result = await callable.call<Object?>(data);
      final out = result.data;
      return out is Map<Object?, Object?> ? Map<String, dynamic>.from(out) : <String, dynamic>{};
    } on FirebaseFunctionsException catch (e) {
      throw SafetyFailure(switch (e.code) {
        'unavailable' || 'deadline-exceeded' || 'internal' => "Couldn't reach Starlit. Check your connection and try again.",
        _ => e.message ?? 'Something went wrong. Please try again.',
      });
    }
  }

  DocumentReference<Map<String, dynamic>> _private(String uid, String doc) =>
      _db.collection('users').doc(uid).collection('private').doc(doc);

  @override
  Future<void> report(String targetUid, ReportReason reason, {String details = '', ReportContext? context, bool block = true}) =>
      _call('report_user', {
        'targetUid': targetUid,
        'reason': reason.code,
        'details': details.trim(),
        if (context != null) 'context': context.toMap(),
        'block': block,
      });

  @override
  Future<void> block(String targetUid) => _call('block_user', {'targetUid': targetUid});

  @override
  Future<void> unblock(String targetUid) => _call('unblock_user', {'targetUid': targetUid});

  @override
  Stream<List<BlockedPerson>> watchBlocked(String uid) =>
      _db.collection('blocks').doc(uid).collection('users').snapshots().map((s) => [
            for (final d in s.docs)
              BlockedPerson(
                uid: d.id,
                name: (d.data()['name'] as String?)?.trim().isNotEmpty == true ? d.data()['name'] as String : 'Someone',
                byMe: d.data()['by'] == uid,
              ),
          ]);

  @override
  Stream<Verification> watchVerification(String uid) => _db
      .collection('verifications')
      .doc(uid)
      .snapshots()
      .map((s) => Verification.fromMap(s.exists ? plainDoc(s.data()) : null));

  @override
  Future<VerificationRequest> startVerification() async {
    final r = await _call('start_verification');
    if (r['requestId'] == null) throw SafetyFailure(r['status'] == 'approved' ? "You're already verified." : 'Please try again.');
    return VerificationRequest(
      requestId: r['requestId'] as String,
      pose: r['pose'] as String? ?? '',
      uploadPath: r['uploadPath'] as String,
    );
  }

  @override
  Future<void> uploadSelfie(String uploadPath, Uint8List jpeg) async {
    try {
      await _storage.ref(uploadPath).putData(jpeg, SettableMetadata(contentType: 'image/jpeg'));
    } on FirebaseException {
      throw const SafetyFailure("Couldn't upload your selfie. Check your connection and try again.");
    }
  }

  @override
  Future<void> submitVerification(String requestId) => _call('submit_verification', {'requestId': requestId});

  @override
  Stream<List<SafetyNotice>> watchNotices(String uid) => _private(uid, 'notices').snapshots().map((s) {
        final items = (plainDoc(s.data())['items'] as List<Object?>?) ?? const <Object?>[];
        final out = [
          for (final raw in items)
            if (raw is Map<Object?, Object?>)
              SafetyNotice(
                kind: '${raw['kind'] ?? ''}',
                text: '${raw['text'] ?? ''}',
                at: raw['at'] is DateTime ? raw['at'] as DateTime : null,
              ),
        ];
        return out.reversed.toList();
      });

  @override
  Future<TrustedContact?> getTrustedContact(String uid) async {
    final d = (await _private(uid, 'safety').get()).data();
    if (d == null) return null;
    return TrustedContact(name: d['trustedName'] as String? ?? '', phone: d['trustedPhone'] as String? ?? '');
  }

  @override
  Future<void> saveTrustedContact(String uid, TrustedContact contact) => _private(uid, 'safety').set({
        'trustedName': contact.name.trim(),
        'trustedPhone': contact.phone.trim(),
        'updatedAt': FieldValue.serverTimestamp(),
      });

  @override
  Future<void> saveConsents(String uid, {required bool birthData}) => _private(uid, 'consents').set({
        'terms': termsVersion,
        'privacy': privacyVersion,
        'birthData': birthData,
        'age18': true,
        'at': FieldValue.serverTimestamp(),
      });

  @override
  Stream<bool> watchFirstDatePartnerOnly() => _db
      .collection('config')
      .doc('safety')
      .snapshots()
      .map((s) => s.data()?['firstDatePartnerOnly'] == true)
      .handleError((Object _) {});

  @override
  Future<Map<String, dynamic>> exportMyData() => _call('export_my_data');

  @override
  Future<void> deleteBirthData() => _call('delete_birth_data');

  @override
  Future<void> deleteAccount(String confirm) => _call('delete_my_account', {'confirm': confirm});
}
