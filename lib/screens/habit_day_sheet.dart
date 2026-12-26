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

/// Everything that can be set for one day of a habit: the exact amount, a
/// rest day, a slip, or nothing at all.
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
    showSnack(context, 'Day cleared', undo: () => _state.setDay(_h, widget.day, _before));
    _set(DayEntry.none);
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
    final t = Theme.of(context);
    final color = habitColor(context, _h.color);
    return SafeArea(
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(16, 0, 16, 16 + MediaQuery.viewInsetsOf(context).bottom),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                CircleAvatar(
                  radius: 22,
                  backgroundColor: color.withValues(alpha: 0.18),
                  child: Icon(habitIcon(_h.icon), color: color),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(_h.name, style: t.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
                      Text('${friendlyDate(dateKey(widget.day))} · ${_h.scheduleLabel(_state.weekStartDay)}',
                          style: t.textTheme.bodySmall?.copyWith(color: t.colorScheme.onSurfaceVariant)),
                    ],
                  ),
                ),
              ],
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
              label: 'Amount',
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
      if (!_before.isEmpty) _Choice(icon: Icons.restart_alt, title: 'Clear this day', selected: false, onTap: _clear),
    ];
  }

  List<Widget> _choices() => [
        _Choice(
          icon: Icons.check_rounded,
          title: _h.isQuit ? 'Stayed away' : 'Done',
          selected: _before.done,
          onTap: () => _set(const DayEntry(done: true)),
        ),
        if (_h.isQuit)
          _Choice(
            icon: Icons.close_rounded,
            title: 'Slipped',
            text: 'Starts the streak again. Your best stays.',
            selected: _before.mark == DayMark.slip,
            onTap: () {
              markSlip(context, _h, widget.day);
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
  const _Choice({required this.icon, required this.title, required this.selected, required this.onTap, this.text});

  final IconData icon;
  final String title;
  final String? text;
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
              color: selected ? scheme.primary : scheme.onSurfaceVariant),
        ),
        title: Text(title, style: TextStyle(fontWeight: selected ? FontWeight.w700 : FontWeight.w500)),
        subtitle: text == null ? null : Text(text!),
        trailing: selected ? Icon(Icons.check_circle, color: scheme.primary) : null,
        onTap: onTap,
      ),
    );
  }
}
