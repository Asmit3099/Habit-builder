import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../config.dart';
import '../data/app_state.dart';
import '../models/models.dart';
import '../services/notifications.dart';
import '../ui/alarm_switch.dart';
import '../ui/common.dart';
import '../ui/habit_form.dart';
import '../utils/dates.dart';

/// HAB-5: change a habit. The same questions as when it was created, on one
/// page.
class HabitEditScreen extends StatefulWidget {
  const HabitEditScreen({super.key, required this.habit});

  final Habit habit;

  @override
  State<HabitEditScreen> createState() => _HabitEditScreenState();
}

class _HabitEditScreenState extends State<HabitEditScreen> {
  late final HabitForm _form;
  late final bool _hasHistory;
  bool _showProblem = false;

  @override
  void initState() {
    super.initState();
    final state = context.read<AppState>();
    _form = HabitForm.edit(widget.habit, state.categoryOf(widget.habit));
    _hasHistory = !state.logFor(widget.habit).isEmpty;
  }

  @override
  void dispose() {
    _form.dispose();
    super.dispose();
  }

  void _changed() => setState(() {});

  Future<void> _save() async {
    final problem = _form.nameProblem ?? _form.goalProblem;
    if (problem != null) {
      setState(() => _showProblem = true);
      showSnack(context, '$problem.');
      return;
    }
    final h = await _form.save(context.read<AppState>());
    if (mounted) Navigator.pop(context, h);
  }

  Future<void> _toggleReminder(bool on) async {
    final state = context.read<AppState>();
    if (!on) {
      setState(() => _form.habit.reminderTime = null);
      return;
    }
    final granted = await NotificationService.ensureReminderPermissions(context, state);
    if (!mounted) return;
    if (!granted) {
      showSnack(context, 'Notifications are off for ${AppConfig.appName}. Turn them on in system settings.');
      return;
    }
    final t = await pickTime(context, state.defaultReminderTime);
    if (t != null) setState(() => _form.habit.reminderTime = t);
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final t = Theme.of(context);
    final h = _form.habit;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Edit habit'),
        actions: [TextButton(onPressed: _save, child: const Text('Save'))],
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              LookSection(form: _form, onChanged: _changed, showProblem: _showProblem),
              if (_hasHistory)
                FormLabel(
                  'Kind: ${kindName(h.type)}',
                  note: "It can't change once a day is marked, or the history would lose its meaning.",
                )
              else ...[
                const FormLabel('Kind'),
                KindPicker(type: h.type, onChanged: (v) => setState(() => _form.type = v)),
              ],
              if (h.type == HabitType.build) ...[
                const FormLabel('How often'),
                RepeatSection(
                  form: _form,
                  weekStartDay: state.weekStartDay,
                  onChanged: _changed,
                  showProblem: _showProblem,
                ),
              ],
              if (h.isMeasure) ...[
                FormLabel('Unit', note: _hasHistory ? 'Amounts you already logged keep their number.' : null),
                MeasureSection(form: _form, onChanged: _changed, showProblem: _showProblem),
                const FormLabel('Quick add', note: 'The first amount on offer when you tap the plus button.'),
                AmountField(controller: _form.step, unit: h.unit, label: 'Quick amount'),
              ],
              if (_hasHistory && !h.isQuit)
                Padding(
                  padding: const EdgeInsets.only(top: 12),
                  child: Text('A new goal counts from today. Earlier days stay as they are.',
                      style: t.textTheme.bodySmall?.copyWith(color: t.colorScheme.onSurfaceVariant)),
                ),
              const FormLabel('Category'),
              CategorySection(form: _form, known: state.categories, onChanged: _changed),
              const SizedBox(height: 16),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Reminder'),
                subtitle: Text(h.reminderTime == null ? 'Off' : formatMinutes(h.reminderTime!)),
                value: h.reminderTime != null,
                onChanged: _toggleReminder,
              ),
              if (h.reminderTime != null) ...[
                AlarmSwitch(
                  value: h.alarm,
                  onChanged: (v) => setState(() => h.alarm = v),
                  contentPadding: EdgeInsets.zero,
                ),
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton.icon(
                    icon: const Icon(Icons.schedule),
                    label: const Text('Change time'),
                    onPressed: () async {
                      final time = await pickTime(context, h.reminderTime);
                      if (time != null) setState(() => h.reminderTime = time);
                    },
                  ),
                ),
              ],
              const SizedBox(height: 16),
              FilledButton(onPressed: _save, child: const Text('Save changes')),
            ],
          ),
        ),
      ),
    );
  }
}
