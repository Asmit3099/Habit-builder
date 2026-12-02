import 'dart:convert';

import '../models/models.dart';
import '../utils/dates.dart';

enum TimerPhase { focus, shortBreak, longBreak }

enum TimerStatus { idle, running, paused, finished, stopped }

/// Persisted, timestamp-based timer state shared by the app and the
/// foreground service isolate. Elapsed time is derived from wall-clock
/// timestamps, so it stays correct if either isolate is paused or killed.
class TimerState {
  TimerState({
    required this.mode,
    this.phase = TimerPhase.focus,
    this.status = TimerStatus.idle,
    required this.durationSec,
    this.accumulatedMs = 0,
    this.anchorMs,
    this.startedAtMs,
    this.round = 0,
    this.roundsBeforeLong = 4,
    this.linkedType = LinkedType.none,
    this.linkedId,
    this.linkedTitle,
    this.alarmScheduled = false,
  });

  static const int stopwatchCapSec = 12 * 3600;

  TimerMode mode;
  TimerPhase phase;
  TimerStatus status;
  int durationSec;
  int accumulatedMs;
  int? anchorMs;
  int? startedAtMs;

  /// Completed focus rounds in the current Pomodoro cycle.
  int round;
  int roundsBeforeLong;
  LinkedType linkedType;
  int? linkedId;
  String? linkedTitle;
  bool alarmScheduled;

  bool get isActive => status == TimerStatus.running || status == TimerStatus.paused;
  bool get isStopwatch => mode == TimerMode.stopwatch;
  bool get isFocusPhase => phase == TimerPhase.focus;

  int elapsedMs(int nowMs) {
    final running = status == TimerStatus.running && anchorMs != null ? nowMs - anchorMs! : 0;
    return accumulatedMs + (running < 0 ? 0 : running);
  }

  int remainingSec(int nowMs) {
    final r = durationSec - (elapsedMs(nowMs) / 1000).floor();
    return r < 0 ? 0 : r;
  }

  int elapsedSec(int nowMs) => (elapsedMs(nowMs) / 1000).floor();

  bool isComplete(int nowMs) => elapsedMs(nowMs) >= durationSec * 1000;

  /// Display value: time left for countdowns, time elapsed for the stopwatch.
  String display(int nowMs) =>
      formatDuration(isStopwatch ? elapsedSec(nowMs) : remainingSec(nowMs));

  double progress(int nowMs) {
    if (durationSec <= 0) return 0;
    final p = elapsedMs(nowMs) / (durationSec * 1000);
    return p.clamp(0.0, 1.0);
  }

  /// Wall-clock time at which the current run ends.
  DateTime endsAt(int nowMs) =>
      DateTime.fromMillisecondsSinceEpoch(nowMs + remainingSec(nowMs) * 1000);

  String get phaseLabel => switch (phase) {
        TimerPhase.focus => mode == TimerMode.stopwatch ? 'Stopwatch' : 'Focus',
        TimerPhase.shortBreak => 'Short break',
        TimerPhase.longBreak => 'Long break',
      };

  String get notificationTitle {
    final base = mode == TimerMode.pomodoro && isFocusPhase
        ? 'Focus · round ${round + 1} of $roundsBeforeLong'
        : phaseLabel;
    return linkedTitle != null && isFocusPhase ? '$base · $linkedTitle' : base;
  }

  String notificationText(int nowMs) {
    final t = display(nowMs);
    final what = isStopwatch ? '$t elapsed' : '$t left';
    return status == TimerStatus.paused ? 'Paused · $what' : what;
  }

  void start(int nowMs) {
    status = TimerStatus.running;
    anchorMs = nowMs;
    startedAtMs ??= nowMs;
  }

  void pause(int nowMs) {
    if (status != TimerStatus.running) return;
    accumulatedMs = elapsedMs(nowMs);
    anchorMs = null;
    status = TimerStatus.paused;
  }

  void resume(int nowMs) {
    if (status != TimerStatus.paused) return;
    anchorMs = nowMs;
    status = TimerStatus.running;
  }

  void finish() {
    accumulatedMs = durationSec * 1000;
    anchorMs = null;
    status = TimerStatus.finished;
  }

  void stop(int nowMs) {
    if (status == TimerStatus.running) accumulatedMs = elapsedMs(nowMs);
    anchorMs = null;
    status = TimerStatus.stopped;
  }

  /// Back to a fresh, not-started phase.
  void resetPhase(TimerPhase newPhase, int newDurationSec) {
    phase = newPhase;
    durationSec = newDurationSec;
    status = TimerStatus.idle;
    accumulatedMs = 0;
    anchorMs = null;
    startedAtMs = null;
    alarmScheduled = false;
  }

  Map<String, Object?> toJson() => {
        'mode': mode.name,
        'phase': phase.name,
        'status': status.name,
        'durationSec': durationSec,
        'accumulatedMs': accumulatedMs,
        'anchorMs': anchorMs,
        'startedAtMs': startedAtMs,
        'round': round,
        'roundsBeforeLong': roundsBeforeLong,
        'linkedType': linkedType.name,
        'linkedId': linkedId,
        'linkedTitle': linkedTitle,
        'alarmScheduled': alarmScheduled,
      };

  String encode() => jsonEncode(toJson());

  static TimerState? decode(String? s) {
    if (s == null || s.isEmpty) return null;
    try {
      final m = jsonDecode(s) as Map<String, dynamic>;
      return TimerState(
        mode: TimerMode.values.byName(m['mode'] as String),
        phase: TimerPhase.values.byName(m['phase'] as String),
        status: TimerStatus.values.byName(m['status'] as String),
        durationSec: m['durationSec'] as int,
        accumulatedMs: m['accumulatedMs'] as int,
        anchorMs: m['anchorMs'] as int?,
        startedAtMs: m['startedAtMs'] as int?,
        round: m['round'] as int,
        roundsBeforeLong: (m['roundsBeforeLong'] as int?) ?? 4,
        linkedType: LinkedType.values.byName(m['linkedType'] as String),
        linkedId: m['linkedId'] as int?,
        linkedTitle: m['linkedTitle'] as String?,
        alarmScheduled: (m['alarmScheduled'] as bool?) ?? false,
      );
    } catch (_) {
      return null;
    }
  }
}
