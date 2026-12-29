# LEARNINGS

Errors hit while building Habit Builder v1 (Flutter, Android, Windows), how each was fixed, and how to avoid it next time.
**Read this before starting work. Add a new entry whenever a new problem costs time.**

Format: **Problem** → **Fix** → **Avoid next time**

---

## Build and toolchain

### 1. Kotlin "Could not close incremental caches" (release build failed after 10 min)
- **Problem:** `:android_file_picker:compileReleaseKotlin` and `:flutter_foreground_task:compileReleaseKotlin` failed. The project is on `D:` and the pub cache is on `C:`, and Kotlin incremental compilation breaks across drives on Windows.
- **Fix:** add `kotlin.incremental=false` to `android/gradle.properties` (done).
- **Avoid:** for a new project on `D:`, add that line before the first build, or keep the project and pub cache on the same drive.

### 2. flutter_local_notifications 23 needs compileSdk 37
- **Problem:** the plugin requires `compileSdk = 37`, but only platform 36 was installed. `sdkmanager --install "platforms;android-37"` fails with "Failed to find package".
- **Fix:** the package name has a minor version, so install `platforms;android-37.0`, then set `compileSdk = 37` in `android/app/build.gradle.kts`.
- **Avoid:** after `flutter pub add`, check each plugin README for compileSdk/minSdk requirements before the first build. List SDK packages with `sdkmanager --list | grep platforms`.

### 3. Release builds take 5–23 minutes and outlive the 10-minute tool timeout
- **Problem:** foreground `flutter build` calls timed out. A background build was killed when the session ended, so the work was lost. The first build also downloaded CMake 3.22.1.
- **Fix:** run `flutter build ...` with `run_in_background` and wait for the completion notice. Don't stack polling/wait loops on top.
- **Avoid:** always start Gradle builds in the background. Try the dev APK itself on the emulator, so that the file the owner gets is the one that was tested, and build the `.aab` only for the final output.

### 4. App crashed on launch in release only ("Habit Builder keeps stopping")
- **Problem:** `Failed to create an instance of androidx.work.impl.WorkDatabase`. With `isMinifyEnabled = true`, R8 removed WorkManager's Room database class, which is created by reflection. WorkManager comes in through `google_mobile_ads`. `flutter analyze` and the unit tests passed; only running the release build showed it.
- **Fix:** keep rules in `android/app/proguard-rules.pro`:
  ```
  -keep class * extends androidx.room.RoomDatabase { <init>(); }
  -keep class androidx.work.impl.WorkDatabase_Impl { *; }
  -keep class androidx.work.** { *; }
  -keep class androidx.room.** { *; }
  ```
- **Avoid:** never call a build "final" until the **release** build has been installed and opened on an emulator or phone. Add these keep rules whenever minify is on and ads/WorkManager are used.

### 5. `INSTALL_FAILED_VERSION_DOWNGRADE` when reinstalling
- **Problem:** `--split-per-abi` APKs get version code `1000 * abi + n` (x86_64 = 4001). Installing the plain `app-release.apk` (version code 1) over it was refused, so the **old crashing build kept running**, which looked like the fix had failed.
- **Fix:** `adb uninstall com.asmit.habitbuilder`, then install.
- **Avoid:** install the same kind of build each time, or uninstall first. Check that `adb install` printed `Success` before trusting a test.

## Dart / Flutter API surprises (plugins newer than expected)

### 6. Plugin APIs had changed
- **Problem:** recent majors changed signatures. `flutter_local_notifications` 23 uses named parameters (`initialize(settings:)`, `show(id:)`, `zonedSchedule(id:, scheduledDate:, ...)`, `cancel(id:)`). `file_picker` 13 uses static methods (`FilePicker.saveFile` returns a `Uri?`; `FilePicker.pickFile` returns `PlatformFile?` with `readAsBytes()`). `flutter_timezone` 5 returns `TimezoneInfo` (use `.identifier`). `flutter_foreground_task` 11's `startService` takes `serviceTypes:`.
- **Fix:** read the plugin source in `%LOCALAPPDATA%\Pub\Cache\hosted\pub.dev\<pkg>-<ver>\lib` before writing code.
- **Avoid:** after `flutter pub add`, check the signatures of the functions you will call first. Don't write from memory.

### 7. `dynamic_color` 2.1 returns a different `ColorScheme` type
- **Problem:** it imports `package:material_ui`, so its `ColorScheme` is not Flutter's. Mixing them gave "Diagnosticable can't be assigned to ColorScheme".
- **Fix:** take only `lightDynamic?.primary` and build Flutter's scheme with `ColorScheme.fromSeed(seedColor: ...)`.
- **Avoid:** check a package's imports when its types don't match Flutter's.

### 8. Name clashes with plugin exports
- **Problem:** `Priority` clashed with `flutter_local_notifications`, and `AppState` clashed with `google_mobile_ads`.
- **Fix:** `import '../models/models.dart' show ScheduleType;` and `import 'package:google_mobile_ads/google_mobile_ads.dart' hide AppState;`.
- **Avoid:** prefer app-specific names (`TaskPriority`, `HabitAppState`), or use `show`/`hide` from the start in files that import plugins. Flutter's `material.dart` has its own `LockState`. `package:intl` also exports a `TextDirection`: in a file with painters, import it with `hide TextDirection`.

### 9. Deprecated Flutter APIs (Flutter 3.47)
- `ReorderableListView.onReorder` → `onReorderItem`. Its `newIndex` is already adjusted, so **remove** the `if (newIndex > oldIndex) newIndex -= 1;` line.
- Run `flutter analyze` after every batch of files, not only at the end.

## Windows / shell gotchas

### 10. Git Bash rewrites Android paths
- **Problem:** `adb shell cat /sdcard/ui.xml` became `C:/Program Files/Git/sdcard/ui.xml`.
- **Fix/Avoid:** prefix adb commands that use device paths with `MSYS_NO_PATHCONV=1`, or use PowerShell.

### 11. Python print fails on characters like `₹` or `—`
- **Problem:** `UnicodeEncodeError: 'charmap' codec` from the cp1252 console.
- **Fix/Avoid:** run with `PYTHONIOENCODING=utf-8`.

### 12. Pillow arcs stroke inward
- **Problem:** in `tool/make_icons.py`, the round caps sat outside the ring because `ImageDraw.arc(width=w)` draws inside the bounding box.
- **Fix:** grow the box by `w/2` so the stroke is centred on the radius.

## Emulator and testing

### 13. Emulator showed the old project's app (a "clicker")
- **Problem:** the AVD keeps its last state, so `com.example.service_app` from another project was on screen. Starting the emulator a second time failed with "Running multiple emulators with the same AVD".
- **Fix:** run `adb devices` first and reuse the running emulator. Launch the app explicitly: `adb shell am start -n com.asmit.habitbuilder/com.asmit.habit_builder.MainActivity`. Uninstall stale apps with the user's OK.
- **Avoid:** before testing, list third-party apps with `adb shell pm list packages -3` and launch this app explicitly.

### 14. The emulator screen is 320×640 and slow (software GPU)
- Taps right after a navigation can land on the next screen (the timer opened slowly, and a second tap opened the link picker). Wait 3–4 s after navigating, and use `uiautomator dump` to find button bounds.
- Cold start measured 7.7 s on this emulator (SwiftShader GPU). Measure the PRD's 1.5 s target on a real phone, not here.

## Editing and store prep

### 15. Bash heredocs holding Dart code fail with "unexpected EOF while looking for matching `'`"
- **Problem:** a `python - <<'PYEOF' ... PYEOF` command containing Dart strings with quotes and `\'` broke in the Bash tool, even with a quoted heredoc delimiter, so the whole batch of edits was lost.
- **Fix:** write the Python edit script to the scratchpad with the Write tool, then run `python <path>`. Make the script print `MISSING` for any old text it can't find instead of asserting, so one stale anchor doesn't block the rest.
- **Avoid:** use the Edit tool or a script file for multi-line code edits; never inline large code in a shell heredoc.

### 16. Removing ads: also strip what the ad SDK merges into the manifest
- **Problem:** dropping `google_mobile_ads` from pubspec leaves other plugins that can still merge `com.google.android.gms.permission.AD_ID` into the final manifest, and Play then asks for an Advertising ID declaration.
- **Fix:** `<uses-permission android:name="com.google.android.gms.permission.AD_ID" tools:node="remove" />` (with `xmlns:tools` on `<manifest>`), and remove `INTERNET` when nothing needs it.
- **Avoid:** after removing an SDK, check the merged manifest (`build/app/intermediates/merged_manifests/release/.../AndroidManifest.xml`) for leftover permissions. Fewer SDKs make the Data safety form "No data collected".

### 17. Docs drift when features are removed
- **Problem:** after the ads were removed, the in-app Privacy dialog, privacy-policy.html and README still described AdMob and billing.
- **Fix/Avoid:** when a feature is removed, grep the repo (`grep -rni "admob\|ads\|billing" lib docs README.md`) and update every user-facing text in the same change.

### 18. First "Start" tap did nothing when the notification-permission dialog appeared
- **Problem:** on a fresh install, `FocusTimerController.start()` awaited `requestNotificationsPermission()`. While the system dialog was up, the timer never started on that tap, and a second tap could have started it twice.
- **Fix:** add a timeout and `catchError` to the permission await, then re-check `state.isActive` before starting.
- **Avoid:** any `await` on a system dialog before a state change needs a timeout and a re-check of the state afterwards. Test first-run flows on a **fresh install** (uninstall first), because permissions granted earlier hide this.

## Home screen widgets (RemoteViews)

### 19. Tinted outline shapes came out as solid blobs
- **Problem:** ring and "today" outline drawables (`<shape>` with only a `<stroke>`) were drawn fully filled once `setColorFilter` tinted them, so every unticked circle looked ticked. Android fills a shape that has no `<solid>` when a colour filter is set.
- **Fix:** add `<solid android:color="@android:color/transparent" />` to every stroke-only shape that gets tinted.
- **Avoid:** look at a screenshot of each widget state (ticked and unticked) before trusting the layout.

### 20. Widget colours were wrong in dark mode
- **Problem:** two causes. A translucent colour filter over a white shape mixes with the white, so faint cells stayed almost white on a dark widget. Colours worked out in Kotlin while drawing also stay as they were when the phone switches theme.
- **Fix:** tint with an opaque colour and set the see-through part with `setImageAlpha`; pass a light and a dark colour with `RemoteViews.setColorInt` (Android 12+). See `tint()` in `WidgetUpdater.kt`.
- **Avoid:** switch the theme both ways with the widget already on screen: `adb shell cmd uimode night yes`, then `no`.

### 21. No `testReleaseUnitTest` task
- **Problem:** `gradlew :app:testReleaseUnitTest` fails with "task not found": Android Gradle Plugin 9 only creates unit test tasks for the debug build.
- **Fix/Avoid:** run `gradlew :app:testDevDebugUnitTest` (since the dev and prod versions, the flavor is part of the name).

### 22. Multi-line search and replace silently missed on CRLF files
- **Problem:** an edit script matched single-line text but not multi-line text, because the target file had Windows line endings. Half the edits applied, and a build was started on the half-edited files.
- **Fix/Avoid:** read with `.replace('\r\n', '\n')` before matching, exit with an error when any edit is missing, and chain the build with `&&` so it can't start on a partial edit.

### 24. Widgets stayed empty after a habit was created or chosen (1.1.0)
- **Problem:** a widget added before any habit existed kept saying "No habits yet", and Habit Card and Habit Week stayed empty after a habit was chosen, although a tap opened the right habit. Launchers apply an update to the views already on screen, so views hidden by `showEmpty()` stayed hidden. For the same reason a future day in Habit Week could keep last week's tick action.
- **Fix:** every widget starts from `newWidget()` in `WidgetUpdater.kt`, which shows the content and hides the empty message. Days that can't be ticked get their own tap action. Fixed in 1.1.1; stuck widgets repair themselves on update.
- **Avoid:** each update must set every property any other state changes (visibility, tap, description). Test each widget from its empty state, **seen on the home screen first**, then add or choose a habit. Seeding data before adding the widget hides this bug.

### 34. A widget preview picture from the small emulator is blurred
- **Problem:** at 320×640 a widget is only about 110 px wide.
- **Fix:** `adb shell wm size 960x1920` and `adb shell wm density 480` give the same layout at three times the resolution. Resize the widget, take the screenshot, crop it to its bounds from `uiautomator dump`, then `wm size reset` and `wm density reset`. Previews are in `res/drawable-nodpi/widget_preview_*.png` and are listed as assets in `pubspec.yaml`.

### 35. A date and an amount look the same
- **Problem:** in a row of days, "23" could be the 23rd or 23 minutes. The tests couldn't notice; a screenshot with real-looking data did.
- **Fix/Avoid:** days without an amount show a dash for habits that show amounts. Look at every new view once with a year of mixed data.

### 36. A quick tap that guesses, and answers that are hard to see (1.3.0)
- **Problem:** plus on a measurable habit added a fixed amount without asking, the way back was only in a day sheet, and "I slipped" was a small grey cross. All tests passed; the first person to use it on a phone was lost.
- **Fix:** plus asks "How much?", Edit and Reset stand next to it, and a quit habit has two equal buttons, Survived (shield) and Relapsed (cross), in the app and on every widget.
- **Avoid:** when a tap could mean more than one thing, ask. Show every answer with the same weight, and put the way back next to the button that changed something.

### 37. A default that was written down can't be changed later
- **Problem:** onboarding saved `themeMode = dark` although nobody had chosen it, so changing the default to "follow the phone" doesn't reach those installs.
- **Fix/Avoid:** save a setting only when the user chooses it.

### 38. The stopwatch clock sat at the left edge
- **Problem:** a `Column` in a `SingleChildScrollView` is only as wide as its widest child. Pomodoro and Timer had something full width below the clock, the stopwatch and a running countdown had not, so the page shrank and moved left. The layout tests only opened the default mode.
- **Fix:** a `SizedBox(width: double.infinity)` in the column.
- **Avoid:** test every mode of a screen, and check positions, not only that nothing overflows.

### 39. Colours that carry meaning must not depend on the habit's colour
- **Problem:** Survived used the habit's own colour and Relapsed a neutral one. On a red habit, Survived came out red.
- **Fix:** green and red are fixed in both themes. Days without an answer are neutral on quit habits.

### 40. New timer lengths didn't reach the Focus screen
- **Problem:** Settings saved a new Pomodoro length, but Focus still showed the old one, even after a restart: the waiting timer has its own saved copy.
- **Fix:** the Focus timer page calls `FocusTimerController.configure()` after each change, and so does a restored backup. A running session keeps its length.
- **Avoid:** when a setting is copied into saved state, update both. Test it by opening the other screen afterwards.

### 41. Two texts that look the same in a test failure
- **Problem:** "Expected 8:00 AM, actual 8:00 AM". `intl` puts a narrow space (`\u202f`) before AM and PM.
- **Fix/Avoid:** replace `\u202f` before comparing times in tests.

### 42. A test that waits for Android hangs forever
- **Problem:** `await NativeBridge...` in a `testWidgets` test never came back, so the run went on until it was stopped. Without a mock, a method channel gets no reply in a test.
- **Fix:** mock the channel. `setMockMessageHandler(name, (_) async => null)` stands for "nothing on Android listens" and gives `MissingPluginException`.
- **Avoid:** run a new test file with `flutter test --timeout 30s` first.

### 43. A record with a list in it never equals another one
- **Problem:** `expect((['a'], 1), (['a'], 1))` fails and prints the same text twice. Records compare lists by identity, and `expect` only looks inside a list that stands on its own.
- **Fix/Avoid:** give lists their own `expect`.

### 44. Starting a service while the app is closed (app locks)
- **Problem:** Android 12 and newer refuse most service starts from the background. An alarm set with `setAndAllowWhileIdle` is not enough.
- **Fix:** start from an exact alarm (`setExactAndAllowWhileIdle`). When a start is refused, `AppLocks.sync` sets one for half a second later. Without the "Alarms & reminders" permission, the lock waits for the next time the app or a widget is used.
- **Avoid:** test such starts with the app closed (`adb shell am kill`), not only from inside the app.

### 45. A locked app counted as open after a restart (app locks)
- **Problem:** the lock page appeared although the locked app was not open. The service's first look goes back 6 hours, and an app that was open when the phone was switched off has no "left" event, so it still counted as open. The tests with a fresh emulator never showed it.
- **Fix:** the first look starts at the last phone start at the earliest, and only the app opened last counts.
- **Avoid:** events can be missing at a restart or a crash. Test "the app was open, restart, open something else".

## Installing on phones

### 23. "App not installed as package conflicts with an existing package"
- **Problem:** the 1.1.0 APK would not install over the first test APKs (`release_apk/`). Those were signed with the debug key because `key.properties` did not exist yet, and Android refuses an update signed with a different key (`INSTALL_FAILED_UPDATE_INCOMPATIBLE`).
- **Fix:** in the old app, Settings > Export backup and check that the file is in Downloads. Uninstall, install the new APK, choose "Start empty", then Settings > Import backup. Checked from 1.0.0 to 1.1.0: every table came back identical.
- **Avoid:** share only APKs signed with the upload key (`apksigner verify --print-certs` must not say "Android Debug"). Copies from Google Play will probably conflict too, because Play signs with its own key.

## Studying other apps

### 25. The reference APK could not be opened, and most of its code was missing
- **Problem:** The reference app's APK is only the base part of a split install (`requiredSplitTypes="base__abi,base__density"`, no `lib/` folder). Without `libapp.so` there is no Dart code to read and the app can't run, so the create habit and theme screens could not be checked.
- **Fix:** use what the base part does hold: `aapt2 dump`, `assets/flutter_assets` (clips, config, sample data), native classes through `dexdump`, and the public store pages. Results are in `Reference_apk/analysis/`.
- **Avoid:** check with `unzip -l app.apk | grep lib/` first. For studying an app's look, screenshots and a short screen recording from the phone are worth more than the APK.

## Layout tests and driving the emulator

### 26. Layout tests reported text that doesn't fit, although it does
- **Problem:** Flutter's test font draws every letter as a full square, so rows "overflowed" at 200% text that fit on a phone. The same run also hid real problems: tab touch areas only 23 px high, and seven day circles too wide for a 320 px screen.
- **Fix:** `loadPhoneFonts()` in `test/fake_state.dart` loads Roboto from the Flutter SDK. `test/look_test.dart` then opens every screen at 320 and 412 px, at 100% and 200% text.
- **Avoid:** call `setUpAll(loadPhoneFonts)` in any test that checks sizes, and measure touch areas with `getRect` instead of trusting how a button looks.

### 27. `AnimatedSize` crashes with a zero duration
- **Problem:** "A RenderAnimatedSize was mutated in its own performLayout" when animations are turned off and the duration is set to `Duration.zero`.
- **Fix/Avoid:** leave `AnimatedSize` out when animations are off. Other animated widgets accept a zero duration.

### 28. System buttons stayed dark on a dark app (Android 15, three-button navigation)
- **Problem:** Flutter asked for light navigation icons, but the buttons stayed dark grey on black. Android 15 adds `FORCE_LIGHT_NAVIGATION_BARS` while the *window background* is light, and ours followed the phone's light mode instead of the theme chosen in the app.
- **Fix:** `matchWindow()` in `MainActivity.kt` sets the window background to the app theme's brightness.
- **Avoid:** when the app has its own dark mode, test it on a phone in light mode with three-button navigation, and check `adb shell dumpsys window | grep mLastAppearance`.
- **Emulator limit:** the Android 15 emulator's launcher draws these buttons itself and keeps them grey on any dark app while the phone is in light mode, its own Camera app included. Judge by the flags (no `LIGHT_NAVIGATION_BARS` on a dark app), and look at the buttons on a real phone.

### 29. Quick `adb` taps ran on after the app had closed
- **Problem:** a chain of `input tap` and `keyevent 4` on fixed positions left the app on the slow emulator, and the next taps opened a Google search on the home screen.
- **Fix/Avoid:** before every tap, check that `dumpsys window` shows this app in `mCurrentFocus`, and find buttons by name with `uiautomator dump`, retrying while the screen loads.

- **More surprises:** `uiautomator dump` lists a text field without its label, so tap it by position. The first text field ever opened on a new emulator brings up the keyboard's own stylus tip, which darkens the page and swallows what `input text` types. Check with `adb logcat -d | grep StylusEducation` before blaming the app.

### 30. Widget tests failed at the end with "A Timer is still pending"
- **Problem:** every change to a habit starts a short timer in `AppState` that updates the reminders later, so tests that tick something ended while it was still waiting.
- **Fix/Avoid:** let the test run past it before it ends: `await tester.pump(const Duration(seconds: 6));`. The `_test` wrapper in `test/habits_ui_test.dart` does this.

### 31. A speed test failed only because other tests were running
- **Problem:** scrolling measured 100 ms per frame while five test processes ran at once, and 11 to 20 ms alone.
- **Fix/Avoid:** measure speed alone and after a warm-up scroll, and keep the limit in the shared test wide (250 ms). It is there to catch a grid that has become many times slower, not to prove 60 frames a second.

### 46. "Semantics are not enabled" stopped a whole test file from loading
- **Problem:** `final add = find.bySemanticsLabel('Add');` in the body of a `group` failed, and none of the tests in that file ran. This finder only works while a test is running.
- **Fix:** make it a function: `Finder add() => find.bySemanticsLabel('Add');`.
- **Avoid:** also look for icons inside their button (`find.descendant`). Habit rows use the same plus and cross as the add button.

### 47. "flutter has exited unexpectedly: PathExistsException" with two test runs at once
- **Problem:** two `flutter test` commands started at the same moment both copied `build/unit_test_assets/NativeAssetsManifest.json`. One crashed before running any test, and left a `flutter_01.log` in the project.
- **Fix:** run the crashed part again and delete the log.
- **Avoid:** give one `flutter test` several files (it runs them in parallel by itself), or start separate runs about 10 seconds apart. Check the exit code of every part.

### 48. A picture of a page from a test was never written
- **Problem:** `matchesGoldenFile('C:/...png')` with `--update-goldens` passed, but there was no file: the drive letter was read as the scheme of a web address.
- **Fix/Avoid:** `matchesGoldenFile(Uri.file('C:/...png'))`, and check that the file is there. Such pictures show a new page without a build.

### 49. `flutter run` can delete the real app and its data from a phone
- **Problem:** when an install fails because the installed copy has another signature (as the one from Google Play has), Flutter uninstalls it, data included, and installs again without asking (`installApp` in `flutter_tools/lib/src/android/android_device.dart`).
- **Fix:** `default-flavor: dev` in `pubspec.yaml`, so a command without `--flavor` only ever touches Habit Dev.
- **Avoid:** never run or install the `prod` flavor on the owner's phone.

## Database changes

### 32. Widgets draw before the app has upgraded the database
- **Problem:** after an app update Android redraws the widgets at once, but the new columns only exist after the app was opened. A query that names a new column fails, and the widget goes blank.
- **Fix:** `WidgetStore.kt` selects all columns and gives a default when one is missing (`Cursor.optional`).
- **Avoid:** test an update with widgets already on the home screen, and look at them **before** opening the app.

### 33. New installs and updated installs can end up with different tables
- **Problem:** sqflite calls `onCreate` for a new database and never `onUpgrade`, so columns that exist only in a migration are missing on a fresh install.
- **Fix:** `onCreate` runs the v1 statements and then every migration. `test/database_test.dart` compares a fresh database with an upgraded one.
- **Avoid:** never add a column in only one of the two places.

## Process lessons (what to do differently from the start)

1. **Verify on a device before saying "done".** The first "final output" `.aab` crashed on launch.
2. **Check plugin requirements and APIs right after `pub add`**: compileSdk, manifest entries, method signatures.
3. **Set Windows-specific Gradle flags up front** (`kotlin.incremental=false`).
4. **Run long builds in the background and test with a single ABI.**
5. **Use names that won't clash** with plugin exports.
6. **Add R8 keep rules for reflection-based libraries** (WorkManager/Room, Gson) before the first release build.
