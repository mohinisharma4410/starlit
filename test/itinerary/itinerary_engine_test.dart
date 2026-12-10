import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:starlit/features/chat/data/demo_chat_repository.dart';
import 'package:starlit/features/itinerary/data/activity_repository.dart';
import 'package:starlit/features/itinerary/data/day_out_repository.dart';
import 'package:starlit/features/itinerary/domain/day_out_models.dart';
import 'package:starlit/features/itinerary/domain/itinerary_engine.dart';
import 'package:starlit/features/itinerary/domain/plan_edits.dart';
import 'package:starlit/features/matches/data/demo_pairs.dart';
import 'package:starlit/features/matches/domain/feed_models.dart';
import 'package:starlit/features/planner/data/venue_repository.dart';
import 'package:starlit/features/planner/domain/venue_scoring.dart';

final venues = parseVenues(File(sampleVenuesAsset).readAsStringSync());
final activities = parseActivities(File(sampleActivitiesAsset).readAsStringSync());
final vectors = jsonDecode(File('test/fixtures/itinerary_vectors.json').readAsStringSync()) as Map<String, dynamic>;

const asha = Taste(
  diet: 'nonveg',
  cuisines: ['italian', 'cafe_bakery'],
  budget: '1000_2500',
  vibes: ['outdoorsy', 'cosy'],
  hobbies: ['photography', 'reading'],
  lat: 12.97,
  lon: 77.64,
);
const karan = Taste(
  diet: 'veg',
  cuisines: ['south_indian', 'italian'],
  budget: '1000_2500',
  vibes: ['live_music', 'outdoorsy'],
  hobbies: ['photography', 'music'],
  lat: 12.93,
  lon: 77.58,
);
const saturday = DayOutInputs(date: '2026-12-12', start: 11 * 60, end: 21 * 60, mood: 'chill', budget: 'comfy');
final now = DateTime.parse('2026-12-07T10:00:00+05:30');

DayOutPlan planOf(List<PlanStop> stops, {DayOutInputs inputs = saturday}) => DayOutPlan(
      pairId: 'demo_m5',
      users: const ['me', 'm5'],
      names: const {'me': 'Asha', 'm5': 'Karan'},
      inputs: inputs,
      stops: stops,
      version: 1,
    );

PlanStop custom(String id, String name, {int minutes = 30}) =>
    PlanStop(id: id, kind: 'custom', name: name, minutes: minutes);

void main() {
  group('matches the Python engine (tools/itinerary/generate_fixtures.py)', () {
    test('travel times', () {
      final places = {
        for (final v in venues) v.id: (v.lat, v.lon),
        for (final a in activities) a.id: (a.lat, a.lon),
      };
      for (final raw in vectors['travel'] as List<dynamic>) {
        final c = raw as Map<String, dynamic>;
        final (la1, lo1) = places[c['from']]!;
        final (la2, lo2) = places[c['to']]!;
        expect(travelMinutes(la1, lo1, la2, lo2), c['minutes'], reason: '${c['from']} -> ${c['to']}');
      }
    });

    test('generated days, stop for stop and minute for minute', () {
      for (final raw in vectors['cases'] as List<dynamic>) {
        final c = raw as Map<String, dynamic>;
        final inputs = DayOutInputs.fromMap(c['inputs']);
        final stops = generateDay(inputs, Taste.fromMap(c['a'] as Map<String, dynamic>),
            Taste.fromMap(c['b'] as Map<String, dynamic>), venues, activities);
        final want = c['stops'] as List<dynamic>;
        final label = '${c['inputs']}';
        expect(
          [for (final s in stops) [s.refId, s.kind, s.meal, s.notBefore]],
          [
            for (final w in want)
              [(w as Map<String, dynamic>)['refId'], w['kind'], w['meal'], w['notBefore']],
          ],
          reason: label,
        );
        expect(
          [for (final t in schedule(stops, inputs.start)) [t.travel, t.start, t.end]],
          c['times'],
          reason: label,
        );
      }
    });

    test('input checks, word for word', () {
      final fixedNow = DateTime.parse(vectors['now'] as String);
      for (final raw in vectors['checks'] as List<dynamic>) {
        final c = raw as Map<String, dynamic>;
        expect(validateInputs(DayOutInputs.fromMap(c['inputs']), fixedNow), c['error'], reason: '${c['inputs']}');
      }
    });
  });

  group('schedule', () {
    test('waits for notBefore and flows on; own stops count 15 min travel', () {
      final t = schedule([
        custom('a', 'A', minutes: 60),
        custom('b', 'B').copyWith(notBefore: 13 * 60),
        custom('c', 'C', minutes: 45),
      ], 11 * 60);
      expect([for (final x in t) [x.start, x.end]], [
        [660, 720],
        [780, 810],
        [825, 870],
      ]);
      expect(t[1].wait, 780 - 735);
      expect(t[0].travel, 0);
    });

    test('table time is the next half hour', () {
      expect(slotFor(13 * 60), 13 * 60);
      expect(slotFor(13 * 60 + 1), 13 * 60 + 30);
      expect(slotFor(13 * 60 + 31), 14 * 60);
    });

    test('clock and hh:mm', () {
      expect(clock(0), '12:00 AM');
      expect(clock(13 * 60 + 5), '1:05 PM');
      expect(hhmm(9 * 60 + 30), '09:30');
      expect(parseHm('21:45'), 21 * 60 + 45);
    });
  });

  group('edits', () {
    final stops = [custom('s1', 'Brunch'), custom('s2', 'Park'), custom('s3', 'Dinner')];

    test('move, remove, add, swap and note say what changed', () {
      var r = moveStop('s3', 0)(stops);
      expect(r.stops.map((s) => s.id), ['s3', 's1', 's2']);
      expect(r.summary, 'moved Dinner earlier');
      expect(moveStop('s1', 2)(stops).summary, 'moved Brunch later');
      expect(moveStop('s1', 0)(stops).summary, '', reason: 'no change, nothing to save');

      r = removeStop('s2')(stops);
      expect(r.stops.map((s) => s.id), ['s1', 's3']);
      expect(r.summary, 'removed Park');

      r = addStop(customStop('Ice cream', 30, 'me'))(stops);
      expect(r.stops.last.name, 'Ice cream');
      expect(r.stops.last.id, 'c4');
      expect(r.summary, 'added Ice cream');

      r = setNote('s2', '  Bring a mat  ')(stops);
      expect(r.stops[1].note, 'Bring a mat');
      expect(r.summary, 'added a note to Park');
      expect(setNote('s2', 'x')(r.stops).summary, 'changed the note on Park');
      expect(setNote('s2', '')(r.stops).summary, 'removed a note from Park');

      r = swapStop('s2', custom('w', 'Lake'))(r.stops);
      expect(r.stops[1].name, 'Lake');
      expect(r.stops[1].note, 'Bring a mat', reason: 'notes stay with the slot');
      expect(r.summary, 'swapped Park for Lake');
    });

    test('edits to a stop that just disappeared fail politely', () {
      expect(() => removeStop('gone')(stops), throwsA(isA<DayOutFailure>()));
      expect(() => setNote('s1', 'x' * 201)(stops), throwsA(isA<DayOutFailure>()));
      final full = [for (var i = 0; i < maxEditStops; i++) custom('s$i', 'Stop $i')];
      expect(() => addStop(custom('x', 'One more'))(full), throwsA(isA<DayOutFailure>()));
      expect(() => customStop('   ', 30, 'me'), throwsA(isA<DayOutFailure>()));
    });

    test('new ids never clash', () {
      expect(nextStopId([custom('c2', 'x')], 'c'), 'c3');
      expect(nextStopId([custom('c2', 'x'), custom('c1', 'y')], 'c'), 'c3');
    });
  });

  group('suggestions, warnings, route', () {
    test('a generated day has no warnings; moving dinner to the morning does', () {
      final stops = generateDay(saturday, asha, karan, venues, activities);
      final hours = placeHours(venues, activities);
      expect(warningsFor(planOf(stops), hours), isEmpty);
      final dinner = stops.firstWhere((s) => s.meal == 'dinner');
      final moved = moveStop(dinner.id, 0)(stops).stops;
      final plan = planOf([for (final s in moved) s.copyWith(clearNotBefore: true)]);
      expect(warningsFor(plan, hours), isNotEmpty);
    });

    test('swap options fit the slot and skip places already in the plan', () {
      final stops = generateDay(saturday, asha, karan, venues, activities);
      final plan = planOf(stops);
      final i = stops.indexWhere((s) => s.kind == 'activity');
      final options = alternativesFor(plan, i, asha, karan, venues, activities);
      expect(options, isNotEmpty);
      final inPlan = stops.map((s) => s.refId).toSet();
      expect(options.every((o) => o.kind == 'activity' && !inPlan.contains(o.refId)), isTrue);

      final lunch = stops.indexWhere((s) => s.meal == 'lunch');
      expect(alternativesFor(plan, lunch, asha, karan, venues, activities).every((o) => o.meal == 'lunch'), isTrue);
      expect(suggestionsToAdd(plan, asha, karan, activities), isNotEmpty);
    });

    test('Google Maps route skips stops without a location', () {
      final stops = generateDay(saturday, asha, karan, venues, activities);
      final url = routeUrl([...stops, custom('c1', 'Ice cream')])!;
      expect(url.host, 'www.google.com');
      expect(url.queryParameters['origin'], '${stops.first.lat},${stops.first.lon}');
      expect(url.queryParameters['destination'], '${stops.last.lat},${stops.last.lon}');
      expect(url.queryParameters['waypoints']!.split('|'), hasLength(stops.length - 2));
      expect(routeUrl([custom('c1', 'x')]), isNull);
    });
  });

  group('demo plans', () {
    late DemoPairs pairs;
    late DemoChatRepository chat;
    late DemoDayOutRepository repo;

    setUp(() {
      pairs = DemoPairs()
        ..add(const MatchPair(
            id: 'demo_m5', otherUid: 'm5', otherName: 'Karan', otherPhoto: null, percent: 72, tag: null, dayOutUnlocked: true));
      chat = DemoChatRepository(pairs, replyDelay: null);
      repo = DemoDayOutRepository(
        chat: chat,
        myUid: () => 'me',
        myName: () => 'Asha',
        myTaste: () => asha,
        otherTaste: (_) async => karan,
        venues: () async => venues,
        activities: () async => activities,
        autoSuggestDelay: const Duration(milliseconds: 10),
        clock: () => now,
      );
    });

    test('needs the first date first', () async {
      pairs = DemoPairs()
        ..add(const MatchPair(id: 'demo_m5', otherUid: 'm5', otherName: 'Karan', otherPhoto: null, percent: 72, tag: null));
      final locked = DemoDayOutRepository(
        chat: DemoChatRepository(pairs, replyDelay: null),
        myUid: () => 'me',
        myName: () => 'Asha',
        myTaste: () => asha,
        otherTaste: (_) async => karan,
        venues: () async => venues,
        activities: () async => activities,
        clock: () => now,
      );
      await expectLater(() => locked.generate('demo_m5', saturday), throwsA(isA<DayOutFailure>()));
    });

    test('generate, Karan suggests a change, book a table, remove it again', () async {
      await expectLater(
          () => repo.generate('demo_m5', const DayOutInputs(date: '2026-12-12', start: 600, end: 700, mood: 'chill', budget: 'comfy')),
          throwsA(isA<DayOutFailure>()),
          reason: 'too short');
      await repo.generate('demo_m5', saturday);
      var plan = (await repo.watch('demo_m5').first)!;
      expect(plan.version, 1);
      expect(plan.lastChange?.kind, 'generate');

      await Future<void>.delayed(const Duration(milliseconds: 50));
      plan = (await repo.watch('demo_m5').first)!;
      expect(plan.version, 2);
      expect(plan.lastChange?.by, 'm5');
      expect(plan.stops.any((s) => s.note.contains("I've wanted to go here")), isTrue);

      final lunch = plan.stops.firstWhere((s) => s.meal == 'lunch');
      final slot = await repo.book('demo_m5', lunch.id);
      plan = (await repo.watch('demo_m5').first)!;
      expect(plan.bookingFor(lunch.id)?.slotMinute, slot);
      expect(plan.stops.firstWhere((s) => s.id == lunch.id).notBefore, slot);
      expect(pairs.byId('demo_m5')!.lastMessage, startsWith('Table booked at ${lunch.name}'));

      await repo.edit('demo_m5', removeStop(lunch.id));
      plan = (await repo.watch('demo_m5').first)!;
      expect(plan.bookings[lunch.id]?.status, 'released');
      expect(pairs.byId('demo_m5')!.lastMessage, startsWith('Released the table at ${lunch.name}'));
      expect(plan.lastChange?.summary, 'removed ${lunch.name}');
    });

    test('activities can\'t be booked', () async {
      await repo.generate('demo_m5', saturday);
      final plan = (await repo.watch('demo_m5').first)!;
      final act = plan.stops.firstWhere((s) => s.kind == 'activity');
      await expectLater(() => repo.book('demo_m5', act.id), throwsA(isA<DayOutFailure>()));
    });
  });
}
