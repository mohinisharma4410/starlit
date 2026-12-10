# Starlit — Phase 0: Setup & Kundli Spike

> **Goal:** the project skeleton runs, and we prove the kundli engine gives correct scores.
> **Status:** Built and verified on the Python side. The Flutter part needs its first run on your machine (see §6).

![Starlit palette](palette.png)

---

## 1. Phase 0 Checklist

| Task | Status |
|---|---|
| Flutter project skeleton (pubspec, lints, folder structure) | ✅ Done |
| Riverpod + go_router wired, 5-tab app shell | ✅ Done |
| Design tokens: your palette, light + dark theme, bundled fonts | ✅ Done |
| Kundli engine: Python reference (server) + Dart port (app) | ✅ Done |
| Kundli spike: verified against an independent library + a published example | ✅ Done, see §4 |
| Engine choice documented | ✅ Done, see §3 |
| Python Cloud Function `calc_kundli` + Firestore security rules | ✅ Done (17 tests passing) |
| CI: GitHub Actions (Flutter analyze + test, Python tests, engine verification) | ✅ Done |
| Matches tab demo: real engine, sample profiles, sorted by % | ✅ Done |
| Generate `android/` and `ios/` folders | 🟡 **You:** `flutter create .` (§6) |
| First `flutter analyze` + `flutter test` run | 🟡 **You:** couldn't run here (§6) |
| Create Firebase project + `flutterfire configure` | 🟡 **You:** needs your Google account (§6) |

---

## 2. What's in the Zip

```
starlit/
├── lib/
│   ├── main.dart                     # starts the app; runs even before Firebase is set up
│   ├── firebase_options.dart         # placeholder, replaced by `flutterfire configure`
│   ├── app/
│   │   ├── app.dart                  # MaterialApp.router, light/dark theme
│   │   ├── router.dart               # go_router with 5 tabs, each keeps its own stack
│   │   ├── providers.dart
│   │   ├── shell/app_shell.dart      # bottom navigation
│   │   └── theme/                    # app_colors.dart, app_theme.dart
│   ├── features/
│   │   ├── kundli/domain/            # ⭐ Dart matching engine (tables, scoring, vibe text)
│   │   ├── matches/                  # demo feed sorted by %, match card, "why you match" sheet
│   │   ├── chat/ planner/ itinerary/ profile/   # placeholder screens for later phases
│   │   └── auth/ onboarding/ safety/            # empty, ready for Phase 1 and Phase 9
│   └── shared/widgets/               # MatchRing (% badge), EmptyState
├── test/
│   ├── kundli/ashtakoota_test.dart   # Dart engine vs Python reference (800 pairs)
│   ├── fixtures/ashtakoota_vectors.json
│   └── widget_test.dart              # tabs render, feed sorted, Day Out locked
├── functions/                        # Python Cloud Functions
│   ├── main.py                       # calc_kundli callable
│   ├── kundli_engine/                # ⭐ reference engine (Swiss Ephemeris + tables)
│   └── tests/                        # 17 pytest tests
├── tools/kundli_spike/
│   ├── verify.py                     # the spike: checks against independent sources
│   ├── results.md                    # latest verification output
│   └── generate_fixtures.py          # regenerates the Dart test vectors
├── assets/fonts/                     # Fraunces + DM Sans (SIL Open Font License)
├── firebase.json, firestore.rules, firestore.indexes.json
├── .github/workflows/ci.yml
└── docs/                             # this file, PROJECT_PLAN.md, palette.png
```

---

## 3. Key Decisions

### 3.1 Where the kundli math runs: split between server and app

| Step | Where | Why |
|---|---|---|
| Birth details → Moon position, nakshatra, pada, Manglik | **Server**, Python + Swiss Ephemeris, once at signup | Birth date, time and place are sensitive, and this way they never need to be stored or exposed. No heavy native astronomy library in the app. |
| Two Moon profiles → 36-point score → % and vibe | **App** (Dart) **and** server (Python), identical logic | Pure table lookups are instant, so hundreds of candidates can be scored on the fly. The server copy does caching in Phase 2. |

**Why not the `jyotish` Flutter package from the plan?** It bundles Swiss Ephemeris through native code. That adds app size and platform build complexity, and it means birth data gets processed on-device. Since matching only needs the Moon's nakshatra and rashi, doing the astronomy once on the server is simpler and more private.

### 3.2 Which tradition's tables

Guna Milan tables vary slightly between authors. We use the tables most widely published by North Indian matching portals:

| Koota | Source we follow | Notes |
|---|---|---|
| Varna | Element-based (water = Brahmin … air = Shudra) | Same as kalagana, AstroSage-style |
| Vashya | OnlineJyotish table, with the Sagittarius/Capricorn half-sign split | Reproduces Astrotalk's published example (0.5 for Jalachara bride + Nara groom). Astroyogi gives 1.5 there; we don't follow it. |
| Tara | Remainders 3, 5, 7 are unfavourable, counted both ways | Same nakshatra scores 3/3 |
| Yoni | Standard 14 × 14 table | Horse–Deer = 3 (FindYourFate, aaps.space); PyJHora uses 1 |
| Graha Maitri | Parashara natural friendships | 5 / 4 / 3 / 1 / 0.5 / 0 |
| Gana | Bride × groom table, identical on Astroyogi, OnlineJyotish, FindYourFate | Asymmetric on purpose |
| Bhakoot | 2/12, 5/9, 6/8 → 0, otherwise 7 | |
| Nadi | Same Nadi → 0, otherwise 8 | |

**Not yet applied:** traditional "cancellation" exceptions (for example, Nadi dosha cancelled when both have the same rashi but different nakshatras). Different schools disagree on these, so they're a Phase 2 product decision.

### 3.3 Pairs that aren't man + woman

Ashtakoota is defined for a groom and a bride, and three kootas (Varna, Vashya, Gana) give different points depending on who is who. For a man and a woman we use the traditional direction. For **every other pairing we average both directions**, so the score is fair and neither person is arbitrarily treated as "the groom".

### 3.4 Unknown birth time

If someone taps "I don't know my birth time", noon is used and the profile is flagged `birthTimeApprox`. The Moon moves about 13° a day, so the nakshatra can be off for people born near a boundary. Manglik is then checked from the Moon only, because the ascendant can't be known.

### 3.5 What users see

Users see only the %, a vibe tag, one line, two highlights and friendly bars. A Dart test enforces that the words guna, dosha, nadi, koota, Manglik and "/36" never appear in that text.

| Guna score | Tag | Line |
|---|---|---|
| 28–36 | ✨ Written in the stars | Your energies just click. |
| 21–27.5 | 💫 Beautiful vibe | You two balance each other out. |
| 18–20.5 | 🔥 Sparks with potential | Worth a coffee to find out. |
| below 18 | 🌙 Unexpected pair | Opposites can attract. |

Across all 11,664 possible pairs, about 12% land in the top band, 39% in "Beautiful vibe", 18% in "Sparks" and 31% in "Unexpected". The average is 20.7/36.

### 3.6 Manglik

Computed and stored privately, but **not used in the score yet** and never shown. Phase 2 decides whether to apply a small internal adjustment.

---

## 4. Verification Results (the spike)

Full output: `tools/kundli_spike/results.md`. Re-run any time with `python tools/kundli_spike/verify.py`.

| Check | Result |
|---|---|
| **Moon position**: our Swiss Ephemeris pipeline vs kalagana's independent ephemeris, 2,000 random Indian births (1960–2007) | Mean difference **14″**, max **23″** (a pada is 12,000″ wide). **0** nakshatra disagreements; **1** rashi disagreement, 11″ from a sign boundary, so the Moon crossed it in under a minute. |
| **Kootas vs kalagana**: all 108 × 108 pada pairs, on the 4 kootas both libraries score the same way (Varna, Graha Maitri, Bhakoot, Nadi) | **0** mismatches out of 11,664 pairs each |
| **Tables vs PyJHora**: read as data only, since PyJHora is AGPL and none of its code is used | Nakshatra-to-animal mapping identical, Gana table identical, Yoni table differs in 2 of 196 cells (the Horse–Deer choice in §3.2) |
| **Published worked example** (Astrotalk): Chitra groom + Shravana bride | **17.5 / 36**, every koota matching the published value |
| **Dart port vs Python** | 800 pairs + 310 Moon longitudes, including sign/nakshatra boundaries, the half-sign split and rounding edge cases, as shared fixtures. Runs with `flutter test`. |

**Bugs the spike caught and fixed:**
1. **Exactly on a boundary (e.g. 30.000°):** rounding error could put the pada in Aries while the rashi said Taurus. Rashi, nakshatra and pada are now all derived from one integer, so they can't disagree.
2. **Python vs Dart rounding:** Python's `round()` rounds 12.5 → 12, while Dart rounds it to 13. This affects scores of 4.5, 13.5, 22.5 and 31.5. Both now round halves up, and the fixtures include these cases.

---

## 5. Palette & Theme

Your four colours are used exactly as given for surfaces, cards, chips and large accents. White text on `#84A282` is only **2.8 : 1** contrast (readable text needs **4.5 : 1**), so three deeper shades were derived for text and buttons:

| Token | Hex | Used for | Contrast |
|---|---|---|---|
| Blush | `#F6E2E9` | Cards, vibe tags, tab indicator | — |
| Cream | `#FEFAF3` | App background | — |
| Sage | `#B8CFB3` | Chips, progress tracks, avatars | — |
| Deep sage | `#84A282` | % rings, icons, big accents | — |
| Forest (derived) | `#4F6E4D` | Primary buttons, white text on it | 5.7 : 1 |
| Ink (derived) | `#2E3A2D` | Body text on cream | 11.5 : 1 |
| Rose (derived) | `#9C4D6A` | Likes, hearts, romantic accents | 5.5 : 1 |

**Dark mode** uses a deep green-black (`#161B16`), with sage and blush as accents.

**Fonts** are bundled in the app (no runtime downloads): **Fraunces** (soft serif, headings and the %) and **DM Sans** (body). Both are under the SIL Open Font License; the licence files are in `assets/fonts/`.

---

## 6. How to Run It

### 6.1 Prerequisites
- Flutter (stable, 3.27 or newer): `flutter --version`
- Python 3.12 (for the backend and the spike)
- Node.js + Firebase CLI: `npm i -g firebase-tools`

### 6.2 App
```bash
unzip starlit-phase0.zip && cd starlit

# 1. Generate the android/ and ios/ folders (keeps all existing files)
flutter create . --org com.yourcompany --project-name starlit --platforms android,ios

# 2. Get packages, check, test
flutter pub get
flutter analyze
flutter test

# 3. Run it (works before Firebase is set up; Profile tab shows the status)
flutter run
```

> **Important:** Flutter's download servers were blocked in the workspace where this was built, so `flutter analyze` and `flutter test` **have not been run yet**. Every Dart file was checked by hand, and the Dart engine mirrors Python logic that is fully tested. Still, run those two commands first, and if anything fails, paste me the output and I'll fix it.
>
> If `flutter pub get` complains about versions, run `flutter pub upgrade --major-versions`.

### 6.3 Firebase
```bash
firebase login
firebase projects:create starlit-dev          # or use the console
dart pub global activate flutterfire_cli
flutterfire configure --project=starlit-dev  # overwrites lib/firebase_options.dart

firebase use starlit-dev
firebase deploy --only firestore:rules
firebase deploy --only functions             # deploys calc_kundli to asia-south1 (Mumbai)
```
Turn on **Authentication → Phone** and **Firestore** (production mode) in the Firebase console. Cloud Functions need the Blaze (pay-as-you-go) plan; the free tier covers development.

### 6.4 Backend tests & the spike
```bash
cd functions
python -m venv .venv && source .venv/bin/activate
pip install -r requirements-dev.txt
python -m pytest -q                      # 17 tests
python ../tools/kundli_spike/verify.py   # re-runs the verification, rewrites results.md
```

### 6.5 Changing the matching tables
Edit **both** `functions/kundli_engine/tables.py` and `lib/features/kundli/domain/ashtakoota_tables.dart`, then:
```bash
python tools/kundli_spike/generate_fixtures.py && flutter test
```
CI fails if the fixtures are out of date or the two engines disagree.

---

## 7. Known Limitations

- **Flutter not compiled yet** (§6.2). This is the first thing to confirm.
- Dosha cancellation rules aren't applied (§3.2).
- Manglik is stored but unused (§3.6).
- Vibe text is hard-coded. It moves to Remote Config in Phase 2 so the copy can change without an app release.
- The matches feed uses 8 sample profiles. Real candidates come from Firestore in Phase 2.
- The app name "Starlit" is a working name. To rename: `name:` in `pubspec.yaml`, the `title` in `app.dart`, plus the bundle IDs from `flutter create`.

---

## 8. Next: Phase 1 — Auth & Profile Building

- [ ] Phone OTP + Google sign-in (`firebase_auth`)
- [ ] 6-step onboarding wizard: basics + photos, **birth details** (date, time + "don't know", place autocomplete → lat/long/time zone), food & taste, date style, little things (flowers, chocolates), location
- [ ] On finish, call `calc_kundli` (already built) and save the profile to `users/{uid}`
- [ ] Profile tab: real data + edit (re-runs `calc_kundli` if birth details change)
- [ ] Firestore rules for the profile fields

**Decision needed before Phase 1:** a place-search provider for birth place and current city. Options are Google Places (best quality, needs an API key with billing) or a bundled list of Indian cities (free and offline, fine for an India-first launch).
