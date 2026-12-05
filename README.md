# Habit Builder

Habits, to-dos, a focus timer and weekly-resetting chore lists on one Today screen.
Fully offline Android app built with Flutter, from `PRD — Habit + Todo + Timer + Weekly Chores App (v1).docx`.

- **Package name:** `com.asmit.habitbuilder` (in `android/app/build.gradle.kts`; it cannot change after the first upload)
- **Min Android:** 8.0 (API 26) · **Target:** API 36 · **Compile:** API 37
- **Storage:** SQLite (`sqflite`), Android Auto Backup, JSON export/import
- **Monetisation:** none in v1. No ads, no purchases, no internet permission. See [Adding ads later](#adding-ads-later).

## Project layout

| Path | What |
|---|---|
| `lib/data/` | Database schema/migrations, `AppState` (all data and settings) |
| `lib/logic/` | Streaks, heatmap statuses, weekly chore reset (pure, unit-tested) |
| `lib/services/` | Reminders, focus timer + foreground service, backup |
| `lib/screens/` | Today, Habits, To-dos, Chores, Stats, Timer, Settings, Onboarding |
| `lib/ui/` | Shared widgets (tick button, progress ring, week dots, streak chip), confetti and haptics |
| `lib/config.dart` | App name and **privacy policy URL: edit before release** |
| `test/logic_test.dart` | Tests for streaks, skipped-week chore resets, timer state |
| `tool/make_icons.py` | Renders Play icon, feature graphic and legacy launcher PNGs |
| `store_assets/` | 512×512 Play icon, 1024×500 feature graphic, phone screenshots |
| `docs/privacy-policy.html` | Privacy policy to host on GitHub Pages |
| `docs/monetization_reference/` | The removed AdMob + "Remove ads" code, kept for later |

## Commands

```powershell
flutter test
```

```powershell
flutter build appbundle --release
```

The bundle is written to `build/app/outputs/bundle/release/app-release.aab`.

## Publishing on Google Play: step by step

### 1. Create the upload key (once, keep it forever)

```powershell
keytool -genkey -v -keystore $env:USERPROFILE\upload-keystore.jks -keyalg RSA -keysize 2048 -validity 10000 -alias upload
```

Create `android/key.properties` (git-ignored, never commit it):

```
storePassword=<password>
keyPassword=<password>
keyAlias=upload
storeFile=C:/Users/<you>/upload-keystore.jks
```

Back up the `.jks` file and the passwords somewhere safe (a password manager plus a USB drive). Without this file the release build is signed with the debug key, which Play rejects.

### 2. Host the privacy policy

1. Fill in `[DEVELOPER NAME]`, `[CONTACT EMAIL]` and `[DATE]` in `docs/privacy-policy.html`.
2. Push to GitHub. In the repo: **Settings > Pages > Source: Deploy from a branch > `main` / `/docs`**.
3. The URL becomes `https://<user>.github.io/<repo>/privacy-policy.html`. Open it to check.
4. Put that URL in `lib/config.dart` (`privacyPolicyUrl`).

### 3. Build the bundle

1. Bump `version:` in `pubspec.yaml` for every upload (`1.0.0+1` → `1.0.1+2`; the number after `+` must always go up).
2. `flutter build appbundle --release` (5–20 minutes).
3. Install a release build on a real phone and open every tab before uploading.

### 4. Play Console account

1. Sign up at <https://play.google.com/console> (one-time US$25 fee, identity verification takes a few days).
2. Choose a **personal** or **organisation** account. New personal accounts must run a closed test (step 7) before production.

### 5. Create the app and the store listing

**Create app:** name *Habit Builder*, default language, App, Free.

**Main store listing** (ready-to-paste text is in `store_assets/listing.md`)
- Short description (max 80 characters), for example: *Habits, to-dos, focus timer and weekly chores. Offline, no ads, no account.*
- Full description (max 4000 characters).
- App icon: `store_assets/play_icon_512.png`.
- Feature graphic: `store_assets/feature_graphic_1024x500.png`.
- Phone screenshots (2–8): `store_assets/screenshots/`.
- Category: Productivity. Contact email: required.

### 6. App content (Policy > App content)

| Section | Answer |
|---|---|
| Privacy policy | Your GitHub Pages URL |
| Ads | **No, my app does not contain ads** |
| App access | All functionality is available without special access |
| Content rating | Fill in the questionnaire (Utility/Productivity, no violence etc.) → usually *Everyone / 3+* |
| Target audience | 13+ (avoids the Families policy) |
| Data safety | **No data collected, no data shared.** Data is not encrypted in transit (none is sent). Users can delete data by clearing storage/uninstalling. |
| Advertising ID | **No** (the `AD_ID` permission is removed in the manifest) |
| Government / financial / health apps | No |
| Foreground service | Type **special use**. Describe: "A focus (Pomodoro) timer that the user starts. The notification shows time left and Pause/Stop buttons, and the service stops when the timer ends." Upload a short screen recording of the timer notification if asked. |
| Exact alarms | `SCHEDULE_EXACT_ALARM`: reminders at a time the user sets. The app asks once, when the first reminder is set, and falls back to inexact alarms if denied. |

### 7. Closed testing (new personal accounts)

1. **Testing > Closed testing > Create track**, upload the `.aab`, add testers by email list or Google Group.
2. You need **at least 12 testers opted in for 14 days in a row**. Share the opt-in link, and ask testers to install and keep the app.
3. Check reminders on several brands (Samsung, Xiaomi, Realme/Oppo, Pixel). Fix issues and upload new versions to the same track (bump the version each time).
4. After 14 days, **Dashboard > Apply for production** and answer the questions about your test.

### 8. Production

1. **Production > Create new release**, upload the latest `.aab`, write release notes.
2. Countries: all, or pick some. Start with a staged rollout (for example 20%) if you like.
3. Send for review. The first review usually takes a few days.

### 9. After launch

- Watch **Android vitals** for crashes and ANRs.
- Reply to reviews.
- Every update: bump the version, build, test on a phone, upload.

## Adding ads later

The AdMob banner, UMP consent and the "Remove ads" purchase were removed for v1. The code is in `docs/monetization_reference/`. To bring it back:

1. `flutter pub add google_mobile_ads in_app_purchase`.
2. Copy `ads.dart.txt` / `billing.dart.txt` back to `lib/services/ads.dart` / `billing.dart`, and wire `AdsService.init`, `BillingService` and `BannerAdSlot` into `main.dart` and `home_shell.dart` again.
3. Manifest: add `INTERNET`, `ACCESS_NETWORK_STATE` and the `com.google.android.gms.ads.APPLICATION_ID` meta-data; delete the `AD_ID` `tools:node="remove"` line.
4. Keep the WorkManager/Room keep rules in `android/app/proguard-rules.pro` (AdMob uses WorkManager; see LEARNINGS #4).
5. Update the privacy policy, Data safety (Device IDs for advertising), the Ads declaration (Yes) and the Advertising ID declaration.

## Known gaps vs the PRD

- UI strings are in Dart, not ARB resource files (PRD: "ready for translation").
- The evening nudge is scheduled for the current day with the live count. If the app isn't opened on a given day, no nudge is sent that day.
- Chore reset runs on app start, on resume and at midnight while the app is open. There is no background job, but the reset is computed from dates, so it is always right the next time the app opens.
