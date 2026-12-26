import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../data/app_state.dart';
import '../logic/habit_log.dart';
import '../logic/streaks.dart';
import '../logic/units.dart';
import '../models/models.dart';
import '../ui/common.dart';
import '../ui/habit_controls.dart';
import '../ui/habit_form.dart' show AmountField, NumberStepper;
import '../utils/dates.dart';

/// Asks how much to add to a day of a measurable habit. An amount that is
/// already there can be edited or reset from here too.
void showAddAmount(BuildContext context, Habit habit, DateTime day) {
  showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    builder: (_) => _AddSheet(
      habit: habit,
      day: day,
      onEdit: () {
        if (context.mounted) showHabitDay(context, habit, day);
      },
    ),
  );
}

/// The habit and what [line] says about it, on top of its sheets.
class _SheetHead extends StatelessWidget {
  const _SheetHead({required this.habit, required this.title, required this.line});

  final Habit habit;
  final String title;
  final String line;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final color = habitColor(context, habit.color);
    return Row(
      children: [
        CircleAvatar(
          radius: 22,
          backgroundColor: color.withValues(alpha: 0.18),
          child: Icon(habitIcon(habit.icon), color: color),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: t.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
              Text(line, style: t.textTheme.bodySmall?.copyWith(color: t.colorScheme.onSurfaceVariant)),
            ],
          ),
        ),
      ],
    );
  }
}

class _AddSheet extends StatefulWidget {
  const _AddSheet({required this.habit, required this.day, required this.onEdit});

  final Habit habit;
  final DateTime day;
  final VoidCallback onEdit;

  @override
  State<_AddSheet> createState() => _AddSheetState();
}

class _AddSheetState extends State<_AddSheet> {
  final _amount = TextEditingController();

  @override
  void dispose() {
    _amount.dispose();
    super.dispose();
  }

  void _add(double? amount) {
    if (amount == null || amount <= 0) return;
    addAmount(context, widget.habit, widget.day, amount);
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final state = context.read<AppState>();
    final t = Theme.of(context);
    final h = widget.habit;
    final typed = parseAmount(_amount.text);
    final soFar = state.amountOn(h, widget.day);
    final when = friendlyDate(dateKey(widget.day));
    return SafeArea(
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(16, 0, 16, 16 + MediaQuery.viewInsetsOf(context).bottom),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _SheetHead(habit: h, title: 'Add to ${h.name}', line: '$when · ${dayText(state, h, widget.day)}'),
            const SizedBox(height: 16),
            AmountField(
              controller: _amount,
              unit: h.unit,
              label: 'How much?',
              autofocus: true,
              onChanged: (_) => setState(() {}),
              onSubmitted: (_) => _add(typed),
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 4,
              children: [
                for (final times in const [1, 2, 4])
                  ActionChip(
                    label: Text('+ ${formatAmount(h.quickAdd * times, h.unit)}'),
                    materialTapTargetSize: MaterialTapTargetSize.padded,
                    onPressed: () => _add(h.quickAdd * times),
                  ),
              ],
            ),
            const SizedBox(height: 12),
            FilledButton(
              onPressed: typed == null || typed <= 0 ? null : () => _add(typed),
              child: Text(typed == null || typed <= 0 ? 'Add' : 'Add ${formatAmount(typed, h.unit)}'),
            ),
            if (soFar > 0) ...[
              const SizedBox(height: 12),
              Text('$when so far: ${formatAmount(soFar, h.unit)}', style: t.textTheme.bodyMedium),
              const SizedBox(height: 4),
              Wrap(
                spacing: 8,
                children: [
                  OutlinedButton.icon(
                    icon: const Icon(Icons.edit_outlined),
                    label: const Text('Edit'),
                    onPressed: () {
                      Navigator.pop(context);
                      widget.onEdit();
                    },
                  ),
                  OutlinedButton.icon(
                    icon: const Icon(Icons.restart_alt),
                    label: const Text('Reset to 0'),
                    onPressed: () {
                      resetDay(context, h, widget.day);
                      Navigator.pop(context);
                    },
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Everything that can be set for one day of a habit: the exact amount, a
/// rest day, survived or relapsed, or nothing at all.
void showHabitDay(BuildContext context, Habit habit, DateTime day) {
  showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    builder: (_) => _DaySheet(habit: habit, day: day),
  );
}

class _DaySheet extends StatefulWidget {
  const _DaySheet({required this.habit, required this.day});

  final Habit habit;
  final DateTime day;

  @override
  State<_DaySheet> createState() => _DaySheetState();
}

class _DaySheetState extends State<_DaySheet> {
  late final AppState _state = context.read<AppState>();
  late final DayEntry _before = _state.entryOn(widget.habit, widget.day);
  late final _amount = TextEditingController(
    text: (_before.amount ?? 0) > 0 ? editableAmount(_before.amount!) : '',
  );
  late int _times = timesOn(widget.habit, _state.logFor(widget.habit), dateKey(widget.day));

  Habit get _h => widget.habit;

  @override
  void dispose() {
    _amount.dispose();
    super.dispose();
  }

  void _close() => Navigator.pop(context);

  void _mark(DayMark? mark) {
    _state.setMark(_h, widget.day, mark);
    _close();
  }

  void _set(DayEntry entry) {
    _state.setDay(_h, widget.day, entry);
    _close();
  }

  void _clear() {
    resetDay(context, _h, widget.day);
    _close();
  }

  void _change(double by) {
    final v = roundAmount((parseAmount(_amount.text) ?? 0) + by);
    setState(() => _amount.text = v <= 0 ? '' : editableAmount(v));
  }

  void _saveAmount() {
    _state.setAmount(_h, widget.day, parseAmount(_amount.text) ?? 0);
    _close();
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(16, 0, 16, 16 + MediaQuery.viewInsetsOf(context).bottom),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _SheetHead(
              habit: _h,
              title: _h.name,
              line: '${friendlyDate(dateKey(widget.day))} · ${_h.scheduleLabel(_state.weekStartDay)}',
            ),
            const SizedBox(height: 16),
            if (_h.isMeasure) ..._amountPart() else if (_h.isCounted) ..._timesPart() else ..._choices(),
          ],
        ),
      ),
    );
  }

  List<Widget> _amountPart() {
    final step = _h.quickAdd;
    return [
      Row(
        children: [
          IconButton.outlined(
            tooltip: 'Take ${formatAmount(step, _h.unit)} off',
            onPressed: parseAmount(_amount.text) == null ? null : () => _change(-step),
            icon: const Icon(Icons.remove),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: AmountField(
              controller: _amount,
              unit: _h.unit,
              label: 'Total for the day',
              hint: '0',
              onChanged: (_) => setState(() {}),
              onSubmitted: (_) => _saveAmount(),
            ),
          ),
          const SizedBox(width: 8),
          IconButton.filledTonal(
            tooltip: 'Add ${formatAmount(step, _h.unit)}',
            onPressed: () => _change(step),
            icon: const Icon(Icons.add),
          ),
        ],
      ),
      const SizedBox(height: 16),
      FilledButton(onPressed: _saveAmount, child: const Text('Save')),
      ..._restAndClear(),
    ];
  }

  List<Widget> _timesPart() => [
        NumberStepper(
          value: _times,
          min: 0,
          max: _h.timesPerDay,
          label: '$_times of ${_h.timesPerDay} times',
          onChanged: (v) => setState(() => _times = v),
        ),
        const SizedBox(height: 16),
        FilledButton(
          onPressed: () {
            _state.setAmount(_h, widget.day, _times.toDouble());
            _close();
          },
          child: const Text('Save'),
        ),
        ..._restAndClear(),
      ];

  List<Widget> _restAndClear() {
    final rest = _before.mark == DayMark.rest;
    return [
      const SizedBox(height: 8),
      _Choice(
        icon: Icons.fiber_manual_record,
        title: 'Rest day',
        text: "Doesn't count and doesn't break your streak",
        selected: rest,
        onTap: () => _mark(rest ? null : DayMark.rest),
      ),
      if (!_before.isEmpty)
        _Choice(
          icon: Icons.restart_alt,
          title: (_before.amount ?? 0) > 0 ? 'Reset to 0' : 'Clear this day',
          selected: false,
          onTap: _clear,
        ),
    ];
  }

  List<Widget> _choices() => [
        _Choice(
          icon: _h.isQuit ? survivedIcon : Icons.check_rounded,
          color: _h.isQuit ? survivedGreen(context) : null,
          title: _h.isQuit ? 'Survived' : 'Done',
          text: _h.isQuit ? 'You stayed away from it' : null,
          selected: _before.done,
          onTap: () => _set(const DayEntry(done: true)),
        ),
        if (_h.isQuit)
          _Choice(
            icon: relapsedIcon,
            color: relapsedRed(context),
            title: 'Relapsed',
            text: 'Starts the streak again. Your best stays.',
            selected: _before.mark == DayMark.slip,
            onTap: () {
              if (_before.mark != DayMark.slip) markRelapsed(context, _h, widget.day);
              _close();
            },
          )
        else
          _Choice(
            icon: Icons.fiber_manual_record,
            title: 'Rest day',
            text: "Doesn't count and doesn't break your streak",
            selected: _before.mark == DayMark.rest,
            onTap: () => _mark(DayMark.rest),
          ),
        _Choice(
          icon: Icons.circle_outlined,
          title: _h.isQuit ? 'Not marked' : 'Not done',
          selected: _before.isEmpty,
          onTap: () => _set(DayEntry.none),
        ),
      ];
}

class _Choice extends StatelessWidget {
  const _Choice({required this.icon, required this.title, required this.selected, required this.onTap, this.text, this.color});

  final IconData icon;
  final String title;
  final String? text;

  /// The icon's own colour, chosen or not.
  final Color? color;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Semantics(
      selected: selected,
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 8),
        leading: SizedBox(
          width: 24,
          child: Icon(icon,
              size: icon == Icons.fiber_manual_record ? 14 : 24,
              color: color ?? (selected ? scheme.primary : scheme.onSurfaceVariant)),
        ),
        title: Text(title, style: TextStyle(fontWeight: selected ? FontWeight.w700 : FontWeight.w500)),
        subtitle: text == null ? null : Text(text!),
        trailing: selected ? Icon(Icons.check_circle, color: scheme.primary) : null,
        onTap: onTap,
      ),
    );
  }
}
