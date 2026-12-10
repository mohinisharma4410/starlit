# Starlit — Phase 9: Trust & Safety

> **Goal:** make Starlit safe enough to launch: verified people, a way out of bad conversations, safer first dates, and India's DPDP Act covered.
> **Status:** Built and tested:
> - **Cloud Functions:** 220 tests passing (28 new in `test_safety.py`).
> - **Backend:** 27 tests passing (admin review queues).
> - **App:** 12 new Dart tests + 3 widget tests, written but not run here (§8).
>
> The legal texts are **drafts**. Have a lawyer review them before launch (§7).

---

## 1. Checklist

| Task (from the project plan) | Status |
|---|---|
| Selfie / photo verification badge | ✅ **Get verified**: copy a random pose in a selfie. A reviewer approves it in the admin panel, then a ✓ badge shows in the feed, chats and profile. The selfie is deleted after review |
| Report & block (from profile, chat and date screens) | ✅ ⋮ on feed cards, in chat and on date cards. Blocking works both ways, ends the chat and cancels plans. 3 reporters in 30 days, or an under-18 report, pauses the profile |
| Content moderation for photos and chat | ✅ Photos: Cloud Vision SafeSearch on every upload, and bad ones are removed with a notice. Chat: abuse is hidden and auto-reported, and money, UPI, phone or link messages get a safety tip. The app nudges you before you send |
| Share-my-date with a trusted contact | ✅ **Share my date** on confirmed date cards: venue, area, time and a map link go by WhatsApp, SMS or copy |
| Only public, partner venues for first dates | ✅ Server rule plus a planner filter: public places only until you've met. `config/safety.firstDatePartnerOnly` also limits first dates to partner venues |
| Privacy policy, terms, data deletion flow (DPDP Act) | ✅ Consent at sign-up, then **Download my data**, **Delete my birth details** and **Delete my account** in Privacy & safety. Terms, privacy policy and guidelines are in the app (drafts) |
| Birth data encryption, no raw birth data exposed | ✅ AES-256-GCM on the server, bound to the owner. The app can't read the document directly, only through `get_my_birth` |

---

## 2. In the App

- **Profile:** a ✓ badge once verified, a **Get verified** button, a banner for messages from Starlit, and **Privacy & safety**.
- **Privacy & safety:** verification, trusted contact, dating-safely tips, blocked people (unblock), messages from Starlit, download my data (JSON, copyable), delete birth details, delete account (type DELETE), and the legal documents.
- **Feed:** ✓ on verified people, and ⋮ to report or block. If your profile is under review the feed says so ("Your profile is paused").
- **Chat:** ✓ next to the name, ⋮ to report or block. Ended chats show *This chat has ended* instead of the message box. Hidden messages never reach the other person; the sender sees them struck through, marked "Not delivered". Flagged messages carry a tip like *Never send money…*.
- **Before sending:** a hurtful message is stopped with a kind note. Money, UPI, phone numbers or links ask *Send anyway?*
- **Dates:** **Share my date with a friend** on confirmed dates, and a 🏳 report button. The planner only lists public places until you've met, with a note saying so.
- **Sign-up:** an 18+ / terms / privacy / birth-data consent box on the birth step, with links. Login links to the terms and privacy policy, which open without signing in.

Demo mode plays the server: blocking closes the match, selfies are approved after 3 seconds, and export shows what's on the phone.

---

## 3. Server

| Callable / trigger | What it does |
|---|---|
| `save_birth`, `get_my_birth` | Encrypt and store, or decrypt for the owner. The secret is `BIRTH_DATA_KEY` |
| `delete_birth_data` | Removes birth, kundli and stars, and sets `kundliReady: false` |
| `report_user`, `block_user`, `unblock_user` | Reports (rate-limited to 20 a day), mutual blocks, closing pairs, cancelling dates and partner bookings, auto-pause |
| `start_verification`, `submit_verification` | A random pose and an upload path, then pending review (1 h cooldown after a rejection) |
| `export_my_data`, `delete_my_account` | DPDP access and erasure. Deleting closes pairs, shows "Deleted user", redacts your messages, removes files, anonymises your reports and deletes the auth user |
| `on_photo_uploaded` (Storage) | SafeSearch: adult or violence ≥ LIKELY, or racy VERY_LIKELY → removed + notice |
| `on_message_created` | Hide (text moved into a report) / warn / ok, then the usual push |
| `refresh_ages` | Finds today's birthdays by an HMAC tag, so encrypted docs still age |
| `propose_date` | Refuses closed chats and non-public first-date venues |

The admin panel's **Trust & safety** page (`/admin/safety`) has the selfie queue (signed 15-minute image URLs beside the profile photos, approve or reject) and the report queue (urgent first: dismiss, warn, suspend, lift pause).

---

## 4. Rules

- `users/{uid}`: `verified` and `suspended` are server-only.
- `private/birth`: no app access at all. `private/notices`: the owner reads. `private/consents`: the owner writes the checked shape with the server time. `private/safety` (trusted contact): owner only.
- `chats/{pair}/messages`: no new messages once the pair is `closed`.
- `blocks/{uid}/users/*` and `verifications/{uid}`: the owner reads, and only the server writes. `config/safety`: readable when signed in. `reports`: closed to the app.
- Storage `verifications/{uid}/{file}`: the owner can upload a JPEG under 5 MB. Nobody reads it from the app.
- New indexes: reports (reporter, target, status), verifications (status), plus single-field collection-group overrides for `private.bdayTag` and `messages.senderId`.

---

## 5. Moderation Lists

`functions/safety/moderation.py` is the source; `lib/features/safety/domain/text_check.dart` mirrors it, checked by `test/fixtures/text_check_vectors.json` (`python tools/safety/generate_fixtures.py`, also run in CI). The word list is short and specific on purpose, because false positives hurt in a dating chat. Add words there, regenerate the fixtures, and both sides follow.

---

## 6. Data

| Where | What |
|---|---|
| `users/{uid}/private/birth` | `{v, kid, nonce, ct, bdayTag}`. AES-GCM with the uid as associated data, so a copied doc won't open for anyone else |
| `users/{uid}/private/notices` | `items: [{kind, text, at}]` |
| `users/{uid}/private/consents` | `{terms, privacy, birthData, age18, at}` |
| `users/{uid}/private/safety` | `{trustedName, trustedPhone}` |
| `blocks/{uid}/users/{other}` | `{by, at, name}` on both sides |
| `reports/{id}` | `{reporter, target, reason, details, context, priority, status, createdAt}` |
| `verifications/{uid}` | `{status, pose, requestId, submittedAt, reviewedAt, reason}` |
| `config/safety` | `{firstDatePartnerOnly: bool}` |

---

## 7. Going Live

1. **Birth data key:** create it once and keep it safe. Losing it means everyone re-enters their birth details.
   ```powershell
   python -c "import base64,os;print(base64.urlsafe_b64encode(os.urandom(32)).decode())"
   firebase functions:secrets:set BIRTH_DATA_KEY
   ```
2. **Encrypt existing birth data** (people who signed up before Phase 9):
   ```powershell
   $env:BIRTH_DATA_KEY = "<same key>"
   python tools/admin/encrypt_birth_data.py --project <project-id>          # dry run
   python tools/admin/encrypt_birth_data.py --project <project-id> --apply
   ```
3. **Cloud Vision API:** enable it in Google Cloud for the project (billing on). Without it, photo checks are skipped and uploads still work.
4. **Deploy:** `firebase deploy --only functions,firestore:rules,firestore:indexes,storage`.
5. **Admin:** set `FIRESTORE_SYNC=1` on the backend so `/admin/safety` shows the queues. Its service account needs the `Service Account Token Creator` role to sign selfie URLs.
6. **Legal:** fill the `[placeholders]` in `assets/legal/*.md` (company name, address, Grievance Officer, refund hours) and have a lawyer review them. Publish the same texts on your website; the Play Store needs a privacy policy URL.
7. **Optional:** set `config/safety.firstDatePartnerOnly = true` once you have enough partner venues.

---

## 8. How to Run

```powershell
cd functions; python -m pytest -q          # 220 passed
cd ../backend; python -m pytest -q         # 27 passed
cd ..; flutter pub get; flutter test       # new: test/safety/safety_test.dart + 3 widget tests
```
Try it in demo mode: sign in with the demo account → Chats → Aditya → ⋮ → Report. Then Profile → Get verified, and Profile → Privacy & safety.

---

## 9. New and Changed Files

- **Server:** `functions/safety/` (crypto, birth, moderation, photos, reports, verify, account, first_dates); `main.py`, `matching/{feed,chat,store}.py`, `planner/dates.py`; `tests/test_safety.py`, `tests/fakes.py`.
- **Backend:** `services/bridge.py` (review queues), `routers/admin.py`, `templates/admin_safety.html`.
- **App:** `lib/features/safety/` (models, text check, repositories, providers, report sheet, verify screen, privacy & safety, share my date, legal, badge, notices). Updated: the chat, chats, feed card, matches, profile, planner, date card, onboarding birth step, login, router, models (`verified`, `closed`, moderation), the Firebase profile repo (birth through functions), and the demo repos.
- **Rules & config:** `firestore.rules`, `storage.rules`, `firestore.indexes.json`, rules tests, CI.
- **Tools & docs:** `tools/safety/generate_fixtures.py`, `tools/admin/encrypt_birth_data.py`, seed scripts (encrypted birth when the key is set), `assets/legal/*.md`.

---

## 10. Known Limitations

- The text filter is a word list, not a model. It won't catch every scam or subtle harassment, which is why reports exist.
- Verification is a human comparison, not liveness detection. A Play Integrity or face-match service could come later.
- Retention promises in the privacy policy (safety reports kept 3 years, backups 35 days) need a scheduled cleanup job, planned for Phase 10.
- Push notifications for safety notices aren't sent yet; people see them in the app.
- Account deletion is immediate but runs as one function call. For very large accounts, move it to a background task.
