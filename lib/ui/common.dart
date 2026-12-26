import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../utils/dates.dart';
import 'celebration.dart';
import 'palettes.dart';

export 'palettes.dart' show habitColors, onHabitColor;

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

/// A stored habit colour, adjusted to stay clear on the current theme.
Color habitColor(BuildContext context, int stored) => displayColor(stored, Theme.of(context).brightness);

/// Card behind a habit: an outline in its own colour, tinted once it's done.
BoxDecoration habitCard(BuildContext context, Color color, {required bool done}) {
  final card = Theme.of(context).colorScheme.surfaceContainerLow;
  return BoxDecoration(
    color: done ? Color.alphaBlend(color.withValues(alpha: 0.14), card) : card,
    borderRadius: BorderRadius.circular(18),
    border: Border.all(color: color.withValues(alpha: done ? 0.5 : 0.28)),
  );
}

/// Ring showing done/total. Animates when the value changes; the text inside
/// keeps it readable without colour.
class ProgressRing extends StatelessWidget {
  const ProgressRing({
    super.key,
    required this.done,
    required this.total,
    this.size = 96,
    this.stroke = 10,
    this.label = 'done',
    this.color,
  });

  final int done;
  final int total;
  final double size;
  final double stroke;
  final String label;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final value = total == 0 ? 0.0 : done / total;
    final complete = total > 0 && done == total;
    final ring = color ?? AppColors.of(context).fill;
    return Semantics(
      label: '$done of $total $label',
      child: SizedBox(
        width: size,
        height: size,
        child: TweenAnimationBuilder<double>(
          tween: Tween(end: value),
          duration: const Duration(milliseconds: 650),
          curve: Curves.easeOutCubic,
          builder: (context, v, _) => CustomPaint(
            painter: _RingPainter(
              value: v,
              track: scheme.surfaceContainerHighest,
              color: ring,
              stroke: stroke,
            ),
            child: Center(
              child: ExcludeSemantics(
                child: FittedBox(
                  child: Padding(
                    padding: EdgeInsets.all(stroke + 4),
                    child: AnimatedSwitcher(
                      duration: const Duration(milliseconds: 300),
                      transitionBuilder: (c, a) => ScaleTransition(scale: a, child: c),
                      child: complete
                          ? Icon(Icons.check_rounded,
                              key: const ValueKey('done'), size: size * 0.4, color: ring)
                          : Column(
                              key: ValueKey('$done/$total'),
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text('$done/$total',
                                    style: Theme.of(context)
                                        .textTheme
                                        .titleLarge
                                        ?.copyWith(fontWeight: FontWeight.bold)),
                                Text(label, style: Theme.of(context).textTheme.labelSmall),
                              ],
                            ),
                    ),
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

/// Round 48dp tick button. Ticking plays a bounce, an expanding burst ring
/// and a haptic; the check mark means "done" is never shown by colour alone.
class TickButton extends StatefulWidget {
  const TickButton({
    super.key,
    required this.done,
    required this.onTap,
    required this.label,
    this.color,
    this.enabled = true,
  });

  final bool done;
  final VoidCallback onTap;
  final String label;
  final Color? color;
  final bool enabled;

  @override
  State<TickButton> createState() => _TickButtonState();
}

class _TickButtonState extends State<TickButton> with SingleTickerProviderStateMixin {
  late final AnimationController _c =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 520));

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  void _tap() {
    final willBeDone = !widget.done;
    Haptics.tick(willBeDone);
    if (willBeDone && !MediaQuery.of(context).disableAnimations) _c.forward(from: 0);
    widget.onTap();
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.enabled
        ? (widget.color ?? Theme.of(context).colorScheme.primary)
        : Theme.of(context).disabledColor;
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Semantics(
      button: true,
      checked: widget.done,
      enabled: widget.enabled,
      label: widget.label,
      excludeSemantics: true,
      child: InkResponse(
        onTap: widget.enabled ? _tap : null,
        radius: 26,
        child: SizedBox(
          width: 48,
          height: 48,
          child: AnimatedBuilder(
            animation: _c,
            builder: (context, child) {
              final v = _c.value;
              // Squash, then overshoot back to full size.
              final double scale;
              if (v == 0) {
                scale = 1.0;
              } else if (v < 0.25) {
                scale = 1 - 0.25 * (v / 0.25);
              } else {
                scale = 0.75 + 0.25 * Curves.elasticOut.transform(((v - 0.25) / 0.75).clamp(0.0, 1.0));
              }
              return Stack(
                alignment: Alignment.center,
                children: [
                  if (v > 0 && v < 1)
                    Container(
                      width: 30 + 26 * v,
                      height: 30 + 26 * v,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: c.withValues(alpha: (1 - v) * 0.7),
                          width: 3 * (1 - v) + 0.5,
                        ),
                      ),
                    ),
                  Transform.scale(scale: scale, child: child),
                ],
              );
            },
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 180),
              curve: Curves.easeOut,
              width: 30,
              height: 30,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: widget.done ? c : Colors.transparent,
                border: Border.all(color: c, width: 2.2),
                boxShadow: [
                  BoxShadow(color: c.withValues(alpha: widget.done && dark ? 0.4 : 0), blurRadius: 10),
                ],
              ),
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 180),
                transitionBuilder: (child, a) => ScaleTransition(scale: a, child: child),
                child: widget.done
                    ? Icon(Icons.check_rounded, key: const ValueKey(1), size: 20, color: onHabitColor(c))
                    : const SizedBox(key: ValueKey(0)),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Last 7 days as small dots (today last). Done = filled with a check,
/// missed = hollow, not scheduled or still open = faint outline.
class WeekDots extends StatelessWidget {
  const WeekDots({super.key, required this.statuses, required this.color});

  /// Oldest first; true = done, false = missed, null = not scheduled/open.
  final List<bool?> statuses;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final done = statuses.where((s) => s == true).length;
    return Semantics(
      label: '$done of the last ${statuses.length} days done',
      excludeSemantics: true,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final s in statuses)
            Container(
              margin: const EdgeInsets.only(right: 4),
              width: 14,
              height: 14,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: s == true ? color : null,
                border: s == null
                    ? Border.all(color: scheme.outline.withValues(alpha: 0.6), width: 1)
                    : Border.all(color: color.withValues(alpha: s == true ? 1 : 0.45), width: 1.6),
              ),
              child: s == true ? Icon(Icons.check_rounded, size: 10, color: onHabitColor(color)) : null,
            ),
        ],
      ),
    );
  }
}

/// Small pill showing a streak with a flame.
class StreakChip extends StatelessWidget {
  const StreakChip({super.key, required this.count, required this.unit});

  final int count;
  final String unit;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final active = count > 0;
    final word = unit == 'wk' ? 'week' : 'day';
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: active ? const Color(0x26FF7043) : scheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.local_fire_department_rounded,
              size: 16, color: active ? const Color(0xFFF4511E) : scheme.onSurfaceVariant),
          const SizedBox(width: 2),
          Text(
            '$count$unit',
            semanticsLabel: '$count $word streak',
            style: Theme.of(context).textTheme.labelMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                  color: active ? (dark ? const Color(0xFFFFAB91) : const Color(0xFFD84315)) : scheme.onSurfaceVariant,
                ),
          ),
        ],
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
          Container(
            width: 4,
            height: 16,
            margin: const EdgeInsets.only(right: 8),
            decoration: BoxDecoration(
              color: Theme.of(context).colorScheme.primary,
              borderRadius: BorderRadius.circular(2),
            ),
          ),
          Expanded(
            child: Semantics(
              header: true,
              child: Text(
                title,
                style: Theme.of(context).textTheme.titleSmall?.copyWith(
                      color: Theme.of(context).colorScheme.onSurface,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 0.2,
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
          Container(
            width: 112,
            height: 112,
            decoration: BoxDecoration(color: t.colorScheme.primaryContainer, shape: BoxShape.circle),
            child: Icon(icon, size: 52, color: t.colorScheme.onPrimaryContainer),
          ),
          const SizedBox(height: 20),
          Text(title,
              style: t.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w700),
              textAlign: TextAlign.center),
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
