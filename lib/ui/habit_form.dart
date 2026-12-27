import 'package:flutter/cupertino.dart' show CupertinoDatePicker, CupertinoDatePickerMode, CupertinoTextThemeData, CupertinoTheme, CupertinoThemeData;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../data/app_state.dart';
import '../logic/units.dart';
import '../models/models.dart';
import '../utils/dates.dart';
import 'common.dart';

/// How often a "build" habit is done.
enum Repeat { daily, severalTimes, perWeek, someDays }

enum MeasureGoal { none, perDay, perWeek }

/// Each kind has its own colour while choosing. The habit's colour is picked
/// later and doesn't depend on it.
Color kindColor(BuildContext context, HabitType type) => switch (type) {
      HabitType.build => Theme.of(context).colorScheme.primary,
      HabitType.quit => habitColor(context, 0xFFF8777D),
      HabitType.measure => habitColor(context, 0xFF75B1FF),
    };

const Map<HabitType, (String, IconData, String)> _kinds = {
  HabitType.build: (
      'Build',
      Icons.trending_up_rounded,
      'Something you want to do. Every day you do it adds to your streak.',
    ),
  HabitType.quit: (
      'Quit',
      Icons.block,
      'Something you want to stop. Mark each day as survived or relapsed. A relapse starts the streak again.',
    ),
  HabitType.measure: ('Measurable', Icons.bar_chart_rounded, 'An amount: minutes, pages, km...'),
};

String kindName(HabitType type) => _kinds[type]!.$1;

/// Categories on offer. Stored by icon key; one is added to the database once
/// a habit uses it.
const List<(String, String)> categoryPresets = [
  ('Art', 'art'),
  ('Finances', 'finances'),
  ('Fitness', 'fitness'),
  ('Health', 'health'),
  ('Nutrition', 'nutrition'),
  ('Social', 'social'),
  ('Study', 'study'),
  ('Work', 'work'),
  ('Morning', 'morning'),
  ('Day', 'day'),
  ('Evening', 'evening'),
  ('Other', 'other'),
];

const Map<String, IconData> _categoryIcons = {
  'art': Icons.palette_outlined,
  'finances': Icons.payments_outlined,
  'fitness': Icons.fitness_center,
  'health': Icons.favorite_border,
  'nutrition': Icons.restaurant_outlined,
  'social': Icons.groups_outlined,
  'study': Icons.school_outlined,
  'work': Icons.work_outline,
  'morning': Icons.wb_twilight,
  'day': Icons.wb_sunny_outlined,
  'evening': Icons.bedtime_outlined,
  'other': Icons.more_horiz,
};

IconData categoryIcon(String key) => _categoryIcons[key] ?? Icons.label_outline;

/// The answers while a habit is created or edited. [habit] is a copy, so
/// leaving without saving changes nothing.
class HabitForm {
  HabitForm.create([HabitType type = HabitType.build])
      : isNew = true,
        habit = Habit(name: '', icon: 'check', color: habitColors.first, createdAt: todayKey()) {
    if (type != HabitType.build) this.type = type;
  }

  HabitForm.edit(Habit h, HabitCategory? category)
      : isNew = false,
        habit = h.copy(),
        category = category == null ? null : (category.name, category.icon) {
    name.text = h.name;
    if (h.isCounted) {
      repeat = Repeat.severalTimes;
      timesPerDay = h.timesPerDay;
    } else {
      repeat = switch (h.scheduleType) {
        ScheduleType.daily => Repeat.daily,
        ScheduleType.weekdays => Repeat.someDays,
        ScheduleType.timesPerWeek => Repeat.perWeek,
      };
    }
    if (h.scheduleType == ScheduleType.weekdays) weekdays = h.weekdays;
    if (h.isMeasure) {
      goal = h.target == null
          ? MeasureGoal.none
          : h.hasWeeklyAmount
              ? MeasureGoal.perWeek
              : MeasureGoal.perDay;
      if (h.target != null) target.text = editableAmount(h.target!);
      step.text = editableAmount(h.quickAdd);
    }
  }

  final bool isNew;
  final Habit habit;
  final name = TextEditingController();
  Repeat repeat = Repeat.daily;
  int timesPerDay = 3;
  int weekdays = 0x1F;
  MeasureGoal goal = MeasureGoal.perDay;
  final target = TextEditingController();
  final step = TextEditingController();

  /// Name and icon key.
  (String, String)? category;
  bool _looksChosen = false;

  void dispose() {
    name.dispose();
    target.dispose();
    step.dispose();
  }

  set type(HabitType t) {
    habit.type = t;
    if (t == HabitType.measure && habit.unit == null) unit = 'min';
    if (!isNew || _looksChosen) return;
    // A fitting start; the next page lets people choose.
    final (icon, color) = switch (t) {
      HabitType.build => ('check', habitColors.first),
      HabitType.quit => ('block', 0xFFF8777D),
      HabitType.measure => ('chart', 0xFF75B1FF),
    };
    habit
      ..icon = icon
      ..color = color;
  }

  set icon(String key) {
    habit.icon = key;
    _looksChosen = true;
  }

  set color(int c) {
    habit.color = c;
    _looksChosen = true;
  }

  set unit(String u) {
    habit.unit = u;
    step.text = editableAmount(defaultStep(u));
  }

  String? get nameProblem => name.text.trim().isEmpty ? 'Give your habit a name' : null;

  String? get goalProblem {
    if (habit.isQuit) return null;
    if (habit.isMeasure) {
      return goal != MeasureGoal.none && parseAmount(target.text) == null
          ? 'Enter an amount, or choose "No goal"'
          : null;
    }
    return repeat == Repeat.someDays && weekdays == 0 ? 'Pick at least one day' : null;
  }

  Future<Habit> save(AppState state) async {
    final h = habit
      ..name = name.text.trim()
      ..scheduleType = ScheduleType.daily
      ..weekdays = everyDayMask
      ..targetPeriod = TargetPeriod.day;
    if (h.isMeasure) {
      h
        ..target = goal == MeasureGoal.none ? null : parseAmount(target.text)
        ..targetPeriod = goal == MeasureGoal.perWeek ? TargetPeriod.week : TargetPeriod.day;
      final s = parseAmount(step.text);
      h.step = s == defaultStep(h.unit) ? null : s;
    } else {
      h
        ..unit = null
        ..step = null
        ..target = null;
      if (h.type == HabitType.build) {
        switch (repeat) {
          case Repeat.daily:
            break;
          case Repeat.severalTimes:
            h.target = timesPerDay.toDouble();
          case Repeat.perWeek:
            h.scheduleType = ScheduleType.timesPerWeek;
          case Repeat.someDays:
            h
              ..scheduleType = ScheduleType.weekdays
              ..weekdays = weekdays;
        }
      }
    }
    final c = category;
    h.categoryId = c == null ? null : (await state.categoryNamed(c.$1, c.$2)).id;
    return state.saveHabit(h);
  }
}

// ------------------------------------------------------------------ pieces

/// Box to choose one of a few options: tinted and outlined when chosen.
class ChoiceBox extends StatelessWidget {
  const ChoiceBox({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
    this.icon,
    this.color,
    this.pill = false,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;
  final IconData? icon;
  final Color? color;

  /// As wide as its text, for a wrapped group. Otherwise it fills its place.
  final bool pill;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final c = color ?? scheme.primary;
    final shape = BorderRadius.circular(pill ? 24 : 14);
    final text = Text(
      label,
      textAlign: TextAlign.center,
      style: TextStyle(
        fontSize: 15,
        fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
        color: selected ? c : scheme.onSurface,
      ),
    );
    return Semantics(
      container: true,
      button: true,
      selected: selected,
      label: label,
      onTap: onTap,
      excludeSemantics: true,
      child: Material(
        color: selected ? Color.alphaBlend(c.withValues(alpha: 0.16), scheme.surfaceContainerLow) : scheme.surfaceContainerLow,
        shape: RoundedRectangleBorder(
          borderRadius: shape,
          side: BorderSide(color: selected ? c : scheme.outlineVariant, width: selected ? 2 : 1),
        ),
        child: InkWell(
          borderRadius: shape,
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 48),
            child: Padding(
              padding: EdgeInsets.symmetric(horizontal: pill ? 16 : 10, vertical: 8),
              child: Row(
                mainAxisSize: pill ? MainAxisSize.min : MainAxisSize.max,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  if (icon != null) ...[
                    Icon(icon, size: 20, color: selected ? c : scheme.onSurfaceVariant),
                    const SizedBox(width: 8),
                  ],
                  Flexible(child: text),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Boxes of equal size next to each other, two in a row when text is large
/// or the screen is small.
class _BoxRow extends StatelessWidget {
  const _BoxRow({required this.children, this.columns});

  final List<Widget> children;
  final int? columns;

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, c) {
        final large = MediaQuery.textScalerOf(context).scale(15) > 20;
        final n = columns ?? (large ? 1 : children.length);
        final width = (c.maxWidth - 8 * (n - 1)) / n;
        return Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [for (final w in children) SizedBox(width: width.floorToDouble(), child: w)],
        );
      });
}

class FormLabel extends StatelessWidget {
  const FormLabel(this.text, {super.key, this.note});

  final String text;
  final String? note;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(top: 24, bottom: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Semantics(
            header: true,
            child: Text(text, style: t.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
          ),
          if (note != null) ...[
            const SizedBox(height: 2),
            Text(note!, style: t.textTheme.bodySmall?.copyWith(color: t.colorScheme.onSurfaceVariant)),
          ],
        ],
      ),
    );
  }
}

/// Minus, a line of text, plus.
class NumberStepper extends StatelessWidget {
  const NumberStepper({
    super.key,
    required this.value,
    required this.min,
    required this.max,
    required this.label,
    required this.onChanged,
  });

  final int value;
  final int min;
  final int max;
  final String label;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) => Row(
        children: [
          IconButton.outlined(
            tooltip: 'Fewer times',
            onPressed: value > min ? () => onChanged(value - 1) : null,
            icon: const Icon(Icons.remove),
          ),
          Expanded(
            child: Text(
              label,
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
            ),
          ),
          IconButton.outlined(
            tooltip: 'More times',
            onPressed: value < max ? () => onChanged(value + 1) : null,
            icon: const Icon(Icons.add),
          ),
        ],
      );
}

/// Digits and one decimal sign.
class AmountField extends StatelessWidget {
  const AmountField({
    super.key,
    required this.controller,
    required this.unit,
    required this.label,
    this.hint,
    this.error,
    this.autofocus = false,
    this.onChanged,
    this.onSubmitted,
  });

  final TextEditingController controller;
  final String? unit;
  final String label;
  final String? hint;
  final String? error;
  final bool autofocus;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;

  @override
  Widget build(BuildContext context) => TextField(
        controller: controller,
        autofocus: autofocus,
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        inputFormatters: [
          FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]')),
          LengthLimitingTextInputFormatter(10),
        ],
        style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w700),
        decoration: InputDecoration(
          labelText: label,
          hintText: hint,
          errorText: error,
          errorMaxLines: 3,
          suffixText: unit == moneyUnit ? null : unitLabel(unit),
          prefixText: unit == moneyUnit ? '$currencySign ' : null,
        ),
        onChanged: onChanged,
        onSubmitted: onSubmitted,
      );
}

// ---------------------------------------------------------------- sections

/// Tick or Measurable. Tick opens Build and Quit.
class KindPicker extends StatelessWidget {
  const KindPicker({super.key, required this.type, required this.onChanged});

  final HabitType type;
  final ValueChanged<HabitType> onChanged;

  @override
  Widget build(BuildContext context) {
    final tick = type != HabitType.measure;
    final (_, _, definition) = _kinds[type]!;
    final color = kindColor(context, type);
    final scheme = Theme.of(context).colorScheme;
    final options = !tick
        ? const SizedBox(width: double.infinity)
        : Padding(
            padding: const EdgeInsets.only(top: 10),
            child: Column(
              children: [
                _BoxRow(children: [
                  for (final t in [HabitType.build, HabitType.quit])
                    ChoiceBox(
                      label: _kinds[t]!.$1,
                      icon: _kinds[t]!.$2,
                      color: kindColor(context, t),
                      selected: type == t,
                      onTap: () => onChanged(t),
                    ),
                ]),
                const SizedBox(height: 10),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: color.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: color.withValues(alpha: 0.3)),
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(Icons.info_outline, size: 20, color: color),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(definition, style: TextStyle(fontSize: 14, height: 1.4, color: scheme.onSurface)),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          );
    return Column(
      children: [
        _KindCard(
          title: 'Tick',
          text: "Yes or no, once you've done it",
          icon: Icons.check_circle_outline_rounded,
          color: kindColor(context, HabitType.build),
          selected: tick,
          onTap: () => onChanged(tick ? type : HabitType.build),
        ),
        // AnimatedSize fails without a duration, so leave it out then.
        if (MediaQuery.disableAnimationsOf(context))
          options
        else
          AnimatedSize(
            duration: motion(context, 220),
            curve: Curves.easeOutCubic,
            alignment: Alignment.topCenter,
            child: options,
          ),
        const SizedBox(height: 14),
        _KindCard(
          title: _kinds[HabitType.measure]!.$1,
          text: _kinds[HabitType.measure]!.$3,
          icon: _kinds[HabitType.measure]!.$2,
          color: kindColor(context, HabitType.measure),
          selected: !tick,
          onTap: () => onChanged(HabitType.measure),
        ),
      ],
    );
  }
}

class _KindCard extends StatelessWidget {
  const _KindCard({
    required this.title,
    required this.text,
    required this.icon,
    required this.color,
    required this.selected,
    required this.onTap,
  });

  final String title;
  final String text;
  final IconData icon;
  final Color color;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final dark = t.brightness == Brightness.dark;
    final card = t.colorScheme.surfaceContainerLow;
    final shape = BorderRadius.circular(18);
    return Semantics(
      container: true,
      button: true,
      selected: selected,
      label: '$title. $text',
      onTap: onTap,
      excludeSemantics: true,
      child: AnimatedContainer(
        duration: motion(context, 220),
        curve: Curves.easeOut,
        decoration: BoxDecoration(
          color: selected ? Color.alphaBlend(color.withValues(alpha: 0.18), card) : card,
          borderRadius: shape,
          border: Border.all(color: selected ? color : color.withValues(alpha: 0.3), width: selected ? 2 : 1),
          boxShadow: [
            BoxShadow(color: color.withValues(alpha: selected && dark ? 0.25 : 0), blurRadius: 18, spreadRadius: -4),
          ],
        ),
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            borderRadius: shape,
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Row(
                children: [
                  Container(
                    width: 48,
                    height: 48,
                    decoration: BoxDecoration(
                      color: color.withValues(alpha: 0.18),
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Icon(icon, size: 26, color: color),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(title, style: t.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
                        const SizedBox(height: 2),
                        Text(text, style: t.textTheme.bodyMedium?.copyWith(color: t.colorScheme.onSurfaceVariant)),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  Icon(
                    selected ? Icons.check_circle : Icons.circle_outlined,
                    color: selected ? color : t.colorScheme.outline,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Name, icon and colour.
class LookSection extends StatelessWidget {
  const LookSection({
    super.key,
    required this.form,
    required this.onChanged,
    this.showProblem = false,
    this.autofocus = false,
  });

  final HabitForm form;
  final VoidCallback onChanged;
  final bool showProblem;
  final bool autofocus;

  @override
  Widget build(BuildContext context) {
    final h = form.habit;
    final color = habitColor(context, h.color);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        TextField(
          controller: form.name,
          autofocus: autofocus,
          textCapitalization: TextCapitalization.sentences,
          maxLength: 40,
          maxLengthEnforcement: MaxLengthEnforcement.enforced,
          decoration: InputDecoration(
            labelText: 'Name',
            hintText: switch (h.type) {
              HabitType.build => 'e.g. Morning walk',
              HabitType.quit => 'e.g. No sugar',
              HabitType.measure => 'e.g. Reading',
            },
            errorText: showProblem ? form.nameProblem : null,
            prefixIcon: Icon(habitIcon(h.icon), color: color),
          ),
          onChanged: (_) => onChanged(),
        ),
        const FormLabel('Icon'),
        Wrap(
          spacing: 4,
          runSpacing: 4,
          children: [
            for (final e in habitIcons.entries)
              Semantics(
                label: 'Icon ${e.key}',
                selected: h.icon == e.key,
                button: true,
                child: InkWell(
                  borderRadius: BorderRadius.circular(12),
                  onTap: () {
                    form.icon = e.key;
                    onChanged();
                  },
                  child: Container(
                    width: 48,
                    height: 48,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(12),
                      color: h.icon == e.key ? color.withValues(alpha: 0.18) : null,
                      border: Border.all(color: h.icon == e.key ? color : Colors.transparent, width: 2),
                    ),
                    child: Icon(e.value, color: h.icon == e.key ? color : null),
                  ),
                ),
              ),
          ],
        ),
        const FormLabel('Colour'),
        Wrap(
          children: [
            for (final c in habitColors)
              Semantics(
                label: 'Colour option',
                selected: h.color == c,
                button: true,
                child: InkResponse(
                  radius: 26,
                  onTap: () {
                    form.color = c;
                    onChanged();
                  },
                  child: Container(
                    width: 42,
                    height: 42,
                    margin: const EdgeInsets.all(3),
                    decoration: BoxDecoration(
                      color: habitColor(context, c),
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: h.color == c ? Theme.of(context).colorScheme.onSurface : Colors.transparent,
                        width: 3,
                      ),
                    ),
                    child: h.color == c ? Icon(Icons.check, color: onHabitColor(habitColor(context, c))) : null,
                  ),
                ),
              ),
          ],
        ),
      ],
    );
  }
}

/// How often a "build" habit is done.
class RepeatSection extends StatelessWidget {
  const RepeatSection({
    super.key,
    required this.form,
    required this.weekStartDay,
    required this.onChanged,
    this.showProblem = false,
  });

  final HabitForm form;
  final int weekStartDay;
  final VoidCallback onChanged;
  final bool showProblem;

  static const _labels = {
    Repeat.daily: 'Every day',
    Repeat.severalTimes: 'Several times a day',
    Repeat.perWeek: 'X days a week',
    Repeat.someDays: 'Some days',
  };

  @override
  Widget build(BuildContext context) {
    final h = form.habit;
    final problem = showProblem ? form.goalProblem : null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _BoxRow(columns: 2, children: [
          for (final e in _labels.entries)
            ChoiceBox(
              label: e.value,
              selected: form.repeat == e.key,
              onTap: () {
                form.repeat = e.key;
                onChanged();
              },
            ),
        ]),
        const SizedBox(height: 16),
        switch (form.repeat) {
          Repeat.daily => const SizedBox.shrink(),
          Repeat.severalTimes => NumberStepper(
              value: form.timesPerDay,
              min: 2,
              max: 20,
              label: '${form.timesPerDay} times a day',
              onChanged: (v) {
                form.timesPerDay = v;
                onChanged();
              },
            ),
          Repeat.perWeek => NumberStepper(
              value: h.timesPerWeek,
              min: 1,
              max: 7,
              label: '${h.timesPerWeek} ${h.timesPerWeek == 1 ? 'day' : 'days'} a week',
              onChanged: (v) {
                h.timesPerWeek = v;
                onChanged();
              },
            ),
          Repeat.someDays => WeekdayPicker(
              mask: form.weekdays,
              weekStartDay: weekStartDay,
              onChanged: (m) {
                form.weekdays = m;
                onChanged();
              },
            ),
        },
        if (problem != null)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(problem, style: TextStyle(color: Theme.of(context).colorScheme.error)),
          ),
      ],
    );
  }
}

/// Unit and goal of a measurable habit.
class MeasureSection extends StatelessWidget {
  const MeasureSection({super.key, required this.form, required this.onChanged, this.showProblem = false});

  final HabitForm form;
  final VoidCallback onChanged;
  final bool showProblem;

  static const _goals = {
    MeasureGoal.perDay: 'Per day',
    MeasureGoal.perWeek: 'Per week',
    MeasureGoal.none: 'No goal',
  };

  Future<void> _custom(BuildContext context) async {
    final text = await askText(context, title: 'Your own unit', hint: 'e.g. laps', maxLength: 10);
    if (text == null) return;
    form.unit = text;
    onChanged();
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final unit = form.habit.unit;
    final custom = !habitUnits.any((u) => u.id == unit);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final u in habitUnits)
              ChoiceBox(
                pill: true,
                label: unitLabel(u.id),
                selected: unit == u.id,
                onTap: () {
                  form.unit = u.id;
                  onChanged();
                },
              ),
            ChoiceBox(
              pill: true,
              label: custom && unit != null ? unit : 'Custom',
              icon: custom ? Icons.edit_outlined : Icons.add,
              selected: custom,
              onTap: () => _custom(context),
            ),
          ],
        ),
        const FormLabel('Goal'),
        _BoxRow(children: [
          for (final e in _goals.entries)
            ChoiceBox(
              label: e.value,
              selected: form.goal == e.key,
              onTap: () {
                form.goal = e.key;
                onChanged();
              },
            ),
        ]),
        const SizedBox(height: 14),
        if (form.goal == MeasureGoal.none)
          Text('Any amount counts for your streak.',
              style: t.textTheme.bodyMedium?.copyWith(color: t.colorScheme.onSurfaceVariant))
        else
          AmountField(
            controller: form.target,
            unit: unit,
            label: form.goal == MeasureGoal.perDay ? 'Amount per day' : 'Amount per week',
            hint: editableAmount(defaultStep(unit) * (form.goal == MeasureGoal.perDay ? 2 : 10)),
            error: showProblem ? form.goalProblem : null,
            onChanged: (_) => onChanged(),
          ),
        if (unit == 'min' || unit == 'hr' || unit == 'sec')
          Padding(
            padding: const EdgeInsets.only(top: 14),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(Icons.timer_outlined, size: 18, color: t.colorScheme.onSurfaceVariant),
                const SizedBox(width: 8),
                Expanded(
                  child: Text('Focus sessions linked to this habit add their time to it.',
                      style: t.textTheme.bodySmall?.copyWith(color: t.colorScheme.onSurfaceVariant)),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

/// One category or none. Tapping the chosen one takes it off again.
class CategorySection extends StatelessWidget {
  const CategorySection({super.key, required this.form, required this.known, required this.onChanged});

  final HabitForm form;

  /// The user's categories, to offer their own ones again.
  final List<HabitCategory> known;
  final VoidCallback onChanged;

  @override
  Widget build(BuildContext context) {
    final names = {for (final p in categoryPresets) p.$1};
    final all = [
      ...categoryPresets,
      for (final c in known)
        if (names.add(c.name)) (c.name, c.icon),
      if (form.category != null && names.add(form.category!.$1)) form.category!,
    ];
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (final c in all)
          ChoiceBox(
            pill: true,
            label: c.$1,
            icon: categoryIcon(c.$2),
            selected: form.category?.$1 == c.$1,
            onTap: () {
              form.category = form.category?.$1 == c.$1 ? null : c;
              onChanged();
            },
          ),
        ChoiceBox(
          pill: true,
          label: 'Custom',
          icon: Icons.add,
          selected: false,
          onTap: () async {
            final text = await askText(context, title: 'Your own category', hint: 'e.g. Family', maxLength: 16);
            if (text == null) return;
            final same = all.where((c) => c.$1.toLowerCase() == text.toLowerCase());
            form.category = same.isEmpty ? (text, 'custom') : same.first;
            onChanged();
          },
        ),
      ],
    );
  }
}

/// Hours and minutes to turn, with AM and PM where the phone uses them.
class TimeWheel extends StatelessWidget {
  const TimeWheel({super.key, required this.minutes, required this.onChanged});

  final int minutes;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    return Container(
      height: 190,
      decoration: BoxDecoration(
        color: t.colorScheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: t.colorScheme.outlineVariant),
      ),
      child: MediaQuery.withClampedTextScaling(
        maxScaleFactor: 1.2,
        child: CupertinoTheme(
          data: CupertinoThemeData(
            brightness: t.brightness,
            primaryColor: t.colorScheme.primary,
            textTheme: CupertinoTextThemeData(
              dateTimePickerTextStyle: TextStyle(
                fontSize: 22,
                fontWeight: FontWeight.w600,
                color: t.colorScheme.onSurface,
              ),
            ),
          ),
          child: CupertinoDatePicker(
            mode: CupertinoDatePickerMode.time,
            initialDateTime: DateTime(2000, 1, 1, minutes ~/ 60, minutes % 60),
            // Five-minute steps, unless the saved time doesn't fit them.
            minuteInterval: minutes % 5 == 0 ? 5 : 1,
            use24hFormat: MediaQuery.alwaysUse24HourFormatOf(context),
            onDateTimeChanged: (d) => onChanged(d.hour * 60 + d.minute),
          ),
        ),
      ),
    );
  }
}

/// A short text in a dialog. Null when cancelled or left empty.
Future<String?> askText(
  BuildContext context, {
  required String title,
  required String hint,
  required int maxLength,
  String initial = '',
  String? action,
}) async {
  final text = await showDialog<String>(
    context: context,
    builder: (_) => _TextDialog(title: title, hint: hint, maxLength: maxLength, initial: initial, action: action),
  );
  final trimmed = text?.trim() ?? '';
  return trimmed.isEmpty ? null : trimmed;
}

class _TextDialog extends StatefulWidget {
  const _TextDialog({
    required this.title,
    required this.hint,
    required this.maxLength,
    required this.initial,
    required this.action,
  });

  final String title;
  final String hint;
  final int maxLength;
  final String initial;
  final String? action;

  @override
  State<_TextDialog> createState() => _TextDialogState();
}

class _TextDialogState extends State<_TextDialog> {
  late final _text = TextEditingController(text: widget.initial);

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: Text(widget.title),
        content: TextField(
          controller: _text,
          autofocus: true,
          maxLength: widget.maxLength,
          decoration: InputDecoration(hintText: widget.hint),
          onSubmitted: (v) => Navigator.pop(context, v),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(context, _text.text), child: Text(widget.action ?? 'Use')),
        ],
      );
}
