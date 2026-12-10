# Starlit — Phase 4: Date Planner (Cafés & Dine-In)

> **Goal:** a matched pair gets places picked for *both* of them, and can invite, accept or reschedule a date right inside the chat.
> **Status:** Built. Server side fully tested here (68 Python tests). The Flutter app and the security-rules tests (now 20) need their first run on your machine. See §8.

---

## 1. Checklist

| Task (from the project plan) | Status |
|---|---|
| Venue data: 50 sample venues for the launch city | ✅ 50 fictional venues across 14 real Bengaluru neighbourhoods |
| Venue scoring for the pair, diet and allergies as hard filters | ✅ Done, on both sides (Python reference + Dart, checked against each other) |
| Plan tab: ranked venues with "why this place" chips | ✅ Done |
| Venue detail: menu highlights, price, hours, map, time slots | ✅ Done ("Open in Maps" opens Google Maps) |
| Date invite in chat → accept / decline / suggest another time | ✅ Done, as a live card inside the chat |
| My Dates (upcoming / past) | ✅ Done |
| Reminders: day before and 2 hours before | ✅ Done (every 15 minutes, push to both) |

---

## 2. How Places Are Picked

Both people's profiles go in, and places for the two of them come out:

```
Hard filters (a place is hidden if either fails):
  • Diet      veg/egg → needs veg options · vegan → vegan · jain → Jain · non-veg → anything
  • Allergies the place must be able to cater for everyone's allergies

Score (0–100% "fit"):
  35%  Cuisine   a cuisine you BOTH love = full · one of you loves = half
  20%  Diet      (always full once it passes the filter)
  15%  Vibe      shared vibe = full · one of you = 60%
  15%  Budget    each person: same band = full, one band off = half; averaged
  10%  Distance  from the midpoint between your two cities; 0 km = full, 15 km+ = none
   5%  Rating    3.0★ = 0 … 5.0★ = full
```

Each card also shows up to four **"why this place"** chips:
- You both love Italian
- Jain options / Pure veg kitchen
- Allergy-aware: nuts
- Rooftop vibe
- Fits both budgets
- 2.3 km from you both
- ★ 4.7

**Example from the tests:** a vegetarian and a non-vegetarian who both like Italian and cosy places get Italian trattorias at the top, every one with veg options, at 80%+ fit. A Jain diner with a nut allergy only ever sees places that offer Jain food and can handle nuts.

> The ranking runs on the phone, because both profiles are already readable there. The same logic exists in Python (`functions/planner/venues.py`), and 80 shared test cases keep the two in sync.

---

## 3. How a Date Gets Made

```
Arjun: Plan tab (or "Plan a date" in the chat) → picks a place → picks a time → "Invite Meera"
        │  propose_date()  checks: you're matched · the place exists · the time is a real slot
        │                          (open hours, on the half hour, ≥2h from now, ≤2 weeks out, not a closed day)
        │                          · no other date already in the works for this pair
        ▼
dates/{id}  status: proposed      +  chat card "Date invite: Bean & Bloom, Sat 6 Dec, 7:30 PM ✨"  → push to Meera
        │
Meera, in the chat card:  [I'm in]   [Another time]   [Decline]
        │  respond_date()
        ├─ accept   → status: accepted   "Said yes! See you at Bean & Bloom, Sat 6 Dec, 7:30 PM 🎉"
        ├─ counter  → new time, now it's Arjun's turn to reply
        ├─ decline  → status: declined
        └─ cancel   (either person, any time before the date)
        ▼
send_date_reminders (every 15 min) → "Date tomorrow ✨" and "Your date is in 2 hours ✨" to both
```

- **The chat card is live.** It reads the date document, so it always shows the current time and status, whoever changed it last. Each change also adds a short note to the chat ("Karan: Said yes! …"), which updates the chats list and sends a push through Phase 3's message function.
- **Only the server writes dates.** The app can't create, change or fake a date, or post a fake invite card. Tests check all three.
- **Time slots** come from the venue's opening hours: every 30 minutes, the last one an hour before closing. Times that suit both people's preferred time of day (brunch, afternoon, evening, late) are marked ✨.

---

## 4. Decisions

- **One date "in the works" per pair.** You can't stack invites; reply to or cancel the current one first. That keeps the chat clear and avoids double bookings.
- **No real table booking yet.** An accepted date is a confirmed plan between the two of you; the venue isn't told. Real reservations, deposits and partner confirmation are Phase 8 (payments + partners). The plan says this explicitly: "(pay, Phase 8)".
- **Fictional sample venues.** All 50 are invented names in real neighbourhoods (Indiranagar, Koramangala, Jayanagar…), with realistic hours, prices, menus, diet options and allergy info. Each one is marked *"Sample venue for testing"* in the app. Replace them with real partners before launch.
- **Bengaluru first.** Venues are matched by city name. Users in other cities see "We're starting in Bengaluru. More cities soon." Demo mode always uses the Bengaluru list.
- **Times are in the venue's time zone (IST)**, whatever the phone's time zone is, so an NRI planning from Dubai still sees "7:30 PM" as the café's 7:30 PM.

---

## 5. Data Added

| Path | Contains | Read | Write |
|---|---|---|---|
| `venues/{id}` | name, area, address, lat/lon, cuisines, vibes, dietOptions, allergyFriendly, priceBand, costForTwo, rating, opens/closes, closedOn, highlights | Signed-in users | Seed script / admin only |
| `dates/{id}` | pairId, users, people, venue snapshot, slot, proposedBy, status, history, reminders | The two people | Server only |
| Chat messages | `type: date_invite \| date_update`, `dateId` | Members | Server only (the app can still only send `text`) |

**New indexes:**
- `dates`: users (array-contains) + slot desc, for My Dates
- `dates`: status + slot, for reminders

---

## 6. Setup

```bash
python tools/seed/seed_venues.py --project starlit-dev        # put the 50 sample venues in Firestore
firebase deploy --only firestore:rules,firestore:indexes,functions
```

**Android:** "Open in Maps" needs this inside `<manifest>` in `android/app/src/main/AndroidManifest.xml`:

```xml
<queries>
  <intent>
    <action android:name="android.intent.action.VIEW" />
    <data android:scheme="https" />
  </intent>
</queries>
```

**iOS:** nothing extra is needed for https links.

---

## 7. New and Changed Files

```
functions/
├── planner/venues.py          # scoring, hard filters, slots, slot formatting
├── planner/dates.py           # propose / respond / cancel, reminders
├── matching/store.py          # + venues & dates storage (atomic date + chat card)
├── main.py                    # + propose_date, respond_date, send_date_reminders
└── tests/test_planner.py      # 21 tests
tools/seed/seed_venues.py      # 50 sample venues → assets + Firestore
tools/planner/generate_fixtures.py
assets/data/venues_bengaluru.json
lib/features/planner/
├── domain/venue.dart, venue_scoring.dart (Taste, scoring, slots, formatting), date_plan.dart
├── data/venue_repository.dart, firebase_dates_repository.dart, demo_dates_repository.dart
├── application/planner_providers.dart
└── presentation/planner_screen.dart, venue_detail_screen.dart,
                 widgets/venue_card.dart, slot_picker.dart, date_card.dart
lib/features/chat/…            # date cards + notes in the chat; ChatMessage.dateId
lib/app/router.dart            # /plan/venue/:venueId?with={pairId}
firestore.rules, firestore.indexes.json, tests/rules (+3 tests)
test/planner/planner_test.dart # 140 shared cases vs Python + demo flow
test/widget_test.dart          # + match → chat → plan → venue → time → invite → "Confirmed 🎉"
```

---

## 8. How to Run

```bash
flutter pub get && flutter analyze && flutter test       # 10 Dart test files
cd functions && python -m pytest -q                       # 68 tests
cd tests/rules && npm install && npm test                 # 20 rules tests (Java 21)
flutter run
```

**Try it in demo mode:**
1. Sign in (OTP `123456`) and finish signup.
2. Like **Karan** → **Say hi** → open the chat → **Plan a date**.
3. Tap the top place → pick a time → **Invite Karan**.
4. In the chat, the card reads *Waiting for Karan*. Two seconds later he says yes and it turns *Confirmed 🎉*.
5. Check **Plan → My dates**.

> **Same caveat as before:** Flutter's servers and the Firebase emulator were blocked where this was built, so the Dart code and the rules tests haven't run yet. All imports, types and lint-sensitive patterns were checked mechanically, and the server logic is fully tested. If anything fails, paste the output and I'll fix it.

---

## 9. Known Limitations

- **Not run yet:** the Dart code and the rules tests (§8).
- **Rare double-invite race:** if both people send an invite at the very same moment, both could get through. Very unlikely; a Firestore transaction can close it if it ever shows up.
- **"Past" dates stay "accepted".** The "We met 💕" confirmation that marks a date as happened is Phase 6.
- **No venue photos yet.** Cards use an icon; add photos when real partner venues come in.
- **Distance is still city to city** (Phase 2 decision), so places are ranked from the midpoint of your two cities' centres.

---

## 10. Next: Phase 5 — Flowers & Chocolates

- [ ] Sample flowers + chocolates catalogue (with tags: roses, lilies, dark, no nuts…)
- [ ] Personalised picks from your *match's* "little things" (their favourite flowers, chocolate type, allergies)
- [ ] An add-on step when sending or accepting a date ("Have these waiting at your table 🌹🍫")
- [ ] Cart + order summary on the date
- [ ] Order status on the date card ("🌹 Roses will be waiting at your table")
