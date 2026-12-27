import 'dart:ui' show DartPluginRegistrant;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_foreground_task/flutter_foreground_task.dart';
import 'package:provider/provider.dart';

import 'app.dart';
import 'data/app_state.dart';
import 'data/database.dart';
import 'models/models.dart' show LinkedType;
import 'screens/habit_detail_screen.dart';
import 'screens/timer_screen.dart' show openTimer;
import 'services/app_update.dart';
import 'services/focus_timer.dart';
import 'services/native_bridge.dart';
import 'services/notifications.dart';
import 'ui/update_gate.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  FlutterForegroundTask.initCommunicationPort();
  FocusTimerController.initService();

  final db = await AppDatabase.open();
  final state = AppState(db)..onRemindersChanged = NotificationService.syncAll;
  await Future.wait([state.load(), NotificationService.init()]);
  if (state.meta('firstUseAt') == null) {
    await state.setMeta('firstUseAt', DateTime.now().toIso8601String(), notify: false);
  }

  final timer = FocusTimerController(state);
  await timer.init();

  runApp(
    MultiProvider(
      providers: [
        ChangeNotifierProvider.value(value: state),
        ChangeNotifierProvider.value(value: timer),
      ],
      child: UpdateWatcher(
        update: AppUpdate(isBusy: () => timer.state.isActive),
        child: const _Lifecycle(child: HabitBuilderApp()),
      ),
    ),
  );

  // Reminder sync runs after the first frame so cold start stays fast.
  WidgetsBinding.instance.addPostFrameCallback((_) {
    NotificationService.syncAll(state);
    NativeBridge.attach(
      state,
      onOpenHabit: (id) => _openHabit(state, id),
      onOpenFocus: (type, id) => _openFocus(state, type, id),
    );
  });
}

/// Shows a habit's history after a tap on a home screen widget.
void _openHabit(AppState state, int habitId) {
  final navigator = appNavigatorKey.currentState;
  if (navigator == null || !state.onboarded || state.habitById(habitId) == null) return;
  final name = 'habit-$habitId';
  String? top;
  navigator.popUntil((route) {
    top = route.settings.name;
    return true;
  });
  if (top == name) return;
  navigator.push(MaterialPageRoute(
    settings: RouteSettings(name: name),
    builder: (_) => HabitDetailScreen(habitId: habitId),
  ));
}

/// The focus timer, asked for on the page that covers a locked app.
void _openFocus(AppState state, LinkedType type, int id) {
  final context = appNavigatorKey.currentContext;
  final title = type == LinkedType.task ? state.taskById(id)?.title : state.habitById(id)?.name;
  if (context == null || !state.onboarded || title == null) return;
  Navigator.of(context).popUntil((route) => route.isFirst);
  openTimer(context, linkedType: type, linkedId: id, linkedTitle: title);
}

/// Started without any screen by WidgetSyncService.kt after a tick on a home
/// screen widget while the app is closed: brings the reminders up to date.
@pragma('vm:entry-point')
Future<void> syncAfterWidgetTick() async {
  WidgetsFlutterBinding.ensureInitialized();
  DartPluginRegistrant.ensureInitialized();
  try {
    final state = AppState(await AppDatabase.open());
    await Future.wait([state.load(), NotificationService.init()]);
    await NotificationService.syncAll(state);
  } finally {
    await const MethodChannel('habit_builder/widget_sync').invokeMethod<void>('done');
  }
}

/// Re-checks the date (weekly chore reset, Today list) when the app resumes.
class _Lifecycle extends StatefulWidget {
  const _Lifecycle({required this.child});

  final Widget child;

  @override
  State<_Lifecycle> createState() => _LifecycleState();
}

class _LifecycleState extends State<_Lifecycle> with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState s) {
    if (s == AppLifecycleState.resumed) context.read<AppState>().onDayMaybeChanged();
    if (s == AppLifecycleState.paused) NativeBridge.flushWidgets();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
