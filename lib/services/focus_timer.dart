import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_foreground_task/flutter_foreground_task.dart';

import '../data/app_state.dart';
import '../models/models.dart';
import 'notifications.dart';
import 'timer_state.dart';

const String _stateKey = 'focus_timer_state';
const String _msgChanged = 'changed';

Future<TimerState?> _loadState() async =>
    TimerState.decode(await FlutterForegroundTask.getData<String>(key: _stateKey));

Future<void> _saveState(TimerState s) =>
    FlutterForegroundTask.saveData(key: _stateKey, value: s.encode());

List<NotificationButton> _buttonsFor(TimerState s) => [
      if (s.status == TimerStatus.running) const NotificationButton(id: 'pause', text: 'Pause'),
      if (s.status == TimerStatus.paused) const NotificationButton(id: 'resume', text: 'Resume'),
      const NotificationButton(id: 'stop', text: 'Stop'),
    ];

const _notificationIcon = NotificationIcon(
  metaDataName: 'com.asmit.habitbuilder.TIMER_ICON',
);

// ------------------------------------------------------------------ service

/// Entry point of the foreground service isolate (TIME-3).
@pragma('vm:entry-point')
void focusTimerServiceCallback() {
  FlutterForegroundTask.setTaskHandler(FocusTaskHandler());
}

/// Runs in the foreground service: keeps the notification up to date, ends
/// the session on time and handles the Pause / Resume / Stop buttons, even
/// when the app's UI has been closed.
class FocusTaskHandler extends TaskHandler {
  bool _busy = false;

  @override
  Future<void> onStart(DateTime timestamp, TaskStarter starter) async {
    await NotificationService.init();
    await _tick();
  }

  @override
  void onRepeatEvent(DateTime timestamp) {
    _tick();
  }

  Future<void> _tick() async {
    if (_busy) return;
    _busy = true;
    try {
      final s = await _loadState();
      if (s == null || !s.isActive) {
        await FlutterForegroundTask.stopService();
        return;
      }
      final now = DateTime.now().millisecondsSinceEpoch;
      if (s.status == TimerStatus.running && s.isComplete(now)) {
        s.finish();
        await _saveState(s);
        if (!s.alarmScheduled) {
          await NotificationService.showTimerEnd(
            '${s.phaseLabel} complete',
            s.isFocusPhase ? 'Nice work! Time for a break.' : 'Break over. Ready to focus?',
          );
        }
        FlutterForegroundTask.sendDataToMain(_msgChanged);
        await FlutterForegroundTask.stopService();
        return;
      }
      await FlutterForegroundTask.updateService(
        notificationTitle: s.notificationTitle,
        notificationText: s.notificationText(now),
      );
    } finally {
      _busy = false;
    }
  }

  @override
  void onNotificationButtonPressed(String id) {
    _handleButton(id);
  }

  Future<void> _handleButton(String id) async {
    final s = await _loadState();
    if (s == null) return;
    final now = DateTime.now().millisecondsSinceEpoch;
    switch (id) {
      case 'pause':
        s.pause(now);
        await NotificationService.cancelTimerEnd();
        s.alarmScheduled = false;
      case 'resume':
        s.resume(now);
        s.alarmScheduled = await NotificationService.scheduleTimerEnd(
          s.endsAt(now),
          '${s.phaseLabel} complete',
          'Your session has ended.',
        );
      case 'stop':
        s.stop(now);
        await NotificationService.cancelTimerEnd();
    }
    await _saveState(s);
    FlutterForegroundTask.sendDataToMain(_msgChanged);
    if (s.status == TimerStatus.stopped) {
      await FlutterForegroundTask.stopService();
      return;
    }
    await FlutterForegroundTask.updateService(
      notificationTitle: s.notificationTitle,
      notificationText: s.notificationText(now),
      notificationButtons: _buttonsFor(s),
    );
  }

  @override
  void onNotificationPressed() {
    FlutterForegroundTask.launchApp('/');
  }

  @override
  Future<void> onDestroy(DateTime timestamp, bool isTimeout) async {}
}

// ------------------------------------------------------------------ app side

class FocusCompletion {
  FocusCompletion({required this.linkedType, required this.linkedId, required this.title});
  final LinkedType linkedType;
  final int linkedId;
  final String title;
}

/// App-side controller for the focus timer screen.
class FocusTimerController extends ChangeNotifier with WidgetsBindingObserver {
  FocusTimerController(this._app);

  final AppState _app;
  late TimerState state;
  Timer? _ticker;
  bool _reconciling = false;

  /// TIME-4: set when a linked focus session finishes; the UI offers to tick it.
  FocusCompletion? pendingCompletion;

  /// Short message for a snackbar after a phase ends.
  String? pendingMessage;

  int get nowMs => DateTime.now().millisecondsSinceEpoch;

  static void initService() {
    FlutterForegroundTask.init(
      androidNotificationOptions: AndroidNotificationOptions(
        channelId: 'focus_timer',
        channelName: 'Focus timer',
        channelDescription: 'Shows the running focus timer',
        channelImportance: NotificationChannelImportance.LOW,
        priority: NotificationPriority.LOW,
        onlyAlertOnce: true,
      ),
      iosNotificationOptions: const IOSNotificationOptions(
        showNotification: false,
        playSound: false,
      ),
      foregroundTaskOptions: ForegroundTaskOptions(
        eventAction: ForegroundTaskEventAction.repeat(1000),
        autoRunOnBoot: false,
        autoRunOnMyPackageReplaced: false,
        allowWakeLock: true,
        allowWifiLock: false,
      ),
    );
  }

  Future<void> init() async {
    state = _freshState(_app.lastTimerMode);
    FlutterForegroundTask.addTaskDataCallback(_onTaskData);
    WidgetsBinding.instance.addObserver(this);
    await reload();
  }

  @override
  void dispose() {
    _ticker?.cancel();
    FlutterForegroundTask.removeTaskDataCallback(_onTaskData);
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) reload();
  }

  void _onTaskData(Object data) {
    if (data == _msgChanged) reload();
  }

  TimerState _freshState(TimerMode mode, {LinkedType? linkedType, int? linkedId, String? linkedTitle}) {
    final dur = switch (mode) {
      TimerMode.pomodoro => _app.pomoFocusMin * 60,
      TimerMode.countdown => _app.countdownMin * 60,
      TimerMode.stopwatch => TimerState.stopwatchCapSec,
    };
    return TimerState(
      mode: mode,
      durationSec: dur,
      roundsBeforeLong: _app.pomoRoundsBeforeLong,
      linkedType: linkedType ?? LinkedType.none,
      linkedId: linkedId,
      linkedTitle: linkedTitle,
    );
  }

  /// Re-reads persisted state and settles finished/stopped sessions.
  Future<void> reload() async {
    final saved = await _loadState();
    if (saved != null) state = saved;
    await _reconcile();
    _syncTicker();
    notifyListeners();
  }

  Future<void> _reconcile() async {
    if (_reconciling) return;
    _reconciling = true;
    try {
      final now = nowMs;
      if (state.status == TimerStatus.running && state.isComplete(now)) {
        // Service gone (killed by the system or never started): settle here.
        if (await FlutterForegroundTask.isRunningService) return;
        state.finish();
        if (!state.alarmScheduled) {
          await NotificationService.showTimerEnd('${state.phaseLabel} complete',
              state.isFocusPhase ? 'Nice work! Time for a break.' : 'Break over. Ready to focus?');
        }
      }
      if (state.status == TimerStatus.finished) {
        await _settleFinished();
      } else if (state.status == TimerStatus.stopped) {
        await _settleStopped(now);
      }
    } finally {
      _reconciling = false;
    }
  }

  Future<void> _log(int minutes) async {
    if (minutes < 1 || state.startedAtMs == null) return;
    await _app.logFocusSession(FocusSession(
      mode: state.mode,
      startedAt: DateTime.fromMillisecondsSinceEpoch(state.startedAtMs!).toIso8601String(),
      durationMin: minutes,
      linkedType: state.linkedType,
      linkedId: state.linkedId,
    ));
  }

  Future<void> _settleFinished() async {
    final wasFocus = state.isFocusPhase;
    if (wasFocus) {
      await _log((state.durationSec / 60).round());
      if (state.linkedType != LinkedType.none && state.linkedId != null) {
        pendingCompletion = FocusCompletion(
          linkedType: state.linkedType,
          linkedId: state.linkedId!,
          title: state.linkedTitle ?? '',
        );
      }
    }
    switch (state.mode) {
      case TimerMode.pomodoro:
        if (wasFocus) {
          state.round += 1;
          final long = state.round >= state.roundsBeforeLong;
          pendingMessage = long ? 'Focus done. Take a long break!' : 'Focus done. Take a short break.';
          state.resetPhase(
            long ? TimerPhase.longBreak : TimerPhase.shortBreak,
            (long ? _app.pomoLongBreakMin : _app.pomoShortBreakMin) * 60,
          );
        } else {
          if (state.phase == TimerPhase.longBreak) state.round = 0;
          pendingMessage = 'Break over. Ready for the next round?';
          state.resetPhase(TimerPhase.focus, _app.pomoFocusMin * 60);
        }
      case TimerMode.countdown:
        pendingMessage = 'Focus session complete.';
        state.resetPhase(TimerPhase.focus, _app.countdownMin * 60);
      case TimerMode.stopwatch:
        pendingMessage = 'Stopwatch reached 12 hours and stopped.';
        state.resetPhase(TimerPhase.focus, TimerState.stopwatchCapSec);
    }
    await _saveState(state);
  }

  Future<void> _settleStopped(int now) async {
    if (state.isFocusPhase) await _log((state.elapsedSec(now) / 60).floor());
    state.round = 0;
    state.resetPhase(
      TimerPhase.focus,
      switch (state.mode) {
        TimerMode.pomodoro => _app.pomoFocusMin * 60,
        TimerMode.countdown => _app.countdownMin * 60,
        TimerMode.stopwatch => TimerState.stopwatchCapSec,
      },
    );
    await _saveState(state);
  }

  void _syncTicker() {
    if (state.status == TimerStatus.running) {
      _ticker ??= Timer.periodic(const Duration(seconds: 1), (_) => _onTick());
    } else {
      _ticker?.cancel();
      _ticker = null;
    }
  }

  void _onTick() {
    if (state.status == TimerStatus.running && state.isComplete(nowMs)) {
      // The service settles completion and messages us; fall back after 3 s.
      if (state.elapsedMs(nowMs) > state.durationSec * 1000 + 3000) reload();
    }
    notifyListeners();
  }

  // ---------------------------------------------------------------- actions

  /// Selects a mode (and optionally a linked item) while idle.
  Future<void> configure({
    TimerMode? mode,
    int? countdownMinutes,
    LinkedType? linkedType,
    int? linkedId,
    String? linkedTitle,
    bool clearLink = false,
  }) async {
    if (state.isActive) return;
    if (countdownMinutes != null) await _app.setTimerDefaults(countdown: countdownMinutes);
    final m = mode ?? state.mode;
    if (mode != null) await _app.setLastTimerMode(m);
    final keepRound = m == state.mode ? state.round : 0;
    final keepPhase = m == state.mode && m == TimerMode.pomodoro ? state.phase : TimerPhase.focus;
    final next = _freshState(
      m,
      linkedType: clearLink ? LinkedType.none : (linkedType ?? state.linkedType),
      linkedId: clearLink ? null : (linkedId ?? state.linkedId),
      linkedTitle: clearLink ? null : (linkedTitle ?? state.linkedTitle),
    );
    next.round = keepRound;
    if (keepPhase != TimerPhase.focus) {
      next.phase = keepPhase;
      next.durationSec =
          (keepPhase == TimerPhase.longBreak ? _app.pomoLongBreakMin : _app.pomoShortBreakMin) * 60;
    }
    state = next;
    await _saveState(state);
    notifyListeners();
  }

  /// Skips a Pomodoro break (or focus phase) without logging it.
  Future<void> skipPhase() async {
    if (state.mode != TimerMode.pomodoro || state.isActive) return;
    if (state.isFocusPhase) {
      state.round += 1;
      final long = state.round >= state.roundsBeforeLong;
      state.resetPhase(long ? TimerPhase.longBreak : TimerPhase.shortBreak,
          (long ? _app.pomoLongBreakMin : _app.pomoShortBreakMin) * 60);
    } else {
      if (state.phase == TimerPhase.longBreak) state.round = 0;
      state.resetPhase(TimerPhase.focus, _app.pomoFocusMin * 60);
    }
    await _saveState(state);
    notifyListeners();
  }

  Future<String?> start() async {
    if (state.isActive) return null;
    // The permission dialog pauses the activity; don't let a slow or lost
    // answer block the timer, and don't start twice if Start was tapped again.
    await NotificationService.requestNotificationPermission()
        .timeout(const Duration(seconds: 30), onTimeout: () {})
        .catchError((Object _) {});
    if (state.isActive) return null;
    final now = nowMs;
    state.start(now);
    state.alarmScheduled = state.isStopwatch
        ? false
        : await NotificationService.scheduleTimerEnd(
            state.endsAt(now),
            '${state.phaseLabel} complete',
            state.isFocusPhase ? 'Nice work! Time for a break.' : 'Break over. Ready to focus?',
          );
    await _saveState(state);
    final result = await _startOrUpdateService();
    _syncTicker();
    notifyListeners();
    return result;
  }

  Future<String?> _startOrUpdateService() async {
    if (await FlutterForegroundTask.isRunningService) {
      await FlutterForegroundTask.updateService(
        notificationTitle: state.notificationTitle,
        notificationText: state.notificationText(nowMs),
        notificationButtons: _buttonsFor(state),
      );
      return null;
    }
    final r = await FlutterForegroundTask.startService(
      serviceId: 4242,
      serviceTypes: [ForegroundServiceTypes.specialUse],
      notificationTitle: state.notificationTitle,
      notificationText: state.notificationText(nowMs),
      notificationIcon: _notificationIcon,
      notificationButtons: _buttonsFor(state),
      notificationInitialRoute: '/',
      callback: focusTimerServiceCallback,
    );
    if (r is ServiceRequestFailure) {
      debugPrint('Timer service failed to start: ${r.error}');
      return 'The timer will keep running while the app is open.';
    }
    return null;
  }

  Future<void> pause() async {
    state.pause(nowMs);
    await NotificationService.cancelTimerEnd();
    state.alarmScheduled = false;
    await _saveState(state);
    await _startOrUpdateService();
    _syncTicker();
    notifyListeners();
  }

  Future<void> resume() async {
    final now = nowMs;
    state.resume(now);
    if (!state.isStopwatch) {
      state.alarmScheduled = await NotificationService.scheduleTimerEnd(
        state.endsAt(now),
        '${state.phaseLabel} complete',
        'Your session has ended.',
      );
    }
    await _saveState(state);
    await _startOrUpdateService();
    _syncTicker();
    notifyListeners();
  }

  /// Stops the session; focus time of at least one minute is logged.
  Future<void> stop() async {
    state.stop(nowMs);
    await NotificationService.cancelTimerEnd();
    await _saveState(state);
    if (await FlutterForegroundTask.isRunningService) {
      await FlutterForegroundTask.stopService();
    }
    await _reconcile();
    pendingMessage = null;
    _syncTicker();
    notifyListeners();
  }

  FocusCompletion? takeCompletion() {
    final c = pendingCompletion;
    pendingCompletion = null;
    return c;
  }

  String? takeMessage() {
    final m = pendingMessage;
    pendingMessage = null;
    return m;
  }
}
