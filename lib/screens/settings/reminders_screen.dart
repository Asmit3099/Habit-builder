import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../config.dart';
import '../../data/app_state.dart';
import '../../models/models.dart';
import '../../services/native_bridge.dart';
import '../../services/notifications.dart';
import '../../ui/alarm_switch.dart';
import '../../ui/common.dart';
import '../../ui/settings_ui.dart';
import '../../utils/dates.dart';

/// Every reminder in one place: change its time, turn it off or add one.
class RemindersScreen extends StatefulWidget {
  const RemindersScreen({super.key});

  @override
  State<RemindersScreen> createState() => _RemindersScreenState();
}

class _RemindersScreenState extends State<RemindersScreen> {
  bool _blocked = false;
  bool _canRing = true;
  late final AppLifecycleListener _lifecycle;

  @override
  void initState() {
    super.initState();
    // Coming back from Android's settings can change the answer.
    _lifecycle = AppLifecycleListener(onResume: _check);
    _check();
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    super.dispose();
  }

  Future<void> _check() async {
    final blocked = !await NotificationService.allowed();
    final canRing = blocked || await NotificationService.canRing();
    if (!mounted || blocked == _blocked && canRing == _canRing) return;
    setState(() {
      _blocked = blocked;
      _canRing = canRing;
    });
  }

  Future<void> _turnOn(AppState state) async {
    final ok = await NotificationService.ensureReminderPermissions(context, state);
    if (!ok) await NativeBridge.openNotificationSettings();
    await _check();
  }

  Future<void> _saveHabit(AppState state, Habit h, int? time) =>
      state.saveHabit((state.habitById(h.id) ?? h).copy()..reminderTime = time);

  Future<void> _ring(AppState state) async {
    if (await allowAlarm(context) && !await NotificationService.canRing()) {
      // Only the alarms are blocked, among this app's notifications.
      await NativeBridge.openNotificationSettings();
    }
    await _check();
    // Alarms that came as notifications until now ring again.
    await NotificationService.syncAll(state);
  }

  Future<void> _add(AppState state, Habit h) async {
    final time = await pickTime(context, state.defaultReminderTime);
    if (time == null || !mounted) return;
    await NotificationService.ensureReminderPermissions(context, state);
    await _saveHabit(state, h, time);
    await _check();
  }

  Widget _row({
    required IconData icon,
    required String name,
    required String when,
    required int time,
    required Future<void> Function(int? time) save,
    bool alarm = false,
    Future<void> Function(bool alarm)? saveAlarm,
    Color? color,
  }) =>
      _ReminderRow(
        alarm: alarm,
        onAlarm: saveAlarm == null
            ? null
            : () async {
                if (!alarm && !await allowAlarm(context)) return;
                await saveAlarm(!alarm);
                await _check();
              },
        icon: icon,
        color: color,
        name: name,
        when: when,
        time: time,
        onChange: () async {
          final t = await pickTime(context, time);
          if (t != null) await save(t);
        },
        onTurnOff: () async {
          await save(null);
          if (mounted) showSnack(context, 'Reminder for $name is off', undo: () => save(time));
        },
      );

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    int byTime(int? a, int? b) => a!.compareTo(b!);
    final habits = state.activeHabits.where((h) => h.reminderTime != null).toList()
      ..sort((a, b) => byTime(a.reminderTime, b.reminderTime));
    final without = state.activeHabits.where((h) => h.reminderTime == null).toList();
    final tasks = state.tasksWithReminder;
    final rings = habits.any((h) => h.alarm) || tasks.any((t) => t.alarm);
    final lists = state.choreLists.where((l) => l.reminderTime != null).toList()
      ..sort((a, b) => byTime(a.reminderTime, b.reminderTime));

    return Scaffold(
      appBar: AppBar(title: const Text('All reminders')),
      body: ListView(
        padding: settingsPadding(context),
        children: [
          if (_blocked)
            _Blocked(
              text: 'Notifications are off for ${AppConfig.appName}, so no reminder can reach you.',
              onTurnOn: () => _turnOn(state),
            )
          else if (rings && !_canRing)
            _Blocked(
              text: 'Android does not let ${AppConfig.appName} ring now, so your alarms come as notifications.',
              onTurnOn: () => _ring(state),
            ),
          if (habits.isEmpty && tasks.isEmpty && lists.isEmpty)
            const EmptyState(
              icon: Icons.notifications_none_rounded,
              title: 'No reminders yet',
              message: 'Add one to a habit, a task or a chore list, and it shows here.',
            ),
          if (habits.isNotEmpty)
            SettingsGroup(
              title: 'Habits',
              children: [
                for (final h in habits)
                  _row(
                    icon: habitIcon(h.icon),
                    color: habitColor(context, h.color),
                    name: h.name,
                    when: h.scheduleType == ScheduleType.weekdays
                        ? weekdaysLabel(h.weekdays, state.weekStartDay)
                        : 'Every day',
                    time: h.reminderTime!,
                    save: (t) => _saveHabit(state, h, t),
                    alarm: h.alarm,
                    saveAlarm: (on) => state.saveHabit(h.copy()..alarm = on),
                  ),
              ],
            ),
          if (tasks.isNotEmpty)
            SettingsGroup(
              title: 'To-dos',
              children: [
                for (final task in tasks)
                  _row(
                    icon: Icons.task_alt_outlined,
                    name: task.title,
                    when: friendlyDate(task.reminderDate),
                    time: task.reminderTime!,
                    save: (t) async {
                      if (t != null && !reminderAt(task.reminderDate, t).isAfter(DateTime.now())) {
                        if (mounted) showSnack(this.context, 'That time has already passed.');
                        return;
                      }
                      task.reminderTime = t;
                      await state.saveTask(task);
                    },
                    alarm: task.alarm,
                    saveAlarm: (on) => state.saveTask(task..alarm = on),
                  ),
              ],
            ),
          if (lists.isNotEmpty)
            SettingsGroup(
              title: 'Weekly chores',
              children: [
                for (final l in lists)
                  _row(
                    icon: Icons.cleaning_services_outlined,
                    name: l.name,
                    when: weekdaysLabel(l.weekdays, state.weekStartDay),
                    time: l.reminderTime!,
                    save: (t) async {
                      l.reminderTime = t;
                      await state.saveChoreList(l);
                    },
                  ),
              ],
            ),
          if (without.isNotEmpty)
            SettingsGroup(
              title: 'Habits without a reminder',
              children: [
                for (final h in without)
                  SettingRow(
                    icon: habitIcon(h.icon),
                    color: habitColor(context, h.color),
                    label: h.name,
                    trailing: const Icon(Icons.add_alert_outlined, semanticLabel: 'Add a reminder'),
                    onTap: () => _add(state, h),
                  ),
              ],
            ),
        ],
      ),
    );
  }
}

class _Blocked extends StatelessWidget {
  const _Blocked({required this.text, required this.onTurnOn});

  final String text;
  final VoidCallback onTurnOn;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Card(
      margin: const EdgeInsets.fromLTRB(12, 8, 12, 0),
      color: scheme.errorContainer,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(text, style: TextStyle(color: scheme.onErrorContainer)),
            const SizedBox(height: 8),
            FilledButton(onPressed: onTurnOn, child: const Text('Turn on')),
          ],
        ),
      ),
    );
  }
}

class _ReminderRow extends StatelessWidget {
  const _ReminderRow({
    required this.icon,
    required this.name,
    required this.when,
    required this.time,
    required this.onChange,
    required this.onTurnOff,
    required this.alarm,
    this.onAlarm,
    this.color,
  });

  final IconData icon;
  final Color? color;
  final String name;
  final String when;
  final int time;
  final VoidCallback onChange;
  final VoidCallback onTurnOff;
  final bool alarm;

  /// Between ringing and a notification. Null for chores, which can't ring.
  final VoidCallback? onAlarm;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    return InkWell(
      onTap: onChange,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 4, 8),
        child: Row(
          children: [
            Icon(icon, size: 22, color: color ?? t.colorScheme.primary),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(name, maxLines: 2, overflow: TextOverflow.ellipsis, style: t.textTheme.bodyLarge),
                  const SizedBox(height: 2),
                  Text.rich(
                    TextSpan(children: [
                      TextSpan(
                        text: formatMinutes(time),
                        style: TextStyle(color: t.colorScheme.primary, fontWeight: FontWeight.w700),
                      ),
                      TextSpan(text: ' · $when'),
                    ]),
                    style: t.textTheme.bodyMedium?.copyWith(color: t.colorScheme.onSurfaceVariant),
                  ),
                ],
              ),
            ),
            if (onAlarm != null)
              IconButton(
                tooltip: alarm ? 'Use a notification for $name' : 'Ring like an alarm for $name',
                isSelected: alarm,
                color: t.colorScheme.onSurfaceVariant,
                icon: const Icon(Icons.alarm_add_outlined),
                selectedIcon: Icon(Icons.alarm_on, color: t.colorScheme.primary),
                onPressed: onAlarm,
              ),
            IconButton(
              tooltip: 'Turn off the reminder for $name',
              icon: const Icon(Icons.notifications_off_outlined),
              onPressed: onTurnOff,
            ),
          ],
        ),
      ),
    );
  }
}

/// The times new reminders start with.
class DefaultTimesScreen extends StatelessWidget {
  const DefaultTimesScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    Future<void> pick(int now, Future<void> Function(int) save) async {
      final t = await pickTime(context, now);
      if (t != null) await save(t);
    }

    return Scaffold(
      appBar: AppBar(title: const Text('Default times')),
      body: ListView(
        padding: settingsPadding(context),
        children: [
          SettingsGroup(
            children: [
              SettingRow(
                icon: Icons.alarm,
                label: 'Habits and to-dos',
                value: formatMinutes(state.defaultReminderTime),
                onTap: () => pick(state.defaultReminderTime, state.setDefaultReminderTime),
              ),
              SettingRow(
                icon: Icons.cleaning_services_outlined,
                label: 'Weekly chores',
                value: formatMinutes(state.choreReminderDefault),
                onTap: () => pick(state.choreReminderDefault, state.setChoreReminderDefault),
              ),
            ],
          ),
          const SettingsNote('New reminders start with these times. The ones you already have stay as they are.'),
        ],
      ),
    );
  }
}
