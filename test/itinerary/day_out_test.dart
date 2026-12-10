import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:starlit/features/chat/data/demo_chat_repository.dart';
import 'package:starlit/features/itinerary/domain/day_out_progress.dart';
import 'package:starlit/features/itinerary/presentation/unlock_celebration.dart';
import 'package:starlit/features/matches/data/demo_pairs.dart';
import 'package:starlit/features/matches/domain/feed_models.dart';
import 'package:starlit/features/planner/data/demo_dates_repository.dart';
import 'package:starlit/features/planner/data/venue_repository.dart';
import 'package:starlit/features/planner/domain/date_plan.dart';
import 'package:starlit/features/planner/domain/venue_scoring.dart';

const _karan = MatchPair(id: 'demo_m5', otherUid: 'm5', otherName: 'Karan', otherPhoto: null, percent: 72, tag: null);

DatePlan _date({required String status, required DateTime slot, Map<String, bool> met = const {}}) => DatePlan(
      id: 'd1', pairId: 'demo_m5', users: const ['me', 'm5'], names: const {'m5': 'Karan'}, venueId: 'v',
      venueName: 'Bean & Bloom', venueArea: 'Indiranagar', costForTwo: 900, slot: slot, proposedBy: 'me',
      status: status, metConfirmations: met,
    );

void main() {
  final now = DateTime(2026, 12, 6, 12);

  group('check-in window (mirrors functions/planner/met.py)', () {
    test('only after an accepted date has started, for 7 days, once per person', () {
      final d = _date(status: 'accepted', slot: now.subtract(const Duration(hours: 3)));
      expect(d.needsCheckIn('me', now), isTrue);
      expect(d.needsCheckIn('me', d.slot.subtract(const Duration(minutes: 1))), isFalse, reason: 'not started');
      expect(d.needsCheckIn('me', d.slot.add(const Duration(days: 7, minutes: 1))), isFalse, reason: 'closed');
      expect(d.copyWith(status: 'proposed').needsCheckIn('me', now), isFalse);
      final answered = d.copyWith(metConfirmations: {'me': true});
      expect(answered.needsCheckIn('me', now), isFalse);
      expect(answered.waitingForOtherCheckIn('me'), isTrue);
      expect(answered.needsCheckIn('m5', now), isTrue);
    });

    test('metConfirmations are read from Firestore maps, ignoring junk', () {
      final d = DatePlan.fromMap('d1', {
        'users': ['me', 'm5'],
        'slot': now,
        'status': 'accepted',
        'metConfirmations': {'me': true, 'm5': 'yes'},
      });
      expect(d.metConfirmations, {'me': true});
    });

    test('feedback only sends what was filled in', () {
      expect(const MetFeedback().isEmpty, isTrue);
      expect(const MetFeedback(note: '   ').isEmpty, isTrue);
      expect(const MetFeedback(venueRating: 4, note: ' Lovely ').toMap(), {'venueRating': 4, 'note': 'Lovely'});
    });
  });

  group('Day Out progress', () {
    test('steps advance with the match that is furthest along', () {
      expect(dayOutProgress(const [], const [], 'me', now).stepsDone, 0);
      expect(dayOutProgress(const [_karan], const [], 'me', now).stepsDone, 1);
      final later = now.add(const Duration(days: 1));
      expect(dayOutProgress(const [_karan], [_date(status: 'proposed', slot: later)], 'me', now).stepsDone, 2);
      final p = dayOutProgress(const [_karan], [_date(status: 'accepted', slot: later)], 'me', now);
      expect((p.stepsDone, p.pair?.otherName), (3, 'Karan'));
      final past = now.subtract(const Duration(hours: 3));
      expect(dayOutProgress(const [_karan], [_date(status: 'accepted', slot: past)], 'me', now).stepsDone, 3,
          reason: 'waiting for the check-in');
      expect(dayOutProgress(const [_karan], [_date(status: 'missed', slot: past)], 'me', now).stepsDone, 1,
          reason: 'a missed date starts the path again');
      expect(dayOutProgress(const [_karan], [_date(status: 'declined', slot: later)], 'me', now).stepsDone, 1);
    });

    test('an unlocked pair means unlocked', () {
      final p = dayOutProgress([_karan.copyWith(dayOutUnlocked: true, firstDateId: 'd1')], const [], 'me', now);
      expect(p.stepsDone, 4);
    });
  });

  test('celebration only for pairs that unlock while you watch', () {
    final unlocked = _karan.copyWith(dayOutUnlocked: true);
    expect(newlyUnlocked(null, [unlocked]), isEmpty, reason: 'first load: no replay');
    expect(newlyUnlocked(const [], [unlocked]), isEmpty, reason: 'new pair, already unlocked');
    expect(newlyUnlocked([unlocked], [unlocked]), isEmpty);
    expect(newlyUnlocked(const [_karan], [unlocked]).single.id, 'demo_m5');
  });

  group('demo check-in', () {
    late DemoPairs pairs;
    late DemoChatRepository chat;
    late DemoDatesRepository dates;
    final venues = parseVenues(File(sampleVenuesAsset).readAsStringSync());
    final venue = venues.firstWhere((v) => v.closedOn.isEmpty);

    setUp(() {
      pairs = DemoPairs()..add(_karan);
      chat = DemoChatRepository(pairs, replyDelay: null);
      dates = DemoDatesRepository(
        chat: chat,
        venueById: (id) async => id == venue.id ? venue : null,
        myUid: () => 'me',
        autoAcceptDelay: const Duration(milliseconds: 10),
        autoConfirmDelay: const Duration(milliseconds: 10),
      );
    });

    Future<String> confirmedDate() async {
      final slot = bookableDays(venue, DateTime.now()).expand((d) => slotsForDay(venue, d, DateTime.now())).first;
      final id = await dates.propose(pairId: 'demo_m5', venueId: venue.id, slot: slot);
      await Future<void>.delayed(const Duration(milliseconds: 50));
      return id;
    }

    test('both say "We met" -> completed and Day Out unlocks for that pair', () async {
      final id = await confirmedDate();
      await expectLater(() => dates.confirmMet(id, met: true), throwsA(isA<DateFailure>()), reason: "hasn't happened yet");

      dates.skipToAfter(id);
      final r = await dates.confirmMet(id, met: true, feedback: const MetFeedback(venueRating: 5));
      expect(r.status, 'waiting');
      expect(dates.feedback['${id}_me']?.venueRating, 5);
      expect(pairs.byId('demo_m5')!.dayOutUnlocked, isFalse);

      await Future<void>.delayed(const Duration(milliseconds: 50));
      final d = (await dates.watchDate(id).first)!;
      expect(d.status, 'completed');
      expect(d.metConfirmations, {'me': true, 'm5': true});
      expect(pairs.byId('demo_m5')!.dayOutUnlocked, isTrue);
      expect(pairs.byId('demo_m5')!.firstDateId, id);
      expect(pairs.byId('demo_m5')!.lastMessage, contains('Day Out is unlocked'));
    });

    test('"Didn\'t happen" -> missed, nothing unlocks, and a new date can be planned', () async {
      final id = await confirmedDate();
      dates.skipToAfter(id);
      expect((await dates.confirmMet(id, met: false)).status, 'missed');
      await Future<void>.delayed(const Duration(milliseconds: 50));
      expect((await dates.watchDate(id).first)!.status, 'missed');
      expect(pairs.byId('demo_m5')!.dayOutUnlocked, isFalse);
      await expectLater(() => dates.confirmMet(id, met: true), throwsA(isA<DateFailure>()));
      await confirmedDate();
    });
  });
}
