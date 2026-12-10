import 'dart:async';

import '../../matches/data/demo_pairs.dart';
import '../../safety/domain/text_check.dart';
import '../domain/chat_models.dart';

/// In-memory chat for demo mode. Your match replies after [replyDelay] so the
/// whole flow (unread badge, "Seen", ordering) can be tried without Firebase.
class DemoChatRepository implements ChatRepository {
  DemoChatRepository(this.pairs, {this.replyDelay = const Duration(seconds: 2)});

  final DemoPairs pairs;

  /// Null turns auto-replies off.
  final Duration? replyDelay;

  final _messages = <String, List<ChatMessage>>{}; // newest first
  final _changes = StreamController<String>.broadcast();
  var _next = 0;

  static const replies = [
    'Haha, I was hoping you would message first 😄',
    'Chai, always. But I can be convinced about coffee.',
    'Okay that sounds fun. This weekend?',
    'Tell me more!',
  ];

  List<ChatMessage> _list(String pairId) => List.unmodifiable(_messages[pairId] ?? const []);

  @override
  Stream<List<ChatMessage>> watchMessages(String pairId, {int limit = 100}) async* {
    yield _list(pairId).take(limit).toList();
    yield* _changes.stream.where((id) => id == pairId).map((_) => _list(pairId).take(limit).toList());
  }

  void _add(
    String pairId,
    String senderId,
    String text, {
    String type = 'text',
    String? dateId,
    bool hidden = false,
    List<String> flags = const [],
  }) {
    final msg = ChatMessage(
      id: 'demo-${_next++}',
      senderId: senderId,
      text: text,
      createdAt: DateTime.now(),
      type: type,
      dateId: dateId,
      hidden: hidden,
      flags: flags,
    );
    (_messages[pairId] ??= []).insert(0, msg);
    _changes.add(pairId);
  }

  /// Demo account: a conversation that already happened ([history] oldest
  /// first). The pair's summary shows the last message, unread if it's theirs.
  void seedHistory(String pairId, List<({String senderId, String text, DateTime at, String type, String? dateId})> history) {
    if (history.isEmpty || (_messages[pairId]?.isNotEmpty ?? false)) return;
    final list = _messages[pairId] ??= [];
    for (final m in history) {
      list.insert(
        0,
        ChatMessage(id: 'demo-${_next++}', senderId: m.senderId, text: m.text, createdAt: m.at, type: m.type, dateId: m.dateId),
      );
    }
    _changes.add(pairId);
    final last = history.last;
    final pair = pairs.byId(pairId);
    pairs.onMessage(pairId, last.text, last.senderId, fromMe: pair == null || last.senderId != pair.otherUid);
  }

  /// What the server does for date invites/updates (and Day Out bookings): a chat card + summary update.
  void postDateEvent(String pairId, String senderId, String text, {required String type, String? dateId}) {
    _add(pairId, senderId, text, type: type, dateId: dateId);
    final pair = pairs.byId(pairId);
    pairs.onMessage(pairId, text, senderId, fromMe: pair == null || senderId != pair.otherUid);
  }

  @override
  Future<void> send(String pairId, String senderId, String text) async {
    final clean = text.trim();
    if (clean.isEmpty) return;
    if (clean.length > maxMessageLength) {
      throw const ChatFailure('Messages can be up to $maxMessageLength characters.');
    }
    if (pairs.byId(pairId)?.closed ?? false) throw const ChatFailure("This chat isn't available any more.");
    // What on_message_created does on the server (Phase 9 moderation).
    final check = checkText(clean);
    if (check.action == TextAction.hide) {
      _add(pairId, senderId, clean, hidden: true, flags: check.reasons);
      return;
    }
    _add(pairId, senderId, clean, flags: check.reasons);
    pairs.onMessage(pairId, clean, senderId, fromMe: true);
    final delay = replyDelay;
    if (delay != null) Timer(delay, () => _reply(pairId));
  }

  void _reply(String pairId) {
    final pair = pairs.byId(pairId);
    if (pair == null || pair.closed) return;
    final sentByThem = (_messages[pairId] ?? const []).where((m) => m.senderId == pair.otherUid).length;
    final text = replies[sentByThem % replies.length];
    _add(pairId, pair.otherUid, text);
    pairs.onMessage(pairId, text, pair.otherUid, fromMe: false);
  }

  @override
  Future<void> markRead(String pairId, String uid) async => pairs.markRead(pairId);
}
