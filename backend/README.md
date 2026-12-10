# Starlit partner backend (Phase 8)

FastAPI + PostgreSQL. It handles four things:
- partner cafés, florists and chocolate shops
- table bookings with real availability
- payments through Razorpay (deposits, flowers & chocolates, refunds)
- commission and payouts

It also runs the admin panel and the partner portal, including QR check-in, and Google Places search for Day Out stops.

## Run it locally (no accounts needed)

```powershell
cd backend
py -3.12 -m venv .venv        # or 3.11
.venv\Scripts\Activate.ps1
pip install -r requirements-dev.txt
python -m pytest -q            # 26 tests
uvicorn app.main:app --reload
```

- Open <http://localhost:8000/admin>. Username `admin`, password `change-me` (set `ADMIN_PASSWORD` before going live).
- Payments are **fake** by default. Payment links open a test page on this server with **Pay** and **Cancel** buttons. Everything after that is the real flow: the webhook, the booking confirmed, commission booked, and the status sent to Firestore.
- With Docker: copy `.env.example` to `.env`, then run `docker compose up --build`. That gives you PostgreSQL and the API on port 8000.

## Onboard a partner (admin panel)

1. **Partners → Add a partner.** Choose the kind (venue, florist or chocolatier) and the commission %. Florists and chocolatiers also need a **shop vendor key**, which must match the `vendor` of their items in `shopItems`.
2. Open the partner and set **Status: active** once the agreement is signed.
3. **Venues only:** add each venue with:
   - the **same id as in the app** (e.g. `bean-bloom`)
   - opening hours and closed days
   - tables for two per half hour
   - the deposit (it comes off the bill; 0 means no deposit)
   - whether bookings confirm instantly or the venue confirms each one

   The app then shows **Reserve a table** for that venue (Firestore `venues/{id}.partner = true`).
4. **New portal sign-in link.** Send it to the partner privately. They open it once on the phone they'll use for check-ins.

## What partners do (portal)

- **Venues:**
  - Confirm or decline bookings (if they confirm each one). Declining refunds the deposit in full.
  - Close times they can't take bookings (private events).
  - Mark no-shows, an hour after the booking time. The deposit stays with the venue.
  - **QR check-in:** scan the guest's code with the phone camera, which opens `/partner/checkin/...`, then tap **Check them in**. For a first date, that also confirms "We met" and unlocks Day Out.
- **Florists and chocolatiers:** *Surprises to deliver* shows what to bring, for whom, which table and when. They mark each one **Delivered**.
- **Everyone:** earnings after commission, and payouts.

## Money rules

| What | Rule |
|---|---|
| Table hold | 20 minutes to pay the deposit, then the table is released |
| Guest cancels | 24 h or more before: full refund · 2 h or more: half · later: none |
| Venue hasn't confirmed yet, or declines | Full refund |
| Date cancelled in the app | The Cloud Functions tell the backend (`/internal/dates/{id}/cancelled`). It cancels the table under the rules above and refunds paid surprises in full |
| Commission | The partner's % of each payment, rounded to the paisa. Refunds reverse it in proportion |
| Payouts | **Admin → partner → Create payout** collects everything unpaid. After the bank transfer, record the UTR with **Mark paid** |

## Going live

1. **Razorpay** (after KYC):
   - Set `PAYMENTS=razorpay`, `RAZORPAY_KEY_ID` and `RAZORPAY_KEY_SECRET`. Start with `rzp_test_` keys.
   - Create a webhook to `https://YOUR-API/webhooks/razorpay` with a secret, and put the same secret in `RAZORPAY_WEBHOOK_SECRET`.
   - Subscribe to `payment_link.paid`, `payment_link.expired`, `payment_link.cancelled`, `refund.processed` and `refund.failed`.
2. **PostgreSQL** (Cloud SQL, Neon, Supabase...): set `DATABASE_URL=postgresql+psycopg://...`. Tables are created at start-up.
3. **Firestore updates:**
   - Set `FIRESTORE_SYNC=1` and `FIREBASE_PROJECT_ID`.
   - Give the service account the *Cloud Datastore User* role. On Cloud Run, the default credentials work.
4. **Cancelled dates:**
   - Set `INTERNAL_SECRET` here.
   - In `functions/.env`, set `PARTNER_API_URL=https://YOUR-API` and `PARTNER_API_SECRET=<same value>`.
   - Then run `firebase deploy --only functions`.
5. **Google Places:**
   - Enable *Places API (New)*.
   - Create a key restricted to that API (and to your server's IP), and set `GOOGLE_PLACES_API_KEY`.
   - Searches only ask for basic fields and are cached for 24 hours, to keep costs low.
6. **Deploy**, e.g. Cloud Run:
   ```
   gcloud run deploy starlit-api --source backend --region asia-south1 --set-env-vars ...
   ```
   Then set `PUBLIC_BASE_URL` to its https address.
7. **Build the app** pointing at it:
   ```
   flutter build apk --release --dart-define=STARLIT_API=https://YOUR-API
   ```
8. Open `/health`: `warnings` must be empty (default passwords, missing secrets and so on).
