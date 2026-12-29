# Change log

Every bug fix, new feature and improvement in Habit Builder, newest first. Use it to answer Google's questions when applying for production ("What did you change based on your closed test?").

**How to add a line** (Claude does this in every chat, see CLAUDE.md)

- Put it in the table under **Not released yet**. When a version is released, replace "Not released yet" in its heading with the date, and start a new table above it.
- **Type:** `Bug fix`, `New feature` or `Improvement`.
- **Found by:** `Tester`, `Owner` (own phone), `Own testing` (emulator and automatic tests), or `–` when it was not recorded. A `–` under **Why** means the same. For a tester, add how they told us (email, chat, Play review) and what they said, without names.
- Only write what really happened. The GitHub repo is public, so no names, email addresses or phone numbers.

**Where the versions went:** 1.0.0 is in closed testing on Google Play. 1.1.0 to 1.4.0 were released on GitHub only. 1.5.0 was sent to closed testing on 27 Dec 2026, so testers get everything from 1.1.0 to 1.5.0 in that one update.

---

## Not released yet: 1.6.0 (on the branch `dev`)

| Date | Type | What changed | Why | Found by |
|---|---|---|---|---|
| 29 Dec 2026 | Improvement | A separate test version, "Habit Dev" with an orange icon, that is installed next to the app from Google Play. Nothing changes for users. | So new versions are tried on a real phone, side by side with the released one, before testers get them. | Owner |
| 29 Dec 2026 | New feature | Alarms: a reminder for a habit or to-do can ring like an alarm clock, with sound and vibration until it is stopped, also in silent mode. Its page has Done, Snooze (10 minutes) and Stop. Habits and to-dos that are done already don't ring. | The owner asked for a real alarm, not only a notification. | Owner |
| 29 Dec 2026 | New feature | Whole day: one page with all habits, to-dos and chores of the day in time order, with a line for the time now. Other days can be opened too, also ahead. | The owner asked for a view of the entire day. | Owner |
| 29 Dec 2026 | Improvement | A to-do with a reminder but no time of its own stands at its reminder in the Today Timeline widget, not under "Any time". | So the widget and the new Whole day page show the same order. | Own testing |
| 29 Dec 2026 | Improvement | A to-do says so when its reminder time has already passed. | Such a reminder never came, and nothing said why. | Own testing |
| 29 Dec 2026 | Bug fix | Delete and Save in a to-do fit on small phones with very large text. | They ran over the edge of the screen. | Own testing |
| 29 Dec 2026 | Improvement | Version in Settings only shows the version number. It no longer opens a long list of software licenses. | The list means nothing to people who use the app and was confusing. | Owner |
| 29 Dec 2026 | Improvement | The + button on Today opens a small menu right above it (Task, Habit, Chore list). The + turns into a cross while it is open. A tap outside, the cross or Back closes it. | It used to open a sheet over half the screen for only three choices, which looked uneven and hid the page. | Owner |
| 27 Dec 2026 | New feature | App locks: chosen apps stay closed until a habit or to-do is done. Tick it on the lock page, start a focus session, or take a 5-minute break. | People asked on Reddit for blocking tied to one task, not only to a timer. | Owner's idea, from research |
| 27 Dec 2026 | Bug fix | After a phone restart, the lock page no longer appears when the locked app isn't open. | An app that was open when the phone was switched off still counted as open. | – |

## 1.5.0: 27 Dec 2026 (Google Play closed testing, GitHub on 29 Dec)

| Date | Type | What changed | Why | Found by |
|---|---|---|---|---|
| 27 Dec 2026 | New feature | Copies from Google Play must update when a new version is out. A running focus session is never interrupted, and the app still opens without a connection. | So everyone has the newest version and its fixes. | Owner |
| 27 Dec 2026 | Improvement | New screenshots and texts on the store page. | To match the new version. | Owner |
| 29 Dec 2026 | Improvement | People still on 1.0.0 get Google Play's own full-screen message to update to 1.5.0 (switched on in Play Console, no app change). | A friend's phone was not asked to update: 1.0.0 has no update check inside it. | Owner |

## 1.4.0: 27 Dec 2026 (GitHub)

| Date | Type | What changed | Why | Found by |
|---|---|---|---|---|
| 27 Dec 2026 | Improvement | New Settings page in five short groups. Every row shows what is chosen. | The owner wanted a more detailed Settings page. | Owner |
| 27 Dec 2026 | New feature | All reminders on one page: change, turn off or add, with a message when Android blocks notifications. | Part of the new Settings page. | Owner |
| 27 Dec 2026 | New feature | Choose the page the app opens on, turn confetti off, or add a soft tick sound. | Part of the new Settings page. | Owner |
| 27 Dec 2026 | Improvement | Categories can be added, renamed, reordered and deleted, and stay until deleted. Archived habits moved to Settings. | Part of the new Settings page. | Owner |
| 27 Dec 2026 | Bug fix | A new Pomodoro or timer length shows on the Focus screen at once. | The waiting timer kept its own old copy, even after a restart. | – |

## 1.3.2: 26 Dec 2026 (GitHub)

| Date | Type | What changed | Why | Found by |
|---|---|---|---|---|
| 26 Dec 2026 | Bug fix | Survived is always green and Relapsed always red, in the app and on every widget. | They used the habit's colour, so Survived came out red on a red habit. | Owner |
| 26 Dec 2026 | Bug fix | The clock on the Focus screen stays in the middle for the stopwatch and while a timer runs. | It moved to the left edge. | Owner |

## 1.3.1: 26 Dec 2026 (GitHub test version)

| Date | Type | What changed | Why | Found by |
|---|---|---|---|---|
| 26 Dec 2026 | Improvement | Habits to quit have two equal buttons, Survived and Relapsed, in the app and on every widget. | "I slipped" was a small grey cross that was hard to see. | Owner |
| 26 Dec 2026 | Improvement | Plus on a measurable habit asks how much to add. Edit and Reset are right next to it. | It added a fixed amount without asking, and the way back was hidden. | Owner |
| 26 Dec 2026 | Improvement | New installs follow the phone's light or dark mode. | The app always started dark. | Owner |

## 1.3.0: 26 Dec 2026 (GitHub test version)

| Date | Type | What changed | Why | Found by |
|---|---|---|---|---|
| 26 Dec 2026 | New feature | Three kinds of habits: build, quit, or measure minutes, pages, km and more, with goals per day or week. | The owner wanted habits to quit and habits to measure, not only to tick. | Owner |
| 26 Dec 2026 | New feature | Habits several times a day, rest days, and categories. | Part of the new habit kinds. | – |
| 26 Dec 2026 | New feature | Three views on the Habits tab: this week, a grid of every day, and amounts with weekly totals. | Part of the new habit kinds. | Owner |
| 26 Dec 2026 | New feature | Focus sessions add their minutes to linked habits. | – | – |
| 26 Dec 2026 | New feature | Habit Progress widget: a ring that fills up to the goal. | – | – |
| 26 Dec 2026 | Bug fix | "Pomodoro" and "Stopwatch" no longer break in two on narrow phones. | The labels did not fit. | – |

## 1.2.0: 26 Dec 2026 (GitHub)

| Date | Type | What changed | Why | Found by |
|---|---|---|---|---|
| 26 Dec 2026 | New feature | Eight colour themes in dark and light, a pure black background and seven new habit colours. | The owner wanted a new look with more choice. | Owner |
| 26 Dec 2026 | Improvement | A floating tab bar with three tabs instead of five. Chores moved into Tasks. | The owner wanted this layout. | Owner |
| 26 Dec 2026 | Bug fix | System buttons match the app's theme on Android 15. | They stayed dark on a dark app. | – |
| 26 Dec 2026 | Bug fix | The last day circle on the habit page is no longer cut off on small screens, and the tabs are easier to hit. | Seven circles were too wide for a 320 px screen, and tab touch areas were only 23 px high. | Own testing |

## 1.1.1: 26 Dec 2026 (released as part of 1.2.0)

| Date | Type | What changed | Why | Found by |
|---|---|---|---|---|
| 26 Dec 2026 | Bug fix | Home screen widgets show habits as soon as they are added or chosen. | A widget added before the first habit stayed on "No habits yet". | – |

## 1.1.0: 26 Dec 2026 (GitHub)

| Date | Type | What changed | Why | Found by |
|---|---|---|---|---|
| 26 Dec 2026 | New feature | Four home screen widgets: Today Timeline, All Habits, Habit Card and Habit Week. They tick without opening the app. | – | – |
| 26 Dec 2026 | New feature | Send feedback and Rate on Google Play in Settings. | – | – |
| 8 Dec 2026 | Improvement | Clearer buttons, section headers and empty pages, a new welcome page, and a better Stats page. | – | – |
| 8 Dec 2026 | Improvement | Privacy policy page with a short summary and dark mode. | – | – |

## 1.0.0: 5 Dec 2026 (first version, Google Play closed testing)

| Date | Type | What changed | Why | Found by |
|---|---|---|---|---|
| 5 Dec 2026 | New feature | Habits with streaks, to-dos, a focus timer and weekly chore lists on one Today screen. Offline, no ads, no account. | First version. | – |
| 5 Dec 2026 | Bug fix | The release build no longer crashes when it opens (fixed before release). | A code shrinker removed a class that was needed at the start. | Own testing |
| 5 Dec 2026 | Bug fix | The first tap on Start works while Android asks for the notification permission (fixed before release). | The timer waited for the answer to that question. | – |

---

## For the production application

- **Feedback from testers:** none is written down here yet. Add each piece as a line above with `Tester` in **Found by**. Google asks what testers said and what changed because of it.
- **Still to check:** whether 1.5.0 is approved, and whether at least 12 testers stay opted in for the 14 days.
