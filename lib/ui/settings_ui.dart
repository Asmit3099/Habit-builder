import 'package:flutter/material.dart';

import 'common.dart';

/// Rows that belong together, on one card under a heading.
class SettingsGroup extends StatelessWidget {
  const SettingsGroup({super.key, this.title, required this.children});

  final String? title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final line = Theme.of(context).colorScheme.outlineVariant.withValues(alpha: 0.5);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (title != null) SectionHeader(title!) else const SizedBox(height: 12),
        Card(
          margin: const EdgeInsets.fromLTRB(12, 6, 12, 0),
          clipBehavior: Clip.antiAlias,
          child: Column(
            children: [
              for (final (i, child) in children.indexed) ...[
                if (i > 0) Divider(height: 1, indent: 52, color: line),
                child,
              ],
            ],
          ),
        ),
      ],
    );
  }
}

/// Icon, name, what is chosen now, and an arrow. The value moves below the
/// name when both don't fit on one line.
class SettingRow extends StatelessWidget {
  const SettingRow({
    super.key,
    required this.icon,
    required this.label,
    this.value,
    this.onTap,
    this.color,
    this.trailing = const Icon(Icons.chevron_right, size: 20),
  });

  final IconData icon;
  final String label;
  final String? value;
  final VoidCallback? onTap;

  /// Of the icon. The accent colour when null.
  final Color? color;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final grey = t.colorScheme.onSurfaceVariant;
    return MergeSemantics(
      child: Semantics(
        button: onTap != null,
        child: InkWell(
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 54),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 12, 8),
              child: Row(
                children: [
                  Icon(icon, size: 22, color: color ?? t.colorScheme.primary),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Wrap(
                      alignment: WrapAlignment.spaceBetween,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      spacing: 12,
                      children: [
                        Text(label, style: t.textTheme.bodyLarge),
                        if (value != null) Text(value!, style: t.textTheme.bodyMedium?.copyWith(color: grey)),
                      ],
                    ),
                  ),
                  if (trailing != null) ...[
                    const SizedBox(width: 6),
                    IconTheme.merge(data: IconThemeData(color: grey), child: trailing!),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class SettingSwitch extends StatelessWidget {
  const SettingSwitch({
    super.key,
    required this.icon,
    required this.label,
    required this.value,
    required this.onChanged,
    this.note,
  });

  final IconData icon;
  final String label;
  final String? note;
  final bool value;
  final ValueChanged<bool>? onChanged;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    return SwitchListTile(
      contentPadding: const EdgeInsets.fromLTRB(16, 0, 12, 0),
      horizontalTitleGap: 14,
      secondary: Icon(icon, size: 22, color: t.colorScheme.primary),
      title: Text(label, style: t.textTheme.bodyLarge),
      subtitle: note == null ? null : Text(note!),
      value: value,
      onChanged: onChanged,
    );
  }
}

/// A line of explanation under a group.
class SettingsNote extends StatelessWidget {
  const SettingsNote(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 10, 24, 0),
      child: Text(text, style: t.textTheme.bodySmall?.copyWith(color: t.colorScheme.onSurfaceVariant)),
    );
  }
}

/// Space at the end of a settings page, clear of the system buttons.
EdgeInsets settingsPadding(BuildContext context) =>
    EdgeInsets.only(bottom: MediaQuery.paddingOf(context).bottom + 24);

/// A sheet with a title and [children], for a choice that needs no page.
Future<T?> showSettingsSheet<T>(
  BuildContext context, {
  required String title,
  required WidgetBuilder builder,
}) =>
    showModalBottomSheet<T>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (ctx) => SingleChildScrollView(
        padding: EdgeInsets.only(bottom: MediaQuery.paddingOf(ctx).bottom + 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 0, 24, 8),
              child: Semantics(
                header: true,
                child: Text(title,
                    style: Theme.of(ctx).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w700)),
              ),
            ),
            builder(ctx),
          ],
        ),
      ),
    );

/// One of several, in a sheet that closes with the choice. Null when it is
/// closed without one.
Future<T?> showChoices<T>(
  BuildContext context, {
  required String title,
  required List<(T, String)> options,
  required T selected,
  String? note,
}) =>
    showSettingsSheet<T>(
      context,
      title: title,
      builder: (ctx) {
        final scheme = Theme.of(ctx).colorScheme;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final (value, name) in options)
              Semantics(
                inMutuallyExclusiveGroup: true,
                child: ListTile(
                  contentPadding: const EdgeInsets.symmetric(horizontal: 24),
                  selected: value == selected,
                  title: Text(name),
                  trailing: value == selected ? Icon(Icons.check_rounded, color: scheme.primary) : null,
                  onTap: () => Navigator.pop(ctx, value),
                ),
              ),
            if (note != null) SettingsNote(note),
          ],
        );
      },
    );
