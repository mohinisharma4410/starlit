# Starlit — Phase 5: Flowers & Chocolates

> **Goal:** add a secret surprise (flowers, chocolates and a card message) to a date, picked from your match's favourites and waiting at the table.
> **Status:** Built. Server side fully tested here (88 Python tests). The Flutter app and the security-rules tests (now 22) need their first run on your machine. See §7.

---

## 1. Checklist

| Task (from the project plan) | Status |
|---|---|
| Sample flowers + chocolates catalogue with tags | ✅ 12 flowers + 12 chocolates (fictional sample vendors) |
| Personalised picks from the *match's* "little things" | ✅ Done. Their favourites first, with a "✨ Karan loves sunflowers" note |
| Add-on step on a date ("Have these waiting at your table") | ✅ Done, from the date card in the chat or in My Dates |
| Cart + order summary attached to the date | ✅ Quantities, card message, total |
| Order status on the date card | ✅ "💐 Sunflower sunshine bunch will be waiting at your table · ₹749" |

---

## 2. It's a Surprise: Privacy by Design

- **Only the buyer can see the order.** It's stored at `users/{buyer}/orders/{dateId}`, and the security rules don't let anyone else read it, including the person it's for. A rules test checks exactly that.
- **The chat never mentions it.** No message is posted, so nothing appears in the chats list or in a push.
- **Both people can plan their own surprise** for the same date without seeing each other's.
- The surprise screen says it plainly: **"🤫 Karan won't see this until the date."**

---

## 3. How Picks Work

```
Hard rules (chocolates):
  • Never anything with an ingredient they're allergic to (nuts, dairy, gluten, soy, egg)
  • Vegan → only vegan chocolates · Veg / Jain / Vegan → nothing with egg
  Flowers are always fine.

Order:
  1. Their favourites (e.g. sunflowers, dark chocolate)
  2. Mixed bouquets (flowers)
  3. Everything else
  Then cheaper first.

"Not my thing": if they picked "Not a flowers person" or "Not into chocolate",
that whole section is left out, with a note saying so.
```

**The server enforces the same safety rules.** Even if someone calls the API directly, `place_order` refuses a nut chocolate for someone with a nut allergy: *"Hazelnut praline box isn't suitable for Meera's diet or allergies."*

> Picks run on the phone. The same logic exists in Python (`functions/shop/gifts.py`), and 80 shared test cases keep the two identical.

---

## 4. Orders

```
Date card ─▶ "Add flowers or chocolates" ─▶ pick items (up to 3 of each, 6 total) + card message (120 chars)
          ─▶ place_order(dateId, items, note)
               • you must be one of the two people; the date must be proposed or accepted and still ahead
               • at least 3 hours before the date (florists need time)
               • prices are taken from the catalogue on the server; the app never sends prices
               • allergy and diet re-checked for the recipient
          ─▶ users/{you}/orders/{dateId}: items, total, note, deliverTo (venue), deliverAt (date time), status "placed"
```

**Surprises follow the date automatically:**

| What happens to the date | What happens to the surprise |
|---|---|
| Rescheduled ("Another time" accepted) | Delivery time moves with it |
| Cancelled or declined | Cancelled |
| Edited again before the date | Replaced (one surprise per person per date) |
| Cart emptied → "Remove surprise" | Cancelled |

**Nothing is charged yet.** Orders are reservations against a sample catalogue. Payment, real florists and chocolatiers, delivery status (preparing / delivered) and refunds are **Phase 8**, and the order document already has the fields for them. The app says so on the screen.

---

## 5. Data Added

| Path | Contains | Read | Write |
|---|---|---|---|
| `shopItems/{id}` | type, name, tags, price, description, vendor, contains, vegan | Signed-in users | Seed script / admin |
| `users/{uid}/orders/{dateId}` | buyer, recipient, items (name, price, qty, lineTotal), total, note, deliverTo, deliverAt, status | **Buyer only** | Server only |

---

## 6. Setup

```bash
python tools/seed/seed_shop.py --project starlit-dev           # put the sample catalogue in Firestore
firebase deploy --only firestore:rules,functions
```

---

## 7. How to Run

```bash
flutter pub get && flutter analyze && flutter test       # 11 Dart test files
cd functions && python -m pytest -q                       # 88 tests
cd tests/rules && npm install && npm test                 # 22 rules tests (Java 21)
flutter run
```

**Try it in demo mode:**
1. Sign in (OTP `123456`) and finish signup.
2. Like **Karan** → **Say hi** → **Plan a date**.
3. Pick a place and a time on a later day → **Invite Karan**.
4. When it says *Confirmed 🎉*, tap **Add flowers or chocolates**.
5. Karan's sunflowers are at the top. Add them and save. The date card now shows what's waiting at the table, and only you see it.

(Aditya in the demo data isn't a flowers person, so his surprise screen shows chocolates only.)

> **Same caveat as before:** Flutter's servers and the Firebase emulator were blocked where this was built, so the Dart code and the rules tests haven't run yet. All imports, types and lint-sensitive patterns were checked mechanically, and the server logic is fully tested. If anything fails, paste the output and I'll fix it.

---

## 8. New and Changed Files

```
functions/shop/gifts.py          # picks, safety rules, place/replace/cancel, follow-the-date hooks
functions/planner/dates.py       # cancel/decline/counter now update surprises
functions/matching/store.py      # + shop items, orders
functions/main.py                # + place_order
functions/tests/test_shop.py     # 20 tests
tools/seed/seed_shop.py, tools/shop/generate_fixtures.py
assets/data/shop_bengaluru.json
lib/features/shop/
├── domain/shop_models.dart      # ShopItem, GiftRecipient, pickGifts, Surprise
├── data/shop_data.dart          # catalogue (asset / Firestore), orders (Firebase / demo)
├── application/shop_providers.dart
└── presentation/surprise_screen.dart
lib/features/planner/presentation/widgets/date_card.dart   # surprise line + button
lib/features/matches/data/demo_profiles.dart               # demo favourites
lib/app/router.dart                                        # /plan/date/:dateId/surprise
firestore.rules, tests/rules (+2 tests)
test/shop/shop_test.dart        # 80 shared cases vs Python + demo orders
test/widget_test.dart           # + add a surprise in the full date flow
```

---

## 9. Known Limitations

- **Not run yet:** the Dart code and the rules tests (§7).
- **No payment or delivery.** That's Phase 8; until then an order is a reservation.
- **No product photos.** Items show 💐 / 🍫 until real vendors supply images.
- **One catalogue for everyone.** Items aren't filtered by the venue's area yet; real vendors will deliver to set areas (Phase 8).

---

## 10. Next: Phase 6 — First-Date Confirmation & Day-Out Unlock

- [ ] After the date time passes, a "How did it go? Did you meet?" prompt to both people
- [ ] "We met 💕" from both → the server unlocks Day Out for that pair
- [ ] Locked Day Out tab with a preview + "Unlocks after your first date"
- [ ] Unlock celebration
- [ ] Optional private feedback (helps improve place suggestions)
