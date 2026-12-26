import 'package:dynamic_color/dynamic_color.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../data/app_state.dart';
import '../ui/common.dart';
import '../ui/palettes.dart';
import '../ui/theme.dart';

String themeModeName(ThemeMode m) => switch (m) {
      ThemeMode.system => 'System',
      ThemeMode.light => 'Light',
      ThemeMode.dark => 'Dark',
    };

/// Mode, colours and pure black. Every choice shows at once, on this page too.
class ThemeScreen extends StatelessWidget {
  const ThemeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final t = Theme.of(context);
    final b = t.brightness;
    return Scaffold(
      appBar: AppBar(title: const Text('Theme')),
      body: ListView(
        padding: EdgeInsets.only(bottom: MediaQuery.paddingOf(context).bottom + 24),
        children: [
          const SectionHeader('Mode'),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
            child: SegmentedButton<ThemeMode>(
              showSelectedIcon: false,
              segments: [
                for (final m in ThemeMode.values)
                  ButtonSegment(
                    value: m,
                    label: FittedBox(fit: BoxFit.scaleDown, child: Text(themeModeName(m))),
                  ),
              ],
              selected: {state.themeMode},
              onSelectionChanged: (s) => state.setThemeMode(s.first),
            ),
          ),
          const SectionHeader('Colours'),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
            child: DynamicColorBuilder(
              builder: (light, dark) => LayoutBuilder(builder: (context, c) {
                const gap = 12.0;
                final columns = (c.maxWidth / 170).floor().clamp(2, 4);
                final width = (c.maxWidth - gap * (columns - 1)) / columns;
                Widget tile(String id, ColorScheme scheme) => SizedBox(
                      width: width,
                      child: _PaletteTile(
                        name: paletteName(id),
                        scheme: scheme,
                        selected: state.paletteId == id,
                        onTap: () => state.setPalette(id),
                      ),
                    );
                return Wrap(
                  spacing: gap,
                  runSpacing: gap,
                  children: [
                    for (final p in appPalettes) tile(p.id, p.scheme(b, pureBlack: state.pureBlack)),
                    tile(
                      wallpaperPaletteId,
                      wallpaperScheme(
                        b,
                        lightSeed: light?.primary,
                        darkSeed: dark?.primary,
                        pureBlack: state.pureBlack,
                      ),
                    ),
                  ],
                );
              }),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
            child: Text(
              'Wallpaper takes its colours from your home screen on Android 12 and newer. '
              'Your habits keep their own colours in every theme.',
              style: t.textTheme.bodySmall?.copyWith(color: t.colorScheme.onSurfaceVariant),
            ),
          ),
          SwitchListTile(
            secondary: const Icon(Icons.contrast),
            title: const Text('Pure black background'),
            subtitle: Text(state.themeMode == ThemeMode.light
                ? 'Only in dark mode'
                : 'In dark mode. Can save battery on OLED screens'),
            value: state.pureBlack,
            onChanged: state.themeMode == ThemeMode.light ? null : state.setPureBlack,
          ),
        ],
      ),
    );
  }
}

/// A small picture of the app in this palette, with its name below.
class _PaletteTile extends StatelessWidget {
  const _PaletteTile({
    required this.name,
    required this.scheme,
    required this.selected,
    required this.onTap,
  });

  final String name;
  final ColorScheme scheme;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final shape = BorderRadius.circular(18);
    final dark = scheme.brightness == Brightness.dark;
    Widget row(int habit, {required bool done}) {
      final color = displayColor(habit, scheme.brightness);
      return Container(
        height: 20,
        margin: const EdgeInsets.only(bottom: 5),
        padding: const EdgeInsets.symmetric(horizontal: 6),
        decoration: BoxDecoration(color: scheme.surfaceContainerLow, borderRadius: BorderRadius.circular(6)),
        child: Row(children: [
          Container(
            width: 10,
            height: 10,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: done ? color : null,
              border: Border.all(color: color, width: 1.5),
            ),
          ),
          const SizedBox(width: 6),
          Expanded(
            child: Container(
              height: 4,
              decoration: BoxDecoration(
                color: scheme.onSurface.withValues(alpha: dark ? 0.55 : 0.45),
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),
          const SizedBox(width: 16),
        ]),
      );
    }

    return Semantics(
      container: true,
      button: true,
      selected: selected,
      label: '$name theme',
      onTap: onTap,
      excludeSemantics: true,
      child: Material(
        color: t.colorScheme.surfaceContainerLow,
        shape: RoundedRectangleBorder(
          borderRadius: shape,
          side: BorderSide(
            color: selected ? t.colorScheme.primary : t.colorScheme.outlineVariant,
            width: selected ? 2 : 1,
          ),
        ),
        child: InkWell(
          borderRadius: shape,
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Container(
                  padding: const EdgeInsets.fromLTRB(8, 8, 8, 7),
                  decoration: BoxDecoration(color: scheme.surface, borderRadius: BorderRadius.circular(12)),
                  child: Column(
                    children: [
                      row(0xFF1E88E5, done: true),
                      row(0xFFFB8C00, done: false),
                      const SizedBox(height: 2),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Container(
                            width: 44,
                            height: 14,
                            padding: const EdgeInsets.all(2),
                            alignment: Alignment.centerLeft,
                            decoration: BoxDecoration(
                              color: scheme.surfaceContainerHigh,
                              borderRadius: BorderRadius.circular(7),
                            ),
                            child: Container(
                              width: 20,
                              decoration: BoxDecoration(
                                color: scheme.primary,
                                borderRadius: BorderRadius.circular(5),
                              ),
                            ),
                          ),
                          const SizedBox(width: 5),
                          Container(
                            width: 14,
                            height: 14,
                            decoration: BoxDecoration(
                              color: scheme.primary,
                              borderRadius: BorderRadius.circular(4),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: Text(name, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13.5)),
                    ),
                    if (selected) Icon(Icons.check_circle, size: 18, color: t.colorScheme.primary),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
