# Starlit — Phase 1: Auth & Profile Building

> **Goal:** a user can sign up and finish the full onboarding wizard, and their kundli is computed.
> **Status:** Built. Python side tested (18 tests). The Flutter part (app + 5 new test files) needs its first run on your machine, same as Phase 0. See §7.

---

## 1. Checklist

| Task (from the project plan) | Status |
|---|---|
| Phone OTP login | ✅ Done, with auto-verify on Android, resend timer and friendly errors |
| Google sign-in | ✅ Done |
| 6-step onboarding wizard with progress bar, back/next and saved drafts | ✅ Done. Every "Continue" saves; closing the app resumes at the same step |
| Basics + photo upload (pick, resize, compress, upload) | ✅ Done. Resized to 1440 px / 85% JPEG on the phone |
| Birth details: date, time + "don't know", birth place search | ✅ Done. 18+ enforced |
| Food & taste, date style, little things, location | ✅ Done |
| On finish: compute kundli, then complete onboarding | ✅ Done. If it fails, onboarding stays open with a retry |
| Profile tab: view + edit (birth changes recompute the kundli) | ✅ Done |
| Firestore + Storage security rules | ✅ Done |
| Demo mode (whole flow works without Firebase) | ✅ Added. OTP is `123456` |
| City search for birth place and current city | ✅ Bundled dataset (your decision from Phase 0 defaulted to this; Google Places can be swapped in later) |

---

## 2. The Flow

```
App start ─▶ Splash ─┬─ signed out ─────────────▶ Login (phone OTP or Google)
                     │                                   │
                     ├─ signed in, not onboarded ◀───────┘
                     │        ▼
                     │   Onboarding 1 ▸ 2 ▸ 3 ▸ 4 ▸ 5 ▸ 6 ─▶ calc_kundli ─▶ onboardingComplete
                     │   (each step saves a draft)                                  │
                     └─ onboarded ◀─────────────────────────────────────────────────┘
                              ▼
                         5-tab app ── Profile ▸ Edit profile ▸ section ▸ Save
```

The rule above is one pure function, `appRedirect()` in `lib/app/router.dart`, and it has its own tests. Signed-in users can never land back on login or onboarding, and signed-out users can't reach the app.

### The six steps

| # | Step | Required | Optional |
|---|---|---|---|
| 1 | Let's start with you | First name, gender, who to meet, 2 photos (0 in demo mode) | Bio (300 chars), up to 6 photos |
| 2 | Your stars | Date of birth (18+), time **or** "I don't know", birth place | — |
| 3 | Food & taste | Diet, at least 1 cuisine, coffee or chai | Sweet tooth, allergies |
| 4 | Your kind of date | Budget, at least 1 vibe | Best times |
| 5 | The little things | At least 1 flower, 1 chocolate and 1 hobby ("not my thing" counts) | — |
| 6 | Where are you? | Current city | Distance (5–100 km), age range (18–60) |

All choices are stored by **id** (`south_indian`, `rooftop`, `sunflowers`…), so labels can be reworded or translated later without migrating data. They live in `lib/features/profile/domain/profile_options.dart`.

---

## 3. Where Data Lives (privacy)

| Path | Contains | Who can read | Who can write |
|---|---|---|---|
| `users/{uid}` | Public profile: name, age, photos, preferences, city | Signed-in users | Owner (validated); `kundliReady` server only |
| `users/{uid}/private/birth` | Raw birth date, time, place | **Owner only** | Owner |
| `users/{uid}/private/stars` | Moon sign + star name, for the owner's profile card | **Owner only** | Server only |
| `users/{uid}/private/kundli` | Engine values (nakshatra, pada, Manglik…) | **Nobody** (server only) | Server only |
| Storage `users/{uid}/photos/*` | Profile photos (JPEG/PNG, under 5 MB) | Signed-in users | Owner |

The public profile stores **age**, not date of birth. A scheduled function to refresh ages on birthdays is noted for Phase 2.

---

## 4. Key Decisions

- **Demo mode.** If Firebase isn't configured, the app swaps in in-memory versions of auth, the database, the kundli function and photo storage. Any phone number works and the code is `123456`. The same in-memory versions drive the tests. Profiles are lost when the app restarts, by design.
- **City search** uses a bundled list built from GeoNames (CC BY 4.0, credited in the app):
  - **India:** all 6,523 places with 5,000+ people, every one tagged with its state, because birth places are often small towns.
  - **Rest of the world:** 5,667 cities over 100,000 people, for NRIs.
  - **Old names work:** Bangalore, Bombay, Gurgaon, Trichy and 22 more.
  - **Ranking:** Indian places come first, then by size. "Kalka, Him" narrows by state.
  - **Size:** 0.84 MB, no API key and no cost.
  - **Data fix:** two Indian towns tagged with Pakistan's time zone in GeoNames are forced to IST. Otherwise they would shift a birth time by 30 minutes.
- **The kundli is computed once, at the end** of onboarding, not at step 2. That avoids paying for a function call for people who drop out midway. Editing birth details later recomputes it.
- **Kundli failure blocks completion.** Phase 2's feed needs the kundli, so "Find my matches ✨" shows a retry message instead of letting someone into an app that can't match them.
- **Hand-written models**, no code generation, so there's no `build_runner` step.

---

## 5. New and Changed Files

```
lib/
├── app/router.dart                          # auth/onboarding guards, splash, edit-profile route
├── features/
│   ├── auth/
│   │   ├── domain/auth_repository.dart      # interface, AppUser, OtpRequest, AuthFailure
│   │   ├── data/firebase_auth_repository.dart   # phone OTP + Google
│   │   ├── data/demo_auth_repository.dart       # in-memory, OTP 123456
│   │   ├── application/auth_providers.dart
│   │   └── presentation/login_screen.dart       # login + splash
│   ├── onboarding/
│   │   ├── domain/onboarding_steps.dart     # the 6 steps + validateStep()
│   │   ├── application/onboarding_controller.dart
│   │   ├── data/city_search.dart            # dataset loader + search ranking
│   │   └── presentation/
│   │       ├── onboarding_screen.dart
│   │       └── steps/                       # basics, birth, food/date/little things/location
│   └── profile/
│       ├── domain/                          # models, options, repository interfaces
│       ├── data/                            # Firebase + demo implementations
│       ├── application/profile_providers.dart   # providers + ProfileService
│       └── presentation/                    # profile tab, edit profile
├── shared/widgets/                          # chips, photo grid, city picker
assets/data/cities.json                      # 12,190 places
tools/data/build_cities.py                   # rebuilds the dataset
functions/main.py                            # + writes private/stars and kundliReady
firestore.rules, storage.rules               # Phase 1 rules
test/
├── app/redirect_test.dart                   # every routing case
├── onboarding/validation_test.dart          # every step's rules, age, data round-trip
├── onboarding/onboarding_controller_test.dart   # full flow, drafts, kundli failure + retry, photos
├── onboarding/city_search_test.dart         # ranking against the real dataset
└── widget_test.dart                         # login → onboarding; app shell; Day Out lock; profile + sign out
```

---

## 6. Firebase Console Setup (one time)

1. **Authentication → Sign-in method:** enable **Phone** and **Google**.
2. **Firestore Database:** create it in production mode, region `asia-south1` (Mumbai).
3. **Storage:** create the default bucket.
4. Deploy rules and the function:
   ```bash
   firebase deploy --only firestore:rules,storage,functions
   ```
5. **Phone auth testing without SMS costs:** Authentication → Sign-in method → Phone → *Phone numbers for testing*, e.g. `+91 99999 00000` with code `123456`.

### Android
- Set `minSdk = 23` in `android/app/build.gradle(.kts)`. Recent Firebase Auth and Firestore need it.
- Add the debug and release **SHA-1 and SHA-256** fingerprints in Firebase project settings, then re-run `flutterfire configure`. Phone auth (Play Integrity) and Google sign-in both need them:
  ```bash
  cd android && ./gradlew signingReport
  ```

### iOS
- Set the deployment target to iOS 13+ in `ios/Podfile` (`platform :ios, '13.0'`).
- In `ios/Runner/Info.plist`, add:
  - `NSPhotoLibraryUsageDescription`: "Choose photos for your Starlit profile."
  - The **reversed client ID** from `GoogleService-Info.plist` as a URL scheme (Google sign-in).
- Phone auth on a real device needs **APNs** set up in Firebase (Project settings → Cloud Messaging), or it falls back to a reCAPTCHA web check.

---

## 7. How to Run

```bash
# First time only (if you haven't since Phase 0)
flutter create . --org com.yourcompany --project-name starlit --platforms android,ios

flutter pub get
flutter analyze
flutter test        # 7 test files
flutter run         # demo mode until `flutterfire configure` has been run

cd functions && python -m pytest -q   # 18 tests
```

> **Same caveat as Phase 0:** Flutter's servers were blocked where this was built, so the Dart code hasn't been compiled. All imports were checked mechanically, every file was reviewed by hand against the pinned package versions, and the logic is covered by tests that will run with `flutter test`. If `flutter analyze` or `flutter test` shows anything, paste the output and I'll fix it.

**Try the demo:** enter any 10-digit number → Send code → `123456` → fill the 6 steps → you land on Matches → Profile tab shows your answers → Edit profile.

---

## 8. Known Limitations

- **Not compiled yet** (§7).
- **Firestore and Storage rules haven't been run against the emulator**, since the emulator download was blocked here. They're written to the documented rules syntax. A rules test suite (`@firebase/rules-unit-testing`) is a good first Phase 2 task.
- **No GPS location.** Current city is chosen from the list. Precise distance arrives with the feed in Phase 2.
- **Age is stored at save time**, so a birthday refresh job is needed (Phase 2).
- **The Matches feed is still the Phase 0 demo.** Real candidates come next.
- **Account deletion and photo moderation** are Phase 9 (Trust & Safety).
- **Country codes:** the phone screen offers India, US, UK, UAE, Singapore and Australia. Add more in `login_screen.dart`.

---

## 9. Next: Phase 2 — Match Engine & Feed

- [ ] Candidate query: gender/interested-in both ways, age range, distance, not already swiped, not blocked
- [ ] Server-side pair scoring + cache in `matchScores/{uidA_uidB}` (the Python engine is ready)
- [ ] Feed from Firestore, sorted by match %, using the Phase 0 cards
- [ ] Like / pass, mutual like → "It's a match ✨" screen + `pairs` document
- [ ] Seed script: 200 test users with varied birth data
- [ ] Rules tests with the Firebase emulator
- [ ] Birthday age refresh (scheduled function)
- [ ] Decide: show % before a like, or only after a mutual like?
