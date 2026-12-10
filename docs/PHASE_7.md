# Starlit — Phase 7: Day Out Itinerary Planner

> **Goal:** once a pair has met, they can plan a whole day out together.
> **Status:** Built. The server side is fully tested here (184 Python tests, 84 of them new). The Flutter app and the security-rules tests (now 29) need their first run on your machine. See §8.

---

## 1. Checklist

| Task (from the project plan) | Status |
|---|---|
| Inputs: date, start/end time, mood, budget | ✅ Any day in the next 2 weeks, 3–14 hours long, between 7:00 AM and 11:30 PM |
| Auto-generated timeline from places + both people's interests, with travel time | ✅ Meals at mealtimes, things to do in between, travel between every stop |
| Timeline: drag to reorder, swap a stop, add your own stop, notes | ✅ Times re-flow straight away after every change |
| Realtime shared editing + "suggested a change" notifications | ✅ Both people edit the same plan live; the other gets a push, at most one every 10 minutes |
| Map view of the whole route | ✅ A drawn map of the day, plus **Open the route in Google Maps** |
| Book restaurant stops from the planner | ✅ **Book a table** on any meal stop, posted in the chat |

**Done when** "a pair can generate, edit and share a full-day plan in realtime" ✅

---

## 2. How a Day Is Built

`functions/itinerary/engine.py` builds the day (the app's demo mode uses an exact Dart copy, checked against shared test data).

It walks through the day from the start time:

1. **Is it mealtime?** Brunch 9:00–11:30, lunch 12:30–2:30, coffee 4:00–5:30, dinner 7:00–9:30. If so, it picks a place to eat:
   - the right kind of place for the meal (a café for coffee, not fine dining)
   - it suits **both** diets and allergies (the Phase 4 rules)
   - it's open the whole time
   - it scores well for both of you (the Phase 4 venue fit) and is close by
2. **Otherwise, something to do**, scored on:

   | What counts | Weight |
   |---|---|
   | Your **hobbies** (both of you > one of you) | 25% |
   | The **mood** you picked | 25% |
   | How close it is to the last stop | 25% |
   | Right time of day (sunset spots at sunset) | 15% |
   | Your date vibes (outdoorsy, live music, ...) | 10% |

   A second park straight after a park loses points, so the day has variety.
3. **Travel** between stops: 10 min to get going + 1.4 × the straight-line distance at 22 km/h, rounded up to 5 minutes. No hop over an hour.
4. **Budget:** Easy (≤ ₹3,000 for two), Comfy (≤ ₹6,000) or Splurge. One meal can't eat more than its share of the budget (dinner gets the most), so there's money left for dinner.
5. Up to **6 stops**. Slots are kept free for meals still to come, and nothing is booked that would make you miss one.

**Times are never stored.** Each stop has a length and, sometimes, a "not before" time (a meal window, an opening time or a booked table). The timeline is worked out from those every time, so moving a stop re-flows the whole day for both of you. Gaps show as *free time*.

---

## 3. Editing Together

Both of you can change the plan at any time:

| Action | How |
|---|---|
| **Reorder** | Hold and drag a stop |
| **Swap** | ⋮ → *Swap for something else*: up to 5 places that fit that time slot and aren't in the plan yet (places to eat for a meal stop, things to do otherwise) |
| **Note** | ⋮ → *Add a note* ("Bring a jacket"). You both see it |
| **Remove** | ⋮ → *Remove*. If it had a table booked, you're asked first and the table is released |
| **Add** | **Add a stop**: your own ("Ice cream walk", 30 min–2 h), or a suggestion that fits the end of the day |
| **New plan** | ✨ in the top bar, then pick the day again. Replaces the plan and releases any tables |

**How it stays in sync:**
- Each edit is applied to the *latest* version of the plan in a Firestore transaction. If you both edit at once, both changes land, and neither overwrites the other.
- The other person sees the change live, with a message like *"Karan moved Silver Oak Park earlier ✏️"*.
- The header shows the last change: *"Last change: Karan added a note to Indigo Wall Gallery"*.
- **Push notifications:**
  - *"Meera planned your Day Out 🗺️"* when a plan is made.
  - *"Meera suggested a change ✏️"* for edits, at most once every 10 minutes so a busy editing session doesn't spam.
  - Tapping either opens the plan directly.

**Warnings on stops** if a change makes something not work: *Closed that day*, *Won't be open yet*, *Closes before you leave*, *Runs past the end of your day*, *Your table is booked for another time*.

---

## 4. Booking a Table

Tap **Book a table** on a meal stop:
- The table is booked for the time the plan reaches that stop, rounded up to the half hour (12:35 → 1:00 PM). The stop then waits for that time.
- The same rules as Phase 4 dates apply: open, at least 2 hours ahead, within 14 days. Otherwise you'll see *"Basil & Burrata can't take a booking then. Try moving it to another time."*
- A note goes into your chat: *"Table booked at Little Napoli for our Day Out: Sat 12 Dec, 1:00 PM 🍽️"*.
- If you remove that stop, or make a new plan, the table is released and the chat says so.

> These are **sample** venues, so "booked" isn't sent to a real restaurant yet. Real partner bookings are Phase 8.

---

## 5. Map

The 🗺️ button switches to the map:
- **The drawn map:** the stops are numbered and joined in order, placed by their real positions (north up). It needs no map key and no internet, and it works in demo mode. Stops you added yourself have no location, so they're listed as *not on the map*.
- **Open the route in Google Maps:** the whole day as one multi-stop route, with street directions.

---

## 6. Data and Security

| Path | What | Who writes |
|---|---|---|
| `activities/{id}` | Things to do (32 fictional Bengaluru spots: parks, lakes, galleries, workshops, games, live music, ...) | Seed script only |
| `dayOuts/{pairId}` | The shared plan: `inputs`, `stops[]`, `bookings{}`, `version`, `lastChange` | `generate_day_out` creates it. **Members edit `stops` only.** `book_day_out_stop` and the trigger write the rest |

The security rules check every edit by a member:
- The edit changes only `stops`, `version`, `lastChange`, `updatedBy` and `updatedAt`.
- `version` goes up by exactly 1.
- The edit names you as the editor, with the server's time.
- `lastChange.kind` is `edit` (only the server can say "book").
- There are at most 10 stops.
- Nobody can create or delete a plan, book a table, or change the day's inputs from the app.
- Reading is checked against the **pair**, so you can open the screen before a plan exists.

**New server pieces:**
- `generate_day_out` (callable)
- `book_day_out_stop` (callable)
- `on_day_out_written` (trigger): releases tables for removed stops and sends the push notifications

---

## 7. Setup

```bash
python tools/seed/seed_activities.py --project starlit-dev   # writes the 32 sample activities
firebase deploy --only firestore:rules,functions
```

---

## 8. How to Run

```bash
flutter pub get && flutter analyze && flutter test       # 12 Dart test files
cd functions && python -m pytest -q                       # 184 tests
cd tests/rules && npm install && npm test                 # 29 rules tests (Java 21)
flutter run
```

**Try it in demo mode:**
1. Get Day Out unlocked with Karan as in Phase 6: like → *Say hi* → *Plan a date* → invite → *Demo: skip to after the date* → **We met 💕**.
2. Go to **Day Out → Day Out with Karan**.
3. Pick a mood (try **Artsy**) and tap **Plan our day ✨**.
4. About 3 seconds later, Karan (demo) adds a note to one of the stops. It appears live with a message.
5. Try the other edits:
   - Drag a stop to reorder.
   - ⋮ → **Swap for something else**.
   - **Book a table** on lunch.
   - **Add a stop** of your own.
   - Tap 🗺️ for the map.

> **Same caveat as before:** the Dart code and the rules tests haven't run here. Everything was checked for imports, types and lint patterns, and the Dart engine is checked against 60 sample days, 40 trips and 10 input checks from the Python engine. If anything fails, paste the output.

---

## 9. New and Changed Files

```
functions/itinerary/engine.py          # builds the day, schedule, travel time, checks, warnings
functions/itinerary/dayout.py          # generate / book / change trigger
functions/matching/store.py            # + venues_in, activities_in, day-out read/write, post_message
functions/main.py                      # + generate_day_out, book_day_out_stop, on_day_out_written
functions/tests/test_itinerary.py      # 84 tests (incl. 60 "always doable" day combos)
tools/seed/seed_activities.py          # 32 sample things to do -> assets/data/activities_bengaluru.json
tools/itinerary/generate_fixtures.py   # Python -> Dart test data
lib/features/itinerary/
├── domain/day_out_models.dart         # Activity, DayOutInputs, PlanStop, DayOutPlan, bookings
├── domain/itinerary_engine.dart       # Dart mirror of engine.py
├── domain/plan_edits.dart             # move / remove / add / swap / note, suggestions, Maps link
├── data/activity_repository.dart      # sample asset + Firestore
├── data/day_out_repository.dart       # Firebase (callables + transactions) and demo versions
├── application/itinerary_providers.dart
└── presentation/
    ├── day_out_plan_screen.dart       # setup form / timeline / map
    └── widgets/ plan_setup_form, stop_tile, stop_sheets, route_map
lib/features/itinerary/presentation/day_out_screen.dart   # unlocked cards open the plan
lib/app/router.dart, app.dart          # /day-out/:pairId; Day Out pushes open the plan
lib/features/planner/...               # venue category, hobbies in taste, shared taste loader
firestore.rules (+ dayOuts, activities), tests/rules (+7)
test/itinerary/itinerary_engine_test.dart, test/widget_test.dart (+ full Day Out flow)
```

---

## 10. Known Limitations

- **Not run yet:** the Dart code and the rules tests (§8).
- **Travel times are estimates.** They come from distance, not live traffic. A Maps-based estimate can replace `travel_minutes` later without touching anything else.
- **The map is drawn, not a street map.** That's deliberate: no API key and no cost. Street directions open in Google Maps.
- **Bookings are on sample venues** (§4). Real restaurant bookings are Phase 8.
- **Weather isn't considered yet.** Every outdoor spot is marked `outdoor`, ready for a "rain plan" swap later.
- **One plan per pair.** A new plan replaces the old one.
- **Two people editing the same note at the same moment:** the later one wins. Different edits at the same time all land.
- **Drag-to-reorder isn't covered by the automated UI test.** The move itself is unit-tested; check it by hand once.

---

## 11. Next: Phase 8 — Python Backend, Real Partners & Payments

From the project plan:
- [ ] FastAPI service + PostgreSQL (partners, inventory, bookings, payouts)
- [ ] Partner onboarding for cafés, florists and chocolate shops (admin panel)
- [ ] Real slot availability and booking confirmation from venues
- [ ] Google Places for non-partner itinerary stops
- [ ] Razorpay payments: table deposits, add-ons, refunds
- [ ] Commission tracking, venue QR check-in, payment webhooks

> **Heads-up:** Phase 8 needs accounts only you can create: Razorpay (KYC), a Google Cloud billing account for the Places API, and a server for FastAPI and PostgreSQL. I can build everything against test keys and sandbox modes first.
