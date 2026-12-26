import 'package:flutter/material.dart';
import 'package:flutter_foreground_task/flutter_foreground_task.dart';
import 'package:provider/provider.dart';

import '../config.dart';
import '../data/app_state.dart';
import '../services/backup.dart';
import '../services/native_bridge.dart';
import '../services/notifications.dart';
import '../ui/common.dart';
import '../ui/palettes.dart';
import '../utils/dates.dart';
import 'feedback_screen.dart';
import 'theme_screen.dart';
import 'widgets_screen.dart';

/// SET-2, SET-4, SET-5, MON-2.
class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    return Scaffold(
      appBar: AppBar(title: const Text('Settings')),
      body: ListView(
        padding: EdgeInsets.only(bottom: MediaQuery.paddingOf(context).bottom + 24),
        children: [
          const SectionHeader('Appearance'),
          ListTile(
            leading: const Icon(Icons.palette_outlined),
            title: const Text('Theme'),
            subtitle: Text('${themeModeName(state.themeMode)} · ${paletteName(state.paletteId)}'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => Navigator.push(
                context, MaterialPageRoute(builder: (_) => const ThemeScreen())),
          ),
          SwitchListTile(
            secondary: const Icon(Icons.vibration),
            title: const Text('Haptic feedback'),
            subtitle: const Text('Gentle vibration when you tick things off'),
            value: state.hapticsEnabled,
            onChanged: state.setHapticsEnabled,
          ),
          ListTile(
            leading: const Icon(Icons.widgets_outlined),
            title: const Text('Home screen widgets'),
            subtitle: const Text('Tick habits without opening the app'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => Navigator.push(
                context, MaterialPageRoute(builder: (_) => const WidgetsScreen())),
          ),
          const SectionHeader('Week'),
          ListTile(
            leading: const Icon(Icons.calendar_today_outlined),
            title: const Text('Week starts on'),
            subtitle: const Text('Chore lists reset at midnight on this day'),
            trailing: DropdownButton<int>(
              value: state.weekStartDay,
              underline: const SizedBox.shrink(),
              items: [
                for (var d = 1; d <= 7; d++) DropdownMenuItem(value: d, child: Text(weekdayLong[d - 1])),
              ],
              onChanged: (d) => state.setWeekStartDay(d!),
            ),
          ),
          const SectionHeader('Focus timer'),
          _NumberTile(
            icon: Icons.timelapse,
            title: 'Pomodoro focus',
            value: state.pomoFocusMin,
            min: 1,
            max: 180,
            unit: 'min',
            onChanged: (v) => state.setTimerDefaults(focus: v),
          ),
          _NumberTile(
            icon: Icons.free_breakfast_outlined,
            title: 'Short break',
            value: state.pomoShortBreakMin,
            min: 1,
            max: 60,
            unit: 'min',
            onChanged: (v) => state.setTimerDefaults(shortBreak: v),
          ),
          _NumberTile(
            icon: Icons.weekend_outlined,
            title: 'Long break',
            value: state.pomoLongBreakMin,
            min: 1,
            max: 90,
            unit: 'min',
            onChanged: (v) => state.setTimerDefaults(longBreak: v),
          ),
          _NumberTile(
            icon: Icons.repeat,
            title: 'Rounds before a long break',
            value: state.pomoRoundsBeforeLong,
            min: 1,
            max: 12,
            unit: '',
            onChanged: (v) => state.setTimerDefaults(rounds: v),
          ),
          _NumberTile(
            icon: Icons.hourglass_bottom,
            title: 'Default countdown',
            value: state.countdownMin,
            min: 1,
            max: 180,
            unit: 'min',
            onChanged: (v) => state.setTimerDefaults(countdown: v),
          ),
          const SectionHeader('Reminders'),
          ListTile(
            leading: const Icon(Icons.alarm),
            title: const Text('Default reminder time'),
            subtitle: const Text('Suggested when you add a habit or task reminder'),
            trailing: Text(formatMinutes(state.defaultReminderTime)),
            onTap: () async {
              final t = await pickTime(context, state.defaultReminderTime);
              if (t != null) await state.setDefaultReminderTime(t);
            },
          ),
          ListTile(
            leading: const Icon(Icons.cleaning_services_outlined),
            title: const Text('Default chore reminder'),
            subtitle: const Text('Used for new chore lists'),
            trailing: Text(formatMinutes(state.choreReminderDefault)),
            onTap: () async {
              final t = await pickTime(context, state.choreReminderDefault);
              if (t != null) await state.setChoreReminderDefault(t);
            },
          ),
          SwitchListTile(
            secondary: const Icon(Icons.nightlight_outlined),
            title: const Text('Evening nudge'),
            subtitle: Text(state.nudgeEnabled
                ? '"You have X things left today" at ${formatMinutes(state.nudgeTime)}'
                : 'Off'),
            value: state.nudgeEnabled,
            onChanged: (v) async {
              if (v) {
                final ok = await NotificationService.ensureReminderPermissions(context, state);
                if (!ok) {
                  if (context.mounted) showSnack(context, 'Turn on notifications for Habit Builder first.');
                  return;
                }
              }
              await state.setNudge(enabled: v);
            },
          ),
          if (state.nudgeEnabled)
            ListTile(
              leading: const SizedBox(width: 24),
              title: const Text('Nudge time'),
              trailing: Text(formatMinutes(state.nudgeTime)),
              onTap: () async {
                final t = await pickTime(context, state.nudgeTime);
                if (t != null) await state.setNudge(time: t);
              },
            ),
          ListTile(
            leading: const Icon(Icons.battery_alert_outlined),
            title: const Text('Reminders arriving late?'),
            subtitle: const Text(
                'Some phones (Xiaomi, Oppo, Realme, Samsung) pause apps to save battery. '
                'Tap to allow Habit Builder to run unrestricted.'),
            isThreeLine: true,
            onTap: () => FlutterForegroundTask.openIgnoreBatteryOptimizationSettings(),
          ),
          const SectionHeader('Backup'),
          ListTile(
            leading: const Icon(Icons.upload_file),
            title: const Text('Export backup'),
            subtitle: Text(_lastBackupLabel(state.meta('lastBackupAt'))),
            onTap: () async {
              try {
                final ok = await BackupService.export(state);
                if (ok && context.mounted) showSnack(context, 'Backup saved.');
              } catch (e) {
                if (context.mounted) showSnack(context, 'Could not save the backup.');
              }
            },
          ),
          ListTile(
            leading: const Icon(Icons.restore),
            title: const Text('Import backup'),
            subtitle: const Text('Replaces all current data with the backup file'),
            onTap: () => _import(context, state),
          ),
          const SectionHeader('Feedback'),
          ListTile(
            leading: const Icon(Icons.forum_outlined),
            title: const Text('Send feedback'),
            subtitle: const Text('Suggest an idea, report a problem or ask a question'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => Navigator.push(
                context, MaterialPageRoute(builder: (_) => const FeedbackScreen())),
          ),
          ListTile(
            leading: const Icon(Icons.star_outline_rounded),
            title: const Text('Rate on Google Play'),
            subtitle: const Text('Opens the Play Store page'),
            onTap: () async {
              final ok = await NativeBridge.openStorePage();
              if (!ok && context.mounted) showSnack(context, 'Could not open Google Play.');
            },
          ),
          const SectionHeader('About'),
          ListTile(
            leading: const Icon(Icons.shield_outlined),
            title: const Text('Privacy'),
            subtitle: const Text('Your data stays on this phone'),
            onTap: () => showDialog(
              context: context,
              builder: (ctx) => AlertDialog(
                title: const Text('Privacy'),
                content: const SingleChildScrollView(
                  child: Text(
                    'Habit Builder has no account and no server. Your habits, tasks, chores and '
                    'focus history are stored only on this device and in your own Android backup.\n\n'
                    'The app does not use the internet, shows no ads and contains no analytics '
                    'or tracking.\n\n'
                    'Feedback you write is only sent if you send it yourself from your email app.\n\n'
                    'Full policy: ${AppConfig.privacyPolicyUrl}',
                  ),
                ),
                actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('OK'))],
              ),
            ),
          ),
          AboutListTile(
            icon: const Icon(Icons.info_outline),
            applicationName: AppConfig.appName,
            applicationVersion: NativeBridge.info.version,
            applicationLegalese: 'Habits, to-dos, focus timer and weekly chores in one app.',
          ),
        ],
      ),
    );
  }

  String _lastBackupLabel(String? iso) {
    final d = iso == null ? null : DateTime.tryParse(iso);
    if (d == null) return 'Save all your data to a file';
    return 'Last backup: ${friendlyDate(dateKey(d))}';
  }

  Future<void> _import(BuildContext context, AppState state) async {
    Map<String, Object?>? data;
    try {
      data = await BackupService.pickBackup();
    } on FormatException catch (e) {
      if (context.mounted) showSnack(context, e.message);
      return;
    } catch (_) {
      if (context.mounted) showSnack(context, 'Could not read that file.');
      return;
    }
    if (data == null || !context.mounted) return;
    final when = DateTime.tryParse('${data['exportedAt']}');
    final ok = await confirm(
      context,
      title: 'Restore this backup?',
      message: 'All current habits, tasks, chores and focus history will be replaced'
          '${when != null ? ' with the backup from ${friendlyDate(dateKey(when))}' : ''}. '
          'This cannot be undone.',
      action: 'Restore',
    );
    if (!ok) return;
    try {
      await state.importData(data);
      if (context.mounted) showSnack(context, 'Backup restored.');
    } on FormatException catch (e) {
      if (context.mounted) showSnack(context, e.message);
    } catch (_) {
      if (context.mounted) showSnack(context, 'That backup could not be restored.');
    }
  }
}

class _NumberTile extends StatelessWidget {
  const _NumberTile({
    required this.icon,
    required this.title,
    required this.value,
    required this.min,
    required this.max,
    required this.unit,
    required this.onChanged,
  });

  final IconData icon;
  final String title;
  final int value;
  final int min;
  final int max;
  final String unit;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    return ListTile(
      leading: Icon(icon),
      title: Text(title),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          IconButton(
            tooltip: 'Decrease $title',
            onPressed: value > min ? () => onChanged(value - 1) : null,
            icon: const Icon(Icons.remove_circle_outline),
          ),
          SizedBox(
            width: 56,
            child: Text(unit.isEmpty ? '$value' : '$value $unit', textAlign: TextAlign.center),
          ),
          IconButton(
            tooltip: 'Increase $title',
            onPressed: value < max ? () => onChanged(value + 1) : null,
            icon: const Icon(Icons.add_circle_outline),
          ),
        ],
      ),
    );
  }
}
