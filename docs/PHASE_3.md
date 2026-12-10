# Starlit — Phase 3: Chat

> **Goal:** matched pairs can talk in real time, see what's unread, and get notified.
> **Status:** Built. Server side fully tested here (47 Python tests). The Flutter app and the security-rules tests (now 17) need their first run on your machine. See §8.

---

## 1. Checklist

| Task (from the project plan) | Status |
|---|---|
| Realtime chat per pair (`chats/{pairId}/messages`), members-only rules | ✅ Done |
| Chats list with last message and unread badge | ✅ Done. "New matches" row + conversations, most recent first |
| Push notifications for new matches and messages (FCM) | ✅ Done. Tapping one opens that chat |
| "Plan a date with {name}" shortcut inside a chat | ✅ Done. Opens the Plan tab for that match (the planner itself is Phase 4) |
| Read receipts ("Seen") | ✅ Bonus |
| Icebreakers when a chat is empty | ✅ Bonus, built from what you both like |
| Unread total on the Chats tab | ✅ Bonus |

---

## 2. How Chat Works

```
Phone ── add message ──▶ chats/{pairId}/messages/{id}     (instant; rules check it)
                                │
                                ▼  Cloud Function on_message_created
                         pairs/{pairId}: lastMessage, lastSenderId, lastMessageAt, unread[them] += 1
                         push to their devices: "Arjun: Hey! Coffee or chai?"

Phone opens chat ──▶ pairs/{pairId}: unread[me] = 0, readAt[me] = server time   ("Seen" for them)
```

- **Messages go straight to Firestore**, not through a function. Delivery is instant, works offline (sent when back online), and costs one write.
- **The security rules do the checking:**
  - only the two matched people can read or write
  - the sender has to be you
  - text has to be 1–1,000 characters
  - the time has to be the server's
  - messages can't be edited or deleted
- **The summary is server-owned.** Last message and unread counts are kept by the function, so nobody can fake them. Each person may only reset **their own** unread count and "read at" time, and the rules check exactly that.
- **Match notifications.** When a like completes a match, the person who liked *earlier* gets "It's a match ✨". The person who completed it is already looking at the match screen.
- **Notifications collapse per chat on Android.** A newer message replaces the older notification from the same chat; iOS groups them by chat.

---

## 3. Data Added

| Path | Contains | Read | Write |
|---|---|---|---|
| `chats/{pairId}/messages/{id}` | `senderId`, `text`, `type: "text"`, `createdAt` | The two members | Members create (validated); no edits or deletes |
| `pairs/{pairId}` (new fields) | `lastMessage`, `lastSenderId`, `lastMessageAt`, `unread{uid: n}`, `readAt{uid: time}`, `completedBy` | Members | Server, plus members resetting their own `unread`/`readAt` |
| `users/{uid}/private/fcm` | `tokens` (up to 20 devices) | Owner | Owner |

**New index:** `pairs` by `users` (array-contains) + `lastMessageAt` desc, for the chats list.

Pairs created in Phase 2 testing don't have the chat fields. Wipe and re-seed test data (`seed_users.py --wipe`), or start fresh.

---

## 4. Decisions

- **No message editing or deleting** for now, which keeps the rules simple and supports reporting abuse (Phase 9). "Unsend within 2 minutes" could come later.
- **Text only.** The `type` field is already there, so Phase 4 can add `date_invite` messages, and photos can follow.
- **The newest 100 messages** are loaded per chat. Older history ("load earlier") can come later.
- **Sign-out removes this phone's push token first**, so you don't get notifications for an account you've left. The server also deletes dead tokens whenever a push fails.
- **Demo mode** has a pretend match who replies after 2 seconds. That makes unread badges, "Seen" and chat ordering visible without Firebase.

---

## 5. App Setup for Push (one time)

**Android**
- Push works once `flutterfire configure` has been run.
- On Android 13 and later, the app asks for notification permission the first time someone signs in.

**iOS**
1. Xcode → Runner → Signing & Capabilities → add **Push Notifications** and **Background Modes → Remote notifications**.
2. Firebase console → Project settings → Cloud Messaging → upload your **APNs key** (.p8 from the Apple Developer portal). The same key also makes phone sign-in smoother (Phase 1 doc).

**Testing push:** use two real devices, or one device and the Firebase console's "Send test message" (Messaging → New campaign → Send test message, with the token from `users/{uid}/private/fcm`).

---

## 6. New and Changed Files

```
functions/
├── matching/chat.py            # message + match side effects, FCM sender with stale-token cleanup
├── matching/store.py           # + get_pair, update_pair_after_message
├── matching/feed.py            # pairs now created with chat fields + completedBy
├── main.py                     # + on_message_created, on_pair_created triggers
└── tests/test_chat.py          # 8 tests (FCM mocked)
lib/
├── core/firestore_convert.dart # Timestamps → DateTime
├── features/chat/
│   ├── domain/chat_models.dart     # ChatMessage, ChatRepository, time labels, icebreakers
│   ├── data/firebase_chat_repository.dart
│   ├── data/demo_chat_repository.dart
│   ├── application/chat_providers.dart   # messages, unread total, pair by id
│   └── presentation/chat_screen.dart, chats_screen.dart
├── features/notifications/       # FCM register/unregister, tap-to-open, sign-out
├── features/matches/data/demo_pairs.dart # shared demo matches (feed + chat)
├── features/planner/presentation/planner_screen.dart   # "Planning a date with …"
├── app/router.dart (/chats/:pairId), app/app.dart (push wiring), app/shell/app_shell.dart (badge)
firestore.rules, firestore.indexes.json
tests/rules/firestore.rules.test.mjs     # +5 chat tests (17 total)
test/chat/chat_test.dart                 # models, time labels, icebreakers, demo chat, unread total
test/widget_test.dart                    # + full chat flow
```

---

## 7. Deploy

```bash
firebase deploy --only firestore:rules,firestore:indexes,functions
```

---

## 8. How to Run

```bash
flutter pub get && flutter analyze && flutter test       # 9 Dart test files
cd functions && python -m pytest -q                       # 47 tests
cd tests/rules && npm install && npm test                 # 17 rules tests (Java 21)
flutter run
```

**Try it in demo mode:**
1. Sign in (OTP `123456`) and finish signup.
2. Like **Karan** → **Say hi**.
3. Tap Karan under *New matches* → tap an icebreaker or type → he replies in 2 seconds and your message shows **Seen**.
4. Go back: the chat sits at the top of the list.
5. Tap **Plan a date** in the chat.

> **Same caveat as before:** Flutter's servers and the Firebase emulator were blocked where this was built, so the Dart code and rules tests haven't run yet. All imports, types and lint-sensitive patterns were checked mechanically, and the server logic is fully tested. If anything fails, paste the output and I'll fix it.

---

## 9. Known Limitations

- **Not run yet:** the Dart code and the rules tests (§8).
- **No in-app banner while the app is open.** If a message arrives for another chat while you're in the app, the Chats badge updates but no pop-up shows. Add `flutter_local_notifications` if you want one.
- **No typing indicator or online status.** Both would add constant writes; they'd need a different setup to be affordable.
- **No unmatch, block or report yet.** These come in Phase 9 (Trust & Safety).
- **Push-token format:** Firebase Admin is starting to steer toward a newer device-ID format. The current Flutter plugin still issues the classic tokens used here; revisit when the Flutter plugin changes.

---

## 10. Next: Phase 4 — Date Planner: Cafés & Dine-In

- [ ] Venue data: 50 sample venues for the launch city
- [ ] Venue scoring for the pair (shared cuisines, both diets as hard filters, vibe, budget, distance from both)
- [ ] Plan tab: ranked venues with "why this place" chips, opened from the chat shortcut built here
- [ ] Date invite inside the chat (`date_invite` message), with accept, decline or suggest another time
- [ ] My Dates (upcoming / past) + reminders
