# App Store listing (draft)

For App Store Connect. Needs an Apple Developer account and a Mac with Xcode to build (`flutter build ipa`).

| Field | Text |
|---|---|
| Name (30) | Starlit: Kundli Match & Dates |
| Subtitle (30) | Matched by stars. Dates for two |
| Category | Lifestyle (primary), Social Networking (secondary) |
| Age rating | 18+ (frequent/intense: none; "Unrestricted web access": No; dating: Yes) |
| Keywords (100) | kundli,astrology,ashtakoota,horoscope,dating,matchmaking,indian,date ideas,cafe,bengaluru |
| Promotional text (170) | Now in Bengaluru: meet people your stars align with, and let us plan the café, the flowers and the whole Day Out. |
| Support URL | https://<your-project>.web.app |
| Privacy policy URL | https://<your-project>.web.app/privacy |

**Description:** use the Play full description (docs/store/PLAY_STORE.md), without the emoji headings if you prefer.

## App Review information

- Sign-in: phone **+91 99999 00001**, code **123456** (a Firebase test phone number with the seeded demo account).
- Notes: "Starlit is an 18+ dating app. Matching uses Vedic astrology (Ashtakoota) computed on our server from birth details the user enters; birth details are encrypted and never shown to other users. The demo account already has matches, chats and dates."
- Guideline 1.2 (user-generated content): reporting and blocking are on every profile, chat and date; abusive messages are filtered; there's a published contact (support@starlit.app).
- Guideline 5.1.1(v): account deletion is in the app (Profile → Privacy & safety → Delete my account).

## App Privacy ("nutrition label")

Data linked to the user, not used for tracking: Contact info (name, phone, email), Sensitive info (birth details, sexual orientation), Location (coarse: city), User content (photos, messages), Purchases, Identifiers (user ID), Diagnostics (crash data). No tracking, no third-party advertising.

## iOS settings to add (ios/Runner/Info.plist)

```xml
<key>NSCameraUsageDescription</key>
<string>Take a selfie to get verified, or a new profile photo.</string>
<key>NSPhotoLibraryUsageDescription</key>
<string>Choose photos for your profile.</string>
```
