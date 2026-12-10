# Starlit — Phase 10: Polish, Testing & Launch

> **Goal:** make Starlit feel finished, prove it works end to end, and give you everything needed to run a beta and publish.
> **Status:**
> - **Software:** done.
> - **Tests:** Cloud Functions 235 tests passing (97% logic coverage, enforced in CI). Backend 28 passing.
> - **App:** new Dart and on-device tests are written but not run here (§7).
>
> The beta, beta fixes and store release are steps only you can take with real people and store accounts. [RELEASE.md](RELEASE.md) walks through them.

---

## 1. Checklist

| Task (from the project plan) | Status |
|---|---|
| Unit tests: kundli scoring, venue scoring, unlock rules | ✅ Already covered by Python↔Dart fixtures (Phases 0, 4, 6–7). Added: feed paging, beta and version gate, error reporter. Python logic coverage is 97%; CI fails below 90% |
| Widget + integration tests for onboarding, feed, booking | ✅ `integration_test/app_test.dart` runs on a real phone: sign-up through all 6 onboarding steps, then the feed, chat, date invite, acceptance, table deposit and QR check-in. Plus new widget tests for feedback and the update gate |
| Performance: image caching, pagination, feed pre-fetch | ✅ Photos are disk-cached (`cached_network_image`, max 1080 px). The feed loads 20 at a time with a cursor, the next page is fetched 5 cards before the end, and the next 3 cards' photos are warmed. Chats load 50 messages and more as you scroll up |
| Animations & micro-interactions (match reveal, % ring, unlock) | ✅ The ring fills and counts up. On a match, the two faces glide together, the ring pops in and the words rise. Cards slide right on like, left on pass. Light haptics. All of it respects the phone's "reduce motion" setting. The unlock celebration came in Phase 6 |
| Beta with 100–200 users in one city | 🧰 Ready to run: App Distribution script, in-app **Send feedback**, automatic error reports, an admin **Beta** page, and a version gate. Plan and success measures in RELEASE.md §4 |
| Fix beta feedback | 🧰 Triage in admin → Beta (status per item, errors ranked by count). Fixes come once testers report |
| Play Store + App Store listings, screenshots, release | 🧰 Listing text, data-safety and privacy answers, review notes with the demo login, app icon and feature graphic, automatic screenshots, the hosted privacy, terms and account-deletion pages, and signing and build steps |

---

## 2. Performance

- **Feed paging:** `get_feed` takes `{pageSize, after}`, where the cursor is the last card's `{percent, distanceKm, uid}`. Paging by the ranking, not by position, means swiping people out of page 1 never makes page 2 skip anyone. Old app builds that send nothing still get the full list.
- **Pre-fetch:** as each card is built, the next three cards' photos go into the image cache. Once 5 or fewer cards are left, the next page loads in the background.
- **Images:** `CachedNetworkImageProvider` keeps photos on disk across restarts, stored at most 1080 px wide.
- **Chat:** the newest 50 messages load first. Scrolling near the oldest one loads 50 more, and the list stays on screen while they load.

## 3. Beta Tools

| In the app | Server | Admin panel (`/admin/beta`) |
|---|---|---|
| Profile → **Send feedback** (bug, idea, love, other), sent with the build number | `send_feedback` (10 a day per person) | Filter by kind. Mark *new*, *planned*, *done* or *wontfix* |
| Crashes and errors reported automatically (release builds only; deduplicated; at most 20 per run) | `report_client_error` (works signed out). Grouped by a fingerprint into one row per bug | Most frequent first, with the builds and platforms affected. Mark *fixed* or *ignored* |
| Below the *Minimum build*: a full-screen "Time for a quick update". Below the *Latest build*: a banner | `config/app` (readable by anyone) | Set both builds, a message and store links |
| Profile shows "Starlit 0.10.0 (10)" | | |

## 4. Release Assets

- `assets/brand/icon.png`, `icon_foreground.png` and `feature_graphic.png`, drawn by `tools/release/make_icon.py`. Run `dart run flutter_launcher_icons` to install the icon.
- `hosting/public/` (from `tools/release/build_site.py`): home, privacy, terms, guidelines and delete-account pages, served by Firebase Hosting.
- `docs/store/PLAY_STORE.md` and `docs/store/APP_STORE.md`: listings, data safety, content rating and review notes.
- `tools/release/beta.ps1`: tests, a signed build and App Distribution in one command.
- `integration_test/screenshots_test.dart` + `test_driver/integration_test.dart`: 8 store screenshots from the demo account.

## 5. Rules & Data

- `config/app`: anyone can read it, only the admin writes.
- `feedback/{id}` and `clientErrors/{id}`: written by functions, read in the admin panel. Closed to the app.
- New indexes for feedback (by person and time, by status) and errors (by status and count).

## 6. Version Numbers

`pubspec.yaml` is now `0.10.0+10`, and `lib/core/app_info.dart` holds the same values (a test fails if they differ). Bump both for every upload.

## 7. How to Run

```powershell
cd functions; pip install -r requirements-dev.txt; python -m pytest -q --cov=.   # 235 passed, ≥90% enforced
cd ../backend; python -m pytest -q                                              # 28 passed
cd ..; flutter pub get; flutter test                                            # unit + widget
flutter test integration_test                                                   # on a connected phone/emulator
```

## 8. New and Changed Files

- **Server:** `functions/ops/feedback.py`, `tests/test_ops.py`; `matching/feed.py` (paging), `main.py`, `matching/store.py`, `tests/fakes.py`, `.coveragerc`.
- **Backend:** bridge (beta methods), `routers/admin.py`, `templates/admin_beta.html`, test.
- **App:**
  - New: `lib/core/{app_info,error_reporter}.dart` and `lib/features/beta/`.
  - Updated: feed (paging, pre-fetch, slide-out), match ring, match reveal, chat (older messages), profile (feedback, version), router and shell (update gate and banner), photo cache, `main.dart`.
- **Tests:** `test/beta/beta_test.dart`, redirect tests, a widget test, `integration_test/`, `test_driver/`.
- **Release:** `tools/release/{make_icon,build_site}.py`, `beta.ps1`, `assets/brand/`, `hosting/public/`, `docs/RELEASE.md`, `docs/store/`, `firebase.json` (hosting), CI (coverage).

## 9. Known Limitations

- Error reports are home-grown, not Crashlytics. Crashlytics needs Gradle plugin changes in your `android` folder. Worth adding after the beta for native (non-Dart) crashes.
- Retention clean-up (safety reports after 3 years) is still a manual job. A scheduled function can come with the first post-launch update.
- Screenshots come out in English, light mode, from the demo account. Add captions and frames in a design tool if you want them.
