import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../config.dart';
import '../data/app_state.dart';
import '../models/models.dart';
import '../services/notifications.dart';
import '../ui/alarm_switch.dart';
import '../ui/common.dart';
import '../utils/dates.dart';

/// TODO-1: quick-add / edit sheet. A title alone is enough.
Future<void> showTaskSheet(BuildContext context, {TaskItem? task, String? defaultDue}) {
  return showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    useSafeArea: true,
    builder: (_) => TaskSheet(task: task, defaultDue: defaultDue),
  );
}

class TaskSheet extends StatefulWidget {
  const TaskSheet({super.key, this.task, this.defaultDue});

  final TaskItem? task;
  final String? defaultDue;

  @override
  State<TaskSheet> createState() => _TaskSheetState();
}

class _TaskSheetState extends State<TaskSheet> {
  late final TextEditingController _title;
  String? _due;
  int? _time;
  late Priority _priority;
  int? _reminder;
  late bool _alarm;

  bool get _isNew => widget.task == null;

  @override
  void initState() {
    super.initState();
    final t = widget.task;
    _title = TextEditingController(text: t?.title ?? '');
    _due = t?.dueDate ?? widget.defaultDue;
    _time = t?.dueTime;
    _priority = t?.priority ?? Priority.medium;
    _reminder = t?.reminderTime;
    _alarm = t?.rings ?? false;
  }

  @override
  void dispose() {
    _title.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final title = _title.text.trim();
    if (title.isEmpty) {
      showSnack(context, 'Type a task first.');
      return;
    }
    final state = context.read<AppState>();
    final t = widget.task ?? TaskItem(title: title, createdAt: DateTime.now().toIso8601String());
    t
      ..title = title
      ..dueDate = _due
      ..dueTime = _time
      ..priority = _priority
      ..reminderTime = _reminder
      ..alarm = _alarm;
    await state.saveTask(t);
    if (mounted) Navigator.pop(context);
  }

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final d = await showDatePicker(
      context: context,
      initialDate: _due != null ? parseDateKey(_due!) : now,
      firstDate: DateTime(now.year - 1),
      lastDate: DateTime(now.year + 5),
    );
    if (d != null) setState(() => _due = dateKey(d));
  }

  Future<void> _setReminder() async {
    final state = context.read<AppState>();
    final ok = await NotificationService.ensureReminderPermissions(context, state);
    if (!mounted) return;
    if (!ok) {
      showSnack(context, 'Notifications are off for ${AppConfig.appName}. Turn them on in system settings.');
      return;
    }
    final t = await pickTime(context, _reminder ?? _time ?? state.defaultReminderTime);
    if (t != null) setState(() => _reminder = t);
  }

  Future<void> _setAlarm(bool on) async {
    if (on) {
      if (!await allowAlarm(context) || !mounted) return;
      // An alarm needs a time first.
      final t = _reminder ?? await pickTime(context, _time ?? context.read<AppState>().defaultReminderTime);
      if (t == null) return;
      _reminder = t;
    }
    if (mounted) setState(() => _alarm = on);
  }

  /// The reminder comes once, on the due day, or on the day of writing it down.
  bool get _reminderIsPast {
    final day = _due ?? (_isNew ? todayKey() : dateKey(DateTime.parse(widget.task!.createdAt)));
    return !(widget.task?.isDone ?? false) &&
        _reminder != null &&
        !reminderAt(day, _reminder!).isAfter(DateTime.now());
  }

  @override
  Widget build(BuildContext context) {
    final today = todayKey();
    final tomorrow = dateKey(addDays(DateTime.now(), 1));
    return Padding(
      padding: EdgeInsets.only(
        left: 16,
        right: 16,
        bottom: MediaQuery.viewInsetsOf(context).bottom + 16,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(_isNew ? 'New task' : 'Edit task', style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: 12),
            TextField(
              controller: _title,
              autofocus: _isNew,
              textCapitalization: TextCapitalization.sentences,
              textInputAction: TextInputAction.done,
              onSubmitted: (_) => _save(),
              decoration: const InputDecoration(
                hintText: 'What do you need to do?',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                ChoiceChip(
                  label: const Text('No date'),
                  selected: _due == null,
                  onSelected: (_) => setState(() => _due = null),
                ),
                ChoiceChip(
                  label: const Text('Today'),
                  selected: _due == today,
                  onSelected: (_) => setState(() => _due = today),
                ),
                ChoiceChip(
                  label: const Text('Tomorrow'),
                  selected: _due == tomorrow,
                  onSelected: (_) => setState(() => _due = tomorrow),
                ),
                ActionChip(
                  avatar: const Icon(Icons.event, size: 18),
                  label: Text(_due != null && _due != today && _due != tomorrow
                      ? friendlyDate(_due!)
                      : 'Pick date'),
                  onPressed: _pickDate,
                ),
              ],
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                InputChip(
                  avatar: const Icon(Icons.schedule, size: 18),
                  label: Text(_time == null ? 'Add time' : formatMinutes(_time!)),
                  onPressed: () async {
                    final t = await pickTime(context, _time ?? 9 * 60);
                    if (t != null) setState(() => _time = t);
                  },
                  onDeleted: _time == null ? null : () => setState(() => _time = null),
                  deleteButtonTooltipMessage: 'Remove time',
                ),
                InputChip(
                  avatar: const Icon(Icons.notifications_outlined, size: 18),
                  label: Text(_reminder == null ? 'Remind me' : 'Remind ${formatMinutes(_reminder!)}'),
                  onPressed: _setReminder,
                  onDeleted: _reminder == null
                      ? null
                      : () => setState(() {
                            _reminder = null;
                            _alarm = false;
                          }),
                  deleteButtonTooltipMessage: 'Remove reminder',
                ),
                FilterChip(
                  avatar: Icon(_alarm ? Icons.alarm_on : Icons.alarm, size: 18),
                  showCheckmark: false,
                  label: const Text(ringLabel),
                  selected: _alarm,
                  onSelected: _setAlarm,
                ),
              ],
            ),
            if (_reminderIsPast)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(
                  '${formatMinutes(_reminder!)} has already passed. Pick a later day or time to be reminded.',
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              ),
            const SizedBox(height: 12),
            Text('Priority', style: Theme.of(context).textTheme.titleSmall),
            const SizedBox(height: 6),
            SegmentedButton<Priority>(
              segments: const [
                ButtonSegment(value: Priority.high, label: Text('High'), icon: Icon(Icons.keyboard_double_arrow_up)),
                ButtonSegment(value: Priority.medium, label: Text('Medium')),
                ButtonSegment(value: Priority.low, label: Text('Low'), icon: Icon(Icons.keyboard_arrow_down)),
              ],
              selected: {_priority},
              onSelectionChanged: (s) => setState(() => _priority = s.first),
            ),
            const SizedBox(height: 16),
            // On two lines when large text needs them.
            OverflowBar(
              alignment: _isNew ? MainAxisAlignment.end : MainAxisAlignment.spaceBetween,
              overflowAlignment: OverflowBarAlignment.end,
              overflowSpacing: 8,
              children: [
                if (!_isNew)
                  TextButton.icon(
                    icon: const Icon(Icons.delete_outline),
                    label: const Text('Delete'),
                    style: TextButton.styleFrom(foregroundColor: Theme.of(context).colorScheme.error),
                    onPressed: () async {
                      await context.read<AppState>().deleteTask(widget.task!);
                      if (context.mounted) Navigator.pop(context);
                    },
                  ),
                FilledButton(onPressed: _save, child: Text(_isNew ? 'Add task' : 'Save')),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
