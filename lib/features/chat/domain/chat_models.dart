import '../../matches/domain/feed_models.dart';
import '../../profile/domain/profile_options.dart';

const maxMessageLength = 1000;

class ChatMessage {
  const ChatMessage({
    required this.id,
    required this.senderId,
    required this.text,
    required this.createdAt,
    this.type = 'text',
    this.dateId,
    this.hidden = false,
    this.flags = const [],
  });

  final String id;
  final String senderId;
  final String text;

  /// Null while a sent message is waiting for the server timestamp.
  final DateTime? createdAt;

  /// text | date_invite | date_update (the last two are written by the server)
  final String type;

  /// For date messages: the dates/{id} this message is about.
  final String? dateId;

  /// Phase 9 moderation: hidden for abuse (only the sender still sees it, greyed),
  /// or flagged with reasons like "phone" / "money" so the reader gets a safety tip.
  final bool hidden;
  final List<String> flags;

  bool get pending => createdAt == null;
  bool get isDateInvite => type == 'date_invite' && dateId != null;
  bool get isDateUpdate => type == 'date_update';

  /// [m] must already have Firestore Timestamps converted to DateTime.
  static ChatMessage fromMap(String id, Map<String, dynamic> m) {
    final at = m['createdAt'];
    return ChatMessage(
      id: id,
      senderId: m['senderId'] as String? ?? '',
      text: m['text'] as String? ?? '',
      createdAt: at is DateTime ? at : null,
      type: m['type'] as String? ?? 'text',
      dateId: m['dateId'] as String?,
      hidden: m['hidden'] == true,
      flags: [
        for (final r in (asStringMap(m['moderation'])['reasons'] as List<Object?>? ?? const <Object?>[])) '$r',
      ],
    );
  }
}

class ChatFailure implements Exception {
  const ChatFailure(this.message);
  final String message;

  @override
  String toString() => message;
}

abstract class ChatRepository {
  /// Newest first.
  Stream<List<ChatMessage>> watchMessages(String pairId, {int limit = 100});

  Future<void> send(String pairId, String senderId, String text);

  /// Resets the current user's unread count and records when they read.
  Future<void> markRead(String pairId, String uid);
}

// ------------------------------------------------------------ formatting

const _months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
const _weekdays = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];

DateTime _day(DateTime t) => DateTime(t.year, t.month, t.day);

String clockTime(DateTime t) {
  final h = t.hour % 12 == 0 ? 12 : t.hour % 12;
  return '$h:${t.minute.toString().padLeft(2, '0')} ${t.hour < 12 ? 'AM' : 'PM'}';
}

/// For the chats list: "9:41 AM", "Yesterday", "Tue", "3 Dec", "3 Dec 2025".
String listTime(DateTime t, DateTime now) {
  final days = _day(now).difference(_day(t)).inDays;
  if (days <= 0) return clockTime(t);
  if (days == 1) return 'Yesterday';
  if (days < 7) return _weekdays[t.weekday - 1];
  if (t.year == now.year) return '${t.day} ${_months[t.month - 1]}';
  return '${t.day} ${_months[t.month - 1]} ${t.year}';
}

/// Separator between days inside a chat: "Today", "Yesterday", "3 December"...
String dayLabel(DateTime t, DateTime now) {
  final days = _day(now).difference(_day(t)).inDays;
  if (days <= 0) return 'Today';
  if (days == 1) return 'Yesterday';
  return t.year == now.year ? '${t.day} ${_months[t.month - 1]}' : '${t.day} ${_months[t.month - 1]} ${t.year}';
}

bool sameDay(DateTime a, DateTime b) => a.year == b.year && a.month == b.month && a.day == b.day;

// ------------------------------------------------------------ icebreakers

/// Conversation starters from what two people share, so an empty chat
/// never feels blank. Max 3.
List<String> icebreakers(SharedInterests shared, {String? vibeTag}) {
  final out = <String>[];
  if (shared.cuisines.isNotEmpty) {
    final c = labelFor(ProfileOptions.cuisines, shared.cuisines.first);
    out.add('We both love $c. Where do you go for the best $c in town?');
  }
  if (shared.vibes.isNotEmpty) {
    final v = labelFor(ProfileOptions.vibes, shared.vibes.first).toLowerCase();
    out.add("Looks like we're both into $v dates. What's your favourite spot?");
  }
  if (shared.hobbies.isNotEmpty) {
    final h = labelFor(ProfileOptions.hobbies, shared.hobbies.first).toLowerCase();
    out.add('Okay, $h: how did you get into it?');
  }
  if (vibeTag != null && out.length < 3) out.add('"$vibeTag"… do you believe the stars? ✨');
  const fallback = [
    'Coffee or chai? This decides everything.',
    "What's the best thing you've eaten this month?",
    'Perfect Sunday: lazy brunch or early trek?',
  ];
  for (final f in fallback) {
    if (out.length >= 3) break;
    out.add(f);
  }
  return out.take(3).toList();
}
