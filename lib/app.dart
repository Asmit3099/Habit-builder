import 'package:dynamic_color/dynamic_color.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import 'config.dart';
import 'data/app_state.dart';
import 'screens/home_shell.dart';
import 'screens/onboarding_screen.dart';
import 'services/native_bridge.dart';
import 'ui/theme.dart';
import 'ui/update_gate.dart';

/// Lets a tap on a home screen widget open a habit from outside the widget tree.
final GlobalKey<NavigatorState> appNavigatorKey = GlobalKey<NavigatorState>();

class HabitBuilderApp extends StatelessWidget {
  const HabitBuilderApp({super.key});

  @override
  Widget build(BuildContext context) {
    final themeMode = context.select<AppState, ThemeMode>((s) => s.themeMode);
    final paletteId = context.select<AppState, String>((s) => s.paletteId);
    final pureBlack = context.select<AppState, bool>((s) => s.pureBlack);
    final onboarded = context.select<AppState, bool>((s) => s.onboarded);
    return DynamicColorBuilder(
      builder: (lightDynamic, darkDynamic) {
        // dynamic_color returns material_ui schemes; take only the wallpaper's
        // primary colour and seed Flutter's own scheme from it.
        final (light, dark) = appThemes(
          paletteId: paletteId,
          pureBlack: pureBlack,
          lightSeed: lightDynamic?.primary,
          darkSeed: darkDynamic?.primary,
        );
        final still = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
        return MaterialApp(
          title: AppConfig.appName,
          navigatorKey: appNavigatorKey,
          debugShowCheckedModeBanner: false,
          themeMode: themeMode,
          theme: light,
          darkTheme: dark,
          themeAnimationDuration: still ? Duration.zero : const Duration(milliseconds: 300),
          themeAnimationCurve: Curves.easeOut,
          builder: (context, child) {
            final brightness = Theme.of(context).brightness;
            NativeBridge.matchWindow(themeMode, dark: brightness == Brightness.dark);
            return AnnotatedRegion<SystemUiOverlayStyle>(
              value: systemBars(brightness),
              child: UpdateGate(child: child!),
            );
          },
          home: onboarded ? const HomeShell() : const OnboardingScreen(),
        );
      },
    );
  }
}
