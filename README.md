# Habit Builder

Habits, to-dos, a focus timer and weekly-resetting chore lists on one Today screen.
Fully offline Android app built with Flutter, from `PRD — Habit + Todo + Timer + Weekly Chores App (v1).docx`.

- **Package name:** `com.asmit.habitbuilder` (in `android/app/build.gradle.kts`, it cannot change after the first upload)
- **Min Android:** 8.0 (API 26) · **Target:** API 36 · **Compile:** API 37
- **Storage:** SQLite (`sqflite`), Android Auto Backup, JSON export/import
- **Monetisation:** AdMob adaptive banner and a one-time `remove_ads` Play Billing product

## Project layout

| Path | What |
|---|---|
| `lib/data/` | Database schema/migrations, `AppState` (all data and settings) |
| `lib/logic/` | Streaks, heatmap statuses, weekly chore reset (pure, unit-tested) |
| `lib/services/` | Reminders, focus timer + foreground service, ads + consent, billing, backup |
| `lib/screens/` | Today, Habits, To-dos, Chores, Stats, Timer, Settings, Onboarding |
| `lib/config.dart` | **Ad unit ID, product ID, privacy policy URL: edit before release** |
| `test/logic_test.dart` | Tests for streaks, skipped-week chore resets, timer state |
| `tool/make_icons.py` | Renders Play icon, feature graphic and legacy launcher PNGs |
| `store_assets/` | 512×512 Play icon and 1024×500 feature graphic |
| `docs/privacy-policy.html` | Privacy policy to host on GitHub Pages / Google Sites |

## Commands

```powershell
flutter test
```

```powershell
flutter run
```

```powershell
flutter build appbundle --release
```

The bundle is written to `build/app/outputs/bundle/release/app-release.aab`.

## Before you publish

1. **Upload key.** Create one and point `android/key.properties` at it (both are git-ignored):
   ```powershell
   keytool -genkey -v -keystore $env:USERPROFILE\upload-keystore.jks -keyalg RSA -keysize 2048 -validity 10000 -alias upload
   ```
   `android/key.properties`:
   ```
   storePassword=<password>
   keyPassword=<password>
   keyAlias=upload
   storeFile=C:/Users/<you>/upload-keystore.jks
   ```
   Without this file the release build is signed with the debug key, which Play rejects.
2. **AdMob.** Create the app and an adaptive banner unit in AdMob. Put the unit ID in `lib/config.dart` and the app ID in `android/app/src/main/AndroidManifest.xml` (`com.google.android.gms.ads.APPLICATION_ID`). Both are Google's test IDs now. In AdMob, also set up the GDPR (EEA/UK) message under Privacy & messaging so the consent form appears.
3. **Remove ads product.** In Play Console > Monetize > In-app products, create `remove_ads` (one-time) at ₹99 / $1.99. It only appears once a build with billing is uploaded to a test track.
4. **Privacy policy.** Fill in the placeholders in `docs/privacy-policy.html`, host it, and set `AppConfig.privacyPolicyUrl`.
5. **Play Console declarations**
   - Data safety: Device or other IDs collected by AdMob for advertising; nothing else collected or shared.
   - Advertising ID: yes (AD_ID permission is declared).
   - Target audience: 13+.
   - Foreground service: type *special use*. Describe the focus timer the user starts.
   - Exact alarms: `SCHEDULE_EXACT_ALARM` for user-set reminders. The app asks for it once, when the first reminder is set, and falls back to inexact alarms when it is denied.
6. **Closed test.** New personal accounts need 12+ testers for 14 days before production access. Test reminders on Samsung, Xiaomi, Realme/Oppo and Pixel.
7. **Version.** Bump `version:` in `pubspec.yaml` (`1.0.0+1` → `1.0.1+2`) for every upload.

## Known gaps vs the PRD

- UI strings are in Dart, not ARB resource files (PRD: "ready for translation").
- The evening nudge is scheduled for the current day with the live count. If the app isn't opened on a given day, no nudge is sent that day.
- Chore reset runs on app start, on resume and at midnight while the app is open. There is no background job, but the reset is computed from dates, so it is always right the next time the app opens.
