import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';

import '../../../core/firestore_convert.dart';
import '../../matches/domain/feed_models.dart' show asStringMap;
import '../domain/date_plan.dart';

/// Writes go through Cloud Functions (they validate opening hours, membership
/// and post the chat card). Reads are live Firestore streams (members only).
class FirebaseDatesRepository implements DatesRepository {
  FirebaseDatesRepository({FirebaseFunctions? functions, FirebaseFirestore? db})
      : _functions = functions ?? FirebaseFunctions.instanceFor(region: 'asia-south1'),
        _db = db ?? FirebaseFirestore.instance;

  final FirebaseFunctions _functions;
  final FirebaseFirestore _db;

  static DateFailure _friendly(FirebaseFunctionsException e) => DateFailure(
        // The server's messages are written for people, so pass them through.
        e.message?.isNotEmpty == true && e.code != 'internal' && e.code != 'unavailable'
            ? e.message!
            : 'Something went wrong. Please try again.',
      );

  @override
  Stream<List<DatePlan>> watchMyDates(String uid) => _db
      .collection('dates')
      .where('users', arrayContains: uid)
      .orderBy('slot', descending: true)
      .limit(50)
      .snapshots()
      .map((s) => [for (final d in s.docs) DatePlan.fromMap(d.id, plainDoc(d.data()))]);

  @override
  Stream<DatePlan?> watchDate(String dateId) => _db.collection('dates').doc(dateId).snapshots().map((s) {
        final data = s.data();
        return data == null ? null : DatePlan.fromMap(s.id, plainDoc(data));
      });

  @override
  Future<String> propose({required String pairId, required String venueId, required DateTime slot}) async {
    try {
      final result = await _functions.httpsCallable('propose_date').call<Object?>({
        'pairId': pairId,
        'venueId': venueId,
        'slot': slot.millisecondsSinceEpoch,
      });
      return asStringMap(result.data)['dateId'] as String? ?? '';
    } on FirebaseFunctionsException catch (e) {
      throw _friendly(e);
    }
  }

  @override
  Future<void> respond(String dateId, DateAction action, {DateTime? slot}) async {
    try {
      await _functions.httpsCallable('respond_date').call<Object?>({
        'dateId': dateId,
        'action': action.name,
        if (slot != null) 'slot': slot.millisecondsSinceEpoch,
      });
    } on FirebaseFunctionsException catch (e) {
      throw _friendly(e);
    }
  }

  @override
  Future<MetResult> confirmMet(String dateId, {required bool met, MetFeedback? feedback}) async {
    try {
      final result = await _functions.httpsCallable('confirm_met').call<Object?>({
        'dateId': dateId,
        'met': met,
        if (feedback != null && !feedback.isEmpty) 'feedback': feedback.toMap(),
      });
      final m = asStringMap(result.data);
      return MetResult(status: m['status'] as String? ?? 'waiting', dayOutUnlocked: m['dayOutUnlocked'] == true);
    } on FirebaseFunctionsException catch (e) {
      throw _friendly(e);
    }
  }
}
