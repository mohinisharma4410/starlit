# Starlit — Phase 6: First-Date Check-in & Day Out Unlock

> **Goal:** Day Out opens only after a real first date, and only for that pair.
> **Status:** Built. Server side fully tested here (100 Python tests). The Flutter app and the security-rules tests (now 25) need their first run on your machine. See §7.

---

## 1. Checklist

| Task (from the project plan) | Status |
|---|---|
| After the date: "How did it go? Did you meet?" prompt to both people | ✅ On the date card in the chat, plus a push 3 hours after the start |
| "We met 💕" from both → server sets `dayOutUnlocked` | ✅ New `confirm_met` callable; only the server can write it |
| Locked Day Out tab (blurred preview + "Unlocks after your first date") | ✅ Blurred sample day and a 4-step progress list for your furthest-along match |
| Unlock celebration | ✅ Pop-up with a bouncy 🗺️ when the pair unlocks while you're in the app (respects "reduce motion") |
| Optional private feedback | ✅ Stars, "would you go again?", a note. Only Starlit sees it, never the match |

---

## 2. The Flow

```
Date accepted ──▶ date time passes ──▶ card says "How did it go?"
                                        + push at +3h: "How did it go? 💕 Did you and Karan meet at Bean & Bloom?"
                                          (only to people who haven't answered; sent once)

  "We met 💕" ──▶ optional private feedback sheet (Skip / Done)
              ──▶ confirm_met(dateId, met=true, feedback?)
                   • first person:  card shows "Waiting for Karan"
                   • second person: date → completed, pair → dayOutUnlocked ✨
                                    chat: "You both said you met 💕 Day Out is unlocked 🗺️"
                                    both apps: unlock celebration → "See Day Out"

  "Didn't happen" ──▶ confirm dialog ──▶ date → missed
                       chat: "Looks like the date didn't happen this time. Plan another? ☕"
                       nothing unlocks; you can plan a new date straight away
```

**The rules (`functions/planner/met.py`):**
- Only the two people on the date can answer, and only for an **accepted** date.
- From the start time until **7 days after**. Before that: *"You can tell us once the date has started."* After that: *"This check-in has closed."*
- **Both** must say "We met". One "Didn't happen" ends it for that date, so nobody can unlock alone.
- Answers are written in a Firestore **transaction**, so if both tap at the same moment, exactly one of them completes the unlock.
- **The first date stays the first.** `firstDateId` and `unlockedAt` are set once and never overwritten by later dates.
- Answering again after it's complete does nothing and posts nothing.

---

## 3. Day Out Tab

| State | What you see |
|---|---|
| **Locked** | A sample day (brunch → walk → sunset → dinner), blurred behind "🔒 Unlocks after your first date", then your progress with the match furthest along: ① Match with someone ② Invite them on a first date ③ Both say yes ④ Meet, then both tap "We met" |
| **Unlocked** | "Unlocked ✨" and a card for each unlocked match: *Day Out with Karan*. The day planner itself is **Phase 7**, and the card says it arrives in the next update |

Unlocking is **per pair**: unlocking with Karan doesn't unlock anything with anyone else.

**Celebration:** it plays only when a pair goes from locked to unlocked while the app is open. Opening the app later with an already-unlocked pair doesn't replay it. "See Day Out" takes you to the tab, closing the chat if it was on top.

---

## 4. Private Feedback

- Stored at `venueFeedback/{dateId}_{uid}` along with the venue, the pair, and the time.
- **Server only.** The security rules let nobody read it from the app, not even the person who wrote it, and a rules test checks that the match can't.
- Never posted to the chat or a notification.
- Validated on the server: rating 1–5, yes/no, note up to 300 characters. Empty feedback isn't stored.
- **Not used for ranking yet.** It's collected now so venue scores can learn from it later (Phase 9 polish).

---

## 5. Data Added

| Path | Field | Written by |
|---|---|---|
| `dates/{id}` | `metConfirmations {uid: bool}`, status `completed` / `missed`, `completedAt` | `confirm_met` only |
| `dates/{id}` | `reminders.after` | `send_date_reminders` |
| `pairs/{id}` | `dayOutUnlocked: true`, `firstDateId`, `unlockedAt` | `confirm_met` only |
| `venueFeedback/{dateId}_{uid}` | venueRating, wouldGoAgain, note, venueId, pairId, at | `confirm_met` only (nobody reads it from the app) |

No new indexes: the reminder job reuses the `status + slot` index, now looking back 7 days as well as ahead 25 hours.

---

## 6. Setup

```bash
firebase deploy --only firestore:rules,functions
```

---

## 7. How to Run

```bash
flutter pub get && flutter analyze && flutter test       # 11 Dart test files
cd functions && python -m pytest -q                       # 100 tests
cd tests/rules && npm install && npm test                 # 25 rules tests (Java 21)
flutter run
```

**Try it in demo mode:**
1. Sign in (OTP `123456`) and finish signup.
2. Open **Day Out**: it's locked, with step 1 next.
3. Like **Karan** → **Say hi** → **Plan a date** → pick a place and time → **Invite Karan**. Wait for *Confirmed 🎉*.
4. On the date card, tap **Demo: skip to after the date** (demo-only; it moves the date 3 hours into the past).
5. The card now says **How did it go?** Tap **We met 💕**, give it some stars, and tap **Done**. The card shows *Waiting for Karan*.
6. Two seconds later Karan (demo) says he met you too: 🎉 **Day Out unlocked**. Tap **See Day Out**.

Or tap **Didn't happen** instead to see the date marked missed, with nothing unlocked.

> **Same caveat as before:** Flutter's servers and the Firebase emulator were blocked where this was built, so the Dart code and the rules tests haven't run yet. All imports, types and lint-sensitive patterns were checked mechanically, and the server logic is fully tested. If anything fails, paste the output and I'll fix it.

---

## 8. New and Changed Files

```
functions/planner/met.py           # confirm_met rules, feedback validation, check-in window
functions/planner/dates.py         # "How did it go?" push (+3h, once, only to people who haven't answered)
functions/matching/store.py        # + record_met (transaction), save_feedback, unlock_day_out
functions/main.py                  # + confirm_met callable
functions/tests/test_met.py        # 12 tests
lib/features/planner/domain/date_plan.dart          # metConfirmations, needsCheckIn, MetFeedback, confirmMet
lib/features/planner/data/*_dates_repository.dart   # confirmMet (Firebase + demo), demo skipToAfter
lib/features/planner/presentation/widgets/date_card.dart          # check-in buttons, statuses
lib/features/planner/presentation/widgets/met_feedback_sheet.dart # new
lib/features/matches/domain/feed_models.dart        # MatchPair.dayOutUnlocked, firstDateId
lib/features/matches/data/demo_pairs.dart           # unlockDayOut
lib/features/itinerary/
├── domain/day_out_progress.dart          # the 4 steps
└── presentation/
    ├── day_out_screen.dart               # locked / unlocked
    └── unlock_celebration.dart           # newlyUnlocked + the pop-up
lib/app/shell/app_shell.dart              # listens for unlocks, shows the celebration
firestore.rules (comments), tests/rules (+3 tests)
test/itinerary/day_out_test.dart          # window, progress, celebration trigger, demo flow
test/widget_test.dart                     # + full "We met" → celebration → Day Out flow
```

---

## 9. Known Limitations

- **Not run yet:** the Dart code and the rules tests (§7).
- **Honour system.** "We met" is taken on trust from both people. No location check-in. That's a deliberate privacy choice.
- **Race on "Didn't happen" vs "We met".** If one person taps each at the same instant, the answer that lands last decides the status. Neither outcome unlocks anything, so this is harmless.
- **Feedback isn't used for suggestions yet** (§4).
- **The "after" push needs the reminder job deployed** (it's the same `send_date_reminders` from Phase 4, every 15 minutes).

---

## 10. Next: Phase 7 — Day-Out Itinerary Planner

- [ ] Inputs: date, start/end time, vibe, budget
- [ ] Auto-generated timeline from places + both people's interests, with travel time between stops
- [ ] Timeline UI: drag to reorder, swap a stop, add your own stop, notes
- [ ] Realtime shared editing for both people + "suggested a change" notifications
- [ ] Map view of the whole route
- [ ] Book restaurant stops through the planner
