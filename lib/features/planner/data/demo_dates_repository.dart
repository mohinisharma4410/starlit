import 'dart:async';

import '../../chat/data/demo_chat_repository.dart';
import '../../partners/domain/partner_models.dart';
import '../domain/date_plan.dart';
import '../domain/venue.dart';
import '../domain/venue_scoring.dart';

/// Dates without Firebase. Applies the same rules as propose_date /
/// respond_date / confirm_met, posts the same chat cards, and has your match
/// say yes after [autoAcceptDelay] (and "We met" after [autoConfirmDelay]) so
/// the full flow can be tried. [skipToAfter] stands in for waiting until the
/// date has happened.
class DemoDatesRepository implements DatesRepository {
  DemoDatesRepository({
    required this.chat,
    required this.venueById,
    required this.myUid,
    this.autoAcceptDelay = const Duration(seconds: 2),
    this.autoConfirmDelay = const Duration(seconds: 2),
  });

  final DemoChatRepository chat;
  final Future<Venue?> Function(String id) venueById;
  final String Function() myUid;
  final Duration? autoAcceptDelay;
  final Duration? autoConfirmDelay;

  /// Private after-date feedback, kept only so tests can check it was sent.
  final feedback = <String, MetFeedback>{};

  final _dates = <String, DatePlan>{};
  final _changes = StreamController<void>.broadcast();
  var _next = 0;

  List<DatePlan> _mine(String uid) =>
      _dates.values.where((d) => d.users.contains(uid)).toList()..sort((a, b) => b.slot.compareTo(a.slot));

  @override
  Stream<List<DatePlan>> watchMyDates(String uid) async* {
    yield _mine(uid);
    yield* _changes.stream.map((_) => _mine(uid));
  }

  @override
  Stream<DatePlan?> watchDate(String dateId) async* {
    yield _dates[dateId];
    yield* _changes.stream.map((_) => _dates[dateId]);
  }

  /// Demo account: a date that already exists (past or upcoming).
  void seed(DatePlan d) => _save(d);

  void _save(DatePlan d) {
    _dates[d.id] = d;
    _changes.add(null);
  }

  @override
  Future<String> propose({required String pairId, required String venueId, required DateTime slot}) async {
    final me = myUid();
    final pair = chat.pairs.byId(pairId);
    if (pair == null) throw const DateFailure('You can only plan dates with your matches.');
    if (pair.closed) throw const DateFailure('This chat has ended.');
    final venue = await venueById(venueId);
    if (venue == null) throw const DateFailure("That place isn't available any more.");
    if (!pair.dayOutUnlocked && !venue.public) {
      throw const DateFailure('First dates are only at public places. Pick a cafe or restaurant.');
    }
    final now = DateTime.now();
    if (!slotsForDay(venue, venueDay(venue, slot), now).contains(slot)) {
      throw const DateFailure("That time isn't available. Please pick another.");
    }
    if (_dates.values.any((d) => d.pairId == pairId && d.isUpcoming(now))) {
      throw const DateFailure('You already have a date in the works. Reply to it or cancel it first.');
    }
    final id = 'demo-date-${_next++}';
    _save(DatePlan(
      id: id,
      pairId: pairId,
      users: [me, pair.otherUid],
      names: {me: 'You', pair.otherUid: pair.otherName},
      venueId: venue.id,
      venueName: venue.name,
      venueArea: venue.area,
      costForTwo: venue.costForTwo,
      slot: slot,
      proposedBy: me,
      status: 'proposed',
    ));
    chat.postDateEvent(pairId, me, 'Date invite: ${venue.name}, ${formatSlot(slot)} ✨', type: 'date_invite', dateId: id);

    final delay = autoAcceptDelay;
    if (delay != null) {
      Timer(delay, () {
        final d = _dates[id];
        if (d != null && d.status == 'proposed' && d.proposedBy == me) {
          _save(d.copyWith(status: 'accepted'));
          chat.postDateEvent(pairId, pair.otherUid, 'Said yes! See you at ${d.venueName}, ${formatSlot(d.slot)} 🎉',
              type: 'date_update', dateId: id);
        }
      });
    }
    return id;
  }

  @override
  Future<void> respond(String dateId, DateAction action, {DateTime? slot}) async {
    final me = myUid();
    final d = _dates[dateId];
    if (d == null || !d.users.contains(me)) throw const DateFailure("That date isn't available.");
    final now = DateTime.now();
    final when = formatSlot(d.slot);
    switch (action) {
      case DateAction.cancel:
        if (!d.canCancel(now)) throw const DateFailure("This date can't be cancelled.");
        _save(d.copyWith(status: 'cancelled'));
        chat.postDateEvent(d.pairId, me, 'Cancelled the date at ${d.venueName} ($when)', type: 'date_update', dateId: d.id);
      case DateAction.accept || DateAction.decline || DateAction.counter:
        if (!d.canRespond(me, now)) throw const DateFailure('This invite has already been answered.');
        if (action == DateAction.accept) {
          _save(d.copyWith(status: 'accepted'));
          chat.postDateEvent(d.pairId, me, 'Said yes! See you at ${d.venueName}, $when 🎉', type: 'date_update', dateId: d.id);
        } else if (action == DateAction.decline) {
          _save(d.copyWith(status: 'declined'));
          chat.postDateEvent(d.pairId, me, "Can't make it to ${d.venueName} this time", type: 'date_update', dateId: d.id);
        } else {
          final venue = await venueById(d.venueId);
          if (slot == null || venue == null || slot == d.slot || !slotsForDay(venue, venueDay(venue, slot), now).contains(slot)) {
            throw const DateFailure("That time isn't available. Please pick another.");
          }
          _save(d.copyWith(slot: slot, proposedBy: me));
          chat.postDateEvent(d.pairId, me, 'Suggested another time: ${formatSlot(slot)}', type: 'date_update', dateId: d.id);
        }
    }
  }

  /// Demo only: move a confirmed date 3 hours into the past, as if it just happened.
  void skipToAfter(String dateId) {
    final d = _dates[dateId];
    if (d == null || d.status != 'accepted') return;
    _save(d.copyWith(slot: DateTime.now().subtract(const Duration(hours: 3))));
  }

  @override
  Future<MetResult> confirmMet(String dateId, {required bool met, MetFeedback? feedback}) async {
    final me = myUid();
    final d = _dates[dateId];
    if (d == null || !d.users.contains(me)) throw const DateFailure("That date isn't available.");
    if (d.status == 'completed') return const MetResult(status: 'completed', dayOutUnlocked: true);
    if (d.status != 'accepted') throw const DateFailure('Only confirmed dates can be checked in.');
    final now = DateTime.now();
    if (d.slot.isAfter(now)) throw const DateFailure('You can tell us once the date has started.');
    if (now.isAfter(d.slot.add(checkInWindow))) throw const DateFailure('This check-in has closed.');
    if (feedback != null && !feedback.isEmpty) this.feedback['${d.id}_$me'] = feedback;
    final result = _record(d, me, met);

    final delay = autoConfirmDelay;
    final other = d.otherUid(me);
    if (met && result.status == 'waiting' && delay != null) {
      Timer(delay, () {
        final latest = _dates[dateId];
        if (latest != null && latest.status == 'accepted' && !latest.metConfirmations.containsKey(other)) {
          _record(latest, other, true);
        }
      });
    }
    return result;
  }

  MetResult _record(DatePlan d, String uid, bool met) {
    final answers = {...d.metConfirmations, uid: met};
    if (!met) {
      _save(d.copyWith(status: 'missed', metConfirmations: answers));
      chat.postDateEvent(d.pairId, uid, "Looks like the date didn't happen this time. Plan another? ☕",
          type: 'date_update', dateId: d.id);
      return const MetResult(status: 'missed', dayOutUnlocked: false);
    }
    if (d.users.every((u) => answers[u] == true)) {
      _save(d.copyWith(status: 'completed', metConfirmations: answers));
      chat.postDateEvent(d.pairId, uid, 'You both said you met 💕 Day Out is unlocked 🗺️',
          type: 'date_update', dateId: d.id);
      chat.pairs.unlockDayOut(d.pairId, d.id);
      return const MetResult(status: 'completed', dayOutUnlocked: true);
    }
    _save(d.copyWith(metConfirmations: answers));
    return const MetResult(status: 'waiting', dayOutUnlocked: false);
  }

  // ---- Phase 8 (demo partner backend)

  /// What the backend writes to dates/{id}.tableBooking.
  void setTableBooking(String dateId, TableBooking booking) {
    final d = _dates[dateId];
    if (d != null) _save(d.copyWith(tableBooking: booking));
  }

  /// A venue QR check-in counts as both people saying "We met".
  void checkedInAtVenue(String dateId) {
    final d = _dates[dateId];
    if (d == null || d.status != 'accepted') return;
    _save(d.copyWith(status: 'completed', metConfirmations: {for (final u in d.users) u: true}));
    chat.postDateEvent(d.pairId, d.users.first, 'Checked in at the venue 💕 Day Out is unlocked 🗺️',
        type: 'date_update', dateId: d.id);
    chat.pairs.unlockDayOut(d.pairId, d.id);
  }
}
