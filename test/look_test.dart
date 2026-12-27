import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:habit_builder/app.dart';
import 'package:habit_builder/data/app_state.dart';
import 'package:habit_builder/models/models.dart';
import 'package:habit_builder/screens/habit_create_screen.dart';
import 'package:habit_builder/screens/habit_day_sheet.dart';
import 'package:habit_builder/screens/habit_detail_screen.dart';
import 'package:habit_builder/screens/habit_edit_screen.dart';
import 'package:habit_builder/screens/home_shell.dart';
import 'package:habit_builder/screens/onboarding_screen.dart';
import 'package:habit_builder/screens/settings/about_screens.dart';
import 'package:habit_builder/screens/settings/app_lock_edit_screen.dart';
import 'package:habit_builder/screens/settings/app_locks_screen.dart';
import 'package:habit_builder/screens/settings/archived_screen.dart';
import 'package:habit_builder/screens/settings/backup_screen.dart';
import 'package:habit_builder/screens/settings/categories_screen.dart';
import 'package:habit_builder/screens/settings/focus_settings_screen.dart';
import 'package:habit_builder/screens/settings/reminders_screen.dart';
import 'package:habit_builder/screens/settings_screen.dart';
import 'package:habit_builder/screens/stats_screen.dart';
import 'package:habit_builder/screens/theme_screen.dart';
import 'package:habit_builder/screens/timer_screen.dart';
import 'package:habit_builder/services/focus_timer.dart';
import 'package:habit_builder/services/timer_state.dart';
import 'package:habit_builder/ui/locked_apps.dart';
import 'package:habit_builder/ui/palettes.dart';
import 'package:habit_builder/ui/update_gate.dart';
import 'package:provider/provider.dart';

import 'fake_state.dart';

Finder _tab(String name) => find.bySemanticsLabel(RegExp('^$name\nTab'));

void main() {
  setUpAll(loadPhoneFonts);

  group('who gets the new look', () {
    test('a new install starts on Green & Black and follows the phone', () async {
      final s = emptyState();
      expect((s.paletteId, s.themeMode), (defaultPaletteId, ThemeMode.system));
      await s.setOnboarded();
      expect((s.paletteId, s.themeMode, s.offerNewLook), (defaultPaletteId, ThemeMode.system, false));
    });

    test('an app from before palettes keeps its look and is asked once', () async {
      final s = emptyState();
      await s.setMeta('onboarded', '1');
      expect((s.paletteId, s.themeMode, s.offerNewLook), (wallpaperPaletteId, ThemeMode.system, true));
      await s.answerNewLook(accept: false);
      expect((s.paletteId, s.themeMode, s.offerNewLook), (wallpaperPaletteId, ThemeMode.system, false));
    });

    test('trying the new look keeps light or dark as it was', () async {
      final s = emptyState();
      await s.setMeta('onboarded', '1');
      await s.setThemeMode(ThemeMode.light);
      await s.answerNewLook(accept: true);
      expect((s.paletteId, s.themeMode, s.offerNewLook), (defaultPaletteId, ThemeMode.light, false));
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
      expect((s.paletteId, s.pureBlack, s.themeMode, s.offerNewLook), ('rose', true, ThemeMode.system, false));
      expect(s.weekStartDay, 7);

      await s.importData(backup({'onboarded': '1', 'palette': 'teal', 'pureBlack': '0', 'themeMode': 'light'}));
      expect((s.paletteId, s.pureBlack, s.themeMode), ('teal', false, ThemeMode.light));
    });
  });

  group('tab bar', () {
    testWidgets('opens every tab, and the add button follows it', (tester) async {
      await showScreen(tester, await busyState(), const HomeShell());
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
      await showScreen(tester, await busyState(), const HomeShell());
      for (final tab in ['Today', 'Habits', 'Tasks']) {
        for (final (button, title) in [('Stats', 'Best streaks'), ('Settings', 'Look & feel')]) {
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
        await showScreen(tester, await busyState(), const HomeShell(), size: smallPhone, textScale: scale);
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
      await showScreen(tester, await busyState(), const HomeShell(), size: smallPhone);
      await tester.drag(find.byType(ListView).first, const Offset(0, -3000));
      await tester.pumpAndSettle();
      final bar = tester.getRect(_tab('Today'));
      expect(tester.getRect(find.text('Wipe mirrors and windows').first).bottom, lessThan(bar.top));
    });

    testWidgets('switches at once when animations are off', (tester) async {
      await showScreen(tester, await busyState(), const HomeShell(), still: true);
      await tester.tap(_tab('Habits'));
      await tester.pump();
      await tester.pump();
      expect(tester.hasRunningAnimations, isFalse);
    });
  });

  testWidgets('system bar icons match the theme, not the phone', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = phone;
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

  testWidgets('the clock is in the middle in every timer mode', (tester) async {
    await showScreen(tester, await busyState(), const TimerScreen());
    double clock() => tester.getCenter(find.byType(CircularProgressIndicator)).dx;
    for (final mode in ['Pomodoro', 'Timer', 'Stopwatch']) {
      await tester.tap(find.text(mode));
      await tester.pumpAndSettle();
      expect(clock(), phone.width / 2, reason: mode);
    }
    // While a countdown runs, its wide slider is gone as well.
    final screen = tester.element(find.byType(TimerScreen));
    screen.read<FocusTimerController>().state =
        TimerState(mode: TimerMode.countdown, durationSec: 600)..status = TimerStatus.paused;
    screen.markNeedsBuild();
    await tester.pumpAndSettle();
    expect(find.text('Resume'), findsOneWidget);
    expect(clock(), phone.width / 2, reason: 'countdown under way');
  });

  testWidgets('the new look card is shown once and applies the theme', (tester) async {
    final s = await busyState();
    await s.setMeta('palette', null);
    await showScreen(tester, s, const HomeShell());
    await tester.tap(find.text('Try it'));
    await tester.pumpAndSettle();
    expect(find.text('Try it'), findsNothing);
    expect((s.paletteId, s.themeMode), (defaultPaletteId, ThemeMode.system));
  });

  testWidgets('the theme page changes palette, mode and pure black', (tester) async {
    final s = await busyState();
    await showScreen(tester, s, const ThemeScreen());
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
    final screens = <String, Widget Function(AppState)>{
      'theme': (_) => const ThemeScreen(),
      'settings': (_) => const SettingsScreen(),
      'focus settings': (_) => const FocusSettingsScreen(),
      'reminders': (_) => const RemindersScreen(),
      'default times': (_) => const DefaultTimesScreen(),
      'backup': (_) => const BackupScreen(),
      'categories': (_) => const CategoriesScreen(),
      'app locks': (s) {
        s.appLocks = [
          AppLock(id: 1, targetType: LinkedType.habit, targetId: 2, packages: [for (var i = 0; i < 9; i++) 'app.$i']),
          AppLock(id: 2, targetType: LinkedType.task, targetId: 1, packages: ['app.1'], startTime: 1439, enabled: false),
        ];
        return const AppLocksScreen();
      },
      'no app locks': (_) => const AppLocksScreen(),
      'new app lock': (_) => const AppLockEditScreen(),
      'change app lock': (_) =>
          AppLockEditScreen(lock: AppLock(id: 1, targetType: LinkedType.habit, targetId: 2, packages: ['app.1'], startTime: 420)),
      'app picker': (_) {
        LockedApps.names.value = {for (var i = 0; i < 40; i++) 'app.$i': 'An app with quite a long name, number $i'};
        return const AppPickerScreen(selected: ['app.3']);
      },
      'lock permissions': (_) => const LockPermissionsScreen(),
      'archived habits': (_) => const ArchivedHabitsScreen(),
      'privacy': (_) => const PrivacyScreen(),
      "what's new": (_) => const WhatsNewScreen(),
      'update needed': (_) => UpdateScreen(onUpdate: () {}),
      'stats': (_) => const StatsScreen(),
      'timer': (_) => const TimerScreen(),
      for (final (id, kind) in [(1, 'tick'), (5, 'quit'), (6, 'amount'), (7, 'weekly amount'), (8, 'counted')]) ...{
        '$kind habit': (_) => HabitDetailScreen(habitId: id),
        'edit $kind habit': (s) => HabitEditScreen(habit: s.habitById(id)!),
      },
      'onboarding': (_) => const OnboardingScreen(),
    };
    for (final (id, mode) in [
      (defaultPaletteId, ThemeMode.dark),
      ('teal', ThemeMode.light),
      (wallpaperPaletteId, ThemeMode.dark),
    ]) {
      for (final (size, scale) in [(smallPhone, 1.0), (smallPhone, 2.0), (phone, 1.0), (phone, 2.0)]) {
        final name = '$id ${mode.name}, ${size.width.round()} wide, text ${(scale * 100).round()}%';
        Future<AppState> state() async {
          final s = await busyState();
          await s.setPalette(id);
          await s.setThemeMode(mode);
          return s;
        }

        testWidgets('tabs: $name', (tester) async {
          await showScreen(tester, await state(), const HomeShell(), size: size, textScale: scale);
          await tester.tap(_tab('Habits'));
          await tester.pumpAndSettle();
          for (final view in ['Tick', 'Measure']) {
            await tester.tap(find.text(view));
            await tester.pumpAndSettle();
          }
          await tester.tap(_tab('Tasks'));
          await tester.pumpAndSettle();
          await tester.tap(find.text('Weekly chores'));
          await tester.pumpAndSettle();
        });

        for (final e in screens.entries) {
          testWidgets('${e.key}: $name', (tester) async {
            final s = await state();
            await showScreen(tester, s, e.value(s), size: size, textScale: scale);
          });
        }

        for (final (kind, steps) in [('Build', 4), ('Quit', 4), ('Measurable', 5)]) {
          testWidgets('new habit, $kind: $name', (tester) async {
            await showScreen(tester, await state(), const HabitCreateScreen(), size: size, textScale: scale);
            await tester.ensureVisible(find.text(kind));
            await tester.tap(find.text(kind));
            await tester.pumpAndSettle();
            for (var i = 1; i < steps; i++) {
              // Once without an answer, to see the message too.
              await tester.tap(find.text('Continue'));
              await tester.pumpAndSettle();
              if (find.widgetWithText(TextField, 'Name').evaluate().isNotEmpty) {
                await tester.tap(find.text('Continue'));
                await tester.pumpAndSettle();
                await tester.enterText(find.byType(TextField), 'Read ten pages of a really long book');
                await tester.pumpAndSettle();
              } else if (find.text('Amount per day').evaluate().isNotEmpty) {
                await tester.tap(find.text('Continue'));
                await tester.pumpAndSettle();
                await tester.enterText(find.byType(TextField), '30');
              }
            }
            expect(find.text('Save habit'), findsOneWidget);
          });
        }

        testWidgets('day sheets: $name', (tester) async {
          final s = await state();
          await showScreen(tester, s, const Scaffold(body: SizedBox.expand()), size: size, textScale: scale);
          for (final h in s.activeHabits) {
            for (final show in [showHabitDay, if (h.isMeasure) showAddAmount]) {
              show(tester.element(find.byType(Scaffold)), h, DateTime.now());
              await tester.pumpAndSettle();
              Navigator.pop(tester.element(find.byType(BottomSheet)));
              await tester.pumpAndSettle();
            }
          }
        });
      }
    }
  });
}
