import 'package:flutter/material.dart';
import 'package:flutter_foreground_task/flutter_foreground_task.dart';
import 'package:provider/provider.dart';

import 'app.dart';
import 'data/app_state.dart';
import 'data/database.dart';
import 'services/ads.dart';
import 'services/billing.dart';
import 'services/focus_timer.dart';
import 'services/notifications.dart';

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
  final billing = BillingService(state);

  runApp(
    MultiProvider(
      providers: [
        ChangeNotifierProvider.value(value: state),
        ChangeNotifierProvider.value(value: timer),
        ChangeNotifierProvider.value(value: billing),
      ],
      child: const _Lifecycle(child: HabitBuilderApp()),
    ),
  );

  // Network-dependent setup runs after the first frame so cold start stays fast.
  WidgetsBinding.instance.addPostFrameCallback((_) {
    NotificationService.syncAll(state);
    billing.init();
    if (!state.adsRemoved) AdsService.init();
  });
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
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
