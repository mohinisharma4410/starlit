import 'dart:typed_data';

import 'safety_models.dart';

abstract class SafetyRepository {
  /// Reports [targetUid]. Blocks them too unless [block] is false.
  Future<void> report(String targetUid, ReportReason reason, {String details = '', ReportContext? context, bool block = true});

  Future<void> block(String targetUid);
  Future<void> unblock(String targetUid);
  Stream<List<BlockedPerson>> watchBlocked(String uid);

  // Selfie verification
  Stream<Verification> watchVerification(String uid);
  Future<VerificationRequest> startVerification();
  Future<void> uploadSelfie(String uploadPath, Uint8List jpeg);
  Future<void> submitVerification(String requestId);

  /// Messages from Starlit, newest first.
  Stream<List<SafetyNotice>> watchNotices(String uid);

  // Share my date
  Future<TrustedContact?> getTrustedContact(String uid);
  Future<void> saveTrustedContact(String uid, TrustedContact contact);

  /// Recorded once at sign-up (DPDP Act consent): terms, privacy, birth data, 18+.
  Future<void> saveConsents(String uid, {required bool birthData});

  /// `config/safety.firstDatePartnerOnly`.
  Stream<bool> watchFirstDatePartnerOnly();

  // Your data (DPDP Act)
  /// Everything Starlit holds about you, as JSON-ready maps.
  Future<Map<String, dynamic>> exportMyData();

  /// Removes birth details and the kundli; you'll need to add them again to match.
  Future<void> deleteBirthData();

  /// Irreversible. [confirm] must be "DELETE".
  Future<void> deleteAccount(String confirm);
}
