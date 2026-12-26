import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:habit_builder/ui/palettes.dart';

void main() {
  test('text is readable in every palette', () {
    final weak = <String>[];
    for (final p in appPalettes) {
      for (final b in Brightness.values) {
        for (final black in [false, true]) {
          final s = p.scheme(b, pureBlack: black);
          final pairs = {
            for (final (name, bg) in [
              ('page', s.surface),
              ('card', s.surfaceContainerLow),
              ('dialog', s.surfaceContainerHigh),
            ]) ...{
              'text on $name': (s.onSurface, bg),
              'muted text on $name': (s.onSurfaceVariant, bg),
              'accent on $name': (s.primary, bg),
              'error on $name': (s.error, bg),
              'break colour on $name': (s.tertiary, bg),
            },
            'text on chip': (s.onSurface, s.surfaceContainerHighest),
            'muted text on chip': (s.onSurfaceVariant, s.surfaceContainerHighest),
            'muted text on tint': (s.onSurfaceVariant, s.primaryContainer),
            'button': (s.onPrimary, s.primary),
            'tint': (s.onPrimaryContainer, s.primaryContainer),
            'second tint': (s.onSecondaryContainer, s.secondaryContainer),
            'break tint': (s.onTertiaryContainer, s.tertiaryContainer),
            'error button': (s.onError, s.error),
            'error tint': (s.onErrorContainer, s.errorContainer),
            'message': (s.onInverseSurface, s.inverseSurface),
            'message action': (s.inversePrimary, s.inverseSurface),
          };
          pairs.forEach((name, c) {
            final v = contrast(c.$1, c.$2);
            if (v < 4.5) weak.add('${p.id} ${b.name}: $name ${v.toStringAsFixed(2)}');
          });
          // Rings and bars have no text: 3 is enough.
          final ring = contrast(p.fill(b), s.surfaceContainerLow);
          if (ring < 3) weak.add('${p.id} ${b.name}: ring ${ring.toStringAsFixed(2)}');
        }
      }
    }
    expect(weak, isEmpty);
  });

  test('survived and relapsed are readable in every palette, and the same in widgets', () {
    final weak = <String>[];
    for (final (name, color) in [('survived', survivedColor), ('relapsed', relapsedColor)]) {
      for (final b in Brightness.values) {
        for (final p in appPalettes) {
          final v = contrast(color(b), p.scheme(b, pureBlack: false).surfaceContainerLow);
          if (v < 4.5) weak.add('$name ${b.name} on ${p.id} ${v.toStringAsFixed(2)}');
        }
        if (contrast(onHabitColor(color(b)), color(b)) < 4.5) weak.add('$name ${b.name} button');
        final dir = b == Brightness.dark ? 'values-night' : 'values';
        final xml = File('android/app/src/main/res/$dir/widget_colors.xml').readAsStringSync();
        final hex = RegExp('name="widget_$name">#(\\w{6})<').firstMatch(xml)![1]!;
        expect(Color(0xFF000000 | int.parse(hex, radix: 16)), color(b), reason: '$name $dir');
      }
    }
    expect(weak, isEmpty);
  });

  test('habit colours and their check marks stay visible', () {
    final weak = <String>[];
    // Colours sold before 1.2.0 keep their light-mode look, pale yellow included.
    const oldAndPale = {0xFFFB8C00, 0xFFFDD835};
    for (final c in habitColors) {
      final hex = c.toRadixString(16);
      final dark = displayColor(c, Brightness.dark), light = displayColor(c, Brightness.light);
      if (contrast(dark, const Color(0xFF161616)) < 4.5) weak.add('$hex dark');
      if (!oldAndPale.contains(c) && contrast(light, const Color(0xFFF8F8FA)) < 3) weak.add('$hex light');
      for (final shown in [dark, light]) {
        if (contrast(onHabitColor(shown), shown) < 3) weak.add('$hex check');
      }
    }
    expect(weak, isEmpty);
  });

  test('palette ids are unique and the default exists', () {
    expect(appPalettes.map((p) => p.id).toSet(), hasLength(appPalettes.length));
    expect(paletteById(defaultPaletteId)?.name, 'Green & Black');
    expect(paletteById(wallpaperPaletteId), isNull);
    expect(paletteName('from-a-newer-version'), 'Wallpaper');
  });
}
