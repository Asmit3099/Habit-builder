# CLAUDE.md

## Learnings: read first, every session

@LEARNINGS.md

`LEARNINGS.md` (imported above, so it loads with this file every time) records the errors already hit in this project, their fixes, and how to avoid them. Follow it. **When a new error costs time, add an entry to LEARNINGS.md** in its Problem → Fix → Avoid format before finishing the turn.

## Project

Habit Builder: an offline Android app (habits, to-dos, focus timer, weekly-reset chores), built from `PRD — Habit + Todo + Timer + Weekly Chores App (v1).docx`. See `README.md` for layout and the release checklist.

- Stack: Flutter 3.47 / Dart 3.13, sqflite, provider, flutter_local_notifications 23, flutter_foreground_task 11, google_mobile_ads 9, in_app_purchase.
- Package name: `com.asmit.habitbuilder` (Kotlin namespace `com.asmit.habit_builder`). Launch activity: `com.asmit.habitbuilder/com.asmit.habit_builder.MainActivity`.
- Two flavors: `prod` is the app on Google Play. `dev` is "Habit Dev" with an orange icon, package `com.asmit.habitbuilder.dev`, installed next to it (launch: `com.asmit.habitbuilder.dev/com.asmit.habit_builder.MainActivity`). `dev` is the default flavor. Texts that name the app as the phone shows it use `AppConfig.appName`.
- compileSdk 37, targetSdk 36, minSdk 26. Release builds use R8 (`isMinifyEnabled = true`); keep rules are in `android/app/proguard-rules.pro`.
- Data model changes: bump `AppDatabase.schemaVersion` and add a migration in `lib/data/database.dart`. Never edit the v1 create statements.

## Environment (Windows)

- Flutter: `D:\Android_Development\development\flutter`
- Android SDK: `D:\Android_Development\Sdk` (adb: `D:/Android_Development/Sdk/platform-tools/adb`)
- Emulator AVD: `Flutter_Emulator` (320×640, Android 15). Run `adb devices` first: it may already be running.
- The project is on `D:` and the pub cache on `C:`, so `kotlin.incremental=false` stays in `android/gradle.properties`.

## Commands

- `flutter analyze` after every batch of edits
- `flutter test`
- Kotlin tests: `gradlew :app:testDevDebugUnitTest` in `android/`
- Dev APK for the owner's phone and the emulator (background): `flutter build apk --release --flavor dev --build-name <version>-dev.<n>` → copy `build/app/outputs/flutter-apk/app-dev-release.apk` to `release_apk/HabitDev-<version>-dev.<n>.apk`. Count `n` up with every build.
- Play bundle (background, 5–20 min): `flutter build appbundle --release --flavor prod` → `build/app/outputs/bundle/prodRelease/app-prod-release.aab`

## Rules

- **Work on the branch `dev`.** `main` only holds what was released. When the owner releases a version, `dev` is merged into `main` and the bundle is built from there.
- **The owner tests with the dev APK**, next to the app from Google Play. Build it when changes are ready to try, and try that same file on the emulator first. For one very small fix, ask whether they want a build. Never give them a `prod` APK for testing: it can't be installed over the copy from Google Play.
- Before calling work done, install the **release** build on the emulator, open it, and check `adb logcat -b crash`, Before starting the work of release build ask me explicitly, there might be a very small fix and I might not even require the release build or test build.  
- Create some list or file in which i can continuously add bugs and feature enhancements, and this list you'll continuously pull and fix those things and cross out those as done. This way I won't need to wait for your work to finish then only I can give the fixes, features or bugs. I'll continuously keep updating the file and you'll continuously keep working on that.
- **Log every change in `CHANGELOG.md`.** In every chat, each bug fix, new feature or improvement (also a small one) gets a line there in the same turn, under "Not released yet": date, type, what changed, why, and who found it. When a version is released, move those lines under its number. The owner uses this file to apply for production on Google Play, so write only what really happened, in plain words, and no personal data (the repo is public).
- Check plugin signatures in the pub cache before using a plugin API you haven't verified here.
- Don't commit `android/key.properties`, `*.jks` or real AdMob IDs taken from secrets.
