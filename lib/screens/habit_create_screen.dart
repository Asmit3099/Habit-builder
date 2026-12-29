import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../config.dart';
import '../data/app_state.dart';
import '../models/models.dart';
import '../services/notifications.dart';
import '../ui/alarm_switch.dart';
import '../ui/common.dart';
import '../ui/habit_form.dart';
import '../ui/palettes.dart';

enum _Step { kind, look, repeat, measure, category, reminder }

/// HAB-1: a new habit, one question per page.
class HabitCreateScreen extends StatefulWidget {
  /// The kind that is chosen at the start.
  final HabitType type;

  const HabitCreateScreen({super.key, this.type = HabitType.build});

  @override
  State<HabitCreateScreen> createState() => _HabitCreateScreenState();
}

class _HabitCreateScreenState extends State<HabitCreateScreen> {
  late final _form = HabitForm.create(widget.type);
  final _scroll = ScrollController();
  int _index = 0;
  bool _forward = true;
  bool _showProblem = false;
  bool _saving = false;

  /// The time on the wheel, kept while the reminder is off.
  int? _time;

  List<_Step> get _steps => [
        _Step.kind,
        _Step.look,
        ...switch (_form.habit.type) {
          HabitType.build => [_Step.repeat],
          HabitType.quit => [_Step.category],
          HabitType.measure => [_Step.measure, _Step.category],
        },
        _Step.reminder,
      ];

  _Step get _step => _steps[_index];

  @override
  void dispose() {
    _form.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _changed() => setState(() {});

  String? get _problem => switch (_step) {
        _Step.look => _form.nameProblem,
        _Step.repeat || _Step.measure => _form.goalProblem,
        _ => null,
      };

  void _go(int index) {
    FocusScope.of(context).unfocus();
    if (_scroll.hasClients) _scroll.jumpTo(0);
    setState(() {
      _forward = index > _index;
      _index = index;
      _showProblem = false;
    });
  }

  void _next() {
    if (_problem != null) {
      setState(() => _showProblem = true);
    } else if (_index == _steps.length - 1) {
      _save();
    } else {
      _go(_index + 1);
    }
  }

  Future<void> _save() async {
    if (_saving) return;
    if (_problem != null) {
      setState(() => _showProblem = true);
      return;
    }
    // Saving early from the name page: a measurable habit has no goal yet.
    if (_form.goalProblem != null) _form.goal = MeasureGoal.none;
    _saving = true;
    final h = await _form.save(context.read<AppState>());
    if (mounted) Navigator.pop(context, h);
  }

  Future<void> _back() async {
    if (_index > 0) return _go(_index - 1);
    if (_form.name.text.trim().isNotEmpty &&
        !await confirm(
          context,
          title: 'Discard this habit?',
          message: '"${_form.name.text.trim()}" is not saved yet.',
          action: 'Discard',
        )) {
      return;
    }
    if (mounted) Navigator.pop(context);
  }

  Future<void> _toggleReminder(bool on) async {
    final state = context.read<AppState>();
    if (on) {
      final granted = await NotificationService.ensureReminderPermissions(context, state);
      if (!mounted) return;
      if (!granted) {
        showSnack(context, 'Notifications are off for ${AppConfig.appName}. Turn them on in system settings.');
        return;
      }
    }
    // Whether you survived is best asked when the day is nearly over.
    _time ??= _form.habit.isQuit ? 21 * 60 : state.defaultReminderTime;
    setState(() => _form.habit.reminderTime = on ? _time : null);
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final state = context.watch<AppState>();
    final steps = _steps;
    final last = _index == steps.length - 1;
    final (title, note) = _question();
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _back();
      },
      child: Scaffold(
        appBar: AppBar(
          leading: IconButton(
            tooltip: _index == 0 ? 'Close' : 'Back',
            icon: Icon(_index == 0 ? Icons.close : Icons.arrow_back),
            onPressed: _back,
          ),
          actions: [
            // Everything after the name has a sensible answer already.
            if (_index > 0 && !last)
              TextButton(onPressed: _form.nameProblem == null ? _save : null, child: const Text('Save')),
            const SizedBox(width: 4),
          ],
          bottom: PreferredSize(
            preferredSize: const Size.fromHeight(16),
            child: _StepBar(step: _index, count: steps.length),
          ),
        ),
        body: SafeArea(
          child: Column(
            children: [
              Expanded(
                child: SingleChildScrollView(
                  controller: _scroll,
                  padding: const EdgeInsets.fromLTRB(16, 20, 16, 16),
                  child: AnimatedSwitcher(
                    duration: motion(context, 240),
                    switchInCurve: Curves.easeOutCubic,
                    layoutBuilder: (current, _) => current!,
                    transitionBuilder: (child, a) => FadeTransition(
                      opacity: a,
                      child: SlideTransition(
                        position: Tween(begin: Offset(_forward ? 0.08 : -0.08, 0), end: Offset.zero).animate(a),
                        child: child,
                      ),
                    ),
                    child: Column(
                      key: ValueKey(_step),
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Semantics(
                          header: true,
                          child: Text(title, style: t.textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w800)),
                        ),
                        if (note != null) ...[
                          const SizedBox(height: 6),
                          Text(note, style: t.textTheme.bodyMedium?.copyWith(color: t.colorScheme.onSurfaceVariant)),
                        ],
                        const SizedBox(height: 20),
                        _page(state),
                      ],
                    ),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(18),
                    boxShadow: [BoxShadow(color: AppColors.of(context).glow, blurRadius: 18, spreadRadius: -4)],
                  ),
                  child: FilledButton(
                    style: FilledButton.styleFrom(
                      minimumSize: const Size.fromHeight(56),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
                      textStyle: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
                    ),
                    onPressed: _next,
                    child: Text(last ? 'Save habit' : 'Continue'),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  (String, String?) _question() => switch (_step) {
        _Step.kind => ('What kind of habit?', null),
        _Step.look => (
            switch (_form.habit.type) {
              HabitType.build => 'What do you want to do?',
              HabitType.quit => 'What do you want to stop?',
              HabitType.measure => 'What do you want to measure?',
            },
            null,
          ),
        _Step.repeat => ('How often?', null),
        _Step.measure => ('How do you track it?', null),
        _Step.category => ('Give it a category', 'Optional. The Habits tab can show one category at a time.'),
        _Step.reminder => (
            'Want a reminder?',
            _form.habit.isQuit ? 'An evening time works well: the day is nearly over.' : 'You can change it any time.',
          ),
      };

  Widget _page(AppState state) => switch (_step) {
        _Step.kind => KindPicker(
            type: _form.habit.type,
            onChanged: (t) => setState(() => _form.type = t),
          ),
        _Step.look => LookSection(
            form: _form,
            onChanged: _changed,
            showProblem: _showProblem,
            autofocus: _form.name.text.isEmpty,
          ),
        _Step.repeat => Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              RepeatSection(
                form: _form,
                weekStartDay: state.weekStartDay,
                onChanged: _changed,
                showProblem: _showProblem,
              ),
              const FormLabel('Category', note: 'Optional. The Habits tab can show one category at a time.'),
              CategorySection(form: _form, known: state.categories, onChanged: _changed),
            ],
          ),
        _Step.measure => MeasureSection(form: _form, onChanged: _changed, showProblem: _showProblem),
        _Step.category => CategorySection(form: _form, known: state.categories, onChanged: _changed),
        _Step.reminder => Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Card(
                margin: EdgeInsets.zero,
                child: Column(
                  children: [
                    SwitchListTile(
                      title: const Text('Remind me'),
                      subtitle: Text(_form.habit.reminderTime == null ? 'Off' : 'On, at the time below'),
                      value: _form.habit.reminderTime != null,
                      onChanged: _toggleReminder,
                    ),
                    if (_form.habit.reminderTime != null)
                      AlarmSwitch(
                        value: _form.habit.alarm,
                        onChanged: (v) => setState(() => _form.habit.alarm = v),
                      ),
                  ],
                ),
              ),
              if (_form.habit.reminderTime != null) ...[
                const SizedBox(height: 16),
                TimeWheel(
                  minutes: _form.habit.reminderTime!,
                  onChanged: (m) => _form.habit.reminderTime = _time = m,
                ),
              ],
            ],
          ),
      };
}

/// One bar per page, filled up to the current one.
class _StepBar extends StatelessWidget {
  const _StepBar({required this.step, required this.count});

  final int step;
  final int count;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Semantics(
      label: 'Step ${step + 1} of $count',
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
        child: Row(
          children: [
            for (var i = 0; i < count; i++)
              Expanded(
                child: AnimatedContainer(
                  duration: motion(context, 240),
                  margin: EdgeInsets.only(right: i == count - 1 ? 0 : 5),
                  height: 4,
                  decoration: BoxDecoration(
                    color: i <= step ? scheme.primary : scheme.surfaceContainerHighest,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
