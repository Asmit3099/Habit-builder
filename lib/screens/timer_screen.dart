import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../data/app_state.dart';
import '../models/models.dart';
import '../services/focus_timer.dart';
import '../services/timer_state.dart';
import '../ui/celebration.dart';
import '../ui/common.dart';
import '../ui/palettes.dart';

/// Opens the focus timer, optionally linked to a habit or task (TIME-4).
Future<void> openTimer(
  BuildContext context, {
  LinkedType? linkedType,
  int? linkedId,
  String? linkedTitle,
}) async {
  final timer = context.read<FocusTimerController>();
  if (linkedType != null && !timer.state.isActive) {
    await timer.configure(linkedType: linkedType, linkedId: linkedId, linkedTitle: linkedTitle);
  }
  if (!context.mounted) return;
  await Navigator.push(context, MaterialPageRoute(builder: (_) => const TimerScreen()));
}

/// Focus timer: Pomodoro, countdown and stopwatch. No ads on this screen.
class TimerScreen extends StatelessWidget {
  const TimerScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final timer = context.watch<FocusTimerController>();
    final app = context.watch<AppState>();
    final s = timer.state;
    final now = timer.nowMs;
    final scheme = Theme.of(context).colorScheme;
    final locked = s.isActive;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Focus'),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 16),
            child: Center(
              child: Text('Today: ${app.focusMinutesOn(DateTime.now())} min',
                  style: Theme.of(context).textTheme.labelLarge),
            ),
          ),
        ],
      ),
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, c) {
            final dial = math.min(c.maxWidth - 48, 300.0).clamp(180.0, 300.0);
            return SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              // Full width, or a mode with nothing wide in it (the stopwatch,
              // a running countdown) ends up at the left edge.
              child: Column(
                children: [
                  const SizedBox(width: double.infinity),
                  SegmentedButton<TimerMode>(
                    // No icons: with them, the names break in two on narrow phones.
                    showSelectedIcon: false,
                    segments: [
                      for (final (mode, name) in const [
                        (TimerMode.pomodoro, 'Pomodoro'),
                        (TimerMode.countdown, 'Timer'),
                        (TimerMode.stopwatch, 'Stopwatch'),
                      ])
                        ButtonSegment(value: mode, label: FittedBox(fit: BoxFit.scaleDown, child: Text(name))),
                    ],
                    selected: {s.mode},
                    onSelectionChanged: locked ? null : (v) => timer.configure(mode: v.first),
                  ),
                  const SizedBox(height: 16),
                  _LinkSelector(locked: locked),
                  const SizedBox(height: 24),
                  Text(
                    s.mode == TimerMode.pomodoro && s.isFocusPhase
                        ? 'Focus · round ${s.round + 1} of ${s.roundsBeforeLong}'
                        : s.phaseLabel,
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(color: scheme.primary),
                  ),
                  const SizedBox(height: 12),
                  SizedBox(
                    width: dial,
                    height: dial,
                    child: Stack(
                      alignment: Alignment.center,
                      children: [
                        SizedBox.expand(
                          child: TweenAnimationBuilder<double>(
                            tween: Tween(
                              end: s.isStopwatch
                                  ? (s.elapsedSec(now) % 3600) / 3600
                                  : 1 - s.progress(now),
                            ),
                            duration: Duration(milliseconds: s.status == TimerStatus.running ? 1000 : 300),
                            builder: (context, v, _) => CircularProgressIndicator(
                              value: v,
                              strokeWidth: 12,
                              strokeCap: StrokeCap.round,
                              backgroundColor: scheme.surfaceContainerHighest,
                              color: s.isFocusPhase ? AppColors.of(context).fill : scheme.tertiary,
                              semanticsLabel: 'Timer progress',
                            ),
                          ),
                        ),
                        Semantics(
                          liveRegion: false,
                          label: s.isStopwatch ? 'Elapsed time' : 'Time left',
                          value: s.display(now),
                          excludeSemantics: true,
                          child: FittedBox(
                            child: Padding(
                              padding: const EdgeInsets.all(24),
                              child: Text(
                                s.display(now),
                                style: Theme.of(context).textTheme.displayLarge?.copyWith(
                                  fontFeatures: const [FontFeature.tabularFigures()],
                                  fontWeight: FontWeight.w300,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (s.status == TimerStatus.paused)
                    Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: Text('Paused', style: TextStyle(color: scheme.tertiary)),
                    ),
                  const SizedBox(height: 16),
                  if (s.mode == TimerMode.countdown && !locked) _CountdownPicker(minutes: s.durationSec ~/ 60),
                  if (s.mode == TimerMode.pomodoro)
                    _RoundDots(done: s.round, total: s.roundsBeforeLong),
                  const SizedBox(height: 24),
                  _Controls(state: s),
                  const SizedBox(height: 16),
                  if (s.mode == TimerMode.pomodoro)
                    Text(
                      '${app.pomoFocusMin} min focus · ${app.pomoShortBreakMin} min break · '
                      '${app.pomoLongBreakMin} min long break after ${app.pomoRoundsBeforeLong} rounds',
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  if (s.isActive)
                    Padding(
                      padding: const EdgeInsets.only(top: 12),
                      child: Text(
                        'The timer keeps running if you leave the app.',
                        textAlign: TextAlign.center,
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }
}

class _Controls extends StatelessWidget {
  const _Controls({required this.state});

  final TimerState state;

  @override
  Widget build(BuildContext context) {
    final timer = context.read<FocusTimerController>();
    final s = state;
    final big = FilledButton.styleFrom(minimumSize: const Size(160, 56), textStyle: const TextStyle(fontSize: 18));

    if (!s.isActive) {
      return Wrap(
        spacing: 12,
        runSpacing: 12,
        alignment: WrapAlignment.center,
        children: [
          FilledButton.icon(
            style: big,
            icon: const Icon(Icons.play_arrow),
            label: Text(s.mode == TimerMode.pomodoro && !s.isFocusPhase ? 'Start break' : 'Start'),
            onPressed: () async {
              Haptics.light();
              final msg = await timer.start();
              if (msg != null && context.mounted) showSnack(context, msg);
            },
          ),
          if (s.mode == TimerMode.pomodoro)
            OutlinedButton.icon(
              style: OutlinedButton.styleFrom(minimumSize: const Size(120, 56)),
              icon: const Icon(Icons.skip_next),
              label: Text(s.isFocusPhase ? 'Skip to break' : 'Skip break'),
              onPressed: timer.skipPhase,
            ),
        ],
      );
    }
    return Wrap(
      spacing: 12,
      runSpacing: 12,
      alignment: WrapAlignment.center,
      children: [
        if (s.status == TimerStatus.running)
          FilledButton.tonalIcon(
            style: big,
            icon: const Icon(Icons.pause),
            label: const Text('Pause'),
            onPressed: () {
              Haptics.light();
              timer.pause();
            },
          )
        else
          FilledButton.icon(
            style: big,
            icon: const Icon(Icons.play_arrow),
            label: const Text('Resume'),
            onPressed: () {
              Haptics.light();
              timer.resume();
            },
          ),
        OutlinedButton.icon(
          style: OutlinedButton.styleFrom(minimumSize: const Size(120, 56)),
          icon: const Icon(Icons.stop),
          label: const Text('Stop'),
          onPressed: () async {
            final focusMin = s.isFocusPhase ? s.elapsedSec(timer.nowMs) ~/ 60 : 0;
            await timer.stop();
            if (context.mounted) {
              showSnack(
                context,
                focusMin >= 1 ? 'Stopped. $focusMin min of focus saved.' : 'Stopped.',
              );
            }
          },
        ),
      ],
    );
  }
}

class _CountdownPicker extends StatelessWidget {
  const _CountdownPicker({required this.minutes});

  final int minutes;

  @override
  Widget build(BuildContext context) {
    final timer = context.read<FocusTimerController>();
    final m = minutes.clamp(1, 180);
    return Column(
      children: [
        Row(
          children: [
            IconButton.outlined(
              tooltip: 'One minute less',
              onPressed: m > 1 ? () => timer.configure(countdownMinutes: m - 1) : null,
              icon: const Icon(Icons.remove),
            ),
            Expanded(
              child: Slider(
                value: m.toDouble(),
                min: 1,
                max: 180,
                divisions: 179,
                label: '$m min',
                semanticFormatterCallback: (v) => '${v.round()} minutes',
                onChanged: (v) => timer.configure(countdownMinutes: v.round()),
              ),
            ),
            IconButton.outlined(
              tooltip: 'One minute more',
              onPressed: m < 180 ? () => timer.configure(countdownMinutes: m + 1) : null,
              icon: const Icon(Icons.add),
            ),
          ],
        ),
        Wrap(
          spacing: 8,
          children: [
            for (final p in [15, 30, 45, 60, 90])
              ChoiceChip(
                label: Text('$p min'),
                selected: m == p,
                onSelected: (_) => timer.configure(countdownMinutes: p),
              ),
          ],
        ),
      ],
    );
  }
}

class _RoundDots extends StatelessWidget {
  const _RoundDots({required this.done, required this.total});

  final int done;
  final int total;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Semantics(
      label: '$done of $total rounds done',
      excludeSemantics: true,
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          for (var i = 0; i < total; i++)
            Container(
              margin: const EdgeInsets.all(4),
              width: 14,
              height: 14,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: i < done ? scheme.primary : null,
                border: Border.all(color: scheme.primary, width: 2),
              ),
            ),
        ],
      ),
    );
  }
}

/// Optional link to a habit or task.
class _LinkSelector extends StatelessWidget {
  const _LinkSelector({required this.locked});

  final bool locked;

  @override
  Widget build(BuildContext context) {
    final timer = context.watch<FocusTimerController>();
    final s = timer.state;
    final label = s.linkedTitle == null ? 'Link a habit or task (optional)' : s.linkedTitle!;
    final icon = switch (s.linkedType) {
      LinkedType.habit => Icons.repeat,
      LinkedType.task => Icons.task_alt,
      LinkedType.none => Icons.link,
    };
    return InputChip(
      avatar: Icon(icon, size: 18),
      label: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 240),
        child: Text(label, overflow: TextOverflow.ellipsis),
      ),
      onPressed: locked ? null : () => _pick(context),
      onDeleted: locked || s.linkedTitle == null ? null : () => timer.configure(clearLink: true),
      deleteButtonTooltipMessage: 'Remove link',
    );
  }

  Future<void> _pick(BuildContext context) async {
    final app = context.read<AppState>();
    final timer = context.read<FocusTimerController>();
    // There is nothing to focus on in a habit you are quitting.
    final habits = app.activeHabits.where((h) => !h.isQuit).toList();
    final tasks = [...app.overdueTasks, ...app.todayOpenTasks, ...app.upcomingTasks];
    await showModalBottomSheet(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          children: [
            if (habits.isEmpty && tasks.isEmpty)
              const Padding(
                padding: EdgeInsets.all(24),
                child: Text('Add a habit or task first to link it to a focus session.'),
              ),
            if (habits.isNotEmpty) const SectionHeader('Habits'),
            for (final h in habits)
              ListTile(
                leading: Icon(habitIcon(h.icon), color: habitColor(ctx, h.color)),
                title: Text(h.name),
                onTap: () {
                  timer.configure(linkedType: LinkedType.habit, linkedId: h.id, linkedTitle: h.name);
                  Navigator.pop(ctx);
                },
              ),
            if (tasks.isNotEmpty) const SectionHeader('Tasks'),
            for (final t in tasks)
              ListTile(
                leading: const Icon(Icons.task_alt),
                title: Text(t.title),
                onTap: () {
                  timer.configure(linkedType: LinkedType.task, linkedId: t.id, linkedTitle: t.title);
                  Navigator.pop(ctx);
                },
              ),
          ],
        ),
      ),
    );
  }
}
