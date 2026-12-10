# Starlit — Phase 2: Match Engine & Feed

> **Goal:** users see real people sorted by match %, can like or pass, and a mutual like becomes a match.
> **Status:** Built. Server side fully tested here (39 Python tests). The Flutter app and the new security-rules tests need their first run on your machine. See §8.

---

## 1. Checklist

| Task (from the project plan) | Status |
|---|---|
| Candidate query: gender both ways, age range both ways, distance, not swiped, not blocked | ✅ Done (server) |
| Pair scoring on the server | ✅ Done. Same engine as Phase 0; kundli data never leaves the server |
| Feed from Firestore, sorted by match %, using the Phase 0 cards | ✅ Done. Now with photos, "you both love…" chips and Like / Pass |
| Like / pass; mutual like → "It's a match ✨" + `pairs` document | ✅ Done. The match is created atomically (Firestore transaction) |
| Seed script: 200 test users | ✅ Done. Dry-run verified here |
| Security rules tests with the Firebase emulator | ✅ Written (13 tests) + added to CI. **Not run here** (emulator download blocked) |
| Birthday age refresh (scheduled function) | ✅ Done. Daily 00:30 IST, handles 29 Feb |
| Decide: show % before a like, or only after a mutual like? | ✅ **Before**, as in your original idea. One flag to change (§4) |
| Matches list | ✅ Bonus: the Chats tab now lists your matches (chat itself is Phase 3) |

---

## 2. How the Feed Works

```
App ── get_feed() ──▶ Cloud Function
                       1. Load my profile + my kundli (server-only)
                       2. Query users: onboarded, kundli ready, gender I want, age in my range   (1 indexed query, ≤300)
                       3. Drop: me, people I've swiped, people I've blocked
                       4. Keep only mutual fits:
                            • they want my gender too
                            • I'm inside their age range too
                            • distance ≤ my radius AND ≤ their radius (city to city)
                       5. Score each pair with the Ashtakoota engine → %, vibe, highlights
                       6. Sort by % (then nearest), return the top 50 as public cards
```

**What a card contains:** name, age, city, distance, photos, bio, %, vibe tag, line, highlights, the friendly breakdown, and shared cuisines/vibes/hobbies.

**What it never contains:** birth date, time or place, nakshatra, rashi, Manglik or guna points. A test checks this.

### Swipes and matches

```
App ── swipe(targetUid, "like" | "pass") ──▶ Cloud Function
          • Re-checks the two are a mutual fit, so nobody can like random users by calling the API
          • Transaction: save my swipe; if it's a like and they already liked me → create pairs/{a_b}
          • Returns { matched, pairId }  → app shows "It's a match ✨"
```

The pair document stores both names and first photos plus the %, so the Matches list needs one read per match.

---

## 3. Data Added

| Path | Contains | Read | Write |
|---|---|---|---|
| `swipes/{uid}/outgoing/{target}` | `action`, `percent`, `at` | The swiper | Server only |
| `pairs/{a_b}` | `users`, `people` (name, photo), `matchPercent`, `tag`, `dayOutUnlocked`, `createdAt` | The two members | Server only |
| `blocks/{uid}/users/{other}` | (Phase 9 writes both directions) | Nobody | Server only |

**New composite indexes** (`firestore.indexes.json`, deployed with `firebase deploy --only firestore`):
1. `users`: onboardingComplete, kundliReady, gender, age (the feed query)
2. `pairs`: users (array-contains), createdAt desc (your matches list)
3. `private` collection group: month, day (birthday job)

---

## 4. Decisions

- **% before liking.** Showing the % up front is your core idea, a feed sorted by match %. To hide it until a mutual like, remove `MatchRing` from `MatchCard` and keep it on the match screen; nothing else changes.
- **Scoring lives on the server.** Phase 1 made kundli data server-only, so the feed can't be scored on the phone. The Dart engine is still used for demo mode, and it's tested to match the Python one exactly.
- **No `matchScores` cache (changed from the plan).** Scoring a pair is a table lookup that takes microseconds. Caching every scored pair would cost a Firestore write per pair per feed load, which is far more expensive than recomputing. The % is stored where it matters: on each swipe and each pair.
- **Distance is city to city**, using the coordinates of the city picked at signup. Precise GPS would add a location permission prompt. Phase 4 venue suggestions may need it, so it's deferred until then.
- **Demo mode** scores everyone against a fixed sample Moon (Cancer), since there's no server to compute the user's own kundli. A few sample people "like you back" so you can see a match happen. Demo mode now has 8 women and 8 men.
- **"Everyone"** includes non-binary people; "men" and "women" don't. Interest must be mutual.

---

## 5. Seed Data

```bash
python tools/seed/seed_users.py --dry-run                     # preview, no Firebase
firebase emulators:start                                       # then, in another terminal:
python tools/seed/seed_users.py --emulator localhost:8080 --project demo-starlit
python tools/seed/seed_users.py --project starlit-dev           # real dev project
python tools/seed/seed_users.py --project starlit-dev --wipe   # remove them again
```

- 200 users in one launch city (`--city bengaluru | pune | mumbai | delhi`), with realistic preferences and birth places.
- **Real kundlis**, computed by the production engine, so the % numbers are genuine.
- Every seeded user is marked `seeded: true`.

Dry run of the default 200 users:

| Stat | Value |
|---|---|
| Gender split | 112 women · 84 men · 4 non-binary |
| Average feed size | **26.7 people** |
| Users with an empty feed | **0** |
| Average top match | **83%** |

A test keeps the seed script's option ids identical to the app's (`profile_options.dart`), so seeded preferences always show correctly.

---

## 6. New and Changed Files

```
functions/
├── matching/feed.py          # eligibility, distance, scoring, ranking, swipe + match, birthdays (pure)
├── matching/store.py         # Store interface + FirestoreStore (queries, transaction)
├── main.py                   # + get_feed, swipe, refresh_ages
└── tests/
    ├── fakes.py              # InMemoryStore
    ├── test_matching.py      # 18 tests
    └── test_seed.py          # 3 tests
tools/seed/seed_users.py
tests/rules/                  # Firestore rules tests (Node + emulator), 13 tests
lib/features/matches/
├── domain/feed_models.dart   # FeedCandidate, FeedPage, MatchPair, FeedRepository
├── data/firebase_feed_repository.dart
├── data/demo_feed_repository.dart
├── data/demo_profiles.dart   # + 8 men, preferences, "likes you back"
├── application/feed_providers.dart   # FeedController (optimistic swipes), pairsProvider
└── presentation/
    ├── matches_screen.dart   # pull to refresh, empty/error/"reading your stars" states
    ├── its_a_match_screen.dart
    └── widgets/match_card.dart, vibe_breakdown_sheet.dart
lib/features/chat/presentation/chats_screen.dart   # lists matches
firestore.rules, firestore.indexes.json, .github/workflows/ci.yml (+ rules job)
test/matches/feed_test.dart   # parsing, demo feed, optimistic swipe + rollback, refresh
test/widget_test.dart         # + like → It's a match → Chats; pass
```

(`lib/features/matches/domain/ranked_match.dart` from Phase 0 was removed.)

---

## 7. Deploy

```bash
firebase deploy --only firestore:rules,firestore:indexes,functions
```

- Index builds take a few minutes. Until they finish, `get_feed` returns an error that includes a link to create the index.
- `refresh_ages` needs **Cloud Scheduler**. Firebase enables it on first deploy, on the Blaze plan.

---

## 8. How to Run

```bash
flutter pub get && flutter analyze && flutter test       # 8 Dart test files
cd functions && python -m pytest -q                       # 39 tests
cd tests/rules && npm install && npm test                 # 13 rules tests (needs Java 21)
flutter run                                               # demo mode until Firebase is configured
```

**Try it in demo mode:** sign in (OTP `123456`) and finish signup. Women looking for men see Karan first at 72%; men looking for women see Ananya first at 79%. Like Karan, Aditya, Ananya or Ishita to get "It's a match ✨", then open Chats.

> **As before:** Flutter's servers and the Firebase emulator were blocked where this was built, so the Dart code and the rules tests haven't run yet. The Python matching code they depend on is fully tested. The rules tests were checked for syntax, and every import was confirmed against the real packages. If anything fails, paste the output and I'll fix it.

---

## 9. Known Limitations

- **Flutter and rules tests not run yet** (§8).
- **Feed size cap:** 300 candidates are read per request (≈300 document reads). That's fine for a one-city launch. Past a few thousand users per city, add a geohash or city field to the query.
- **No pagination:** the feed returns the top 50. Pull to refresh gets the next best once you've swiped.
- **No undo** on a pass yet.
- **Blocking UI** arrives in Phase 9 (the feed already respects `blocks/`).

---

## 10. Next: Phase 3 — Chat

- [ ] Realtime chat per pair (`chats/{pairId}/messages`), rules: members only
- [ ] Chats list with last message and unread badge (builds on the new Matches list)
- [ ] Push notifications for new matches and messages (FCM)
- [ ] "Plan a date with {name}" shortcut inside a chat (leads into Phase 4)
