import 'dart:async';

import 'package:flutter/material.dart' show ThemeMode;
import 'package:flutter/services.dart';

import '../data/app_state.dart';
import '../ui/celebration.dart' show Sounds;
import 'app_update.dart' show UpdateResult;

/// Version and phone details, shown to the user before they go in a feedback email.
class AppInfo {
  const AppInfo({this.version = '', this.build = 0, this.android = '', this.phone = ''});

  final String version;
  final int build;
  final String android;
  final String phone;

  String get summary => 'Habit Builder $version ($build), Android $android, $phone';
}

/// The home screen widgets on offer. Names match `WidgetKind` in Kotlin.
enum HomeWidget {
  today('Today Timeline', 'Habits, to-dos and chores for today, in time order.'),
  list('All Habits', 'Every habit with its streak, this week and a tick button.'),
  card('Habit Card', 'One habit: tick it off and see your last weeks at a glance.', perHabit: true),
  week('Habit Week', 'This week for one habit. Tap a day to change it.', perHabit: true),
  progress('Habit Progress', 'A ring that fills up to your goal, and a button to add to it.', perHabit: true);

  const HomeWidget(this.title, this.description, {this.perHabit = false});

  final String title;
  final String description;
  final bool perHabit;
}

/// Talks to MainActivity.kt: home screen widgets, email, Play Store.
class NativeBridge {
  NativeBridge._();

  static const _channel = MethodChannel('habit_builder/native');

  static AppInfo info = const AppInfo();
  static AppState? _state;
  static Timer? _refresh;
  static (ThemeMode, bool)? _window;

  /// Keeps widgets and app in step, in both directions. Call once at start.
  static Future<void> attach(AppState state, {required void Function(int habitId) onOpenHabit}) async {
    _state = state;
    state.addListener(_scheduleRefresh);
    Sounds.player = (name) => _call<void>('playSound', name);
    _channel.setMethodCallHandler((call) async {
      switch (call.method) {
        case 'widgetTicked':
          await state.load();
        case 'openHabit':
          onOpenHabit(call.arguments as int);
      }
    });
    _scheduleRefresh();
    final habitId = await _call<int>('takeOpenHabit');
    if (habitId != null) onOpenHabit(habitId);
    final m = await _call<Map<Object?, Object?>>('appInfo');
    if (m != null) {
      info = AppInfo(
        version: m['version'] as String,
        build: m['build'] as int,
        android: m['android'] as String,
        phone: m['phone'] as String,
      );
    }
  }

  static void _scheduleRefresh() {
    _refresh?.cancel();
    _refresh = Timer(const Duration(milliseconds: 400), _refreshNow);
  }

  /// Redraws widgets at once when the app goes to the background.
  static void flushWidgets() {
    if (_refresh?.isActive ?? false) {
      _refresh!.cancel();
      _refreshNow();
    }
  }

  static Future<void> _refreshNow() async {
    // Widgets read the database: wait for writes that are still queued.
    await _state?.db.rawQuery('SELECT 1');
    await _call<void>('refreshWidgets');
  }

  /// Tells Android which theme is showing, for the start screen and for the
  /// system buttons below the app. Cheap to call on every build.
  static void matchWindow(ThemeMode mode, {required bool dark}) {
    if (_window == (mode, dark)) return;
    _window = (mode, dark);
    _call<void>('matchWindow', {'mode': mode.name, 'dark': dark});
  }

  /// Asks the launcher to add [widget]. False when the launcher can't do that.
  static Future<bool> pinWidget(HomeWidget widget, {int? habitId}) async =>
      await _call<bool>('pinWidget', {'kind': widget.name, 'habitId': habitId}) ?? false;

  /// Opens the user's email app with a draft. False when there is none.
  static Future<bool> sendEmail({required String to, required String subject, required String body}) async =>
      await _call<bool>('sendEmail', {'to': to, 'subject': subject, 'body': body}) ?? false;

  static Future<bool> openStorePage() async => await _call<bool>('openStorePage') ?? false;

  /// Opens a web page in the user's browser. The app itself never goes online.
  static Future<bool> openUrl(String url) async => await _call<bool>('openUrl', url) ?? false;

  /// Android's page for this app's notifications.
  static Future<bool> openNotificationSettings() async =>
      await _call<bool>('openNotificationSettings') ?? false;

  /// Whether Google Play has a newer version. False when Play can't tell.
  static Future<bool> updateWaiting() async => await _call<bool>('updateWaiting') ?? false;

  /// Shows Google Play's full-screen update page. After an update, Play
  /// starts the app again, so usually only the other results come back.
  static Future<UpdateResult> startUpdate() async =>
      UpdateResult.values.asNameMap()[await _call<String>('startUpdate')] ?? UpdateResult.failed;

  static Future<bool> requestReview() async => await _call<bool>('requestReview') ?? false;

  static Future<T?> _call<T>(String method, [Object? arguments]) async {
    try {
      return await _channel.invokeMethod<T>(method, arguments);
    } on PlatformException {
      return null;
    } on MissingPluginException {
      return null;
    }
  }
}
