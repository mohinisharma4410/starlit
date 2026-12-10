# Releasing Starlit (Phase 10)

Everything here runs on your computer, in the project folder, in PowerShell. The `android` folder isn't in the zips, so the Android steps below edit **your** copy.

---

## 1. One-time Android setup

**App name and icon**
```powershell
dart run flutter_launcher_icons        # writes the icon from assets/brand into android/ and ios/
```
In `android/app/src/main/AndroidManifest.xml`, set `android:label="Starlit"` on `<application>`, and add this inside `<manifest>` (lets "Share my date" open WhatsApp and SMS):
```xml
<queries>
  <intent><action android:name="android.intent.action.VIEW" /><data android:scheme="https" /></intent>
  <intent><action android:name="android.intent.action.SENDTO" /><data android:scheme="sms" /></intent>
</queries>
```

**Versions** in `android/app/build.gradle.kts` (inside `defaultConfig`):
```kotlin
minSdk = 23
targetSdk = 36          // Google Play requires API 36 for new apps and updates
```
Keep `applicationId` as registered in Firebase (e.g. `app.starlit`); it can never change after the first Play upload.

## 2. Signing key (once, keep it forever)

```powershell
keytool -genkey -v -keystore $env:USERPROFILE\starlit-upload.jks -keyalg RSA -keysize 2048 -validity 10000 -alias upload
```
Create `android/key.properties` (never commit it; it's in `.gitignore`):
```
storePassword=<password>
keyPassword=<password>
keyAlias=upload
storeFile=C:\\Users\\<you>\\starlit-upload.jks
```
In `android/app/build.gradle.kts`, add at the top:
```kotlin
import java.util.Properties
import java.io.FileInputStream

val keystoreProperties = Properties().apply {
    val f = rootProject.file("key.properties")
    if (f.exists()) load(FileInputStream(f))
}
```
and inside `android { ... }`:
```kotlin
signingConfigs {
    create("release") {
        keyAlias = keystoreProperties["keyAlias"] as String?
        keyPassword = keystoreProperties["keyPassword"] as String?
        storeFile = (keystoreProperties["storeFile"] as String?)?.let { file(it) }
        storePassword = keystoreProperties["storePassword"] as String?
    }
}
buildTypes {
    release {
        signingConfig = signingConfigs.getByName("release")
    }
}
```
Back up the `.jks` file and passwords somewhere safe. With Play App Signing on, a lost upload key can be reset, but it takes days.

## 3. Builds

| What | Command |
|---|---|
| APK for testers | `flutter build apk --release --obfuscate --split-debug-info=build/symbols` |
| Play Store bundle | `flutter build appbundle --release --obfuscate --split-debug-info=build/symbols` |
| iOS (on a Mac) | `flutter build ipa --release --obfuscate --split-debug-info=build/symbols` |

**Every upload needs a higher build number.** Bump `version:` in `pubspec.yaml` (e.g. `0.10.0+10` → `0.10.1+11`) and the two constants in `lib/core/app_info.dart` (a test checks they match). Keep each `build/symbols` folder: `flutter symbolize -i <stack.txt> -d build/symbols/app.android-arm64.symbols` turns an obfuscated crash from the admin panel back into readable code.

## 4. Beta: 100–200 people in Bengaluru

**Distribute:** Firebase console → App Distribution → Testers & groups → create group `beta`, add emails. Then:
```powershell
$env:FIREBASE_ANDROID_APP_ID = "1:1234567890:android:abc..."   # Project settings → Your apps
.\tools\release\beta.ps1 -Notes "First beta"
```
Testers get an email with an install link. On iPhone, use TestFlight (needs the Mac build).

If you'll publish on Play from a new personal developer account, also run a **Play closed test** (Testing → Closed testing) with at least 12 of the same testers for 14 days. Play requires it before production access.

**Turn on before inviting:**
1. Production Firebase project with everything deployed: `firebase deploy --only functions,firestore:rules,firestore:indexes,storage,hosting`
2. `BIRTH_DATA_KEY` secret, Cloud Vision API (Phase 9 §7)
3. Backend running with `FIRESTORE_SYNC=1` (Phase 8 §7), Razorpay in **test mode** for the beta
4. Admin panel → **Beta** → set *Latest build* to the build you sent

**Each week**
- Admin → **Beta**: read the feedback (🐞 bugs first), mark it *planned*, *done* or *wontfix*. Errors are sorted by how many times they happened: fix the top ones.
- Admin → **Trust & safety**: clear the selfie and report queues daily.
- Ship a new build with `beta.ps1`, then raise *Latest build* (testers see "A new version is ready"). If an old build is broken, raise *Minimum build* and it asks people to update before continuing.

**Measures that say it's ready for the stores**

| Measure | Target |
|---|---|
| Crash-free sessions (from the errors list vs. active testers) | ≥ 99% |
| Testers who finish onboarding | ≥ 80% |
| Matches that send a message | ≥ 50% |
| Invites accepted | ≥ 30% |
| Open 🐞 feedback marked *planned* for more than a week | 0 |
| Reports reviewed within 24 h | 100% |

## 5. Store screenshots

With an emulator or phone connected (a Pixel 7 gives Play-ready 1080×2400):
```powershell
flutter drive --driver=test_driver/integration_test.dart --target=integration_test/screenshots_test.dart
```
PNGs land in `screenshots/`. They use the demo account, so no real person appears.

## 6. Website (privacy, terms, account deletion)

```powershell
python tools/release/build_site.py
firebase deploy --only hosting
```
Gives `https://<project>.web.app/privacy`, `/terms`, `/guidelines` and `/delete-account`, the URLs Play and Apple ask for. Re-run after editing `assets/legal/*.md`.

## 7. Store listings

See [store/PLAY_STORE.md](store/PLAY_STORE.md) and [store/APP_STORE.md](store/APP_STORE.md): text, data safety answers and review notes.

## 8. Release checklist

- [ ] `flutter test` and `python -m pytest` green; `flutter test integration_test` green on a real phone
- [ ] Version bumped (pubspec + app_info)
- [ ] Legal placeholders filled, lawyer reviewed, site deployed
- [ ] Production Razorpay keys (KYC done) and Razorpay webhook pointing at the production backend
- [ ] Demo login works on production (for store reviewers)
- [ ] Admin → Beta: *Latest build* updated after the store release
