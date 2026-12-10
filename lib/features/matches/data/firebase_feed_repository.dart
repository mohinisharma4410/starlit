import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';

import '../../../core/firestore_convert.dart';
import '../../profile/domain/user_profile.dart';
import '../domain/feed_models.dart';

/// Feed and swipes go through Cloud Functions (kundli data never leaves the
/// server). Pairs are read straight from Firestore (members-only rule).
class FirebaseFeedRepository implements FeedRepository {
  FirebaseFeedRepository({FirebaseFunctions? functions, FirebaseFirestore? db})
      : _functions = functions ?? FirebaseFunctions.instanceFor(region: 'asia-south1'),
        _db = db ?? FirebaseFirestore.instance;

  final FirebaseFunctions _functions;
  final FirebaseFirestore _db;

  static FeedFailure _friendly(FirebaseFunctionsException e) => FeedFailure(switch (e.code) {
        'failed-precondition' => 'Finish your profile to see matches.',
        'not-found' => 'This profile is no longer available.',
        'permission-denied' => 'You can only respond to people in your feed.',
        'unavailable' || 'deadline-exceeded' => 'No connection. Pull down to try again.',
        _ => 'Something went wrong. Please try again.',
      });

  @override
  Future<FeedPage> loadFeed(UserProfile me, {FeedCursor? after}) async {
    try {
      final result = await _functions
          .httpsCallable('get_feed')
          .call<Object?>({'pageSize': feedPageSize, if (after != null) 'after': after.toMap()});
      return FeedPage.fromMap(result.data);
    } on FirebaseFunctionsException catch (e) {
      throw _friendly(e);
    }
  }

  @override
  Future<SwipeResult> swipe(String targetUid, {required bool like}) async {
    try {
      final result = await _functions
          .httpsCallable('swipe')
          .call<Object?>({'targetUid': targetUid, 'action': like ? 'like' : 'pass'});
      final m = asStringMap(result.data);
      return SwipeResult(matched: m['matched'] == true, pairId: m['pairId'] as String?);
    } on FirebaseFunctionsException catch (e) {
      throw _friendly(e);
    }
  }

  /// Most recent conversation first (lastMessageAt starts as the match time).
  @override
  Stream<List<MatchPair>> watchPairs(String uid) => _db
      .collection('pairs')
      .where('users', arrayContains: uid)
      .orderBy('lastMessageAt', descending: true)
      .snapshots()
      .map((s) => [for (final d in s.docs) MatchPair.fromMap(d.id, plainDoc(d.data()), uid)]);
}
