import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';

import '../../../core/firestore_convert.dart';
import '../../chat/data/demo_chat_repository.dart';
import '../../matches/domain/feed_models.dart' show asStringMap;
import '../../planner/domain/venue.dart';
import '../../planner/domain/venue_scoring.dart';
import '../domain/day_out_models.dart';
import '../domain/itinerary_engine.dart';
import '../domain/plan_edits.dart';

abstract class DayOutRepository {
  /// The pair's plan, live. null until someone makes one.
  Stream<DayOutPlan?> watch(String pairId);

  /// Make (or remake) the plan. Throws [DayOutFailure].
  Future<void> generate(String pairId, DayOutInputs inputs);

  /// Apply [edit] to the latest stops (in a transaction). Throws [DayOutFailure].
  Future<void> edit(String pairId, PlanEdit edit);

  /// Book the table for a meal stop; returns the booked time (minutes). Throws [DayOutFailure].
  Future<int> book(String pairId, String stopId);
}

/// generate/book go through Cloud Functions; edits are direct Firestore
/// transactions (the security rules only let members change the stops).
class FirebaseDayOutRepository implements DayOutRepository {
  FirebaseDayOutRepository({required this.myUid, FirebaseFunctions? functions, FirebaseFirestore? db})
      : _functions = functions ?? FirebaseFunctions.instanceFor(region: 'asia-south1'),
        _db = db ?? FirebaseFirestore.instance;

  final String Function() myUid;
  final FirebaseFunctions _functions;
  final FirebaseFirestore _db;

  static DayOutFailure _friendly(FirebaseFunctionsException e) => DayOutFailure(
        e.message?.isNotEmpty == true && e.code != 'internal' && e.code != 'unavailable'
            ? e.message!
            : 'Something went wrong. Please try again.',
      );

  DocumentReference<Map<String, dynamic>> _ref(String pairId) => _db.collection('dayOuts').doc(pairId);

  @override
  Stream<DayOutPlan?> watch(String pairId) => _ref(pairId).snapshots().map((s) {
        final data = s.data();
        return data == null ? null : DayOutPlan.fromMap(pairId, plainDoc(data));
      });

  @override
  Future<void> generate(String pairId, DayOutInputs inputs) async {
    try {
      await _functions.httpsCallable('generate_day_out').call<Object?>({'pairId': pairId, 'inputs': inputs.toMap()});
    } on FirebaseFunctionsException catch (e) {
      throw _friendly(e);
    }
  }

  @override
  Future<void> edit(String pairId, PlanEdit edit) async {
    final uid = myUid();
    try {
      await _db.runTransaction((tx) async {
        final snap = await tx.get(_ref(pairId));
        final data = snap.data();
        if (data == null) throw const DayOutFailure('That plan isn\'t available any more.');
        final plan = DayOutPlan.fromMap(pairId, plainDoc(data));
        final result = edit(plan.stops);
        if (result.summary.isEmpty) return;
        if (result.stops.length > maxEditStops) throw const DayOutFailure('That\'s a full day already.');
        final summary = result.summary.length > 120 ? '${result.summary.substring(0, 117)}...' : result.summary;
        tx.update(_ref(pairId), {
          'stops': [for (final s in result.stops) s.toMap()],
          'version': plan.version + 1,
          'updatedBy': uid,
          'updatedAt': FieldValue.serverTimestamp(),
          'lastChange': {'by': uid, 'kind': 'edit', 'summary': summary, 'at': FieldValue.serverTimestamp()},
        });
      });
    } on FirebaseException {
      throw const DayOutFailure('Couldn\'t save that change. Check your connection and try again.');
    }
  }

  @override
  Future<int> book(String pairId, String stopId) async {
    try {
      final result =
          await _functions.httpsCallable('book_day_out_stop').call<Object?>({'pairId': pairId, 'stopId': stopId});
      return (asStringMap(result.data)['slotMinute'] as num?)?.toInt() ?? 0;
    } on FirebaseFunctionsException catch (e) {
      throw _friendly(e);
    }
  }
}

/// Day Out without Firebase: same rules as generate_day_out / book_day_out_stop,
/// built with the Dart engine. After you make a plan, your match "suggests a
/// change" (adds a note) after [autoSuggestDelay], so shared editing can be tried.
class DemoDayOutRepository implements DayOutRepository {
  DemoDayOutRepository({
    required this.chat,
    required this.myUid,
    required this.myName,
    required this.myTaste,
    required this.otherTaste,
    required this.venues,
    required this.activities,
    this.autoSuggestDelay = const Duration(seconds: 3),
    DateTime Function()? clock,
  }) : _clock = clock ?? DateTime.now;

  final DemoChatRepository chat;
  final String Function() myUid;
  final String Function() myName;
  final Taste Function() myTaste;
  final Future<Taste> Function(String uid) otherTaste;
  final Future<List<Venue>> Function() venues;
  final Future<List<Activity>> Function() activities;
  final Duration? autoSuggestDelay;
  final DateTime Function() _clock;

  final _plans = <String, DayOutPlan>{};
  final _changes = StreamController<String>.broadcast();

  void _save(DayOutPlan plan) {
    _plans[plan.pairId] = plan;
    _changes.add(plan.pairId);
  }

  @override
  Stream<DayOutPlan?> watch(String pairId) async* {
    yield _plans[pairId];
    yield* _changes.stream.where((id) => id == pairId).map((_) => _plans[pairId]);
  }

  @override
  Future<void> generate(String pairId, DayOutInputs inputs) async {
    final me = myUid();
    final pair = chat.pairs.byId(pairId);
    if (pair == null) throw const DayOutFailure('You can only plan a Day Out with your matches.');
    if (!pair.dayOutUnlocked) throw const DayOutFailure('Day Out unlocks after your first date.');
    final problem = validateInputs(inputs, _clock());
    if (problem != null) throw DayOutFailure(problem);

    final stops = generateDay(inputs, myTaste(), await otherTaste(pair.otherUid), await venues(), await activities());
    if (stops.isEmpty) {
      throw const DayOutFailure("We couldn't fit anything into that day. Try a longer day or a bigger budget.");
    }
    final existing = _plans[pairId];
    if (existing != null && existing.bookings.values.any((b) => b.isConfirmed)) {
      chat.postDateEvent(pairId, me, 'New Day Out plan. The earlier table booking was released.', type: 'date_update');
    }
    final version = (existing?.version ?? 0) + 1;
    _save(DayOutPlan(
      pairId: pairId,
      users: [me, pair.otherUid],
      names: {me: myName(), pair.otherUid: pair.otherName},
      inputs: inputs,
      stops: stops,
      version: version,
      lastChange: PlanChange(by: me, kind: 'generate', summary: existing == null ? 'planned your Day Out' : 'made a new plan'),
    ));

    final delay = autoSuggestDelay;
    if (delay != null) {
      Timer(delay, () {
        final latest = _plans[pairId];
        if (latest == null || latest.version != version) return;
        final target = latest.stops.where((s) => s.kind == 'activity').firstOrNull ?? latest.stops.first;
        _apply(latest, setNote(target.id, "Ooh, I've wanted to go here! 😍"), pair.otherUid);
      });
    }
  }

  /// Demo account: a plan your match already made, with explicit tastes
  /// (no one is signed in yet when the demo account is set up).
  Future<void> seedPlan({
    required String pairId,
    required DayOutInputs inputs,
    required String me,
    required String myName,
    required Taste myTaste,
    required String other,
    required String otherName,
    required Taste otherTaste,
  }) async {
    if (_plans.containsKey(pairId)) return;
    final stops = generateDay(inputs, myTaste, otherTaste, await venues(), await activities());
    if (stops.isEmpty) return;
    _save(DayOutPlan(
      pairId: pairId,
      users: [me, other],
      names: {me: myName, other: otherName},
      inputs: inputs,
      stops: stops,
      version: 1,
      lastChange: PlanChange(by: other, kind: 'generate', summary: 'planned your Day Out'),
    ));
  }

  void _apply(DayOutPlan plan, PlanEdit edit, String by) {
    final result = edit(plan.stops);
    if (result.summary.isEmpty) return;
    if (result.stops.length > maxEditStops) throw const DayOutFailure('That\'s a full day already.');
    // What the server trigger does: release tables for stops that are gone.
    final ids = {for (final s in result.stops) s.id};
    final bookings = {...plan.bookings};
    for (final e in plan.bookings.entries) {
      if (e.value.isConfirmed && !ids.contains(e.key)) {
        bookings[e.key] = StopBooking(status: 'released', slotMinute: e.value.slotMinute, venueName: e.value.venueName);
        chat.postDateEvent(plan.pairId, by, "Released the table at ${e.value.venueName} (it's no longer in the plan).",
            type: 'date_update');
      }
    }
    _save(plan.copyWith(
      stops: result.stops,
      bookings: bookings,
      version: plan.version + 1,
      lastChange: PlanChange(by: by, kind: 'edit', summary: result.summary),
    ));
  }

  @override
  Future<void> edit(String pairId, PlanEdit edit) async {
    final plan = _plans[pairId];
    if (plan == null) throw const DayOutFailure('That plan isn\'t available any more.');
    _apply(plan, edit, myUid());
  }

  @override
  Future<int> book(String pairId, String stopId) async {
    final me = myUid();
    final plan = _plans[pairId];
    if (plan == null || !plan.users.contains(me)) throw const DayOutFailure('That plan isn\'t available.');
    final index = plan.stops.indexWhere((s) => s.id == stopId);
    if (index < 0) throw const DayOutFailure('That stop isn\'t in the plan any more.');
    final stop = plan.stops[index];
    if (!stop.isFood || stop.refId == null) throw const DayOutFailure('Only places to eat can be booked.');
    final venue = (await venues()).where((v) => v.id == stop.refId).firstOrNull;
    if (venue == null) throw const DayOutFailure('That place isn\'t available any more.');

    final slot = slotFor(schedule(plan.stops, plan.inputs.start)[index].start);
    final current = plan.bookingFor(stopId);
    if (current != null && current.slotMinute == slot) return slot;
    final instant = localInstant(plan.inputs.date, slot, utcOffsetMinutes: venue.utcOffsetMinutes);
    if (!slotsForDay(venue, venueDay(venue, instant), _clock()).contains(instant)) {
      throw DayOutFailure("${venue.name} can't take a booking then. Try moving it to another time.");
    }
    final stops = [...plan.stops]..[index] = stop.copyWith(notBefore: slot);
    _save(plan.copyWith(
      stops: stops,
      bookings: {
        ...plan.bookings,
        stopId: StopBooking(status: 'confirmed', slotMinute: slot, venueName: venue.name, by: me),
      },
      version: plan.version + 1,
      lastChange: PlanChange(by: me, kind: 'book', summary: 'booked a table at ${venue.name}'),
    ));
    chat.postDateEvent(
      pairId,
      me,
      'Table booked at ${venue.name} for our Day Out: ${formatSlot(instant, utcOffsetMinutes: venue.utcOffsetMinutes)} 🍽️',
      type: 'date_update',
    );
    return slot;
  }
}
