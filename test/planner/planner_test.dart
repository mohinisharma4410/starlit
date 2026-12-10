import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:starlit/features/chat/data/demo_chat_repository.dart';
import 'package:starlit/features/matches/data/demo_pairs.dart';
import 'package:starlit/features/matches/domain/feed_models.dart';
import 'package:starlit/features/planner/data/demo_dates_repository.dart';
import 'package:starlit/features/planner/data/venue_repository.dart';
import 'package:starlit/features/planner/domain/date_plan.dart';
import 'package:starlit/features/planner/domain/venue.dart';
import 'package:starlit/features/planner/domain/venue_scoring.dart';
import 'package:starlit/features/planner/presentation/widgets/venue_card.dart';

/// Compares the Dart planner with the Python reference (functions/planner).
/// Regenerate fixtures with: python tools/planner/generate_fixtures.py
void main() {
  final venues = parseVenues(File(sampleVenuesAsset).readAsStringSync());
  final byId = {for (final v in venues) v.id: v};
  final fx = jsonDecode(File('test/fixtures/planner_vectors.json').readAsStringSync()) as Map<String, dynamic>;
  List<Map<String, dynamic>> cases(String key) => (fx[key] as List<dynamic>).cast<Map<String, dynamic>>();

  test('50 sample venues load', () {
    expect(venues, hasLength(50));
    expect(venues.every((v) => v.sample && v.city == 'Bengaluru'), isTrue);
  });

  test('venue ranking matches Python for ${cases('scoring').length} pairs', () {
    for (final (i, c) in cases('scoring').indexed) {
      final a = Taste.fromMap(c['a'] as Map<String, dynamic>);
      final b = Taste.fromMap(c['b'] as Map<String, dynamic>);
      final expected = (c['ranked'] as List<dynamic>).cast<Map<String, dynamic>>();
      final ranked = rankVenues(venues, a, b);

      expect(ranked.map((r) => r.venue.id).toSet(), expected.map((e) => e['id']).toSet(), reason: 'case $i: same venues pass the filters');
      final fits = ranked.map((r) => r.score.fit).toList();
      expect(fits, [...fits]..sort((x, y) => y.compareTo(x)), reason: 'case $i: sorted by fit');
      for (final e in expected) {
        final mine = ranked.firstWhere((r) => r.venue.id == e['id']);
        expect((mine.score.fit - (e['fit'] as num)).abs(), lessThanOrEqualTo(1), reason: 'case $i ${e['id']} fit');
        expect(mine.score.distanceKm, closeTo((e['distanceKm'] as num).toDouble(), 0.11), reason: 'case $i ${e['id']} km');
      }
    }
  });

  test('time slots match Python for ${cases('slots').length} venue/day/now combinations', () {
    for (final (i, c) in cases('slots').indexed) {
      final v = byId[c['venueId']]!;
      final now = DateTime.fromMillisecondsSinceEpoch(c['nowMs'] as int, isUtc: true);
      final parts = (c['day'] as String).split('-').map(int.parse).toList();
      final slots = slotsForDay(v, DateTime.utc(parts[0], parts[1], parts[2]), now);
      expect(slots.map((s) => s.millisecondsSinceEpoch).toList(), c['slotsMs'], reason: 'case $i ${v.id}');
    }
  });

  test('slot labels match the server text', () {
    for (final c in cases('formats')) {
      expect(formatSlot(DateTime.fromMillisecondsSinceEpoch(c['ms'] as int, isUtc: true)), c['text']);
    }
  });

  group('details', () {
    const veg = Taste(diet: 'veg', cuisines: ['south_indian'], budget: 'lt1000', vibes: ['quiet'], lat: 12.93, lon: 77.58);
    const jain = Taste(diet: 'jain', cuisines: ['south_indian'], allergies: ['nuts'], budget: 'lt1000', lat: 12.93, lon: 77.58);

    test('reasons are friendly and capped at 4', () {
      final top = rankVenues(venues, veg, jain).first;
      expect(top.reasons.length, lessThanOrEqualTo(4));
      expect(top.reasons.first, 'You both love South Indian');
      expect(top.reasons, contains('Jain options'));
    });

    test('rupees use Indian digit grouping', () {
      expect(rupees(800), '₹800');
      expect(rupees(1200), '₹1,200');
      expect(rupees(125000), '₹1,25,000');
    });

    test('preferred times of day', () {
      final evening = DateTime.utc(2026, 12, 5, 14, 0); // 7:30 PM IST
      expect(slotMatchesTimes(evening, ['evening']), isTrue);
      expect(slotMatchesTimes(evening, ['brunch']), isFalse);
      expect(slotMatchesTimes(evening, const []), isFalse);
    });
  });

  group('demo dates', () {
    late DemoPairs pairs;
    late DemoChatRepository chat;
    late DemoDatesRepository dates;
    final venue = venues.firstWhere((v) => v.closedOn.isEmpty);
    DateTime firstSlot() => bookableDays(venue, DateTime.now()).expand((d) => slotsForDay(venue, d, DateTime.now())).first;

    setUp(() {
      pairs = DemoPairs()
        ..add(const MatchPair(id: 'demo_m5', otherUid: 'm5', otherName: 'Karan', otherPhoto: null, percent: 72, tag: null));
      chat = DemoChatRepository(pairs, replyDelay: null);
      dates = DemoDatesRepository(
        chat: chat,
        venueById: (id) async => id == venue.id ? venue : null,
        myUid: () => 'me',
        autoAcceptDelay: const Duration(milliseconds: 10),
      );
    });

    test('invite -> card in chat -> they say yes', () async {
      final slot = firstSlot();
      final id = await dates.propose(pairId: 'demo_m5', venueId: venue.id, slot: slot);
      final msgs = await chat.watchMessages('demo_m5').first;
      expect(msgs.first.isDateInvite, isTrue);
      expect(msgs.first.dateId, id);
      expect(pairs.byId('demo_m5')!.lastMessage, startsWith('Date invite: ${venue.name}'));
      expect((await dates.watchDate(id).first)!.status, 'proposed');

      await Future<void>.delayed(const Duration(milliseconds: 50));
      final d = (await dates.watchDate(id).first)!;
      expect(d.status, 'accepted');
      expect(d.isConfirmed(DateTime.now()), isTrue);
      expect(pairs.byId('demo_m5')!.unread, 1, reason: "their 'yes' is a new message");
    });

    test('one plan at a time, valid times only, then cancel frees it up', () async {
      final slot = firstSlot();
      final bad = slot.add(const Duration(minutes: 10));
      await expectLater(() => dates.propose(pairId: 'demo_m5', venueId: venue.id, slot: bad), throwsA(isA<DateFailure>()));
      await expectLater(() => dates.propose(pairId: 'nope', venueId: venue.id, slot: slot), throwsA(isA<DateFailure>()));
      final id = await dates.propose(pairId: 'demo_m5', venueId: venue.id, slot: slot);
      await expectLater(() => dates.propose(pairId: 'demo_m5', venueId: venue.id, slot: slot), throwsA(isA<DateFailure>()));
      await expectLater(() => dates.respond(id, DateAction.accept), throwsA(isA<DateFailure>()), reason: "can't accept your own invite");
      await dates.respond(id, DateAction.cancel);
      expect((await dates.watchDate(id).first)!.status, 'cancelled');
      await dates.propose(pairId: 'demo_m5', venueId: venue.id, slot: slot);
    });

    test('DatePlan helpers', () {
      final d = DatePlan(
        id: 'd', pairId: 'p', users: const ['me', 'm5'], names: const {'m5': 'Karan'}, venueId: 'v', venueName: 'V',
        venueArea: 'A', costForTwo: 1000, slot: DateTime.now().add(const Duration(days: 1)), proposedBy: 'm5',
        status: 'proposed',
      );
      final now = DateTime.now();
      expect(d.canRespond('me', now), isTrue);
      expect(d.canRespond('m5', now), isFalse);
      expect(d.otherName('me'), 'Karan');
      expect(d.isUpcoming(now), isTrue);
      expect(d.copyWith(status: 'declined').isUpcoming(now), isFalse);
    });
  });

  test('Venue.fromMap tolerates missing fields', () {
    final v = Venue.fromMap('x', {'name': 'X'});
    expect(v.utcOffsetMinutes, 330);
    expect(v.closedOn, isEmpty);
  });
}
