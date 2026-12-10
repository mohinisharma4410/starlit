# Google Play listing (draft)

Paste these into Play Console → **Grow → Store presence → Main store listing**. The limits are Play's.

## App details

| Field | Text |
|---|---|
| App name (30) | Starlit: Kundli Match & Dates |
| Short description (80) | Meet people your stars align with. We plan the perfect first date for two. |
| Category | Dating |
| Tags | Dating, Astrology |
| Contact email | support@starlit.app |
| Website | https://<your-project>.web.app |
| Privacy policy | https://<your-project>.web.app/privacy |

## Full description (4000)

Find someone your stars align with, then go on a date you'll both love.

Starlit matches you using Ashtakoota, the traditional Vedic way of comparing two birth charts, and turns the result into something simple: a match percentage and a few friendly words about why you click. Your birth details stay encrypted and private. Nobody ever sees them, only how well your stars align.

✨ MATCHED BY THE STARS
• See people sorted by how well your stars align
• Tap a match to see why: shared nature, temperament, the little things
• Shared tastes count too: cuisines, date vibes and hobbies you both love

☕ DATES, PLANNED FOR TWO
• Cafés and restaurants picked for both of your tastes, diets and budget
• Invite with a time that actually works, and reserve your table in the app
• Surprise them: flowers or chocolates waiting at the table, from local shops

🗺️ UNLOCK DAY OUT
• After your first date, plan a whole day together: brunch, a walk, a show, dinner
• Edit it together, book tables and follow the route on a map

🛡️ SAFETY FIRST
• Selfie verification badges
• First dates only at busy public places
• Share your date plan with a friend in one tap
• Report or block from anywhere; our team reviews every report
• Messages asking for money get a safety warning

Starlit is for people 18 and over. Now in Bengaluru, with more cities soon.

## Graphics

- App icon: `assets/brand/icon.png` (512×512 export: resize the 1024 file)
- Feature graphic: `assets/brand/feature_graphic.png` (1024×500)
- Phone screenshots (2–8, 16:9 or 9:16, min 1080 px): run the screenshot test (docs/RELEASE.md §5) and use `screenshots/02_matches.png`, `03_why_you_match.png`, `05_chat_with_dates.png`, `06_plan_a_date.png`, `07_day_out.png`, `08_profile.png`

## App content (Policy → App content)

| Section | Answer |
|---|---|
| Privacy policy | the hosted /privacy URL |
| App access | **Some features need sign-in.** Give reviewers the demo login: phone +91 99999 00001, code 123456. This only works if that number is a Firebase **test phone number** (Authentication → Sign-in method → Phone → Phone numbers for testing) and you ran `tools/seed/seed_demo_accounts.py` on the production project |
| Ads | No ads |
| Content rating | IARC questionnaire: category "Social networking / dating". Users interact and share info: Yes. Shares location: No (city only). Digital purchases: Yes (deposits, flowers & chocolates). Expect a rating of 18+ / Mature |
| Target audience | 18 and over only |
| News app | No |
| Government app | No |
| Financial features | None (payments go through Razorpay; no loans or trading) |
| Health | None |
| Data safety | see below |
| Account deletion | In-app: Profile → Privacy & safety → Delete my account. Web: the hosted /delete-account URL |

## Data safety form

All data is encrypted in transit. Users can ask for deletion (in the app and on the web page).

| Data type | Collected | Shared | Optional? | Why |
|---|---|---|---|---|
| Name | Yes | No (shown to matches, which Play doesn't count as sharing) | Required | App functionality |
| Phone number | Yes | No | Required (or Google sign-in email) | Account management |
| Email address | Yes, with Google sign-in | No | Optional | Account management |
| Date of birth / birth time & place ("Other personal info") | Yes | No | Required | App functionality (matching) |
| Gender, sexual orientation ("Other info") | Yes | No | Required | App functionality |
| Approximate location (city you choose) | Yes | No | Required | App functionality |
| Photos | Yes | No | Required | App functionality, Fraud prevention (verification selfie) |
| Messages (in-app) | Yes | No | Optional | App functionality, Safety (moderation) |
| Purchase history | Yes | Yes: with the venue or shop you book | Optional | App functionality |
| Crash logs / diagnostics | Yes | No | Required | Analytics (stability) |
| App interactions (likes, matches) | Yes | No | Required | App functionality |
| Device IDs (push token) | Yes | No | Optional | App functionality (notifications) |

Payment card / UPI details are handled by Razorpay, not Starlit. Say so in the form ("processed by a payment processor").

## Before you press "Send for review"

- [ ] Target SDK 36 (Android 16): Play has blocked new apps and updates below API 36 since 31 Aug 2026. Flutter's default `targetSdk` follows the Flutter version: check `android/app/build.gradle.kts`
- [ ] Signed with your upload key (docs/RELEASE.md §2); Play App Signing on
- [ ] **New personal developer accounts:** Play asks for a closed test with at least 12 testers for 14 days before production. Your beta group covers this (docs/RELEASE.md §4)
- [ ] Demo login works on the production project
- [ ] Legal pages hosted, `[placeholders]` filled, reviewed by a lawyer
