import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';

import '../../../core/app_info.dart';
import '../domain/beta_models.dart';

class FirebaseBetaRepository implements BetaRepository {
  FirebaseBetaRepository({FirebaseFirestore? db, FirebaseFunctions? functions})
      : _db = db ?? FirebaseFirestore.instance,
        _functions = functions ?? FirebaseFunctions.instanceFor(region: 'asia-south1');

  final FirebaseFirestore _db;
  final FirebaseFunctions _functions;

  @override
  Stream<AppConfig> watchAppConfig() => _db
      .collection('config')
      .doc('app')
      .snapshots()
      .map((s) => AppConfig.fromMap(s.data()))
      .handleError((Object _) {}); // offline or not set up yet: never block the app

  @override
  Future<void> sendFeedback(FeedbackKind kind, String text, {String screen = ''}) async {
    try {
      await _functions.httpsCallable('send_feedback').call<Object?>({
        'kind': kind.code,
        'text': text.trim(),
        'screen': screen,
        'appBuild': appBuild,
        'platform': platformName,
      });
    } on FirebaseFunctionsException catch (e) {
      throw BetaFailure(e.code == 'resource-exhausted' || e.code == 'invalid-argument'
          ? (e.message ?? 'Please try again.')
          : "Couldn't send. Check your connection and try again.");
    }
  }

  @override
  Future<void> reportError(String message, String stack, {required bool fatal}) async {
    try {
      await _functions.httpsCallable('report_client_error').call<Object?>({
        'message': message,
        'stack': stack,
        'fatal': fatal,
        'appBuild': appBuild,
        'platform': platformName,
      });
    } catch (_) {
      // Reporting must never cause another error.
    }
  }
}
