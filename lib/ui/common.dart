import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../utils/dates.dart';

/// Habit icons are stored by key so icon fonts stay tree-shaken.
const Map<String, IconData> habitIcons = {
  'check': Icons.check_circle_outline,
  'water': Icons.water_drop_outlined,
  'book': Icons.menu_book_outlined,
  'fitness': Icons.fitness_center,
  'run': Icons.directions_run,
  'meditate': Icons.self_improvement,
  'sleep': Icons.bedtime_outlined,
  'food': Icons.restaurant_outlined,
  'study': Icons.school_outlined,
  'code': Icons.code,
  'art': Icons.brush_outlined,
  'music': Icons.music_note_outlined,
  'money': Icons.savings_outlined,
  'nosmoke': Icons.smoke_free,
  'plant': Icons.local_florist_outlined,
  'heart': Icons.favorite_border,
  'sun': Icons.wb_sunny_outlined,
  'walk': Icons.directions_walk,
  'pill': Icons.medication_outlined,
  'phone': Icons.phonelink_erase,
  'journal': Icons.edit_note,
  'clean': Icons.cleaning_services_outlined,
  'pets': Icons.pets_outlined,
  'language': Icons.translate,
};

IconData habitIcon(String key) => habitIcons[key] ?? Icons.check_circle_outline;

const List<int> habitColors = [
  0xFF00897B, // teal
  0xFF43A047, // green
  0xFF1E88E5, // blue
  0xFF5E35B1, // deep purple
  0xFF8E24AA, // purple
  0xFFD81B60, // pink
  0xFFE53935, // red
  0xFFF4511E, // deep orange
  0xFFFB8C00, // orange
  0xFFFDD835, // yellow
  0xFF6D4C41, // brown
  0xFF546E7A, // blue grey
];

/// Ring showing done/total. Text inside keeps it readable without colour.
class ProgressRing extends StatelessWidget {
  const ProgressRing({
    super.key,
    required this.done,
    required this.total,
    this.size = 96,
    this.stroke = 10,
  });

  final int done;
  final int total;
  final double size;
  final double stroke;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final value = total == 0 ? 0.0 : done / total;
    return Semantics(
      label: '$done of $total done today',
      child: SizedBox(
        width: size,
        height: size,
        child: CustomPaint(
          painter: _RingPainter(
            value: value,
            track: scheme.surfaceContainerHighest,
            color: scheme.primary,
            stroke: stroke,
          ),
          child: Center(
            child: ExcludeSemantics(
              child: FittedBox(
                child: Padding(
                  padding: EdgeInsets.all(stroke + 4),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text('$done/$total',
                          style: Theme.of(context)
                              .textTheme
                              .titleLarge
                              ?.copyWith(fontWeight: FontWeight.bold)),
                      Text('done', style: Theme.of(context).textTheme.labelSmall),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _RingPainter extends CustomPainter {
  _RingPainter({required this.value, required this.track, required this.color, required this.stroke});

  final double value;
  final Color track;
  final Color color;
  final double stroke;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final r = rect.deflate(stroke / 2);
    final base = Paint()
      ..color = track
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke;
    canvas.drawArc(r, 0, math.pi * 2, false, base);
    if (value <= 0) return;
    final fg = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = stroke;
    canvas.drawArc(r, -math.pi / 2, math.pi * 2 * value, false, fg);
  }

  @override
  bool shouldRepaint(_RingPainter old) =>
      old.value != value || old.color != color || old.track != track;
}

/// Round 48dp tick button. Shows a check mark when done (not colour alone).
class TickButton extends StatelessWidget {
  const TickButton({
    super.key,
    required this.done,
    required this.onTap,
    required this.label,
    this.color,
  });

  final bool done;
  final VoidCallback onTap;
  final String label;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final c = color ?? Theme.of(context).colorScheme.primary;
    return Semantics(
      button: true,
      checked: done,
      label: label,
      child: InkResponse(
        onTap: onTap,
        radius: 26,
        child: SizedBox(
          width: 48,
          height: 48,
          child: Center(
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 120),
              width: 30,
              height: 30,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: done ? c : Colors.transparent,
                border: Border.all(color: c, width: 2.2),
              ),
              child: done ? const Icon(Icons.check, size: 20, color: Colors.white) : null,
            ),
          ),
        ),
      ),
    );
  }
}

class SectionHeader extends StatelessWidget {
  const SectionHeader(this.title, {super.key, this.trailing});

  final String title;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 20, 8, 4),
      child: Row(
        children: [
          Expanded(
            child: Semantics(
              header: true,
              child: Text(
                title,
                style: Theme.of(context).textTheme.titleSmall?.copyWith(
                      color: Theme.of(context).colorScheme.primary,
                      fontWeight: FontWeight.w600,
                    ),
              ),
            ),
          ),
          ?trailing,
        ],
      ),
    );
  }
}

class EmptyState extends StatelessWidget {
  const EmptyState({
    super.key,
    required this.icon,
    required this.title,
    required this.message,
    this.actions = const [],
  });

  final IconData icon;
  final String title;
  final String message;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 40),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 64, color: t.colorScheme.primary),
          const SizedBox(height: 16),
          Text(title, style: t.textTheme.titleLarge, textAlign: TextAlign.center),
          const SizedBox(height: 8),
          Text(message,
              style: t.textTheme.bodyMedium?.copyWith(color: t.colorScheme.onSurfaceVariant),
              textAlign: TextAlign.center),
          if (actions.isNotEmpty) ...[
            const SizedBox(height: 20),
            Wrap(spacing: 8, runSpacing: 8, alignment: WrapAlignment.center, children: actions),
          ],
        ],
      ),
    );
  }
}

/// Seven toggle chips, ordered from the user's week-start day.
class WeekdayPicker extends StatelessWidget {
  const WeekdayPicker({
    super.key,
    required this.mask,
    required this.weekStartDay,
    required this.onChanged,
  });

  final int mask;
  final int weekStartDay;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 6,
      runSpacing: 6,
      children: [
        for (final wd in orderedWeekdays(weekStartDay))
          FilterChip(
            label: Text(weekdayShort[wd - 1]),
            tooltip: weekdayLong[wd - 1],
            selected: hasWeekday(mask, wd),
            showCheckmark: false,
            onSelected: (_) => onChanged(toggleWeekday(mask, wd)),
          ),
      ],
    );
  }
}

Future<int?> pickTime(BuildContext context, int? initialMinutes) async {
  final init = initialMinutes ?? 8 * 60;
  final t = await showTimePicker(
    context: context,
    initialTime: TimeOfDay(hour: init ~/ 60, minute: init % 60),
  );
  return t == null ? null : t.hour * 60 + t.minute;
}

Future<bool> confirm(
  BuildContext context, {
  required String title,
  required String message,
  String action = 'Delete',
  bool destructive = true,
}) async {
  final r = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(title),
      content: Text(message),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
        FilledButton(
          style: destructive
              ? FilledButton.styleFrom(
                  backgroundColor: Theme.of(ctx).colorScheme.error,
                  foregroundColor: Theme.of(ctx).colorScheme.onError,
                )
              : null,
          onPressed: () => Navigator.pop(ctx, true),
          child: Text(action),
        ),
      ],
    ),
  );
  return r ?? false;
}

void showSnack(BuildContext context, String message) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(message)));
}
