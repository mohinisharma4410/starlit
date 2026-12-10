/// Trust & safety (Phase 9): reports, blocks, selfie verification, notices,
/// trusted contact, consent and the DPDP data rights.
library;

/// Mirrors functions/safety/reports.py REASONS.
enum ReportReason {
  fakeProfile('fake_profile', 'Fake profile or catfishing'),
  inappropriatePhotos('inappropriate_photos', 'Inappropriate photos'),
  harassment('harassment', 'Rude, abusive or threatening'),
  scam('scam', 'Asking for money or a scam'),
  underage('underage', 'Seems under 18'),
  dateBehaviour('date_behaviour', 'Made me feel unsafe on a date'),
  other('other', 'Something else');

  const ReportReason(this.code, this.label);
  final String code;
  final String label;
}

/// Where a report was made from, so reviewers can find the conversation.
class ReportContext {
  const ReportContext({required this.screen, this.pairId, this.messageId, this.dateId});
  final String screen; // feed | chat | date | profile
  final String? pairId;
  final String? messageId;
  final String? dateId;

  Map<String, String> toMap() => {
        'screen': screen,
        if (pairId != null) 'pairId': pairId!,
        if (messageId != null) 'messageId': messageId!,
        if (dateId != null) 'dateId': dateId!,
      };
}

class BlockedPerson {
  const BlockedPerson({required this.uid, required this.name, required this.byMe});
  final String uid;
  final String name;

  /// False when they blocked you: listed only so you know, can't be undone from your side.
  final bool byMe;
}

enum VerificationStatus { none, pending, approved, rejected }

class Verification {
  const Verification({this.status = VerificationStatus.none, this.pose, this.reason, this.retryAt});
  final VerificationStatus status;
  final String? pose;
  final String? reason;
  final DateTime? retryAt;

  static Verification fromMap(Map<String, dynamic>? m) {
    if (m == null) return const Verification();
    final status = VerificationStatus.values.where((s) => s.name == m['status']).firstOrNull ?? VerificationStatus.none;
    final reviewed = m['reviewedAt'];
    return Verification(
      status: status,
      pose: m['pose'] as String?,
      reason: m['reason'] as String?,
      retryAt: status == VerificationStatus.rejected && reviewed is DateTime ? reviewed.add(const Duration(hours: 1)) : null,
    );
  }
}

/// What start_verification hands back: the pose to copy and where to upload.
class VerificationRequest {
  const VerificationRequest({required this.requestId, required this.pose, required this.uploadPath});
  final String requestId;
  final String pose;
  final String uploadPath;
}

/// A message from Starlit (photo removed, verification result, a warning).
class SafetyNotice {
  const SafetyNotice({required this.kind, required this.text, this.at});
  final String kind;
  final String text;
  final DateTime? at;

  /// Stable enough to remember which ones were dismissed on this phone.
  String get key => '$kind|${at?.millisecondsSinceEpoch ?? text.hashCode}';
}

class TrustedContact {
  const TrustedContact({required this.name, required this.phone});
  final String name;
  final String phone;

  bool get isEmpty => phone.trim().isEmpty;
}

/// Versions of the documents the person agreed to (DPDP consent record).
const termsVersion = '2026-12';
const privacyVersion = '2026-12';

class SafetyFailure implements Exception {
  const SafetyFailure(this.message);
  final String message;

  @override
  String toString() => message;
}

/// Turns E.164-ish input into something sms:/wa.me accept. Indian numbers by default.
String? normalisePhone(String raw) {
  final digits = raw.replaceAll(RegExp(r'[^\d+]'), '');
  final bare = digits.startsWith('+') ? digits.substring(1) : digits;
  if (RegExp(r'^[6-9]\d{9}$').hasMatch(bare)) return '+91$bare';
  if (RegExp(r'^91[6-9]\d{9}$').hasMatch(bare)) return '+$bare';
  if (digits.startsWith('+') && RegExp(r'^\d{8,15}$').hasMatch(bare)) return digits;
  return null;
}

/// The "Share my date" text sent to a trusted contact.
String shareDateMessage({
  required String myName,
  required String matchName,
  required String venueName,
  required String venueArea,
  required String when,
  String? mapsUrl,
}) {
  final b = StringBuffer()
    ..writeln("Hi! I'm on a first date through Starlit. Sharing the plan so someone knows:")
    ..writeln('With: $matchName')
    ..writeln('Where: $venueName, $venueArea')
    ..writeln('When: $when');
  if (mapsUrl != null) b.writeln('Map: $mapsUrl');
  b.write("I'll text you when I'm home. – $myName");
  return b.toString();
}
