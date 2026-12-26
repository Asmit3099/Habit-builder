import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter/material.dart';
import 'package:intl/intl.dart' hide TextDirection;
import 'package:provider/provider.dart';

import '../data/app_state.dart';
import '../logic/streaks.dart';
import '../logic/units.dart';
import '../models/models.dart';
import '../utils/dates.dart';
import 'common.dart';
import 'habit_controls.dart' show doneColor, openColor, relapsedRed;

/// Both grids draw everything with one painter each: a page of habits has
/// thousands of days, and a widget for every day would make scrolling stutter.

TextPainter _text(String s, TextStyle style, TextScaler scaler) => TextPainter(
      text: TextSpan(text: s, style: style),
      textDirection: TextDirection.ltr,
      textScaler: scaler,
      maxLines: 1,
    )..layout();

/// Weekdays down, weeks across, this week on the right. As many weeks as fit.
/// Done is filled, a rest day has a dot, a relapse a cross and today an outline.
class HeatGrid extends StatelessWidget {
  const HeatGrid({super.key, required this.habit});

  final Habit habit;

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final t = Theme.of(context);
    final scaler = MediaQuery.textScalerOf(context);
    return LayoutBuilder(builder: (context, c) {
      const gap = 3.0;
      final labels = scaler.scale(18);
      final weeks = ((c.maxWidth - labels + gap) / (14 + gap)).floor().clamp(4, 53);
      final cell = (c.maxWidth - labels + gap) / weeks - gap;
      final today = dateOnly(DateTime.now());
      final first = addDays(weekStartOf(today, state.weekStartDay), -7 * (weeks - 1));
      final log = state.logFor(habit);
      final days = [
        for (var i = 0; i < weeks * 7; i++) dayStatus(habit, log, addDays(first, i), today, state.weekStartDay),
      ];
      final top = scaler.scale(18);
      final done = days.where((s) => s == DayStatus.done).length;
      return Semantics(
        label: '$done ${done == 1 ? 'day' : 'days'} in the last $weeks weeks',
        child: CustomPaint(
          size: Size(c.maxWidth, top + 7 * (cell + gap) - gap),
          painter: _HeatPainter(
            days: days,
            first: first,
            todayIndex: today.difference(first).inHours ~/ 24,
            weekStartDay: state.weekStartDay,
            cell: cell,
            gap: gap,
            left: labels,
            top: top,
            color: openColor(context, habit),
            done: doneColor(context, habit),
            relapsed: relapsedRed(context),
            label: TextStyle(fontFamily: t.textTheme.bodySmall?.fontFamily, fontSize: 11, color: t.colorScheme.onSurfaceVariant),
            scaler: scaler,
          ),
        ),
      );
    });
  }
}

class _HeatPainter extends CustomPainter {
  const _HeatPainter({
    required this.days,
    required this.first,
    required this.todayIndex,
    required this.weekStartDay,
    required this.cell,
    required this.gap,
    required this.left,
    required this.top,
    required this.color,
    required this.done,
    required this.relapsed,
    required this.label,
    required this.scaler,
  });

  final List<DayStatus> days;
  final DateTime first;
  final int todayIndex;
  final int weekStartDay;
  final double cell;
  final double gap;
  final double left;
  final double top;
  final Color color;
  final Color done;
  final Color relapsed;
  final TextStyle label;
  final TextScaler scaler;

  @override
  void paint(Canvas canvas, Size size) {
    final step = cell + gap;
    final order = orderedWeekdays(weekStartDay);
    for (final row in const [0, 2, 4]) {
      final p = _text(weekdayLetter[order[row] - 1], label, scaler);
      p.paint(canvas, Offset(0, top + row * step + (cell - p.height) / 2));
    }
    // A month's name stands over its first full week, if there is room.
    var free = left;
    for (var w = 0; w < days.length ~/ 7; w++) {
      final start = addDays(first, w * 7);
      if (start.day > 7) continue;
      final p = _text(DateFormat.MMM().format(start), label, scaler);
      final x = left + w * step;
      if (x < free || x + p.width > size.width) continue;
      p.paint(canvas, Offset(x, 0));
      free = x + p.width + 6;
    }

    final fill = Paint();
    final mark = Paint()
      ..strokeWidth = 1.8
      ..strokeCap = StrokeCap.round;
    for (var i = 0; i < days.length; i++) {
      final s = days[i];
      if (s == DayStatus.future) continue;
      final rect = Offset(left + (i ~/ 7) * step, top + (i % 7) * step) & Size.square(cell);
      final box = RRect.fromRectAndRadius(rect, Radius.circular(cell * 0.26));
      final strength = switch (s) {
        DayStatus.done => 1.0,
        DayStatus.partly => 0.5,
        DayStatus.missed || DayStatus.pending => 0.18,
        _ => 0.08,
      };
      // See-through, because a finished habit has a tinted card.
      fill.color = switch (s) {
        DayStatus.done => done,
        DayStatus.slip => relapsed,
        _ => color.withValues(alpha: strength),
      };
      canvas.drawRRect(box, fill);
      if (s == DayStatus.rest) {
        canvas.drawCircle(rect.center, cell * 0.16, mark..color = color);
      } else if (s == DayStatus.slip) {
        final r = rect.deflate(cell * 0.3);
        mark.color = onHabitColor(relapsed);
        canvas
          ..drawLine(r.topLeft, r.bottomRight, mark)
          ..drawLine(r.topRight, r.bottomLeft, mark);
      }
      if (i == todayIndex && s != DayStatus.done && s != DayStatus.slip) {
        canvas.drawRRect(
          box.deflate(0.8),
          Paint()
            ..color = color
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.6,
        );
      }
    }
  }

  @override
  bool shouldRepaint(_HeatPainter old) =>
      old.first != first ||
      old.todayIndex != todayIndex ||
      old.cell != cell ||
      old.left != left ||
      old.color != color ||
      old.done != done ||
      old.relapsed != relapsed ||
      old.label != label ||
      old.weekStartDay != weekStartDay ||
      !listEquals(old.days, days);
}

/// Amounts per day with a total per week, this week on the right.
class AmountTable extends StatelessWidget {
  const AmountTable({super.key, required this.habit});

  final Habit habit;

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final t = Theme.of(context);
    final scaler = MediaQuery.textScalerOf(context);
    return LayoutBuilder(builder: (context, c) {
      const gap = 4.0;
      final labels = scaler.scale(34);
      final weeks = ((c.maxWidth - labels + gap) / (scaler.scale(42) + gap)).floor().clamp(2, 12);
      final cell = Size((c.maxWidth - labels + gap) / weeks - gap, scaler.scale(16) + 10);
      final today = dateOnly(DateTime.now());
      final first = addDays(weekStartOf(today, state.weekStartDay), -7 * (weeks - 1));
      final log = state.logFor(habit);
      final days = [for (var i = 0; i < weeks * 7; i++) addDays(first, i)];
      final totals = [for (var w = 0; w < weeks; w++) state.weekAmountFor(habit, days[w * 7])];
      final top = scaler.scale(14) + 6;
      String spoken(int w) => '${w == weeks - 1 ? 'This week' : 'Week of ${DateFormat('d MMMM').format(days[w * 7])}'}: '
          '${formatAmount(totals[w], habit.unit)}';
      return Semantics(
        label: [for (var w = weeks - 1; w >= 0; w--) spoken(w)].join('. '),
        child: CustomPaint(
          size: Size(c.maxWidth, top + 8 * (cell.height + gap) + 2),
          painter: _AmountPainter(
            heads: [for (var w = 0; w < weeks; w++) DateFormat('d MMM').format(days[w * 7])],
            rows: [for (final wd in orderedWeekdays(state.weekStartDay)) weekdayShort[wd - 1]],
            days: [for (final d in days) dayStatus(habit, log, d, today, state.weekStartDay)],
            amounts: [for (final d in days) log.amounts[dateKey(d)] ?? 0],
            totals: totals,
            goal: habit.hasWeeklyAmount ? habit.target : null,
            todayIndex: days.indexOf(today),
            cell: cell,
            gap: gap,
            left: labels,
            top: top,
            color: habitColor(context, habit.color),
            text: TextStyle(fontFamily: t.textTheme.bodySmall?.fontFamily, fontSize: 12, color: t.colorScheme.onSurface),
            dim: t.colorScheme.onSurfaceVariant,
            scaler: scaler,
          ),
        ),
      );
    });
  }
}

class _AmountPainter extends CustomPainter {
  const _AmountPainter({
    required this.heads,
    required this.rows,
    required this.days,
    required this.amounts,
    required this.totals,
    required this.goal,
    required this.todayIndex,
    required this.cell,
    required this.gap,
    required this.left,
    required this.top,
    required this.color,
    required this.text,
    required this.dim,
    required this.scaler,
  });

  final List<String> heads;
  final List<String> rows;
  final List<DayStatus> days;
  final List<double> amounts;
  final List<double> totals;

  /// Weekly goal: a week that reaches it has a filled total.
  final double? goal;
  final int todayIndex;
  final Size cell;
  final double gap;
  final double left;
  final double top;
  final Color color;
  final TextStyle text;
  final Color dim;
  final TextScaler scaler;

  @override
  void paint(Canvas canvas, Size size) {
    final dx = cell.width + gap, dy = cell.height + gap;
    final small = text.copyWith(fontSize: 11, color: dim);

    void centred(String s, TextStyle style, Rect r) {
      final p = _text(s, style, scaler);
      final fit = p.width > r.width - 4 ? (r.width - 4) / p.width : 1.0;
      canvas
        ..save()
        ..translate(r.center.dx - p.width * fit / 2, r.center.dy - p.height * fit / 2)
        ..scale(fit);
      p.paint(canvas, Offset.zero);
      canvas.restore();
    }

    Rect at(int row, int column) =>
        Offset(left + column * dx, top + row * dy + (row == 7 ? 2 : 0)) & cell;
    void box(Rect r, double strength) => canvas.drawRRect(
          RRect.fromRectAndRadius(r, const Radius.circular(7)),
          Paint()..color = color.withValues(alpha: strength),
        );

    for (var w = 0; w < heads.length; w++) {
      final now = w == heads.length - 1;
      centred(heads[w], now ? small.copyWith(color: text.color, fontWeight: FontWeight.w700) : small,
          Rect.fromLTWH(left + w * dx, 0, cell.width, top - 6));
    }
    for (var row = 0; row < 8; row++) {
      final p = _text(row == 7 ? 'Total' : rows[row],
          row == 7 ? small.copyWith(color: text.color, fontWeight: FontWeight.w700) : small, scaler);
      p.paint(canvas, Offset(0, at(row, 0).center.dy - p.height / 2));
    }

    for (var i = 0; i < days.length; i++) {
      final s = days[i];
      if (s == DayStatus.future) continue;
      final r = at(i % 7, i ~/ 7);
      final done = s == DayStatus.done;
      box(r, switch (s) {
        DayStatus.done => 1,
        DayStatus.partly => 0.3,
        DayStatus.missed || DayStatus.pending => 0.12,
        _ => 0.06,
      });
      if (amounts[i] > 0) {
        centred(
          compactAmount(amounts[i]),
          text.copyWith(fontWeight: FontWeight.w700, color: done ? onHabitColor(color) : null),
          r,
        );
      } else if (s == DayStatus.rest) {
        canvas.drawCircle(r.center, 2.5, Paint()..color = color);
      }
      if (i == todayIndex && !done) {
        canvas.drawRRect(
          RRect.fromRectAndRadius(r.deflate(0.8), const Radius.circular(6.2)),
          Paint()
            ..color = color
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.6,
        );
      }
    }
    for (var w = 0; w < totals.length; w++) {
      final r = at(7, w);
      final met = goal != null && totals[w] >= goal! - 1e-6;
      if (met) box(r, 1);
      centred(
        totals[w] == 0 ? '–' : compactAmount(totals[w]),
        text.copyWith(fontWeight: FontWeight.w800, color: met ? onHabitColor(color) : color),
        r,
      );
    }
  }

  @override
  bool shouldRepaint(_AmountPainter old) =>
      old.goal != goal ||
      old.todayIndex != todayIndex ||
      old.cell != cell ||
      old.left != left ||
      old.color != color ||
      old.text != text ||
      !listEquals(old.heads, heads) ||
      !listEquals(old.rows, rows) ||
      !listEquals(old.days, days) ||
      !listEquals(old.amounts, amounts) ||
      !listEquals(old.totals, totals);
}
