import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../data/app_state.dart';
import '../models/models.dart';
import '../services/notifications.dart';
import '../ui/common.dart';
import '../utils/dates.dart';

/// HAB-1 / HAB-5: create or edit a habit.
class HabitEditScreen extends StatefulWidget {
  const HabitEditScreen({super.key, this.habit});

  final Habit? habit;

  @override
  State<HabitEditScreen> createState() => _HabitEditScreenState();
}

class _HabitEditScreenState extends State<HabitEditScreen> {
  final _form = GlobalKey<FormState>();
  late final TextEditingController _name;
  late String _icon;
  late int _color;
  late ScheduleType _schedule;
  late int _weekdays;
  late int _times;
  int? _reminder;

  bool get _isNew => widget.habit == null;

  @override
  void initState() {
    super.initState();
    final h = widget.habit;
    _name = TextEditingController(text: h?.name ?? '');
    _icon = h?.icon ?? 'check';
    _color = h?.color ?? habitColors.first;
    _schedule = h?.scheduleType ?? ScheduleType.daily;
    _weekdays = h?.weekdays ?? 0x1F;
    if (_weekdays == 0 || _weekdays == everyDayMask) _weekdays = 0x1F;
    _times = h?.timesPerWeek ?? 3;
    _reminder = h?.reminderTime;
  }

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    if (_schedule == ScheduleType.weekdays && _weekdays == 0) {
      showSnack(context, 'Pick at least one day.');
      return;
    }
    final state = context.read<AppState>();
    final h = widget.habit ??
        Habit(name: '', icon: _icon, color: _color, createdAt: todayKey());
    h
      ..name = _name.text.trim()
      ..icon = _icon
      ..color = _color
      ..scheduleType = _schedule
      ..weekdays = _schedule == ScheduleType.weekdays ? _weekdays : everyDayMask
      ..timesPerWeek = _times
      ..reminderTime = _reminder;
    await state.saveHabit(h);
    if (mounted) Navigator.pop(context, h);
  }

  Future<void> _toggleReminder(bool on) async {
    final state = context.read<AppState>();
    if (!on) {
      setState(() => _reminder = null);
      return;
    }
    final granted = await NotificationService.ensureReminderPermissions(context, state);
    if (!mounted) return;
    if (!granted) {
      showSnack(context, 'Notifications are off for Habit Builder. Turn them on in system settings.');
      return;
    }
    final t = await pickTime(context, state.defaultReminderTime);
    if (t != null) setState(() => _reminder = t);
  }

  @override
  Widget build(BuildContext context) {
    final weekStart = context.select<AppState, int>((s) => s.weekStartDay);
    final color = habitColor(context, _color);
    return Scaffold(
      appBar: AppBar(
        title: Text(_isNew ? 'New habit' : 'Edit habit'),
        actions: [TextButton(onPressed: _save, child: const Text('Save'))],
      ),
      body: Form(
        key: _form,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            TextFormField(
              controller: _name,
              autofocus: _isNew,
              textCapitalization: TextCapitalization.sentences,
              maxLength: 40,
              maxLengthEnforcement: MaxLengthEnforcement.enforced,
              decoration: InputDecoration(
                labelText: 'Name',
                hintText: 'e.g. Read 10 pages',
                border: const OutlineInputBorder(),
                prefixIcon: Icon(habitIcon(_icon), color: color),
              ),
              validator: (v) => (v == null || v.trim().isEmpty) ? 'Give your habit a name' : null,
            ),
            const SizedBox(height: 8),
            Text('Icon', style: Theme.of(context).textTheme.titleSmall),
            const SizedBox(height: 8),
            Wrap(
              spacing: 4,
              runSpacing: 4,
              children: [
                for (final e in habitIcons.entries)
                  Semantics(
                    label: 'Icon ${e.key}',
                    selected: _icon == e.key,
                    button: true,
                    child: InkWell(
                      borderRadius: BorderRadius.circular(12),
                      onTap: () => setState(() => _icon = e.key),
                      child: Container(
                        width: 48,
                        height: 48,
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(12),
                          color: _icon == e.key ? color.withValues(alpha: 0.18) : null,
                          border: Border.all(
                            color: _icon == e.key ? color : Colors.transparent,
                            width: 2,
                          ),
                        ),
                        child: Icon(e.value, color: _icon == e.key ? color : null),
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 16),
            Text('Colour', style: Theme.of(context).textTheme.titleSmall),
            const SizedBox(height: 8),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final c in habitColors)
                  Semantics(
                    label: 'Colour option',
                    selected: _color == c,
                    button: true,
                    child: InkResponse(
                      onTap: () => setState(() => _color = c),
                      child: Container(
                        width: 44,
                        height: 44,
                        decoration: BoxDecoration(
                          color: habitColor(context, c),
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: _color == c
                                ? Theme.of(context).colorScheme.onSurface
                                : Colors.transparent,
                            width: 3,
                          ),
                        ),
                        child: _color == c ? Icon(Icons.check, color: onHabitColor(habitColor(context, c))) : null,
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 20),
            Text('Schedule', style: Theme.of(context).textTheme.titleSmall),
            const SizedBox(height: 8),
            SegmentedButton<ScheduleType>(
              segments: const [
                ButtonSegment(value: ScheduleType.daily, label: Text('Every day')),
                ButtonSegment(value: ScheduleType.weekdays, label: Text('Some days')),
                ButtonSegment(value: ScheduleType.timesPerWeek, label: Text('X per week')),
              ],
              selected: {_schedule},
              onSelectionChanged: (s) => setState(() => _schedule = s.first),
            ),
            const SizedBox(height: 12),
            if (_schedule == ScheduleType.weekdays)
              WeekdayPicker(
                mask: _weekdays,
                weekStartDay: weekStart,
                onChanged: (m) => setState(() => _weekdays = m),
              ),
            if (_schedule == ScheduleType.timesPerWeek)
              Row(
                children: [
                  IconButton.outlined(
                    tooltip: 'Fewer times',
                    onPressed: _times > 1 ? () => setState(() => _times--) : null,
                    icon: const Icon(Icons.remove),
                  ),
                  Expanded(
                    child: Text(
                      '$_times ${_times == 1 ? 'time' : 'times'} per week',
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                  ),
                  IconButton.outlined(
                    tooltip: 'More times',
                    onPressed: _times < 7 ? () => setState(() => _times++) : null,
                    icon: const Icon(Icons.add),
                  ),
                ],
              ),
            const SizedBox(height: 12),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Reminder'),
              subtitle: Text(_reminder == null ? 'Off' : formatMinutes(_reminder!)),
              value: _reminder != null,
              onChanged: _toggleReminder,
            ),
            if (_reminder != null)
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  icon: const Icon(Icons.schedule),
                  label: const Text('Change time'),
                  onPressed: () async {
                    final t = await pickTime(context, _reminder);
                    if (t != null) setState(() => _reminder = t);
                  },
                ),
              ),
            const SizedBox(height: 24),
            FilledButton(onPressed: _save, child: Text(_isNew ? 'Create habit' : 'Save changes')),
          ],
        ),
      ),
    );
  }
}
