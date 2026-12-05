import 'package:dynamic_color/dynamic_color.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'config.dart';
import 'data/app_state.dart';
import 'screens/home_shell.dart';
import 'screens/onboarding_screen.dart';

const Color _seed = Color(0xFF00897B);

class HabitBuilderApp extends StatelessWidget {
  const HabitBuilderApp({super.key});

  ThemeData _theme(ColorScheme scheme) => ThemeData(
        colorScheme: scheme,
        useMaterial3: true,
        visualDensity: VisualDensity.standard,
        materialTapTargetSize: MaterialTapTargetSize.padded,
        appBarTheme: AppBarTheme(
          backgroundColor: scheme.surface,
          surfaceTintColor: Colors.transparent,
          scrolledUnderElevation: 2,
        ),
        cardTheme: CardThemeData(
          elevation: 0,
          color: scheme.surfaceContainerLow,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        ),
        bottomSheetTheme: const BottomSheetThemeData(
          showDragHandle: true,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(28))),
        ),
        floatingActionButtonTheme: FloatingActionButtonThemeData(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        ),
        navigationBarTheme: NavigationBarThemeData(
          backgroundColor: scheme.surfaceContainer,
          labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
        ),
        snackBarTheme: SnackBarThemeData(
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        ),
        pageTransitionsTheme: const PageTransitionsTheme(
          builders: {TargetPlatform.android: PredictiveBackPageTransitionsBuilder()},
        ),
      );

  @override
  Widget build(BuildContext context) {
    final themeMode = context.select<AppState, ThemeMode>((s) => s.themeMode);
    final onboarded = context.select<AppState, bool>((s) => s.onboarded);
    // Material You colours on Android 12+, teal seed elsewhere.
    return DynamicColorBuilder(
      builder: (lightDynamic, darkDynamic) {
        // dynamic_color returns material_ui schemes; seed Flutter's own scheme
        // from the wallpaper's primary colour instead.
        final Color lightSeed = lightDynamic?.primary ?? _seed;
        final Color darkSeed = darkDynamic?.primary ?? lightDynamic?.primary ?? _seed;
        final light = ColorScheme.fromSeed(seedColor: lightSeed, brightness: Brightness.light);
        final dark = ColorScheme.fromSeed(seedColor: darkSeed, brightness: Brightness.dark);
        return MaterialApp(
          title: AppConfig.appName,
          debugShowCheckedModeBanner: false,
          themeMode: themeMode,
          theme: _theme(light),
          darkTheme: _theme(dark),
          home: onboarded ? const HomeShell() : const OnboardingScreen(),
        );
      },
    );
  }
}
