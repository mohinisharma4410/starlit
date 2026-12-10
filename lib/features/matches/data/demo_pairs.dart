import 'dart:async';

import '../domain/feed_models.dart';

/// Matches shared by the demo feed and demo chat (no Firebase).
/// Plays the role of the `pairs` collection + the on_message_created function.
class DemoPairs {
  final _pairs = <MatchPair>[];
  final _changes = StreamController<List<MatchPair>>.broadcast();

  List<MatchPair> get all => List.unmodifiable(_pairs);

  MatchPair? byId(String id) => _pairs.where((p) => p.id == id).firstOrNull;

  Stream<List<MatchPair>> watch() async* {
    yield all;
    yield* _changes.stream;
  }

  void _emit() => _changes.add(all);

  void add(MatchPair pair) {
    if (byId(pair.id) != null) return;
    _pairs.insert(0, pair);
    _emit();
  }

  /// Updates the summary like the server trigger does, and moves the chat to the top.
  void onMessage(String pairId, String text, String senderId, {required bool fromMe}) {
    final i = _pairs.indexWhere((p) => p.id == pairId);
    if (i < 0) return;
    final p = _pairs.removeAt(i);
    final now = DateTime.now();
    _pairs.insert(
      0,
      p.copyWith(
        lastMessage: text,
        lastSenderId: senderId,
        lastMessageAt: now,
        unread: fromMe ? p.unread : p.unread + 1,
        // Replying means they've read everything before it.
        theirReadAt: fromMe ? p.theirReadAt : now,
      ),
    );
    _emit();
  }

  /// What confirm_met does on the server when both people said "We met".
  void unlockDayOut(String pairId, String dateId) {
    final i = _pairs.indexWhere((p) => p.id == pairId);
    if (i < 0 || _pairs[i].dayOutUnlocked) return;
    _pairs[i] = _pairs[i].copyWith(dayOutUnlocked: true, firstDateId: dateId);
    _emit();
  }

  /// People blocked either way (Phase 9): never shown in the feed again.
  final blocked = <String>{};

  /// What block_user / report_user do to the match on the server.
  void closeWith(String otherUid) {
    blocked.add(otherUid);
    var changed = false;
    for (var i = 0; i < _pairs.length; i++) {
      if (_pairs[i].otherUid == otherUid && !_pairs[i].closed) {
        _pairs[i] = _pairs[i].copyWith(closed: true);
        changed = true;
      }
    }
    if (changed) _emit();
  }

  void markRead(String pairId) {
    final i = _pairs.indexWhere((p) => p.id == pairId);
    if (i < 0 || _pairs[i].unread == 0) return;
    _pairs[i] = _pairs[i].copyWith(unread: 0);
    _emit();
  }
}
