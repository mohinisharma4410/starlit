# Starlit

Kundli-matched dating with a built-in date planner. Flutter app + Firebase + Python Cloud Functions.

- **Project plan (all phases):** [docs/PROJECT_PLAN.md](docs/PROJECT_PLAN.md)
- **Phase 0 (setup + kundli spike):** [docs/PHASE_0.md](docs/PHASE_0.md)
- **Phase 1 (auth + profile building):** [docs/PHASE_1.md](docs/PHASE_1.md)
- **Phase 2 (match feed, likes, matches):** [docs/PHASE_2.md](docs/PHASE_2.md)
- **Phase 3 (chat, read receipts, push):** [docs/PHASE_3.md](docs/PHASE_3.md)
- **Phase 4 (date planner, invites, reminders):** [docs/PHASE_4.md](docs/PHASE_4.md)
- **Phase 5 (secret flowers & chocolates):** [docs/PHASE_5.md](docs/PHASE_5.md)
- **Phase 6 (first-date check-in, Day Out unlock):** [docs/PHASE_6.md](docs/PHASE_6.md)
- **Phase 7 (Day Out planner: shared timeline, bookings, map):** [docs/PHASE_7.md](docs/PHASE_7.md)
- **Phase 8 (partner backend: bookings, Razorpay, QR check-in, admin & partner portal):** [docs/PHASE_8.md](docs/PHASE_8.md) · [backend/README.md](backend/README.md)
- **Phase 9 (trust & safety: verification, report & block, moderation, share my date, DPDP, encrypted birth data):** [docs/PHASE_9.md](docs/PHASE_9.md)
- **Design system ("Moonlit garden" UI):** [docs/DESIGN.md](docs/DESIGN.md)
- **Phase 10 (polish, paging, animations, on-device tests, beta tools, store release):** [docs/PHASE_10.md](docs/PHASE_10.md) · [docs/RELEASE.md](docs/RELEASE.md)
- **Demo account (+91 99999 00001, code 123456: everything ready to try):** [docs/DEMO_ACCOUNT.md](docs/DEMO_ACCOUNT.md)
- **Kundli verification results:** [tools/kundli_spike/results.md](tools/kundli_spike/results.md)

## Quick start

```bash
flutter create . --org com.yourcompany --project-name starlit --platforms android,ios
flutter pub get
flutter test
flutter run   # demo mode until Firebase is configured: any number, OTP 123456
```

Backend, seed data and security rules:

```bash
cd functions && pip install -r requirements-dev.txt && python -m pytest -q
python tools/seed/seed_users.py --dry-run
cd tests/rules && npm install && npm test   # needs Java 21
```

Firebase setup: [docs/PHASE_0.md §6](docs/PHASE_0.md#6-how-to-run-it) and [docs/PHASE_1.md §6](docs/PHASE_1.md#6-firebase-console-setup-one-time).
