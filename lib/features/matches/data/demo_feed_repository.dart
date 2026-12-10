import '../../kundli/domain/ashtakoota.dart';
import '../../kundli/domain/match_vibe.dart';
import '../../profile/domain/user_profile.dart';
import '../domain/feed_models.dart';
import 'demo_pairs.dart';
import 'demo_profiles.dart';

/// Feed + likes without Firebase. Scores with the on-device Dart engine
/// (identical to the server's Python engine) against [demoMe]'s Moon.
class DemoFeedRepository implements FeedRepository {
  DemoFeedRepository({DemoPairs? pairs}) : pairs = pairs ?? DemoPairs();

  /// Shared with the demo chat so messages show up in the matches list.
  final DemoPairs pairs;
  final _swiped = <String>{};
  final _shown = <String, FeedCandidate>{}; // last scores shown, reused for pairs

  List<String> _common(List<String> mine, List<String> theirs) =>
      mine.where((x) => x != 'none' && theirs.contains(x)).toList();

  @override
  Future<FeedPage> loadFeed(UserProfile me, {FeedCursor? after, int pageSize = feedPageSize}) async {
    final candidates = <FeedCandidate>[];
    for (final p in demoPeople) {
      if (_swiped.contains(p.id) || pairs.blocked.contains(p.id)) continue;
      if (!wantsGender(me.interestedIn, p.gender) || !wantsGender(p.interestedIn, me.gender)) continue;
      final result = Ashtakoota.match(demoMe.moon, p.moon, aGender: me.gender, bGender: p.gender);
      final vibe = MatchVibe.from(result);
      candidates.add(FeedCandidate(
        uid: p.id,
        name: p.name,
        age: p.age,
        city: p.city,
        distanceKm: p.distanceKm,
        photos: const [],
        bio: p.bio,
        percent: vibe.percent,
        tag: vibe.tag,
        emoji: vibe.emoji,
        line: vibe.line,
        highlights: vibe.highlights,
        breakdown: vibe.breakdown,
        shared: SharedInterests(
          cuisines: _common(me.food.cuisines, p.cuisines),
          vibes: _common(me.date.vibes, p.vibes),
          hobbies: _common(me.littleThings.hobbies, p.hobbies),
        ),
        verified: p.verified,
      ));
    }
    _shown
      ..clear()
      ..addEntries(candidates.map((c) => MapEntry(c.uid, c)));
    candidates.sort(FeedCursor.compare);
    // Paged like get_feed: everything after the cursor's place in the ranking.
    final from = after == null ? 0 : candidates.indexWhere(after.precedes);
    final rest = from < 0 ? const <FeedCandidate>[] : candidates.sublist(from);
    final page = rest.take(pageSize).toList();
    return FeedPage(
      status: 'ok',
      candidates: page,
      next: rest.length > pageSize ? FeedCursor.of(page.last) : null,
    );
  }

  @override
  Future<SwipeResult> swipe(String targetUid, {required bool like}) async {
    _swiped.add(targetUid);
    final person = demoPeople.where((p) => p.id == targetUid).firstOrNull;
    if (!like || person == null || !person.likesYouBack) return const SwipeResult(matched: false);
    final pairId = 'demo_$targetUid';
    final shown = _shown[targetUid];
    pairs.add(MatchPair(
      id: pairId,
      otherUid: person.id,
      otherName: person.name,
      otherPhoto: null,
      percent: shown?.percent,
      tag: shown?.tag,
      otherVerified: person.verified,
    ));
    return SwipeResult(matched: true, pairId: pairId);
  }

  @override
  Stream<List<MatchPair>> watchPairs(String uid) => pairs.watch();

  /// Demo account: an existing match with [personId] (scored like a real like).
  /// Returns the pair id.
  String seedMatch(String personId, {bool dayOutUnlocked = false, String? firstDateId}) {
    final person = demoPeople.firstWhere((p) => p.id == personId);
    _swiped.add(personId);
    final vibe = MatchVibe.from(Ashtakoota.match(demoMe.moon, person.moon, aGender: 'woman', bGender: person.gender));
    final pairId = 'demo_$personId';
    pairs.add(MatchPair(
      id: pairId,
      otherUid: person.id,
      otherName: person.name,
      otherPhoto: null,
      percent: vibe.percent,
      tag: vibe.tag,
      dayOutUnlocked: dayOutUnlocked,
      firstDateId: firstDateId,
      otherVerified: person.verified,
    ));
    return pairId;
  }
}
