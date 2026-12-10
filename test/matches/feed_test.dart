import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:starlit/features/auth/application/auth_providers.dart';
import 'package:starlit/features/auth/data/demo_auth_repository.dart';
import 'package:starlit/features/auth/domain/auth_repository.dart';
import 'package:starlit/features/matches/application/feed_providers.dart';
import 'package:starlit/features/matches/data/demo_feed_repository.dart';
import 'package:starlit/features/matches/domain/feed_models.dart';
import 'package:starlit/features/profile/application/profile_providers.dart';
import 'package:starlit/features/profile/data/demo_profile_data.dart';
import 'package:starlit/features/profile/domain/user_profile.dart';

const _man = UserProfile(
  uid: 'u1',
  name: 'Arjun',
  gender: 'man',
  interestedIn: ['women'],
  food: FoodPrefs(cuisines: ['italian']),
  date: DatePrefs(vibes: ['rooftop']),
  littleThings: LittleThings(hobbies: ['music']),
  onboardingComplete: true,
);
const _woman = UserProfile(uid: 'u2', name: 'Asha', gender: 'woman', interestedIn: ['men'], onboardingComplete: true);

void main() {
  group('parsing server data', () {
    // Shape returned by the get_feed Cloud Function (maps may be untyped).
    final Map<Object?, Object?> serverPage = {
      'status': 'ok',
      'candidates': [
        <Object?, Object?>{
          'uid': 'seed_001', 'name': 'Meera', 'age': 26, 'city': 'Pune, Maharashtra', 'distanceKm': 4,
          'photos': ['https://x/p.jpg'], 'bio': 'Hi', 'percent': 78, 'tag': 'Beautiful vibe', 'emoji': '💫',
          'line': 'You two balance each other out.', 'highlights': ['Luck is on your side'],
          'breakdown': [<Object?, Object?>{'label': 'Luck together', 'fill': 1.0}],
          'shared': <Object?, Object?>{'cuisines': ['italian'], 'vibes': <Object?>[], 'hobbies': ['music']},
        },
      ],
    };

    test('FeedPage / FeedCandidate', () {
      final page = FeedPage.fromMap(serverPage);
      expect(page.starsPending, isFalse);
      final c = page.candidates.single;
      expect(c.name, 'Meera');
      expect(c.percent, 78);
      expect(c.photos, ['https://x/p.jpg']);
      expect(c.breakdown.single.label, 'Luck together');
      expect(c.shared.cuisines, ['italian']);
      expect(c.shared.vibes, isEmpty);
      expect(page.without('seed_001').candidates, isEmpty);
    });

    test('stars pending and junk input', () {
      expect(FeedPage.fromMap({'status': 'stars_pending', 'candidates': <Object?>[]}).starsPending, isTrue);
      expect(FeedPage.fromMap(null).candidates, isEmpty);
    });

    test('MatchPair picks the other person', () {
      final pair = MatchPair.fromMap('a_b', {
        'users': ['a', 'b'],
        'people': {'a': {'name': 'Asha', 'photo': null}, 'b': {'name': 'Rohan', 'photo': 'p.jpg'}},
        'matchPercent': 81,
        'tag': 'Written in the stars',
      }, 'a');
      expect(pair.otherUid, 'b');
      expect(pair.otherName, 'Rohan');
      expect(pair.otherPhoto, 'p.jpg');
      expect(pair.percent, 81);
    });

    test('wantsGender', () {
      expect(wantsGender(['men'], 'man'), isTrue);
      expect(wantsGender(['men'], 'woman'), isFalse);
      expect(wantsGender(['everyone'], 'nonbinary'), isTrue);
      expect(wantsGender(['women'], null), isFalse);
    });
  });

  group('demo feed', () {
    test('a man looking for women sees women who want men, sorted by %', () async {
      final page = await DemoFeedRepository().loadFeed(_man);
      final names = page.candidates.map((c) => c.name).toList();
      expect(names.first, 'Ananya');
      expect(page.candidates.first.percent, 79);
      expect(names, isNot(contains('Rohan')));
      final percents = page.candidates.map((c) => c.percent).toList();
      expect(percents, [...percents]..sort((a, b) => b.compareTo(a)));
      expect(page.candidates.first.shared.cuisines, ['italian']);
    });

    test('a woman looking for men sees men, top is Karan at 72%', () async {
      final page = await DemoFeedRepository().loadFeed(_woman);
      expect(page.candidates.first.name, 'Karan');
      expect(page.candidates.first.percent, 72);
      expect(page.candidates.every((c) => c.uid.startsWith('m')), isTrue);
    });

    test('likes, passes and pairs', () async {
      final repo = DemoFeedRepository();
      final pairs = <List<MatchPair>>[];
      final sub = repo.watchPairs('u2').listen(pairs.add);
      await repo.loadFeed(_woman);

      expect((await repo.swipe('m3', like: true)).matched, isFalse, reason: 'Vivaan does not like back');
      expect((await repo.swipe('m4', like: false)).matched, isFalse, reason: 'a pass never matches');
      final match = await repo.swipe('m5', like: true);
      expect(match.matched, isTrue);

      final after = await repo.loadFeed(_woman);
      expect(after.candidates.map((c) => c.uid), isNot(anyOf(contains('m3'), contains('m4'), contains('m5'))));

      await Future<void>.delayed(Duration.zero);
      expect(pairs.last.single.otherName, 'Karan');
      expect(pairs.last.single.percent, 72, reason: 'pair keeps the % that was shown');
      await sub.cancel();
    });
  });

  group('FeedController', () {
    ProviderContainer makeContainer(FeedRepository repo, UserProfile me) {
      final container = ProviderContainer(overrides: [
        authRepositoryProvider.overrideWithValue(DemoAuthRepository(signedInAs: AppUser(uid: me.uid))),
        profileRepositoryProvider.overrideWithValue(DemoProfileRepository(seed: me)),
        feedRepositoryProvider.overrideWithValue(repo),
      ]);
      addTearDown(container.dispose);
      container.listen(feedControllerProvider, (prev, next) {});
      return container;
    }

    test('swipe removes the card at once; a failure puts it back', () async {
      final repo = _FlakyRepo();
      final container = makeContainer(repo, _woman);
      final page = await container.read(feedControllerProvider.future);
      final first = page.candidates.first;

      repo.fail = true;
      final call = container.read(feedControllerProvider.notifier).swipe(first, like: true);
      expect(container.read(feedControllerProvider).requireValue.candidates, isNot(contains(first)));
      await expectLater(call, throwsA(isA<FeedFailure>()));
      expect(container.read(feedControllerProvider).requireValue.candidates.first.uid, first.uid);

      repo.fail = false;
      final ok = await container.read(feedControllerProvider.notifier).swipe(first, like: true);
      expect(ok.matched, isTrue);
      expect(container.read(feedControllerProvider).requireValue.candidates.map((c) => c.uid), isNot(contains(first.uid)));
    });

    test('refresh reloads without dropping to an empty screen', () async {
      final repo = _FlakyRepo();
      final container = makeContainer(repo, _woman);
      await container.read(feedControllerProvider.future);
      final loads = repo.loads;
      await container.read(feedControllerProvider.notifier).refresh();
      expect(repo.loads, loads + 1);
      expect(container.read(feedControllerProvider).requireValue.candidates, isNotEmpty);
    });
  });
}

class _FlakyRepo implements FeedRepository {
  final _demo = DemoFeedRepository();
  bool fail = false;
  int loads = 0;

  @override
  Future<FeedPage> loadFeed(UserProfile me, {FeedCursor? after}) {
    loads++;
    return _demo.loadFeed(me);
  }

  @override
  Future<SwipeResult> swipe(String targetUid, {required bool like}) async {
    if (fail) throw const FeedFailure('No connection');
    return _demo.swipe(targetUid, like: like);
  }

  @override
  Stream<List<MatchPair>> watchPairs(String uid) => _demo.watchPairs(uid);
}
