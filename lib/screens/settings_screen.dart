import 'package:flutter/material.dart';
import 'package:flutter_foreground_task/flutter_foreground_task.dart';
import 'package:provider/provider.dart';

import '../config.dart';
import '../data/app_state.dart';
import '../services/native_bridge.dart';
import '../services/notifications.dart';
import '../ui/common.dart';
import '../ui/palettes.dart';
import '../ui/settings_ui.dart';
import '../utils/dates.dart';
import 'feedback_screen.dart';
import 'settings/about_screens.dart';
import 'settings/app_locks_screen.dart';
import 'settings/archived_screen.dart';
import 'settings/backup_screen.dart';
import 'settings/categories_screen.dart';
import 'settings/focus_settings_screen.dart';
import 'settings/reminders_screen.dart';
import 'theme_screen.dart';
import 'widgets_screen.dart';

const _startPages = {
  StartPage.today: 'Today',
  StartPage.weekly: 'Habits · Weekly',
  StartPage.tick: 'Habits · Tick',
  StartPage.measure: 'Habits · Measure',
  StartPage.todos: 'Tasks · To-dos',
  StartPage.chores: 'Tasks · Chores',
};

/// Everything you can set, with its current value, one line each. Longer
/// choices open their own page or sheet. (SET-2, SET-4, SET-5)
class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    void open(Widget page) => Navigator.push(context, MaterialPageRoute(builder: (_) => page));
    final reminders = state.reminderCount;

    return Scaffold(
      appBar: AppBar(title: const Text('Settings')),
      body: ListView(
        padding: settingsPadding(context),
        children: [
          SettingsGroup(
            title: 'Look & feel',
            children: [
              SettingRow(
                icon: Icons.palette_outlined,
                label: 'Theme',
                value: '${themeModeName(state.themeMode)} · ${paletteName(state.paletteId)}',
                onTap: () => open(const ThemeScreen()),
              ),
              SettingRow(
                icon: Icons.celebration_outlined,
                label: 'Celebrations',
                value: switch ((state.confetti, state.tickSound)) {
                  (true, true) => 'Confetti & sound',
                  (true, false) => 'Confetti',
                  (false, true) => 'Sound',
                  (false, false) => 'Message only',
                },
                onTap: () => _celebrations(context),
              ),
              SettingSwitch(
                icon: Icons.vibration,
                label: 'Haptic feedback',
                value: state.hapticsEnabled,
                onChanged: state.setHapticsEnabled,
              ),
              SettingRow(
                icon: Icons.widgets_outlined,
                label: 'Home screen widgets',
                onTap: () => open(const WidgetsScreen()),
              ),
            ],
          ),
          SettingsGroup(
            title: 'Your day',
            children: [
              SettingRow(
                icon: Icons.open_in_new_rounded,
                label: 'Open app on',
                value: _startPages[state.startPage],
                onTap: () async {
                  final v = await showChoices(
                    context,
                    title: 'Open app on',
                    options: [for (final e in _startPages.entries) (e.key, e.value)],
                    selected: state.startPage,
                    note: 'Used the next time the app starts.',
                  );
                  if (v != null) await state.setStartPage(v);
                },
              ),
              SettingRow(
                icon: Icons.calendar_today_outlined,
                label: 'Week starts on',
                value: weekdayLong[state.weekStartDay - 1],
                onTap: () async {
                  final v = await showChoices(
                    context,
                    title: 'Week starts on',
                    options: [for (var d = 1; d <= 7; d++) (d, weekdayLong[d - 1])],
                    selected: state.weekStartDay,
                    note: 'Weekly chores start fresh at midnight on this day.',
                  );
                  if (v != null) await state.setWeekStartDay(v);
                },
              ),
              SettingRow(
                icon: Icons.timer_outlined,
                label: 'Focus timer',
                value: '${state.pomoFocusMin} / ${state.pomoShortBreakMin} / ${state.pomoLongBreakMin} min',
                onTap: () => open(const FocusSettingsScreen()),
              ),
              SettingRow(
                icon: Icons.lock_outline_rounded,
                label: 'App locks',
                value: state.activeLockCount == 0 ? 'Off' : '${state.activeLockCount} on',
                onTap: () => open(const AppLocksScreen()),
              ),
              SettingRow(
                icon: Icons.label_outline,
                label: 'Categories',
                value: state.categories.isEmpty ? 'None yet' : '${state.categories.length}',
                onTap: () => open(const CategoriesScreen()),
              ),
              SettingRow(
                icon: Icons.archive_outlined,
                label: 'Archived habits',
                value: state.archivedHabits.isEmpty ? 'None' : '${state.archivedHabits.length}',
                onTap: () => open(const ArchivedHabitsScreen()),
              ),
            ],
          ),
          SettingsGroup(
            title: 'Reminders',
            children: [
              SettingRow(
                icon: Icons.notifications_outlined,
                label: 'All reminders',
                value: reminders == 0 ? 'None' : '$reminders active',
                onTap: () => open(const RemindersScreen()),
              ),
              SettingRow(
                icon: Icons.alarm,
                label: 'Default times',
                value: '${formatMinutes(state.defaultReminderTime)}, ${formatMinutes(state.choreReminderDefault)}',
                onTap: () => open(const DefaultTimesScreen()),
              ),
              SettingRow(
                icon: Icons.nightlight_outlined,
                label: 'Evening nudge',
                value: state.nudgeEnabled ? formatMinutes(state.nudgeTime) : 'Off',
                onTap: () => _nudge(context),
              ),
              SettingRow(
                icon: Icons.battery_alert_outlined,
                label: 'Reminders arriving late?',
                onTap: () => _late(context),
              ),
            ],
          ),
          SettingsGroup(
            title: 'Data & privacy',
            children: [
              SettingRow(
                icon: Icons.save_alt_rounded,
                label: 'Backup',
                value: lastBackup(state) ?? 'Not yet',
                onTap: () => open(const BackupScreen()),
              ),
              SettingRow(
                icon: Icons.shield_outlined,
                label: 'Privacy',
                value: 'Stays on this phone',
                onTap: () => open(const PrivacyScreen()),
              ),
            ],
          ),
          SettingsGroup(
            title: 'Help',
            children: [
              SettingRow(
                icon: Icons.forum_outlined,
                label: 'Send feedback',
                onTap: () => open(const FeedbackScreen()),
              ),
              SettingRow(
                icon: Icons.star_outline_rounded,
                label: 'Rate on Google Play',
                onTap: () async {
                  final ok = await NativeBridge.openStorePage();
                  if (!ok && context.mounted) showSnack(context, 'Could not open Google Play.');
                },
              ),
              SettingRow(
                icon: Icons.auto_awesome_outlined,
                label: "What's new",
                onTap: () => open(const WhatsNewScreen()),
              ),
              SettingRow(
                icon: Icons.info_outline,
                label: 'Version',
                value: NativeBridge.info.version,
                onTap: () => showLicensePage(
                  context: context,
                  applicationName: AppConfig.appName,
                  applicationVersion: NativeBridge.info.version,
                  applicationLegalese: 'Habits, to-dos, focus timer and weekly chores in one app.',
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  void _celebrations(BuildContext context) => showSettingsSheet<void>(
        context,
        title: 'Celebrations',
        builder: (_) => Consumer<AppState>(
          builder: (context, state, _) => Column(
            children: [
              SettingSwitch(
                icon: Icons.celebration_outlined,
                label: 'Confetti',
                note: 'When you reach a streak or finish everything for today. The message always shows.',
                value: state.confetti,
                onChanged: state.setConfetti,
              ),
              SettingSwitch(
                icon: Icons.volume_up_outlined,
                label: 'Sound',
                note: 'A soft sound when you tick something off. Quiet when your phone is on silent.',
                value: state.tickSound,
                onChanged: state.setTickSound,
              ),
            ],
          ),
        ),
      );

  void _nudge(BuildContext context) => showSettingsSheet<void>(
        context,
        title: 'Evening nudge',
        builder: (_) => Consumer<AppState>(
          builder: (context, state, _) => Column(
            children: [
              SettingSwitch(
                icon: Icons.nightlight_outlined,
                label: 'Remind me in the evening',
                note: 'Says how many things are left today. Nothing comes when all is done.',
                value: state.nudgeEnabled,
                onChanged: (v) async {
                  if (v && !await NotificationService.ensureReminderPermissions(context, state)) {
                    if (context.mounted) {
                      // A message would be hidden behind the sheet.
                      Navigator.pop(context);
                      showSnack(context, 'Turn on notifications for Habit Builder first.');
                    }
                    return;
                  }
                  await state.setNudge(enabled: v);
                },
              ),
              if (state.nudgeEnabled)
                SettingRow(
                  icon: Icons.schedule,
                  label: 'Time',
                  value: formatMinutes(state.nudgeTime),
                  onTap: () async {
                    final t = await pickTime(context, state.nudgeTime);
                    if (t != null) await state.setNudge(time: t);
                  },
                ),
            ],
          ),
        ),
      );

  void _late(BuildContext context) => showSettingsSheet<void>(
        context,
        title: 'Reminders arriving late?',
        builder: (ctx) => Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text(
                'Some phones, such as Xiaomi, Oppo, Realme and Samsung, pause apps to save battery. '
                'On the next screen, allow Habit Builder to run without limits.',
              ),
              const SizedBox(height: 16),
              FilledButton(
                onPressed: () {
                  Navigator.pop(ctx);
                  FlutterForegroundTask.openIgnoreBatteryOptimizationSettings();
                },
                child: const Text('Open battery settings'),
              ),
            ],
          ),
        ),
      );
}
