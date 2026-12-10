import 'dart:async';
import 'dart:typed_data';

import '../../matches/data/demo_pairs.dart';
import '../../matches/data/demo_profiles.dart';
import '../../profile/data/demo_profile_data.dart';
import '../domain/safety_models.dart';
import '../domain/safety_repository.dart';

/// Trust & safety without Firebase. Plays the server: blocking closes the
/// match, a selfie is approved after [reviewDelay], data export is built from
/// the in-memory stores.
class DemoSafetyRepository implements SafetyRepository {
  DemoSafetyRepository({
    required this.uid,
    DemoPairs? pairs,
    this.profiles,
    this.reviewDelay = const Duration(seconds: 3),
    this.onAccountDeleted,
  }) : pairs = pairs ?? DemoPairs();

  /// The signed-in user (demo mode has one at a time).
  final String uid;
  final DemoPairs pairs;
  final DemoProfileRepository? profiles;

  /// Null: selfies stay "pending" (tests).
  final Duration? reviewDelay;

  /// Demo mode signs out after deleting.
  final Future<void> Function()? onAccountDeleted;

  final reports = <({String target, ReportReason reason, String details, Map<String, String>? context})>[];
  final _blocked = <String, BlockedPerson>{};
  final _blockedChanges = StreamController<void>.broadcast();
  var _verification = const Verification();
  final _verificationChanges = StreamController<Verification>.broadcast();
  final _notices = <SafetyNotice>[];
  final _noticeChanges = StreamController<void>.broadcast();
  TrustedContact? _contact;
  bool? consentedBirthData;
  bool partnerOnly = false;
  final uploaded = <String>{};

  String _nameOf(String other) =>
      pairs.all.where((p) => p.otherUid == other).firstOrNull?.otherName ??
      demoPeople.where((p) => p.id == other).firstOrNull?.name ??
      'Someone';

  @override
  Future<void> report(String targetUid, ReportReason reason, {String details = '', ReportContext? context, bool block = true}) async {
    if (details.length > 1000) throw const SafetyFailure('Please keep it under 1000 characters.');
    reports.add((target: targetUid, reason: reason, details: details.trim(), context: context?.toMap()));
    if (block) await this.block(targetUid);
  }

  @override
  Future<void> block(String targetUid) async {
    _blocked[targetUid] = BlockedPerson(uid: targetUid, name: _nameOf(targetUid), byMe: true);
    pairs.closeWith(targetUid);
    _blockedChanges.add(null);
  }

  @override
  Future<void> unblock(String targetUid) async {
    if (_blocked[targetUid]?.byMe != true) return;
    _blocked.remove(targetUid);
    pairs.blocked.remove(targetUid); // they can show up in the feed again; the old chat stays closed
    _blockedChanges.add(null);
  }

  @override
  Stream<List<BlockedPerson>> watchBlocked(String uid) async* {
    yield _blocked.values.toList();
    yield* _blockedChanges.stream.map((_) => _blocked.values.toList());
  }

  @override
  Stream<Verification> watchVerification(String uid) async* {
    yield _verification;
    yield* _verificationChanges.stream;
  }

  void _setVerification(Verification v) {
    _verification = v;
    _verificationChanges.add(v);
  }

  String? _requestId;
  var _n = 0;

  @override
  Future<VerificationRequest> startVerification() async {
    if (_verification.status == VerificationStatus.approved) throw const SafetyFailure("You're already verified.");
    if (_verification.status == VerificationStatus.pending && _requestId == null) {
      throw const SafetyFailure("We're already checking your selfie.");
    }
    const poses = ['Give a thumbs up 👍', 'Make a peace sign ✌️', 'Touch your nose with one finger', 'Wave at the camera 👋'];
    final id = 'req${_n++}';
    _requestId = id;
    final pose = poses[_n % poses.length];
    _setVerification(Verification(status: VerificationStatus.none, pose: pose));
    return VerificationRequest(requestId: id, pose: pose, uploadPath: 'verifications/$uid/$id.jpg');
  }

  @override
  Future<void> uploadSelfie(String uploadPath, Uint8List jpeg) async {
    if (jpeg.isEmpty) throw const SafetyFailure('That photo was empty. Please try again.');
    uploaded.add(uploadPath);
  }

  @override
  Future<void> submitVerification(String requestId) async {
    if (requestId != _requestId || !uploaded.contains('verifications/$uid/$requestId.jpg')) {
      throw const SafetyFailure('Please take the selfie first.');
    }
    _requestId = null;
    _setVerification(Verification(status: VerificationStatus.pending, pose: _verification.pose));
    final delay = reviewDelay;
    if (delay != null) Timer(delay, approve);
  }

  /// What a reviewer approving the selfie does.
  void approve() {
    _setVerification(const Verification(status: VerificationStatus.approved));
    profiles?.markVerified(uid);
    addNotice('verification', "You're verified ✓ Your badge now shows on your profile.");
  }

  void addNotice(String kind, String text) {
    _notices.insert(0, SafetyNotice(kind: kind, text: text, at: DateTime.now()));
    _noticeChanges.add(null);
  }

  @override
  Stream<List<SafetyNotice>> watchNotices(String uid) async* {
    yield List.of(_notices);
    yield* _noticeChanges.stream.map((_) => List.of(_notices));
  }

  @override
  Future<TrustedContact?> getTrustedContact(String uid) async => _contact;

  @override
  Future<void> saveTrustedContact(String uid, TrustedContact contact) async {
    if (normalisePhone(contact.phone) == null) throw const SafetyFailure('Please enter a valid phone number.');
    _contact = contact;
  }

  @override
  Future<void> saveConsents(String uid, {required bool birthData}) async {
    consentedBirthData = birthData;
  }

  @override
  Stream<bool> watchFirstDatePartnerOnly() => Stream.value(partnerOnly);

  @override
  Future<Map<String, dynamic>> exportMyData() async {
    final me = await profiles?.getProfile(uid);
    final birth = await profiles?.getBirth(uid);
    return {
      'profile': me?.toMap(),
      'birthDetails': birth?.toMap(),
      'matches': [for (final p in pairs.all) {'with': p.otherName, 'closed': p.closed}],
      'reportsYouMade': [for (final r in reports) {'reason': r.reason.code, 'details': r.details}],
      'verification': _verification.status.name,
      'note': 'Demo mode: this is what the app holds on this phone. The real export comes from the server.',
    };
  }

  @override
  Future<void> deleteBirthData() async {
    profiles?.deleteBirth(uid);
  }

  @override
  Future<void> deleteAccount(String confirm) async {
    if (confirm != 'DELETE') throw const SafetyFailure('Type DELETE to confirm.');
    profiles?.deleteUser(uid);
    await onAccountDeleted?.call();
  }
}
