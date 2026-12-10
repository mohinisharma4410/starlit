# Starlit — Phase 8: Partner Backend, Bookings & Payments

> **Goal:** move from sample data to real venues, real bookings and revenue.
> **Status:** Built and tested against test modes:
> - **Backend:** FastAPI + PostgreSQL, 26 tests passing here.
> - **Cloud Functions:** 192 tests passing here.
> - **App:** not run yet (§8).
>
> Going live needs accounts only you can create (Razorpay KYC, Google Cloud billing, a server). It's a checklist, see §7.

---

## 1. Checklist

| Task (from the project plan) | Status |
|---|---|
| FastAPI service + PostgreSQL (partners, inventory, bookings, payouts) | ✅ `backend/`: 10 tables, Docker + Compose, CI against real PostgreSQL |
| Partner onboarding: cafés, florists, chocolate shops (admin panel) | ✅ `/admin`: partners, venues (hours, tables, deposit), commission, portal links, payouts |
| Real time-slot availability + booking confirmation from venues | ✅ Tables per half hour, live holds, closures. Venues confirm instantly or one by one in their portal |
| Google Places for non-partner itinerary stops | ✅ **Add a stop → Any place** in Day Out. Cheap field mask, 24 h cache |
| Razorpay: table deposit, add-ons, refunds on cancellation | ✅ Payment Links for deposits and flowers & chocolates. Refunds by the cancellation rules |
| Commission tracking per booking/order | ✅ A ledger line per payment and per refund. Payouts with bank references |
| Venue QR check-in → alternative first-date confirmation | ✅ The guest shows a QR, the venue scans it: checked in, "We met", Day Out unlocked |
| Webhooks: Razorpay → FastAPI → Firestore | ✅ Signed, applied once, then written to `dates/{id}.tableBooking` and `orders/{id}.payment` |

**Done when** *"a real user can book and pay at a real partner café with real flowers delivered"*: all the software for it is here and tested end to end in test mode. What's left is business setup: a signed café and florist, Razorpay KYC, and deploying (§7).

---

## 2. How It Fits Together

```
 Starlit app ──(Firebase ID token)──▶ FastAPI  /v1/...         ◀── partner portal (venue's phone)
      ▲                                  │  PostgreSQL            ◀── admin panel (you)
      │ live status                      ├─▶ Razorpay payment link ──(guest pays)──▶ webhook /webhooks/razorpay
      │                                  │                                                   │
   Firestore ◀────── booking / payment status, "We met" on check-in ◀────────────────────────┘
      ▲
 Cloud Functions ── date cancelled ──▶ /internal/dates/{id}/cancelled  (release table, refund)
```

The app never trusts itself with money:
- Amounts come from the backend (deposits) or the server-priced order (Phase 5).
- Status arrives through Firestore, written by the backend after a **signed** Razorpay webhook.
- A webhook delivered twice is applied once.

---

## 3. In the App

**On a confirmed date at a partner venue** (on the date card in the chat):

| State | What you see |
|---|---|
| Can reserve | **Reserve a table** |
| Held (20 min) | "Table held for you. Pay the ₹500 deposit to confirm it (it comes off your bill)." **Pay ₹500** opens Razorpay in the browser |
| Waiting for the venue | "Deposit paid. Waiting for Bean & Bloom to confirm your table." |
| Reserved | **Table reserved · ₹500 paid**, **Check-in QR**, **Cancel table** (it says what you'd get back) |
| Checked in | "Checked in at Bean & Bloom ✓". The first date counts as met, and Day Out unlocks |
| Cancelled / declined / expired | One line saying what happened and what was refunded |

**Flowers & chocolates:** after adding a surprise, **Pay ₹1,649** appears under it, and then **Paid ✓**. A paid surprise can't be changed any more (enforced on the server too).

**Day Out → Add a stop → Any place:** search anywhere. A result becomes a stop with a real location, so it's on the map and travel time is worked out.

**When it's off:**
- With Firebase but no `STARLIT_API`, all of this is hidden and the app works as before.
- **In demo mode it's all simulated.** Every sample venue is a "partner" with a ₹500 deposit, payment is a **TEST MODE** sheet, the QR sheet has **Demo: the venue scans it**, and place search looks through the samples.

---

## 4. Rules

| | |
|---|---|
| **Availability** | 30-minute slots from opening until an hour before closing, at least 2 h ahead, up to 14 days. Then: tables per slot, minus live holds and bookings, minus closures |
| **Double-booking** | Each venue's bookings are serialised with a PostgreSQL row lock |
| **Hold** | 20 minutes to pay. A payment that lands just after the hold ran out still gets the table if it's free; if not, it's refunded in full automatically |
| **Guest cancels** | 24 h+ before: full refund · 2 h+: half · later: none. Before the venue confirms: full refund |
| **Venue declines** | Full refund |
| **No-show** | The venue can mark it an hour after the booking time. The deposit stays with the venue |
| **Check-in** | From 2 h before to 4 h after the booking time, and only by the booking's own venue |
| **Date cancelled in the app** | The table is cancelled under the guest rules, and paid surprises are refunded in full |
| **Commission** | The partner's rate (e.g. 15%) of each payment, rounded to the paisa. Refunds reverse it in proportion. Flowers & chocolates are split by vendor; items from non-partner vendors earn no partner share |

---

## 5. Admin Panel & Partner Portal

- **`/admin`** (username and password):
  - overview: money in, refunded, commission, bookings by status
  - partners: add, set active, commission %, shop vendor key
  - venues
  - one-time portal sign-in links
  - payouts: create, then mark paid with the bank UTR
  - bookings
  - payments, with refunds
- **`/partner`** (magic link, then a cookie on the venue's phone):
  - **Venues:** bookings (confirm / decline / no-show), closures, QR check-in. Scanning the QR with the phone camera opens the check-in page.
  - **Florists and chocolatiers:** *Surprises to deliver*: what, for whom, which venue and when. Mark each one **Delivered**.
  - **Both:** earnings and payouts.

Security:
- Passwords are compared in constant time.
- Form posts from other sites are refused.
- Portal links are stored hashed.
- A new portal link replaces the old one.
- `/internal` calls need the shared secret.
- `/health` lists any unsafe settings.

---

## 6. Data

**PostgreSQL** (`backend/app/models.py`; money in paise, times in UTC):
- `partners`
- `venues` (same ids as Firestore)
- `blackouts`
- `bookings` (QR token)
- `payments` (+ delivery details for surprises)
- `refunds`
- `ledger`
- `payouts`
- `webhook_events` (applied-once record)
- `place_cache`

**Firestore**, written by the backend:
- `venues/{id}.partner`, `depositPaise`, `autoConfirm`
- `dates/{id}.tableBooking`
- `users/{uid}/orders/{dateId}.payment`
- On QR check-in: the date's `status: completed` and `metConfirmations`, the pair's `dayOutUnlocked`, and a chat message

---

## 7. Going Live (your accounts)

1. **Razorpay:**
   - Complete KYC.
   - Start with `rzp_test_` keys.
   - Add the webhook `https://YOUR-API/webhooks/razorpay` for `payment_link.paid`, `payment_link.expired`, `payment_link.cancelled`, `refund.processed` and `refund.failed`.
2. **PostgreSQL** (Cloud SQL / Neon / Supabase), then **deploy the API** (Cloud Run, `asia-south1`). Steps are in `backend/README.md`.
3. **Settings:** `FIRESTORE_SYNC=1` with Firestore access, and `INTERNAL_SECRET`. In `functions/.env`, set `PARTNER_API_URL` and `PARTNER_API_SECRET`.
4. **Google Places:** enable **Places API (New)** with a restricted key.
5. **Sign a café and a florist.**
   - Add them in `/admin`, using the café's real Firestore venue id, and set them active.
   - Send each of them their portal link.
   - Set the florist's **shop vendor key** to match their catalogue items.
6. **Build the app:**
   ```
   flutter build apk --release --split-per-abi --dart-define=STARLIT_API=https://YOUR-API
   ```
7. Check `/health` shows no warnings. Then do one real booking yourself with a small deposit, and refund it from `/admin`.

---

## 8. How to Run

```powershell
cd backend; pip install -r requirements-dev.txt; python -m pytest -q   # 26 tests
uvicorn app.main:app --reload                                          # http://localhost:8000/admin
cd ..\functions; python -m pytest -q                                   # 192 tests
cd ..; flutter pub get; flutter test                                   # 13 Dart test files
```

The app has two new packages: `http` and `qr_flutter`. Run **`flutter pub get`** first.

**Try it in demo mode:**
1. Log in with the demo account (**+91 99999 00001**, code **123456**).
2. Open **Chats → Karan**. On the upcoming date, tap **Reserve a table**, then **Pay ₹500** (test).
3. You'll see **Table reserved**. Tap **Check-in QR**, then **Demo: the venue scans it**.
4. Add a surprise to a date, then tap **Pay**.
5. In Day Out, go to **Add a stop → Any place** and search "Indiranagar".

**Try the real payment flow without Razorpay:**
1. Run the backend locally.
2. Create a partner and venue in `/admin`.
3. Call the API with a Firebase token. The payment link opens the backend's own **test payment page**, and everything after that is the real code path.

> **The app side hasn't run yet.** If `flutter test` fails, paste the output.

---

## 9. New and Changed Files

```
backend/                               # NEW: the FastAPI service
├── app/main.py, config.py, db.py, models.py, errors.py
├── app/services/  availability, bookings, payments, ledger, places, providers (Razorpay + fake), bridge (Firestore)
├── app/routers/   api (/v1), webhooks (+ /internal), admin, partner, fakepay
├── app/templates/ admin, partner portal, test payment page
├── tests/         26 tests
├── Dockerfile, docker-compose.yml, .env.example, README.md
functions/partners_link.py             # tells the backend when a date is cancelled
functions/planner/dates.py             # calls it on cancel / decline
functions/shop/gifts.py                # a paid surprise can't be changed
lib/core/backend_config.dart           # STARLIT_API
lib/features/partners/                 # NEW: models, HTTP + demo clients, providers, table/QR/payment UI
lib/features/planner/...               # date.tableBooking, venue.partner, date card shows the table
lib/features/shop/...                  # surprise.payment, Pay button
lib/features/itinerary/...             # "Any place" search in Add a stop
pubspec.yaml                           # + http, qr_flutter
test/partners/partner_test.dart, test/widget_test.dart (+ reserve → pay → QR check-in)
.github/workflows/ci.yml               # + backend job with PostgreSQL
```

---

## 10. Known Limitations

- **The app side hasn't run yet** (§8).
- **No real accounts here:** Razorpay, Google Places and PostgreSQL are tested with fakes and SQLite. The CI job checks the tables build on real PostgreSQL.
- **Database migrations:** tables are created at start-up. Later schema changes will need Alembic. Add it before the first change to a live database.
- **Day Out table bookings** still use the Phase 7 sample bookings. Partner bookings are for dates.
- **Payouts are recorded, not sent.** You transfer the money and type in the UTR. Razorpay Route can automate this later.
- **Changing a paid surprise isn't possible.** Cancel the date and the money comes back.
- **Partner portal times** show in the venue's time zone, but the admin bookings list shows UTC.
