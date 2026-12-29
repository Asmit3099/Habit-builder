import 'package:flutter/material.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:timezone/data/latest_all.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

import '../config.dart';
import '../data/app_state.dart';
import '../models/models.dart' show Habit, ScheduleType;
import '../utils/dates.dart';
import 'native_bridge.dart';

/// Local reminders. Scheduled notifications survive reboots and app updates
/// through the plugin's boot receiver (see AndroidManifest.xml).
class NotificationService {
  NotificationService._();

  static final FlutterLocalNotificationsPlugin plugin = FlutterLocalNotificationsPlugin();
  static bool _initialized = false;

  static const int timerEndId = 9000;
  static const int nudgeId = 900001;
  static const int _habitBase = 100000;
  static const int _taskBase = 2000000;
  static const int _choreBase = 3000000;

  static const _reminderChannel = AndroidNotificationDetails(
    'reminders',
    'Reminders',
    channelDescription: 'Habit, task and chore reminders',
    importance: Importance.high,
    priority: Priority.high,
    icon: 'ic_stat_check',
    category: AndroidNotificationCategory.reminder,
  );

  static const _nudgeChannel = AndroidNotificationDetails(
    'evening_nudge',
    'Evening nudge',
    channelDescription: 'A gentle evening summary of what is left today',
    importance: Importance.defaultImportance,
    icon: 'ic_stat_check',
  );

  static const _timerChannel = AndroidNotificationDetails(
    'timer_alerts',
    'Focus timer alerts',
    channelDescription: 'Sound and vibration when a focus session ends',
    importance: Importance.high,
    priority: Priority.high,
    icon: 'ic_stat_check',
    category: AndroidNotificationCategory.alarm,
    enableVibration: true,
    playSound: true,
  );

  static AndroidFlutterLocalNotificationsPlugin? get _android =>
      plugin.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();

  /// Safe to call from the main isolate and the timer service isolate.
  static Future<void> init() async {
    if (_initialized) return;
    tzdata.initializeTimeZones();
    try {
      final info = await FlutterTimezone.getLocalTimezone();
      tz.setLocalLocation(tz.getLocation(info.identifier));
    } catch (_) {
      // Unknown zone id: keep the default (UTC) rather than crash.
    }
    await plugin.initialize(
      settings: const InitializationSettings(
        android: AndroidInitializationSettings('ic_stat_check'),
      ),
    );
    _initialized = true;
  }

  static Future<bool> canScheduleExact() async =>
      await _android?.canScheduleExactNotifications() ?? false;

  static Future<AndroidScheduleMode> _scheduleMode() async => await canScheduleExact()
      ? AndroidScheduleMode.exactAllowWhileIdle
      : AndroidScheduleMode.inexactAllowWhileIdle;

  /// Whether Android lets this app show notifications at all.
  static Future<bool> allowed() async {
    try {
      return await _android?.areNotificationsEnabled() ?? true;
    } catch (_) {
      return true;
    }
  }

  /// REM-5: asks for notification permission (Android 13+) and, once, for the
  /// exact-alarm permission. Called only when the user first sets a reminder.
  static Future<bool> ensureReminderPermissions(BuildContext context, AppState state) async {
    final android = _android;
    if (android == null) return true;
    final granted = await android.requestNotificationsPermission() ?? true;
    if (!granted) return false;
    final exact = await android.canScheduleExactNotifications() ?? true;
    if (!exact && state.meta('exactAlarmAsked') != '1' && context.mounted) {
      await state.setMeta('exactAlarmAsked', '1', notify: false);
      if (!context.mounted) return granted;
      final go = await _explain(
        context,
        title: 'On-time reminders',
        text: 'To deliver reminders at the exact minute you choose, allow '
            '"Alarms & reminders" for ${AppConfig.appName} on the next screen. '
            'Without it, Android may deliver them a few minutes late.',
      );
      if (go) await android.requestExactAlarmsPermission();
    }
    return granted;
  }

  /// Reminders that ring are played by Kotlin (android/.../alarm), under the
  /// same conditions as `Alarms.canRing`. When false, they come as
  /// notifications like all others.
  static Future<bool> canRing() async {
    try {
      if (!await canScheduleExact() || !await allowed()) return false;
    } catch (_) {
      return false;
    }
    try {
      final channels = await _android?.getNotificationChannels() ?? const [];
      return !channels.any((c) => c.id == 'alarms' && c.importance == Importance.none);
    } catch (_) {
      return true;
    }
  }

  /// Asks for what an alarm needs: notifications, to stop it, and the exact
  /// time. Opening on a locked phone is optional, so that is asked once.
  /// False when it couldn't ring.
  static Future<bool> ensureAlarmPermissions(BuildContext context, AppState state) async {
    final android = _android;
    if (android == null) return true;
    if (!(await android.requestNotificationsPermission() ?? true)) return false;
    if (!await canScheduleExact()) {
      if (!context.mounted) return false;
      final go = await _explain(
        context,
        title: 'Let alarms ring',
        text: 'An alarm has to ring at the exact minute. Allow "Alarms & reminders" for ${AppConfig.appName} on the '
            'next screen.',
      );
      if (!go) return false;
      await android.requestExactAlarmsPermission();
      if (!await canScheduleExact()) return false;
    }
    if (state.meta('alarmPageAsked') != '1' && !await NativeBridge.canFillLockScreen() && context.mounted) {
      await state.setMeta('alarmPageAsked', '1', notify: false);
      if (!context.mounted) return true;
      final go = await _explain(
        context,
        title: 'Show alarms on the lock screen',
        text: 'Allow full-screen notifications for ${AppConfig.appName} on the next screen, and an alarm fills the screen '
            'of a locked phone. Without it, the alarm still rings, and you stop it from its notification.',
      );
      if (go) await android.requestFullScreenIntentPermission();
    }
    return true;
  }

  static Future<bool> _explain(BuildContext context, {required String title, required String text}) async =>
      await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text(title),
          content: Text(text),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Not now')),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Allow')),
          ],
        ),
      ) ??
      false;

  /// Asks for notification permission for the focus timer (Android 13+).
  static Future<void> requestNotificationPermission() async {
    await _android?.requestNotificationsPermission();
  }

  static tz.TZDateTime _nextInstance(int minutes, {int? weekday}) {
    final now = tz.TZDateTime.now(tz.local);
    var t = tz.TZDateTime(tz.local, now.year, now.month, now.day, minutes ~/ 60, minutes % 60);
    if (weekday != null) {
      while (t.weekday != weekday) {
        t = tz.TZDateTime(tz.local, t.year, t.month, t.day + 1, t.hour, t.minute);
      }
    }
    if (!t.isAfter(now)) {
      final step = weekday != null ? 7 : 1;
      t = tz.TZDateTime(tz.local, t.year, t.month, t.day + step, t.hour, t.minute);
    }
    return t;
  }

  static String _reminderText(Habit h) {
    if (h.isQuit) return 'Survived or relapsed today? Tap to mark the day.';
    if (h.isMeasure) return 'Time for "${h.name}". Tap to add an amount.';
    return 'Time for "${h.name}". Tap to tick it off.';
  }

  /// Cancels and reschedules every reminder from the current data.
  static Future<void> syncAll(AppState s) async {
    if (!_initialized) return;
    try {
      final pending = await plugin.pendingNotificationRequests();
      for (final p in pending) {
        if (p.id != timerEndId) await plugin.cancel(id: p.id);
      }
      final mode = await _scheduleMode();
      final canRing = await NotificationService.canRing();
      const details = NotificationDetails(android: _reminderChannel);

      for (final h in s.activeHabits) {
        final time = h.reminderTime;
        if (time == null || h.id == null || h.alarm && canRing) continue;
        final body = _reminderText(h);
        if (h.scheduleType == ScheduleType.weekdays) {
          for (var wd = 1; wd <= 7; wd++) {
            if (!hasWeekday(h.weekdays, wd)) continue;
            await plugin.zonedSchedule(
              id: _habitBase + h.id! * 10 + wd,
              scheduledDate: _nextInstance(time, weekday: wd),
              notificationDetails: details,
              androidScheduleMode: mode,
              title: h.name,
              body: body,
              matchDateTimeComponents: DateTimeComponents.dayOfWeekAndTime,
            );
          }
        } else {
          await plugin.zonedSchedule(
            id: _habitBase + h.id! * 10,
            scheduledDate: _nextInstance(time),
            notificationDetails: details,
            androidScheduleMode: mode,
            title: h.name,
            body: body,
            matchDateTimeComponents: DateTimeComponents.time,
          );
        }
      }

      final now = tz.TZDateTime.now(tz.local);
      for (final t in s.tasks) {
        final time = t.reminderTime;
        if (t.isDone || time == null || t.id == null || t.alarm && canRing) continue;
        final d = parseDateKey(t.reminderDate);
        final at = tz.TZDateTime(tz.local, d.year, d.month, d.day, time ~/ 60, time % 60);
        if (!at.isAfter(now)) continue;
        await plugin.zonedSchedule(
          id: _taskBase + t.id!,
          scheduledDate: at,
          notificationDetails: details,
          androidScheduleMode: mode,
          title: t.title,
          body: t.dueDate != null ? 'Due ${friendlyDate(t.dueDate!).toLowerCase()}' : 'Task reminder',
        );
      }

      for (final l in s.choreLists) {
        final time = l.reminderTime;
        if (time == null || l.id == null) continue;
        final count = s.choresOf(l).length;
        for (var wd = 1; wd <= 7; wd++) {
          if (!hasWeekday(l.weekdays, wd)) continue;
          await plugin.zonedSchedule(
            id: _choreBase + l.id! * 10 + wd,
            scheduledDate: _nextInstance(time, weekday: wd),
            notificationDetails: details,
            androidScheduleMode: mode,
            title: 'Chore day: ${l.name}',
            body: count > 0 ? '$count chores on your list this week.' : 'Time for your chores.',
            matchDateTimeComponents: DateTimeComponents.dayOfWeekAndTime,
          );
        }
      }

      if (s.nudgeEnabled) {
        final left = s.remainingToday;
        final at = tz.TZDateTime(
            tz.local, now.year, now.month, now.day, s.nudgeTime ~/ 60, s.nudgeTime % 60);
        if (left > 0 && at.isAfter(now)) {
          await plugin.zonedSchedule(
            id: nudgeId,
            scheduledDate: at,
            notificationDetails: const NotificationDetails(android: _nudgeChannel),
            androidScheduleMode: mode,
            title: 'Evening check-in',
            body: 'You have $left ${left == 1 ? 'thing' : 'things'} left today.',
          );
        }
      }
    } catch (e) {
      debugPrint('Reminder sync failed: $e');
    }
  }

  // ---------------------------------------------------------------- timer

  /// Schedules the end-of-session alert as an exact alarm. Returns false
  /// when exact alarms are not allowed (the timer service alerts instead).
  static Future<bool> scheduleTimerEnd(DateTime at, String title, String body) async {
    if (!_initialized || !await canScheduleExact()) return false;
    try {
      await plugin.zonedSchedule(
        id: timerEndId,
        scheduledDate: tz.TZDateTime.from(at, tz.local),
        notificationDetails: const NotificationDetails(android: _timerChannel),
        androidScheduleMode: AndroidScheduleMode.exactAllowWhileIdle,
        title: title,
        body: body,
      );
      return true;
    } catch (_) {
      return false;
    }
  }

  static Future<void> cancelTimerEnd() async {
    if (!_initialized) return;
    await plugin.cancel(id: timerEndId);
  }

  /// Sound and vibration now. Respects Do Not Disturb (no DND bypass).
  static Future<void> showTimerEnd(String title, String body) async {
    if (!_initialized) return;
    await plugin.show(
      id: timerEndId,
      title: title,
      body: body,
      notificationDetails: const NotificationDetails(android: _timerChannel),
    );
  }
}
