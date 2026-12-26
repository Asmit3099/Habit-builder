import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:habit_builder/logic/units.dart';
import 'package:habit_builder/services/native_bridge.dart';
import 'package:habit_builder/ui/common.dart';
import 'package:habit_builder/ui/palettes.dart';

const _kotlin = 'android/app/src/main/kotlin/com/asmit/habit_builder/widget';

/// Home screen widgets are Kotlin. These tests fail when they drift from Dart.
void main() {
  test('widgets draw the same icons as the app', () {
    final source = File('$_kotlin/WidgetIcons.kt').readAsStringSync();
    final points = {
      for (final m in RegExp(r'"(\w+)" to 0x([0-9a-f]+)').allMatches(source))
        m[1]!: int.parse(m[2]!, radix: 16),
    };
    final expected = {
      for (final e in habitIcons.entries) e.key: e.value.codePoint,
      'task': Icons.task_alt.codePoint,
      'chore': Icons.cleaning_services_outlined.codePoint,
    };
    expect(points, expected);
  });

  test('widgets show bright habit colours like the app does', () {
    final source = File('$_kotlin/WidgetIcons.kt').readAsStringSync();
    final colors = {
      for (final m in RegExp(r'0x([0-9A-F]{8})\.toInt\(\) to 0x([0-9A-F]{8})\.toInt\(\)').allMatches(source))
        int.parse(m[1]!, radix: 16): int.parse(m[2]!, radix: 16),
    };
    expect(colors, shownInLight);
  });

  test('widgets know the same units as the app', () {
    final source = File('$_kotlin/WidgetLogic.kt').readAsStringSync();
    final units = [
      for (final m in RegExp(r'HabitUnit\("(\w+)", ([\d.]+)(?:, "(\w+)")?\)').allMatches(source))
        (m[1]!, double.parse(m[2]!), m[3]),
    ];
    expect(units, [for (final u in habitUnits) (u.id, u.step, u.one)]);
  });

  test('every widget exists on both sides and has a preview image', () {
    final source = File('$_kotlin/WidgetProviders.kt').readAsStringSync();
    final keys = [
      for (final m in RegExp(r'[A-Z]+\("(\w+)", \w+::class\.java, (true|false)\)').allMatches(source))
        (m[1]!, m[2] == 'true'),
    ];
    expect(keys.toSet(), {for (final w in HomeWidget.values) (w.name, w.perHabit)});
    for (final w in HomeWidget.values) {
      expect(
        File('android/app/src/main/res/drawable-nodpi/widget_preview_${w.name}.png').existsSync(),
        isTrue,
        reason: w.name,
      );
    }
  });
}
