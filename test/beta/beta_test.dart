import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:starlit/core/app_info.dart';
import 'package:starlit/core/error_reporter.dart';
import 'package:starlit/features/beta/data/demo_beta_repository.dart';
import 'package:starlit/features/beta/domain/beta_models.dart';
import 'package:starlit/features/matches/data/demo_feed_repository.dart';
import 'package:starlit/features/matches/domain/feed_models.dart';
import 'package:starlit/features/profile/domain/user_profile.dart';
import 'package:starlit/shared/widgets/match_ring.dart';

const _man = UserProfile(uid: 'me', name: 'Arjun', gender: 'man', interestedIn: ['women']);

void main() {
  test('app_info matches pubspec version', () {
    final line = File('pubspec.yaml').readAsLinesSync().firstWhere((l) => l.startsWith('version:'));
    expect(line.trim(), 'version: $appVersion+$appBuild', reason: 'bump lib/core/app_info.dart with pubspec.yaml');
  });

  test('version gate', () {
    const c = AppConfig(minBuild: 8, latestBuild: 12);
    expect(updateStatus(c, 7), UpdateStatus.required);
    expect(updateStatus(c, 10), UpdateStatus.available);
    expect(updateStatus(c, 12), UpdateStatus.current);
    expect(updateStatus(const AppConfig(), appBuild), UpdateStatus.current, reason: 'no config: never blocks');
    final read = AppConfig.fromMap(const {'minBuild': 9, 'androidUrl': 'https://a', 'iosUrl': 'https://i'});
    expect(read.storeUrl('android'), 'https://a');
    expect(read.storeUrl('ios'), 'https://i');
  });

  test('error reporter: once per error, capped per run', () async {
    final sent = <String>[];
    final r = ErrorReporter((m, s, {required fatal}) async => sent.add(m), maxPerRun: 3);
    final st = StackTrace.current;
    expect(r.record(StateError('a'), st), isTrue);
    expect(r.record(StateError('a'), st), isFalse, reason: 'same error again');
    r.record(StateError('b'), st);
    r.record(StateError('c'), st);
    expect(r.record(StateError('d'), st), isFalse, reason: 'cap reached');
    await Future<void>.delayed(Duration.zero);
    expect(sent, ['Bad state: a', 'Bad state: b', 'Bad state: c']);
  });

  test('demo feedback', () async {
    final repo = DemoBetaRepository();
    await repo.sendFeedback(FeedbackKind.idea, '  Dark mode for the map  ', screen: 'day_out');
    expect(repo.feedback.single.text, 'Dark mode for the map');
    await expectLater(repo.sendFeedback(FeedbackKind.bug, '   '), throwsA(isA<BetaFailure>()));
  });

  group('feed paging (same rules as get_feed)', () {
    test('pages by cursor, every card once, in order', () async {
      final repo = DemoFeedRepository();
      final whole = (await repo.loadFeed(_man, pageSize: 100)).candidates.map((c) => c.uid).toList();
      expect(whole.length, greaterThan(4));

      final seen = <String>[];
      FeedCursor? after;
      do {
        final page = await repo.loadFeed(_man, after: after, pageSize: 3);
        seen.addAll(page.candidates.map((c) => c.uid));
        after = page.next;
      } while (after != null);
      expect(seen, whole);
    });

    test('append skips duplicates and carries the next cursor', () {
      FeedCandidate c(String uid, int p) => FeedCandidate.fromMap({'uid': uid, 'percent': p, 'distanceKm': 2});
      final a = FeedPage(status: 'ok', candidates: [c('x', 90), c('y', 80)], next: FeedCursor.of(c('y', 80)));
      final b = FeedPage(status: 'ok', candidates: [c('y', 80), c('z', 70)]);
      final both = a.append(b);
      expect(both.candidates.map((x) => x.uid), ['x', 'y', 'z']);
      expect(both.hasMore, isFalse);
      expect(FeedCursor.of(c('y', 80)).precedes(c('z', 70)), isTrue);
      expect(FeedCursor.of(c('y', 80)).precedes(c('x', 90)), isFalse);
      expect(FeedCursor.fromMap(const {'percent': 80, 'distanceKm': 2, 'uid': 'y'})!.toMap(),
          {'percent': 80, 'distanceKm': 2, 'uid': 'y'});
    });
  });

  testWidgets('match ring counts up, or appears at once with reduced motion', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: Center(child: MatchRing(percent: 80))));
    expect(find.text('0%'), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('80%'), findsNothing);
    await tester.pumpAndSettle();
    expect(find.text('80%'), findsOneWidget);

    await tester.pumpWidget(const MaterialApp(
      home: MediaQuery(data: MediaQueryData(disableAnimations: true), child: Center(child: MatchRing(percent: 64))),
    ));
    expect(find.text('64%'), findsOneWidget);
  });
}
