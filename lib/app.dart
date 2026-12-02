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
        snackBarTheme: const SnackBarThemeData(behavior: SnackBarBehavior.floating),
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
