import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:starlit/features/auth/application/auth_providers.dart';
import 'package:starlit/features/auth/data/demo_auth_repository.dart';
import 'package:starlit/features/auth/domain/auth_repository.dart';
import 'package:starlit/features/chat/application/chat_providers.dart';
import 'package:starlit/features/chat/data/demo_chat_repository.dart';
import 'package:starlit/features/chat/domain/chat_models.dart';
import 'package:starlit/features/matches/application/feed_providers.dart';
import 'package:starlit/features/matches/data/demo_feed_repository.dart';
import 'package:starlit/features/matches/data/demo_pairs.dart';
import 'package:starlit/features/matches/domain/feed_models.dart';

const _pair = MatchPair(
  id: 'demo_m5', otherUid: 'm5', otherName: 'Karan', otherPhoto: null, percent: 72, tag: 'Beautiful vibe');

void main() {
  group('models', () {
    test('ChatMessage: a message waiting for the server time is pending', () {
      final pending = ChatMessage.fromMap('a', {'senderId': 'u', 'text': 'Hi', 'createdAt': null});
      expect(pending.pending, isTrue);
      final sent = ChatMessage.fromMap('b', {'senderId': 'u', 'text': 'Hi', 'createdAt': DateTime(2026, 12, 4)});
      expect(sent.pending, isFalse);
    });

    test('MatchPair reads my unread count and their read time', () {
      final readAt = DateTime(2026, 12, 4, 10);
      final p = MatchPair.fromMap('a_b', {
        'users': ['a', 'b'],
        'people': {'b': {'name': 'Rohan'}},
        'lastMessage': 'See you!',
        'lastSenderId': 'b',
        'lastMessageAt': DateTime(2026, 12, 4, 9),
        'unread': {'a': 3, 'b': 0},
        'readAt': {'b': readAt},
      }, 'a');
      expect(p.unread, 3);
      expect(p.theirReadAt, readAt);
      expect(p.hasMessages, isTrue);
      expect(MatchPair.fromMap('x', {'users': ['a', 'b']}, 'a').unread, 0);
    });
  });

  group('time labels', () {
    final now = DateTime(2026, 12, 4, 15, 30); // a Friday
    test('list times', () {
      expect(listTime(DateTime(2026, 12, 4, 9, 5), now), '9:05 AM');
      expect(listTime(DateTime(2026, 12, 4, 0, 0), now), '12:00 AM');
      expect(listTime(DateTime(2026, 12, 3, 22), now), 'Yesterday');
      expect(listTime(DateTime(2026, 12, 1, 12), now), 'Tue');
      expect(listTime(DateTime(2026, 11, 20), now), '20 Nov');
      expect(listTime(DateTime(2025, 11, 20), now), '20 Nov 2025');
    });
    test('day separators', () {
      expect(dayLabel(DateTime(2026, 12, 4, 1), now), 'Today');
      expect(dayLabel(DateTime(2026, 12, 3, 23), now), 'Yesterday');
      expect(dayLabel(DateTime(2026, 11, 28), now), '28 Nov');
      expect(clockTime(DateTime(2026, 1, 1, 13, 7)), '1:07 PM');
    });
  });

  group('icebreakers', () {
    test('built from what you share, max 3', () {
      final ideas = icebreakers(
        const SharedInterests(cuisines: ['italian'], vibes: ['rooftop'], hobbies: ['trekking']),
        vibeTag: 'Beautiful vibe',
      );
      expect(ideas, hasLength(3));
      expect(ideas.first, contains('Italian'));
      expect(ideas[1], contains('rooftop'));
      expect(ideas[2], contains('trekking'));
    });
    test('falls back to friendly openers', () {
      final ideas = icebreakers(const SharedInterests());
      expect(ideas, hasLength(3));
      expect(ideas.first, contains('Coffee or chai'));
    });
  });

  group('demo chat', () {
    late DemoPairs pairs;
    setUp(() => pairs = DemoPairs()..add(_pair));

    test('send updates messages and the chat summary', () async {
      final chat = DemoChatRepository(pairs, replyDelay: null);
      final seen = <List<ChatMessage>>[];
      final sub = chat.watchMessages('demo_m5').listen(seen.add);
      await chat.send('demo_m5', 'me', '  Hey Karan!  ');
      await chat.send('demo_m5', 'me', '   '); // ignored
      await Future<void>.delayed(Duration.zero);

      expect(seen.last.single.text, 'Hey Karan!');
      final p = pairs.byId('demo_m5')!;
      expect(p.lastMessage, 'Hey Karan!');
      expect(p.lastSenderId, 'me');
      expect(p.unread, 0, reason: 'my own messages are never unread for me');
      await sub.cancel();
    });

    test('a reply makes it unread, marks mine as seen, and markRead clears it', () async {
      final chat = DemoChatRepository(pairs, replyDelay: const Duration(milliseconds: 10));
      await chat.send('demo_m5', 'me', 'Coffee or chai?');
      await Future<void>.delayed(const Duration(milliseconds: 50));

      final p = pairs.byId('demo_m5')!;
      expect(p.lastSenderId, 'm5');
      expect(p.lastMessage, DemoChatRepository.replies.first);
      expect(p.unread, 1);
      expect(p.theirReadAt, isNotNull);

      await chat.markRead('demo_m5', 'me');
      expect(pairs.byId('demo_m5')!.unread, 0);
    });

    test('rejects messages over the limit', () async {
      final chat = DemoChatRepository(pairs, replyDelay: null);
      await expectLater(() => chat.send('demo_m5', 'me', 'x' * (maxMessageLength + 1)), throwsA(isA<ChatFailure>()));
    });

    test('newest conversation moves to the top', () async {
      pairs.add(const MatchPair(id: 'demo_m4', otherUid: 'm4', otherName: 'Aditya', otherPhoto: null, percent: 69, tag: null));
      expect(pairs.all.first.id, 'demo_m4');
      await DemoChatRepository(pairs, replyDelay: null).send('demo_m5', 'me', 'hi');
      expect(pairs.all.first.id, 'demo_m5');
    });
  });

  test('unread total adds up all chats (Chats tab badge)', () async {
    final feed = DemoFeedRepository();
    feed.pairs
      ..add(_pair)
      ..add(const MatchPair(id: 'demo_m4', otherUid: 'm4', otherName: 'Aditya', otherPhoto: null, percent: 69, tag: null))
      ..onMessage('demo_m5', 'hi', 'm5', fromMe: false)
      ..onMessage('demo_m5', 'there', 'm5', fromMe: false)
      ..onMessage('demo_m4', 'hello', 'm4', fromMe: false);
    final container = ProviderContainer(overrides: [
      authRepositoryProvider.overrideWithValue(DemoAuthRepository(signedInAs: const AppUser(uid: 'me'))),
      feedRepositoryProvider.overrideWithValue(feed),
    ]);
    addTearDown(container.dispose);
    container.listen(pairsProvider, (prev, next) {});
    await container.read(authStateProvider.future);
    await container.read(pairsProvider.future);
    await Future<void>.delayed(Duration.zero);
    expect(container.read(unreadTotalProvider), 3);
  });
}
