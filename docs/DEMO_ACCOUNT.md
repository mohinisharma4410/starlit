# Starlit Demo Account

A phone number that logs straight into a lived-in account, so anyone you send the app to can try every feature in a couple of minutes without going through signup.

| Account | Number | Code |
|---|---|---|
| **Asha** (main demo) | **+91 99999 00001** | **123456** |
| Karan (her match; Firebase only) | +91 99999 00002 | 123456 |

On the login screen, tap **Try the demo account**, then **Demo account: use code 123456**.

## What's already there

- **Matches:** the feed to swipe on, plus two matches:
  - **Karan**: they've chatted, been on a first date, and have a second date coming up.
  - **Aditya**: a brand-new match, for trying *Say hi* and a first date invite yourself.
- **Chats:** the whole conversation with Karan, with the date cards inside it:
  - the first date, marked *You met 💕*
  - the upcoming second date, marked *Confirmed 🎉*
- **Flowers & chocolates:** **Add a surprise** on the upcoming date. Asha's account shows what Karan likes, and Karan's shows that Asha loves sunflowers.
- **Day Out:** unlocked with Karan, with a plan for the coming Saturday ready to edit:
  - reorder, swap, add notes and your own stops
  - book a table
  - see the map
- **Plan a Date:** places ranked for the two of you, to invite Aditya out.

## In the app as it is now (demo mode, no Firebase)

Nothing to set up. The account is created on the phone when you sign in.
- Karan and Aditya "reply" by themselves: they answer chats, say yes to invites, and say "We met".
- Data lasts until the app is closed. Sign in again for a fresh copy.
- Any other number still works with 123456 and starts a new account from signup.

## With Firebase (shared, from anywhere)

Run this once, after the venues and activities are seeded:

```powershell
$env:GOOGLE_APPLICATION_CREDENTIALS="C:\Users\MohiniSharma\keys\starlit-dev.json"
python tools\seed\seed_activities.py    --project starlit-dev
python tools\seed\seed_demo_accounts.py --project starlit-dev
firebase deploy --only functions      # includes the change that keeps the seeded chat history quiet
```

Then, in the Firebase console, open **Authentication → Sign-in method → Phone → Phone numbers for testing** and add both numbers with code **123456**. Test numbers get no SMS, cost nothing and work on any phone.

How it behaves with Firebase:
- **Two real people can play both sides.** Log in as **Asha** on one phone and **Karan** on another. Chat, invite each other, accept, and edit the same Day Out together, all live.
- **Reset** whenever you like (for example after the second date has passed), by running the script again. Times are worked out from when you run it.
- **Remove** the accounts with `--wipe`.
- **The demo accounts are ordinary accounts.** Other users can see them in their feed. Wipe them before a public launch.
