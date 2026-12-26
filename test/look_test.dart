import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:habit_builder/app.dart';
import 'package:habit_builder/data/app_state.dart';
import 'package:habit_builder/models/models.dart';
import 'package:habit_builder/screens/habit_detail_screen.dart';
import 'package:habit_builder/screens/habit_edit_screen.dart';
import 'package:habit_builder/screens/home_shell.dart';
import 'package:habit_builder/screens/onboarding_screen.dart';
import 'package:habit_builder/screens/settings_screen.dart';
import 'package:habit_builder/screens/stats_screen.dart';
import 'package:habit_builder/screens/theme_screen.dart';
import 'package:habit_builder/screens/timer_screen.dart';
import 'package:habit_builder/services/focus_timer.dart';
import 'package:habit_builder/services/timer_state.dart';
import 'package:habit_builder/ui/palettes.dart';
import 'package:habit_builder/ui/theme.dart';
import 'package:provider/provider.dart';

import 'fake_state.dart';

const _small = Size(320, 640);
const _phone = Size(412, 915);

Future<void> _show(
  WidgetTester tester,
  AppState state,
  Widget screen, {
  Size size = _phone,
  double textScale = 1,
  bool still = false,
  EdgeInsets bars = const EdgeInsets.only(top: 24, bottom: 48),
}) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = size;
  addTearDown(tester.view.reset);
  final timer = FocusTimerController(state)..state = TimerState(mode: TimerMode.pomodoro, durationSec: 1500);
  final (light, dark) = appThemes(paletteId: state.paletteId, pureBlack: state.pureBlack);
  await tester.pumpWidget(MultiProvider(
    providers: [
      ChangeNotifierProvider.value(value: state),
      ChangeNotifierProvider.value(value: timer),
    ],
    child: MaterialApp(
      theme: light,
      darkTheme: dark,
      themeMode: state.themeMode,
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(
          textScaler: TextScaler.linear(textScale),
          disableAnimations: still,
          padding: bars,
          viewPadding: bars,
        ),
        child: child!,
      ),
      home: screen,
    ),
  ));
  await tester.pumpAndSettle();
}

Finder _tab(String name) => find.bySemanticsLabel(RegExp('^$name\nTab'));

void main() {
  setUpAll(loadPhoneFonts);

  group('who gets the new look', () {
    test('a new install starts dark on Green & Black and keeps it', () async {
      final s = emptyState();
      expect((s.paletteId, s.themeMode), (defaultPaletteId, ThemeMode.dark));
      await s.setOnboarded();
      expect((s.paletteId, s.themeMode, s.offerNewLook), (defaultPaletteId, ThemeMode.dark, false));
    });

    test('an app from before palettes keeps its look and is asked once', () async {
      final s = emptyState();
      await s.setMeta('onboarded', '1');
      expect((s.paletteId, s.themeMode, s.offerNewLook), (wallpaperPaletteId, ThemeMode.system, true));
      await s.answerNewLook(accept: false);
      expect((s.paletteId, s.themeMode, s.offerNewLook), (wallpaperPaletteId, ThemeMode.system, false));
    });

    test('trying the new look turns dark mode on', () async {
      final s = emptyState();
      await s.setMeta('onboarded', '1');
      await s.setThemeMode(ThemeMode.light);
      await s.answerNewLook(accept: true);
      expect((s.paletteId, s.themeMode, s.offerNewLook), (defaultPaletteId, ThemeMode.dark, false));
    });

    test('restoring a backup from before palettes keeps the look on this phone', () async {
      final s = emptyState();
      await s.setOnboarded();
      await s.setPalette('rose');
      await s.setPureBlack(true);
      Map<String, Object?> backup(Map<String, String> meta) => {
            'app': 'habit_builder',
            'tables': {
              'meta': [for (final e in meta.entries) {'key': e.key, 'value': e.value}],
            },
          };
      await s.importData(backup({'onboarded': '1', 'weekStart': '7'}));
      expect((s.paletteId, s.pureBlack, s.themeMode, s.offerNewLook), ('rose', true, ThemeMode.dark, false));
      expect(s.weekStartDay, 7);

      await s.importData(backup({'onboarded': '1', 'palette': 'teal', 'pureBlack': '0', 'themeMode': 'light'}));
      expect((s.paletteId, s.pureBlack, s.themeMode), ('teal', false, ThemeMode.light));
    });
  });

  group('tab bar', () {
    testWidgets('opens every tab, and the add button follows it', (tester) async {
      await _show(tester, await busyState(), const HomeShell());
      expect(tester.getSemantics(_tab('Today')), isSemantics(isButton: true, isSelected: true));
      expect(find.bySemanticsLabel('Add'), findsOneWidget);

      await tester.tap(_tab('Habits'));
      await tester.pumpAndSettle();
      expect(find.bySemanticsLabel('New habit'), findsOneWidget);

      await tester.tap(_tab('Tasks'));
      await tester.pumpAndSettle();
      expect(find.bySemanticsLabel('Add task'), findsOneWidget);
      expect(find.text('Call home').hitTestable(), findsOneWidget);

      await tester.tap(find.text('Weekly chores'));
      await tester.pumpAndSettle();
      expect(find.bySemanticsLabel('New chore list'), findsOneWidget);
      expect(find.text('Laundry').hitTestable(), findsOneWidget);
      await tester.tap(find.bySemanticsLabel('New chore list'));
      await tester.pumpAndSettle();
      expect(find.text('Create list'), findsOneWidget);
    });

    testWidgets('stats and settings open from every tab', (tester) async {
      await _show(tester, await busyState(), const HomeShell());
      for (final tab in ['Today', 'Habits', 'Tasks']) {
        for (final (button, title) in [('Stats', 'Best streaks'), ('Settings', 'Appearance')]) {
          await tester.tap(_tab(tab));
          await tester.pumpAndSettle();
          await tester.tap(find.byTooltip(button).hitTestable());
          await tester.pumpAndSettle();
          if (button == 'Stats') await tester.scrollUntilVisible(find.text(title), 200, scrollable: find.byType(Scrollable).last);
          expect(find.text(title), findsOneWidget, reason: '$button from $tab');
          await tester.pageBack();
          await tester.pumpAndSettle();
        }
      }
    });

    testWidgets('targets are at least 48 and stay on a small screen', (tester) async {
      for (final scale in [1.0, 2.0]) {
        await _show(tester, await busyState(), const HomeShell(), size: _small, textScale: scale);
        for (final tab in ['Today', 'Habits', 'Tasks']) {
          await tester.tap(_tab(tab));
          await tester.pumpAndSettle();
          for (final t in ['Today', 'Habits', 'Tasks']) {
            final r = tester.getRect(_tab(t));
            expect(r.width >= 48 && r.height >= 48, isTrue, reason: '$t $r');
            expect(r.left >= 0 && r.right <= 320 && r.bottom <= 640 - 48, isTrue, reason: '$t $r');
          }
        }
      }
    });

    testWidgets('the last row can be scrolled clear of the bar', (tester) async {
      await _show(tester, await busyState(), const HomeShell(), size: _small);
      await tester.drag(find.byType(ListView).first, const Offset(0, -3000));
      await tester.pumpAndSettle();
      final bar = tester.getRect(_tab('Today'));
      expect(tester.getRect(find.text('Wipe mirrors and windows').first).bottom, lessThan(bar.top));
    });

    testWidgets('switches at once when animations are off', (tester) async {
      await _show(tester, await busyState(), const HomeShell(), still: true);
      await tester.tap(_tab('Habits'));
      await tester.pump();
      await tester.pump();
      expect(tester.hasRunningAnimations, isFalse);
    });
  });

  testWidgets('system bar icons match the theme, not the phone', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = _phone;
    tester.view.padding = const FakeViewPadding(top: 24, bottom: 48);
    addTearDown(tester.view.reset);
    final s = await busyState();
    final timer = FocusTimerController(s)..state = TimerState(mode: TimerMode.pomodoro, durationSec: 1500);
    await tester.pumpWidget(MultiProvider(
      providers: [
        ChangeNotifierProvider.value(value: s),
        ChangeNotifierProvider.value(value: timer),
      ],
      child: const HabitBuilderApp(),
    ));
    for (final (mode, icons) in [(ThemeMode.dark, Brightness.light), (ThemeMode.light, Brightness.dark)]) {
      await s.setThemeMode(mode);
      await tester.pumpAndSettle();
      final style = SystemChrome.latestStyle!;
      expect((style.statusBarIconBrightness, style.systemNavigationBarIconBrightness), (icons, icons));
    }
  });

  testWidgets('the new look card is shown once and applies the theme', (tester) async {
    final s = await busyState();
    await s.setMeta('palette', null);
    await _show(tester, s, const HomeShell());
    await tester.tap(find.text('Try it'));
    await tester.pumpAndSettle();
    expect(find.text('Try it'), findsNothing);
    expect((s.paletteId, s.themeMode), (defaultPaletteId, ThemeMode.dark));
  });

  testWidgets('the theme page changes palette, mode and pure black', (tester) async {
    final s = await busyState();
    await _show(tester, s, const ThemeScreen());
    for (final p in appPalettes) {
      await tester.ensureVisible(find.bySemanticsLabel('${p.name} theme'));
      await tester.tap(find.bySemanticsLabel('${p.name} theme'));
      await tester.pumpAndSettle();
      expect(s.paletteId, p.id);
    }
    await tester.ensureVisible(find.text('Pure black background'));
    await tester.tap(find.text('Pure black background'));
    await tester.pumpAndSettle();
    expect(s.pureBlack, isTrue);
    await tester.scrollUntilVisible(find.text('Light'), -200, scrollable: find.byType(Scrollable).first);
    await tester.tap(find.text('Light'));
    await tester.pumpAndSettle();
    expect(s.themeMode, ThemeMode.light);
  });

  // Any overflow or layout error fails these.
  group('every screen fits', () {
    final screens = <String, Widget Function()>{
      'theme': () => const ThemeScreen(),
      'settings': () => const SettingsScreen(),
      'stats': () => const StatsScreen(),
      'timer': () => const TimerScreen(),
      'habit': () => const HabitDetailScreen(habitId: 1),
      'edit habit': () => const HabitEditScreen(),
      'onboarding': () => const OnboardingScreen(),
    };
    for (final (id, mode) in [
      (defaultPaletteId, ThemeMode.dark),
      ('teal', ThemeMode.light),
      (wallpaperPaletteId, ThemeMode.dark),
    ]) {
      for (final (size, scale) in [(_small, 1.0), (_small, 2.0), (_phone, 1.0), (_phone, 2.0)]) {
        final name = '$id ${mode.name}, ${size.width.round()} wide, text ${(scale * 100).round()}%';
        Future<AppState> state() async {
          final s = await busyState();
          await s.setPalette(id);
          await s.setThemeMode(mode);
          return s;
        }

        testWidgets('tabs: $name', (tester) async {
          await _show(tester, await state(), const HomeShell(), size: size, textScale: scale);
          for (final tab in ['Habits', 'Tasks']) {
            await tester.tap(_tab(tab));
            await tester.pumpAndSettle();
          }
          await tester.tap(find.text('Weekly chores'));
          await tester.pumpAndSettle();
        });

        for (final e in screens.entries) {
          testWidgets('${e.key}: $name', (tester) async {
            await _show(tester, await state(), e.value(), size: size, textScale: scale);
          });
        }
      }
    }
  });
}
