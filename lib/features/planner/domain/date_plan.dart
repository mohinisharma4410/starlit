import '../../matches/domain/feed_models.dart' show asStringMap;
import '../../partners/domain/partner_models.dart';

enum DateAction { accept, decline, counter, cancel }

/// How long after a date people can still say whether they met (server: planner/met.py).
const checkInWindow = Duration(days: 7);

/// Optional, private after-date feedback. Never shown to the match.
class MetFeedback {
  const MetFeedback({this.venueRating, this.wouldGoAgain, this.note = ''});
  final int? venueRating; // 1-5
  final bool? wouldGoAgain;
  final String note;

  bool get isEmpty => venueRating == null && wouldGoAgain == null && note.trim().isEmpty;

  Map<String, Object?> toMap() => {
        if (venueRating != null) 'venueRating': venueRating,
        if (wouldGoAgain != null) 'wouldGoAgain': wouldGoAgain,
        if (note.trim().isNotEmpty) 'note': note.trim(),
      };
}

class MetResult {
  const MetResult({required this.status, required this.dayOutUnlocked});

  /// waiting | completed | missed
  final String status;
  final bool dayOutUnlocked;
}

/// dates/{id}, written only by the server (propose_date / respond_date).
class DatePlan {
  const DatePlan({
    required this.id,
    required this.pairId,
    required this.users,
    required this.names,
    required this.venueId,
    required this.venueName,
    required this.venueArea,
    required this.costForTwo,
    required this.slot,
    required this.proposedBy,
    required this.status,
    this.utcOffsetMinutes = 330,
    this.metConfirmations = const {},
    this.tableBooking,
  });

  final String id;
  final String pairId;
  final List<String> users;
  final Map<String, String> names; // uid -> first name
  final String venueId;
  final String venueName;
  final String venueArea;
  final int? costForTwo;
  final DateTime slot;
  final String proposedBy;

  /// proposed | accepted | declined | cancelled | completed (both met) | missed
  final String status;
  final int utcOffsetMinutes;

  /// uid -> "we met" answer, after the date (Phase 6).
  final Map<String, bool> metConfirmations;

  /// The table at a partner venue, if one was reserved (Phase 8; written by the backend).
  final TableBooking? tableBooking;

  bool isUpcoming(DateTime now) => slot.isAfter(now) && (status == 'proposed' || status == 'accepted');
  bool isConfirmed(DateTime now) => status == 'accepted' && slot.isAfter(now);

  String otherUid(String me) => users.firstWhere((u) => u != me, orElse: () => '');
  String otherName(String me) => names[otherUid(me)] ?? 'your match';

  /// The invitee can accept, decline or suggest another time.
  bool canRespond(String me, DateTime now) => status == 'proposed' && proposedBy != me && slot.isAfter(now);
  bool canCancel(DateTime now) => isUpcoming(now);

  /// After an accepted date has started, each person says whether they met.
  bool needsCheckIn(String me, DateTime now) =>
      status == 'accepted' &&
      !slot.isAfter(now) &&
      !now.isAfter(slot.add(checkInWindow)) &&
      !metConfirmations.containsKey(me);

  bool waitingForOtherCheckIn(String me) => status == 'accepted' && metConfirmations[me] == true;

  DatePlan copyWith({
    DateTime? slot,
    String? proposedBy,
    String? status,
    Map<String, bool>? metConfirmations,
    TableBooking? tableBooking,
  }) =>
      DatePlan(
        id: id,
        pairId: pairId,
        users: users,
        names: names,
        venueId: venueId,
        venueName: venueName,
        venueArea: venueArea,
        costForTwo: costForTwo,
        slot: slot ?? this.slot,
        proposedBy: proposedBy ?? this.proposedBy,
        status: status ?? this.status,
        utcOffsetMinutes: utcOffsetMinutes,
        metConfirmations: metConfirmations ?? this.metConfirmations,
        tableBooking: tableBooking ?? this.tableBooking,
      );

  /// [m] must already have Firestore Timestamps converted to DateTime.
  static DatePlan fromMap(String id, Map<String, dynamic> m) {
    final venue = asStringMap(m['venue']);
    final people = asStringMap(m['people']);
    final slot = m['slot'];
    return DatePlan(
      id: id,
      pairId: m['pairId'] as String? ?? '',
      users: (m['users'] is List<Object?>) ? (m['users'] as List<Object?>).whereType<String>().toList() : const [],
      names: {
        for (final e in people.entries) e.key: (asStringMap(e.value)['name'] as String?) ?? '',
      },
      venueId: m['venueId'] as String? ?? '',
      venueName: venue['name'] as String? ?? '',
      venueArea: venue['area'] as String? ?? '',
      costForTwo: (venue['costForTwo'] as num?)?.toInt(),
      slot: slot is DateTime ? slot : DateTime.fromMillisecondsSinceEpoch(0),
      proposedBy: m['proposedBy'] as String? ?? '',
      status: m['status'] as String? ?? 'proposed',
      metConfirmations: {
        for (final e in asStringMap(m['metConfirmations']).entries)
          if (e.value is bool) e.key: e.value as bool,
      },
      tableBooking: TableBooking.fromMap(m['tableBooking']),
    );
  }
}

class DateFailure implements Exception {
  const DateFailure(this.message);
  final String message;

  @override
  String toString() => message;
}

abstract class DatesRepository {
  /// All of the user's dates (newest slot first).
  Stream<List<DatePlan>> watchMyDates(String uid);

  Stream<DatePlan?> watchDate(String dateId);

  /// Returns the new date's id. Throws [DateFailure].
  Future<String> propose({required String pairId, required String venueId, required DateTime slot});

  /// [slot] is required for [DateAction.counter]. Throws [DateFailure].
  Future<void> respond(String dateId, DateAction action, {DateTime? slot});

  /// "We met" / "It didn't happen" after the date. Throws [DateFailure].
  Future<MetResult> confirmMet(String dateId, {required bool met, MetFeedback? feedback});
}
