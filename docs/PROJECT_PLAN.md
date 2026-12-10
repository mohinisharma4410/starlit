# Starlit — Kundli-Matched Dating + Date Planner App

> **Working name:** Starlit. Rename anytime.
> **Platform:** Flutter (Android + iOS)
> **Backend:** Firebase first → Python (FastAPI) added in Phase 8 for partners, bookings & payments

---

## 1. The Idea in One Paragraph

Users sign up with their birth details, food tastes and date preferences. Behind the scenes we compute their kundli and run **Ashtakoota Guna Milan (36 gunas)** against other users, then show matches **sorted by match %**, described in warm, friendly language instead of astrology jargon. Once two people match, a **Date Planner** suggests cafés and dine-in spots based on *both* people's food preferences, lets them book a table, and add **flowers** and **chocolates** to be ready at the venue. After the **first date is confirmed**, a **Day-Out Itinerary Planner** unlocks so they can plan a full day together.

---

## 2. Core Principles

1. **Kundli logic stays in the back.** Users never see "guna", "dosha", "Nadi" or "18/36". They see a % and a vibe line.
2. **No one feels rejected.** Low scores and doshas get soft, positive framing.
3. **The date is the product.** Matching gets people in. Planning, booking and add-ons keep them (and earn revenue).
4. **Privacy first.** Birth date, time and place are sensitive. Only derived values are used for matching; raw birth data is never shown to others.

---

## 3. Tech Stack

| Layer | Choice | Why |
|---|---|---|
| App | Flutter 3.x, Dart 3 | One codebase, Android + iOS |
| State management | Riverpod | Testable, scales well |
| Navigation | go_router | Deep links, tabs, guarded routes |
| Auth | Firebase Auth (phone OTP + Google) | Phone OTP is the norm in India |
| Database | Cloud Firestore | Realtime chat, simple scaling |
| Files | Firebase Storage | Profile photos |
| Server logic | Cloud Functions (**Python** runtime) | Match scoring, unlock rules, notifications. Keeps Python in the stack from day one |
| Push | Firebase Cloud Messaging | Match, message and booking alerts |
| Kundli engine | `jyotish` Flutter package (Ashtakoota + Manglik) or `kalagana` (Python) in Cloud Functions | Verified in Phase 0 spike |
| Kundli chart UI | `kundali_chart` package | Optional "see my chart" screen |
| Maps / places | Google Maps + Places API | Venue discovery, distance |
| Payments (Phase 8) | Razorpay | UPI, cards, India-first |
| Partner backend (Phase 8) | FastAPI + PostgreSQL | Venue partners, inventory, bookings, commissions |
| Analytics / crashes | Firebase Analytics + Crashlytics | |

---

## 4. App Structure (Tabs)

```
Bottom navigation
├── 💫 Matches      → feed sorted by match %, profile cards, like / pass
├── 💬 Chats        → conversations with mutual matches
├── 📅 Plan a Date  → cafés & dine-in, flowers, chocolates, bookings
├── 🗺️ Day Out      → itinerary planner (🔒 locked until first date confirmed)
└── 👤 Profile      → my profile, preferences, settings, safety
```

### Folder structure

```
lib/
├── main.dart
├── app/                 # router, theme, app shell
├── core/                # constants, utils, error handling, extensions
├── features/
│   ├── auth/
│   ├── onboarding/      # profile building wizard
│   ├── kundli/          # engine wrapper, guna tables, % + vibe mapping
│   ├── matches/         # feed, cards, like/pass
│   ├── chat/
│   ├── planner/         # cafés, booking, flowers, chocolates, cart
│   ├── itinerary/       # day-out planner (locked feature)
│   ├── profile/
│   └── safety/          # report, block, verification
└── shared/              # widgets, models, services
```

Each feature folder: `data/` (repositories, DTOs) · `domain/` (models, logic) · `presentation/` (screens, widgets, providers).

---

## 5. Onboarding — What We Collect

| Step | Fields | Used for |
|---|---|---|
| 1. Basics | Name, gender, interested in, photos (2–6), short bio | Profile & filters |
| 2. Birth details | Date of birth, **time of birth** (with "I don't know exact time" option), **place of birth** (autocomplete → lat/long + timezone) | Kundli |
| 3. Food & taste | Veg / non-veg / vegan / Jain, favourite cuisines (multi-select), coffee or chai, sweet tooth level, allergies | Café suggestions |
| 4. Date style | Budget per date (₹ bands), vibe (cosy, rooftop, live music, quiet, outdoorsy), preferred time (brunch / evening / late) | Venue ranking |
| 5. Little things | Favourite flowers, chocolate preferences (dark / milk / no nuts…), hobbies & interests | Flowers, chocolates, itinerary |
| 6. Location | Current city / area, max distance | Feed filtering, venue distance |

**Unknown birth time:** compute with 12:00 noon, flag the profile `birthTimeApprox = true`, and slightly soften the match label. The moon moves about 13° a day, so the nakshatra can change during the day.

---

## 6. Kundli Matching Logic (Backend Only)

### 6.1 At signup — compute once, store on the profile

From birth date, time and place:
- Moon sign (rashi)
- Moon nakshatra + pada
- Mars house from Lagna and Moon → `isManglik`

Store these **derived values only** in a private `kundli` sub-document.

### 6.2 Matching = table lookup (fast and cheap)

Ashtakoota only needs both people's **moon nakshatra + rashi**, so scoring a pair is a lookup with no heavy astronomy. That means we can score hundreds of candidates instantly.

| Koota | Max points | Friendly name shown in app |
|---|---|---|
| Varna | 1 | Shared values |
| Vashya | 2 | Natural pull |
| Tara | 3 | Luck together |
| Yoni | 4 | Physical chemistry |
| Graha Maitri | 5 | Mind connection |
| Gana | 6 | Temperament match |
| Bhakoot | 7 | Emotional bond |
| Nadi | 8 | Long-term harmony |
| **Total** | **36** | |

### 6.3 Score → % → vibe

`matchPercent = round(gunaScore / 36 × 100)`

| Guna score | % shown | Tag | Example line |
|---|---|---|---|
| 28–36 | 78–100% | ✨ Written in the stars | "Your energies just *click*." |
| 21–27 | 58–77% | 💫 Beautiful vibe | "You two balance each other out." |
| 18–20 | 50–57% | 🔥 Sparks with potential | "Worth a coffee to find out." |
| < 18 | < 50% | 🌙 Unexpected pair | "Opposites can attract." |

- The profile card shows the **top 2 strongest kootas** as highlights, e.g. "Mind connection is rare · Emotional bond runs deep 💞".
- **Manglik:** never shown as a label. If one partner is Manglik and the other isn't, apply a small internal score adjustment (configurable), with no warning text.
- **Language:** we say "your moon signs are in harmony" / "your stars align", not "sun sign", because the math is moon-based.
- All tagline text lives in a remote config file so copy can be changed without an app update.

### 6.4 Feed ranking

```
candidates = users matching filters (gender, age range, city, distance, not blocked, not already swiped)
for each candidate: compute matchPercent (cached per pair)
sort by: matchPercent DESC, then recency of activity, then distance
```

Pair scores are cached in `matchScores/{uidA_uidB}` (sorted uid pair), so they're computed only once.

---

## 7. Date Planner Logic

### 7.1 Venue suggestion score

For a matched pair, rank each venue by:

```
venueScore =
    0.35 × cuisineOverlap(venue, userA ∪ userB favourites, weighted to shared ones)
  + 0.20 × dietFit(venue, both diets)            // hard filter: veg-only person → venue must have veg options
  + 0.15 × vibeMatch(venue tags, both vibes)
  + 0.15 × budgetFit(venue price band, both budgets)
  + 0.10 × distanceScore(midpoint of both users)
  + 0.05 × rating
```

Allergies and diet are **hard filters**, not weights.

### 7.2 Flowers & chocolates
- Shown as add-ons during booking: "Have these waiting at your table 🌹🍫"
- Suggestions are personalised from the *other person's* favourites (their favourite flowers, chocolate type, no-nut flags).
- Delivered to the booked venue for the booked time slot.

### 7.3 Booking flow
```
Pick venue → pick date & time slot → add flowers/chocolates (optional)
→ send date invite to match → match accepts → confirm booking → (pay, Phase 8)
→ reminder notifications → date day
```

### 7.4 First-date confirmation → unlock Day Out
A date counts as "happened" when **both** of these are true:
1. The booking time has passed, and
2. **Both** users tap "We met! 💕" (or scan a venue QR check-in code in Phase 8)

Then a Cloud Function sets `pairs/{pairId}.dayOutUnlocked = true` and both users get the "Day Out unlocked 🗺️" celebration screen.

---

## 8. Day-Out Itinerary Planner (Unlocked Feature)

- Choose a date, start and end time, and a vibe (adventure, chill, foodie, culture).
- Auto-builds a timeline: e.g. brunch → museum / park → shopping → sunset spot → dinner.
- Uses both users' interests, food preferences and budget, with travel time between stops.
- Drag to reorder, swap a stop, add custom stops.
- Shared and editable by both people in realtime; either can suggest changes.
- Can book the restaurant stops through the same planner flow.

---

## 9. Firestore Data Model

```
users/{uid}
  name, gender, interestedIn, bio, photos[], city, geo, ageRange, maxDistanceKm
  foodPrefs { diet, cuisines[], coffeeOrChai, sweetTooth, allergies[] }
  datePrefs { budgetBand, vibes[], preferredTimes[] }
  littleThings { flowers[], chocolates[], hobbies[] }
  verified, createdAt, lastActiveAt

users/{uid}/private/kundli          // readable only by Cloud Functions
  rashi, nakshatra, pada, isManglik, birthTimeApprox

matchScores/{uidA_uidB}
  gunaScore, percent, kootaBreakdown{}, tag, highlights[]

swipes/{uid}/outgoing/{targetUid}   { action: like|pass, at }

pairs/{pairId}                      // created on mutual like
  users[2], matchPercent, createdAt, dayOutUnlocked, firstDateId

chats/{pairId}/messages/{msgId}     { from, text, at, type }

venues/{venueId}
  name, geo, address, cuisines[], dietOptions[], vibes[], priceBand, rating,
  photos[], timeSlots, isPartner

shopItems/{itemId}                  { type: flower|chocolate, name, price, tags[], vendorId, photos[] }

dates/{dateId}
  pairId, venueId, slot, addOns[], status: invited|accepted|confirmed|completed|cancelled,
  metConfirmations { uidA: bool, uidB: bool }

itineraries/{itineraryId}
  pairId, date, stops[{ placeId, start, end, note }], updatedBy, updatedAt

reports/{reportId}                  { by, against, reason, at }
```

**Security rules:** users read only their own private data; `matchScores` and `pairs` are readable only by the two users involved; `dayOutUnlocked` is writable only by Cloud Functions.

---

## 10. Phases & Tasks

### Phase 0 — Setup & Kundli Spike (Week 1) ✅ see PHASE_0.md
**Goal:** project skeleton runs, and we prove the kundli engine gives correct scores.

- [x] Create Flutter project, set up flavours (dev / prod)
- [x] Add Riverpod, go_router, lint rules, folder structure
- [x] Create Firebase project; connect Android + iOS (FlutterFire CLI)
- [x] Design tokens: colours, typography, spacing (romantic and celestial theme, light + dark)
- [x] **Kundli spike:** test `jyotish` (Dart) vs `kalagana` (Python Cloud Function)
  - [x] Compute moon rashi + nakshatra for 10 known birth charts
  - [x] Compare guna scores against Drik Panchang / AstroSage for 10 known pairs
  - [x] Pick the engine; document the choice
- [x] Set up CI (GitHub Actions: analyze + test)

**Done when:** app launches with empty tabs, and the engine matches reference scores on all 10 test pairs.

---

### Phase 1 — Auth & Profile Building (Weeks 2–3) ✅ see PHASE_1.md
**Goal:** a user can sign up and finish the full onboarding wizard.

- [x] Phone OTP login + Google sign-in
- [x] Onboarding wizard (6 steps, progress bar, back/next, save draft)
  - [x] Basics + photo upload (crop, compress, upload to Storage)
  - [x] Birth details: date picker, time picker + "don't know" toggle, place autocomplete → lat/long/timezone
  - [x] Food & taste chips
  - [x] Date style chips + budget slider
  - [x] Little things (flowers, chocolates, hobbies)
  - [x] Location permission + city/distance
- [x] On finish: Cloud Function computes kundli → writes `private/kundli`
- [x] Profile tab: view + edit profile (re-compute kundli if birth details change)
- [x] Firestore security rules v1

**Done when:** a new user completes onboarding, and their kundli data appears in Firestore.

---

### Phase 2 — Match Engine & Feed (Weeks 4–5) ✅ see PHASE_2.md
**Goal:** users see other people sorted by match %.

- [x] Ashtakoota scoring function + unit tests for all 8 kootas
- [x] Score → % → tag → highlight mapping
- [ ] Vibe copy in Remote Config (still hard-coded; move before launch)
- [x] Candidate query (filters: gender, age, distance, city, not swiped, not blocked)
- [x] ~~Pair score caching in `matchScores`~~ replaced by scoring on request (cheaper; see PHASE_2.md §4)
- [x] Matches feed UI: card stack or scrollable list, big % ring, vibe line, top 2 highlights
- [x] Profile detail view with friendly koota breakdown bars
- [x] Like / pass + mutual like → create `pairs` doc + "It's a match ✨" screen
- [x] Seed script: 200 fake users with varied birth data for testing

**Done when:** the feed shows real computed %, sorted correctly, and mutual likes create a pair.

---

### Phase 3 — Chat (Week 6) ✅ see PHASE_3.md
**Goal:** matched pairs can talk.

- [x] Chats list (last message, unread badge)
- [x] Realtime chat screen (text, emoji, timestamps, read receipts)
- [x] Push notifications for new messages and new matches
- [x] "Plan a date with {name}" shortcut button inside the chat

**Done when:** two test devices can chat in realtime with push notifications.

---

### Phase 4 — Date Planner: Cafés & Dine-In (Weeks 7–8) ✅ see PHASE_4.md
**Goal:** a pair gets personalised venue suggestions and can send a date invite.

- [x] Venue data: seed 50 sample venues for one launch city (JSON → Firestore)
- [x] Venue scoring function (Section 7.1) with diet/allergy hard filters
- [x] Planner tab: pick a match → ranked venue list with "why this place" chips ("You both love Italian 🍝")
- [x] Venue detail: menu highlights, price band, map, time slots (photos come with real partner venues)
- [x] Date invite flow: pick slot → send invite in chat → accept / decline / suggest another time
- [x] My Dates screen (upcoming, past)
- [x] Reminder notifications (day before, 2 hours before)

**Done when:** a pair can pick a suggested café and both see a confirmed upcoming date.

---

### Phase 5 — Flowers & Chocolates (Week 9) ✅ see PHASE_5.md
**Goal:** add-ons can be attached to a date.

- [x] Seed sample flowers + chocolates catalogue (with tags: rose, lily, dark, no-nuts…)
- [x] Personalised picks based on the *match's* "little things"
- [x] Add-on step from the date card (in chat and My Dates)
- [ ] Standalone browse section (not needed yet: surprises are always for a specific date)
- [x] Cart + order summary attached to the date
- [x] Order status on the date card ("🌹 Roses will be waiting at your table")

**Done when:** a booked date can carry flower/chocolate add-ons with personalised suggestions.

---

### Phase 6 — First Date Confirmation & Day-Out Unlock (Week 10) ✅ see PHASE_6.md
**Goal:** the itinerary planner unlocks only after a real first date.

- [x] After the slot time passes: "How did it go? Did you meet?" prompt to both users
- [x] "We met 💕" confirmation from both → Cloud Function sets `dayOutUnlocked`
- [x] Locked state UI on the Day Out tab (blurred preview + "Unlocks after your first date")
- [x] Unlock celebration animation
- [x] Optional private feedback (collected; used for venue suggestions later)

**Done when:** Day Out stays locked until both confirm, then unlocks for that pair only.

---

### Phase 7 — Day-Out Itinerary Planner (Weeks 11–12) ✅ see PHASE_7.md
**Goal:** pairs can plan a full day out together.

- [x] Inputs: date, start/end time, vibe, budget
- [x] Auto-generate timeline from places + both users' interests, with travel time between stops
- [x] Timeline UI: drag to reorder, swap stop, add custom stop, notes
- [x] Realtime shared editing for both users + "suggested a change" notifications
- [x] Map view of the whole route (drawn map + open in Google Maps)
- [x] Book restaurant stops through the planner flow (sample venues; real bookings in Phase 8)

**Done when:** a pair can generate, edit and share a full-day plan in realtime.

---

### Phase 8 — Python Backend, Real Partners & Payments (Weeks 13–16) ✅ software done, see PHASE_8.md
**Goal:** move from sample data to real venues, real bookings and revenue.

- [x] FastAPI service + PostgreSQL (partners, inventory, bookings, payouts)
- [x] Partner onboarding: cafés, florists, chocolate shops (admin panel)
- [x] Real time-slot availability + booking confirmation from venues
- [x] Google Places API for discovery of non-partner venues (itinerary stops)
- [x] Razorpay payments: table deposit, add-ons, refunds on cancellation
- [x] Commission tracking per booking/order
- [x] Venue QR check-in → alternative first-date confirmation
- [x] Webhooks: Razorpay → FastAPI → Firestore status updates

**Done when:** a real user can book and pay at a real partner café with real flowers delivered.

---

### Phase 9 — Trust & Safety (runs alongside Phases 3–8, must finish before launch) ✅ see PHASE_9.md
- [x] Selfie / photo verification badge
- [x] Report & block (from profile, chat and date screens)
- [x] Content moderation for photos and chat (Cloud Vision / text filters)
- [x] Share-my-date with a trusted contact (venue + time)
- [x] Only public, partner venues for first dates
- [x] Privacy policy, terms, data deletion flow (DPDP Act compliance in India)
- [x] Birth data encryption + no raw birth data exposed to other users

---

### Phase 10 — Polish, Testing & Launch (Weeks 17–18) ✅ software done, see PHASE_10.md + RELEASE.md
- [x] Unit tests: kundli scoring, venue scoring, unlock rules
- [x] Widget + integration tests for onboarding, feed, booking
- [x] Performance: image caching, pagination, feed pre-fetch
- [x] Animations & micro-interactions (match reveal, % ring, unlock)
- [ ] Beta with 100–200 users in one city (Firebase App Distribution / TestFlight): tooling ready, see RELEASE.md §4
- [ ] Fix beta feedback: triage in admin → Beta
- [ ] Play Store + App Store listings, screenshots, release: drafts, icon, screenshot test and site ready (docs/store/)

---

## 11. Timeline Summary

| Phase | What | Weeks |
|---|---|---|
| 0 | Setup & kundli spike | 1 |
| 1 | Auth & profile building | 2–3 |
| 2 | Match engine & feed | 4–5 |
| 3 | Chat | 6 |
| 4 | Date planner: cafés | 7–8 |
| 5 | Flowers & chocolates | 9 |
| 6 | First-date unlock | 10 |
| 7 | Day-out itinerary | 11–12 |
| 8 | Python backend, partners, payments | 13–16 |
| 9 | Trust & safety | parallel, before launch |
| 10 | Polish & launch | 17–18 |

**MVP cut (if you want to launch faster):** Phases 0–4 + the safety basics from 9 ≈ **8–9 weeks**. Flowers, chocolates, unlock and itinerary come in v1.1.

---

## 12. Risks & How We Handle Them

| Risk | Mitigation |
|---|---|
| Not enough users in one city (empty feed) | Launch in **one city** only; campus and community launches; waitlist |
| Venue partners hard to sign | Start with sample + Google Places venues; sign 10–15 partner cafés before Phase 8 |
| Unknown birth times hurt accuracy | Noon default + approx flag + softer labels |
| Low scores feel like rejection | Never show raw gunas; positive framing for every band |
| Safety on in-person dates | Verification, public venues, share-my-date, report/block |
| Sensitive data (birth details) | Store derived values for matching, encrypt raw data, clear consent |

---

## 13. Open Decisions

- [ ] Final app name + logo
- [ ] Launch city
- [ ] Card-stack swipe vs scrollable list for the feed
- [x] Should the % be shown before or only after a mutual like? → **Before** (PHASE_2.md §4)
- [ ] Monetisation mix: booking commission, add-on margin, premium (see who liked you, unlimited likes)
- [ ] Kundli engine: Dart on-device vs Python Cloud Function (decided in Phase 0)

---

## 14. Next Step

Start **Phase 0**: create the Flutter project, wire Firebase, and run the kundli spike against 10 known birth-chart pairs.
