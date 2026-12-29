# Habit Builder

Habits, to-dos, a focus timer and weekly-resetting chore lists on one Today screen.
Fully offline Android app built with Flutter, from `PRD — Habit + Todo + Timer + Weekly Chores App (v1).docx`.

- **Package name:** `com.asmit.habitbuilder` (in `android/app/build.gradle.kts`; it cannot change after the first upload). The test version is `com.asmit.habitbuilder.dev`, see [Dev version](#dev-version)
- **Min Android:** 8.0 (API 26) · **Target:** API 36 · **Compile:** API 37
- **Storage:** SQLite (`sqflite`), Android Auto Backup, JSON export/import
- **Monetisation:** none in v1. No ads, no purchases, no internet permission. See [Adding ads later](#adding-ads-later).

## Project layout

| Path | What |
|---|---|
| `lib/data/` | Database schema/migrations, `AppState` (all data and settings) |
| `lib/logic/` | Streaks and what counts for each kind of habit, units and amounts, weekly chore reset (pure, unit-tested) |
| `lib/services/` | Reminders, focus timer + foreground service, backup |
| `lib/screens/` | Three tabs (Today, Habits, Tasks with to-dos and chores), Stats, Timer, Theme, Onboarding, and Settings with its pages in `settings/` |
| `android/app/src/main/kotlin/.../widget/` | Home screen widgets (Kotlin). See [Home screen widgets](#home-screen-widgets) |
| `android/app/src/main/kotlin/.../alarm/` | Reminders that ring: rules, service and alarm page (Kotlin). See [Alarms](#alarms) |
| `android/app/src/main/kotlin/.../lock/` | App locks: rules, service and lock page (Kotlin). See [App locks](#app-locks) |
| `lib/ui/` | Colour themes, floating tab bar, shared widgets (tick button, progress ring, streak chip), habit buttons, form and grids, confetti and haptics |
| `lib/config.dart` | App name, feedback email and **privacy policy URL: edit before release** |
| `test/` | Tests for streaks, amounts, database upgrades and backups (on a real SQLite), habit screens, chore resets, timer state, feedback, theme contrast, screen layout, and Dart/Kotlin widget parity |
| `android/app/src/test/` | Kotlin tests for the widgets' streak and reset rules, for alarms and for app locks |
| `tool/make_sounds.py` | Makes the two optional tick sounds in `res/raw` |
| `tool/make_icons.py` | Renders Play icon, feature graphic and legacy launcher PNGs |
| `store_assets/` | 512×512 Play icon, 1024×500 feature graphic, phone screenshots |
| `docs/privacy-policy.html` | Privacy policy to host on GitHub Pages |
| `docs/monetization_reference/` | The removed AdMob + "Remove ads" code, kept for later |

## Commands

```powershell
flutter test
```

```powershell
cd android; ./gradlew :app:testDevDebugUnitTest
```

```powershell
flutter build appbundle --release --flavor prod
```

The bundle is written to `build/app/outputs/bundle/prodRelease/app-prod-release.aab`.

## Dev version

"Habit Dev" (orange icon) is the same code with its own package name, so it is installed next to Habit Builder from Google Play. Each has its own data, reminders, widgets and permissions.

| | Habit Builder (`prod`) | Habit Dev (`dev`) |
|---|---|---|
| Package name | `com.asmit.habitbuilder` | `com.asmit.habitbuilder.dev` |
| Branch | `main`: only what was released | `dev`: all new work |
| For | Google Play | Trying changes on a phone |

```powershell
flutter build apk --release --flavor dev --build-name 1.6.0-dev.1
```

- The APK is written to `build/app/outputs/flutter-apk/app-dev-release.apk`. Count the number after `dev.` up with every build: Settings > Version shows it. A newer dev APK installs over the older one and keeps its data.
- Without `--flavor`, every command uses `dev` (`default-flavor` in `pubspec.yaml`). Keep it that way: when the signature of an installed app differs, `flutter run` uninstalls that app with its data, and with `prod` that would be the real app. A bundle built with the wrong flavor can't do harm: Google Play refuses another package name.
- The name and icon are in `android/app/src/dev/res`, and the name for texts inside the app is in `lib/config.dart`.
- To test with real data: in Habit Builder, Settings > Backup > Export backup, then in Habit Dev, Settings > Backup > Import backup. Reminders then come from both apps.
- Anything that needs Google Play can't be tried in Habit Dev: mandatory updates, the rating card and the store page. Use the internal testing track for those.
- **To release:** merge `dev` into `main`, then follow [Build the bundle](#3-build-the-bundle).

## Kinds of habits

| Kind | A day counts when | Logging |
|---|---|---|
| Build | It is ticked, or done the chosen number of times | One tap, or one tap for each time |
| Quit | It is marked "Survived" (shield) | Two buttons: Survived, or Relapsed (cross), which ends the streak; the best streak stays |
| Measurable | The daily goal is reached; without a daily goal, any amount | Plus asks how much to add; Edit and Reset are next to it |

- `habit_log.done = 1` always means "this day counts". `value` holds the amount or number of times, `state` holds `rest` or `slip` (shown as "Relapsed").
- Survived is green and Relapsed is red whatever colour the habit has (`survivedColor` and `relapsedColor` in `lib/ui/palettes.dart`, and `widget_colors.xml` for widgets).
- Every change goes through `AppState.setDay`. Days keep what they earned: a new goal applies from today on.
- Weekly goals (X days a week, or an amount a week) have streaks in weeks. Rest days are passed over and never break a streak.
- Units are in `lib/logic/units.dart`. Focus sessions add their minutes to linked habits measured in min, hr or sec.
- Categories are kept until they are deleted in Settings > Categories. The Habits tab shows the ones with an active habit.
- To try an upgrade on a copy of a real database: `$env:UPGRADE_DB="C:\path\habit_builder.db"; flutter test test/database_test.dart`.

## Settings

- `lib/screens/settings_screen.dart` has five groups with one line per row, and each row shows its value. Rows, sheets and cards are in `lib/ui/settings_ui.dart`.
- Choices are saved in the `meta` table, so backups include them: `openOn`, `confetti`, `tickSound`, `haptics`, `weekStart`, `pomo...`, `countdownMin`, `reminderDefault`, `choreReminderDefault`, `nudge...`.
- **For every release:** add the version to `lib/whats_new.dart`. A test fails when it is missing.
- A lock for this app itself and other fonts are planned for a later version.

## Alarms

A reminder on a habit or to-do can ring like an alarm clock ("Ring like an alarm", column `alarm`, database version 4).

- **Planning:** Kotlin, not Dart, because an alarm has to look at the data when it rings: what is done stays quiet. Rules are in `AlarmRules.kt`, with tests in `AlarmRulesTest.kt`. `Alarms.sync` runs after every change, from `WidgetUpdater.updateAll`, and after a restart, an app update and a new permission. It sets one exact alarm, for the next moment something rings.
- **Ringing:** `AlarmService` plays the phone's own alarm sound at the alarm volume and vibrates, for 5 minutes at most, then leaves a "Missed alarm" notification. `AlarmActivity` is the page with Done, Snooze (10 minutes) and Stop. The notification has the same buttons.
- **Permissions:** notifications and "Alarms & reminders" are needed. Without them, the reminder comes as a normal notification (`NotificationService.canRing` in Dart and `Alarms.canRing` in Kotlin: change both together). Full-screen notifications are optional and asked for once; without them the alarm rings with a notification only.
- An alarm more than 2 minutes late (the phone was off) doesn't ring and is shown as missed. Android can't ring before a restarted phone was unlocked once.

## Whole day

`lib/screens/day_screen.dart`, opened from Today. `dayPlan` puts a habit at its reminder, a to-do at its own time or its reminder, and chores at the reminder of their list. The Today Timeline widget uses the same order.

## App locks

Settings > App locks keeps chosen apps closed until a habit is done for the day, or a to-do for good.

- **Rules:** `lib/logic/app_lock.dart` for the pages and `AppLockRules.kt` for the locking. Change both together; `test/app_lock_test.dart` and `AppLockRulesTest.kt` cover the same cases. A lock follows the habit's own days: days off, rest days and finished weeks are free. Habits to quit can't unlock anything.
- **Locking:** `AppLockService` runs only while something is locked. With the screen on it asks Android once a second which app is open (Usage access) and opens `AppLockActivity` over a locked one (Display over other apps). It stops when everything is done.
- **Starting it:** `AppLocks.sync` runs after every change, from `WidgetUpdater.updateAll`, and from an alarm at each start time and at midnight, after a restart and after an app update. Android lets a closed app start a service from an exact alarm, not from an ordinary one.
- **Way out:** "Open for 5 minutes" after 10 seconds, three times a day for all locks together (`Breaks`). A lock can also be switched off in Settings.
- **Never locked:** this app, Settings, the phone app, the home screen, the system and Google Play (`AppLocks.neverLocked`).
- **Storage:** table `app_lock` (database version 3), in backups. Breaks are in the `app_locks` preferences.
- Which apps are open is compared and forgotten. Never store or log it: the privacy policy says so.

## Mandatory updates

- Installs from Google Play must update: on start and on every return to the app, `lib/services/app_update.dart` asks Play for a newer version and opens Play's full-screen update page. Closing that page leaves `lib/ui/update_gate.dart` on screen until the app is updated.
- Only apps that Play installed are checked. Play can't update an APK from GitHub, because it is signed with another key.
- The app opens as usual when Play can't be asked (no connection), when an update fails, and while a focus session is running.
- It uses `com.google.android.play:app-update`, which goes through the Play Store app and adds no permission.
- **Every** version on Play is mandatory. Versions up to 1.4.0 don't have this check. To reach them, use Play Console: **App bundle explorer > Recovery tools > Prompt users to update**, and choose the old bundle. Google then shows a full-screen prompt at every cold start, which people can still dismiss.
- Play's own page only appears in builds installed from Play. Test it with internal testing: install one version from there, then upload one with a higher version code.

## Colour themes

- Themes live in `lib/ui/palettes.dart`. To add one, add an `AppPalette` with a page, a card and two accents. `test/palettes_test.dart` fails if any text in it is hard to read.
- New installs start on Green & Black and follow the phone's light or dark mode. Installs from 1.1.1 and older keep their wallpaper colours and see a one-time card on Today.
- The choice is saved in the `meta` table (`palette`, `pureBlack`, `themeMode`), so backups include it.
- Habits store one of the `habitColors` values. `displayColor` adjusts it for a dark or light card; the stored value never changes.
- Home screen widgets don't follow the chosen theme. They use the wallpaper's colours on Android 12 and newer.

## Home screen widgets

| Widget | Shows | Ticks |
|---|---|---|
| Today Timeline | Today's habits, to-dos and chores in time order | All three |
| All Habits | Every habit with streak and this week | Today |
| Habit Card | One habit: streak (or today's amount) and a heat grid of past weeks | Today |
| Habit Week | One habit: this week's seven days | Any of the last 7 days |
| Habit Progress | One habit: a ring that fills up to its goal | Today |

- The button ticks, or counts one more. A quit habit has a shield (survived) and a cross (relapsed) instead; a day in Habit Week goes from survived to relapsed to empty. For a measurable habit, plus opens a small window (`WidgetAmountActivity`) that asks how much and can change or reset the day. Rest days are set in the app.

- Widgets are native Kotlin and read `habit_builder.db` directly (`WidgetStore.kt`), so they work and roll over at midnight without the app running. **When a table or column changes, update `WidgetStore.kt` too**, and let it cope with a missing column: after an app update, widgets draw before the app was opened and has upgraded the database.
- `WidgetLogic.kt` repeats the streak, due-today, amount and weekly-reset rules from `lib/logic/`. Change both together; `WidgetLogicTest.kt` covers the same cases as `test/logic_test.dart`.
- New habit icons go in `habitIcons` (Dart) and `WidgetIcons.kt`. `test/widget_icons_test.dart` fails if they differ.
- After a tick, `WidgetSyncService` tells the open app to reload, or runs `syncAfterWidgetTick` (`lib/main.dart`) in the background to update reminders.

## Feedback and ratings

- **Settings > Send feedback** opens the user's email app with a draft to `AppConfig.feedbackEmail`. The app itself sends nothing, so it needs no internet permission and Data safety stays "No data collected".
- **Settings > Rate on Google Play** opens the store page.
- After a streak milestone or a finished day, the app may request Google Play's own rating card: from day 7, after 5 days with ticks, at most every 30 days (`shouldAskForReview`). Play decides whether it appears, and it only works in copies installed from Google Play, so test it on a testing track. Don't put a "Do you like the app?" question in front of it: Play's policy forbids that.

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
2. `flutter build appbundle --release --flavor prod` (5–20 minutes).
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
| Foreground service | Type **special use**, two uses. Describe: "1. A focus (Pomodoro) timer that the user starts. The notification shows time left and Pause/Stop buttons, and the service stops when the timer ends. 2. App locks that the user sets up: chosen apps stay closed until a habit or to-do is done. While an app is locked, the service checks on the device which app is open and shows a page over a locked one. It stops as soon as nothing is locked." Upload a short screen recording of both if asked. |
| Usage access and Display over other apps | Only for app locks, and only if the user turns them on after an explanation in the app. Which apps are open is never stored or sent, so Data safety stays "No data collected". |
| Foreground service, second type | **System exempted**, only while an alarm rings: "A reminder that the user sets to ring like an alarm clock. It rings until the user stops it, 5 minutes at most." |
| Full-screen intent | Alarms on habits and to-dos. Alarms are not the app's core function, so don't ask for the permission to be granted beforehand: the app asks the user, and works without it. |
| Exact alarms | `SCHEDULE_EXACT_ALARM`: reminders and alarms at a time the user sets. The app asks once, when the first reminder is set, and falls back to inexact alarms if denied. |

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
