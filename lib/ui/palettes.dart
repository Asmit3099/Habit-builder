import 'package:flutter/material.dart';

/// Stored in the `meta` table under `palette`. Never rename an id: people's
/// saved choice and their backups use it.
const String defaultPaletteId = 'green';

/// Material You: colours from the phone's wallpaper (Android 12+), otherwise
/// the teal the app shipped with before palettes existed.
const String wallpaperPaletteId = 'wallpaper';

const Color _nearBlack = Color(0xFF0A0A0A);
const Color _lightPage = Color(0xFFEBEBED);
const Color _lightCard = Color(0xFFF8F8FA);

/// One colour theme. The page and card stay almost grey, so the accent and
/// the habits' own colours stand out. Light mode shares one page and card.
class AppPalette {
  const AppPalette({
    required this.id,
    required this.name,
    required this.page,
    required this.card,
    required this.darkAccent,
    required this.lightAccent,
    this.lightFill,
    this.coolBreak = false,
  });

  final String id;
  final String name;
  final Color page;
  final Color card;
  final Color darkAccent;

  /// Dark enough for text on the light page (4.5 contrast or more).
  final Color lightAccent;

  /// Brighter version for rings and bars in light mode, never for text.
  final Color? lightFill;

  /// Break time in the timer is amber, or blue where the accent is orange.
  final bool coolBreak;

  Color fill(Brightness b) => b == Brightness.dark ? darkAccent : (lightFill ?? lightAccent);

  ColorScheme scheme(Brightness b, {bool pureBlack = false}) =>
      b == Brightness.dark ? _dark(pureBlack) : _light();

  ColorScheme _dark(bool pureBlack) {
    const danger = Color(0xFFFF6B6B);
    final breakColor = coolBreak ? const Color(0xFF75B1FF) : const Color(0xFFFFB86B);
    final background = pureBlack ? Colors.black : page;
    final high = _mix(card, Colors.white, 0.085);
    final tint = _mix(card, darkAccent, 0.16);
    return ColorScheme(
      brightness: Brightness.dark,
      primary: darkAccent,
      onPrimary: _nearBlack,
      primaryContainer: tint,
      onPrimaryContainer: darkAccent,
      secondary: darkAccent,
      onSecondary: _nearBlack,
      secondaryContainer: tint,
      onSecondaryContainer: darkAccent,
      tertiary: breakColor,
      onTertiary: _nearBlack,
      tertiaryContainer: _mix(card, breakColor, 0.16),
      onTertiaryContainer: breakColor,
      error: danger,
      onError: _nearBlack,
      errorContainer: _mix(card, danger, 0.18),
      onErrorContainer: danger,
      surface: background,
      onSurface: Colors.white,
      onSurfaceVariant: const Color(0xFFA3A3A3),
      surfaceDim: background,
      surfaceBright: high,
      surfaceContainerLowest: background,
      surfaceContainerLow: card,
      surfaceContainer: card,
      surfaceContainerHigh: _mix(card, Colors.white, 0.045),
      surfaceContainerHighest: high,
      outline: const Color(0xFF757575),
      outlineVariant: high,
      inverseSurface: const Color(0xFFF2F2F2),
      onInverseSurface: const Color(0xFF111113),
      inversePrimary: lightAccent,
      surfaceTint: Colors.transparent,
    );
  }

  ColorScheme _light() {
    const danger = Color(0xFFC62828);
    const text = Color(0xFF111113);
    final breakColor = coolBreak ? const Color(0xFF186DB7) : const Color(0xFF8A5000);
    // Small text sits on the tints, so it needs a slightly deeper accent.
    Color deep(Color c) => _mix(c, Colors.black, 0.18);
    final tint = _mix(_lightCard, lightAccent, 0.12);
    return ColorScheme(
      brightness: Brightness.light,
      primary: lightAccent,
      onPrimary: Colors.white,
      primaryContainer: tint,
      onPrimaryContainer: deep(lightAccent),
      secondary: lightAccent,
      onSecondary: Colors.white,
      secondaryContainer: tint,
      onSecondaryContainer: deep(lightAccent),
      tertiary: breakColor,
      onTertiary: Colors.white,
      tertiaryContainer: _mix(_lightCard, breakColor, 0.14),
      onTertiaryContainer: deep(breakColor),
      error: danger,
      onError: Colors.white,
      errorContainer: _mix(_lightCard, danger, 0.14),
      onErrorContainer: deep(danger),
      surface: _lightPage,
      onSurface: text,
      onSurfaceVariant: const Color(0xFF5F5F66),
      surfaceDim: const Color(0xFFDDDCDF),
      surfaceBright: _lightCard,
      surfaceContainerLowest: Colors.white,
      surfaceContainerLow: _lightCard,
      surfaceContainer: _lightCard,
      surfaceContainerHigh: _lightCard,
      surfaceContainerHighest: const Color(0xFFDDDCDF),
      outline: const Color(0xFF7A7A82),
      outlineVariant: const Color(0xFFD3D3D8),
      inverseSurface: const Color(0xFF1C1C1F),
      onInverseSurface: Colors.white,
      inversePrimary: darkAccent,
      surfaceTint: Colors.transparent,
    );
  }
}

const List<AppPalette> appPalettes = [
  AppPalette(
    id: defaultPaletteId,
    name: 'Green & Black',
    page: _nearBlack,
    card: Color(0xFF161616),
    darkAccent: Color(0xFF56C775),
    lightAccent: Color(0xFF1C7038),
    lightFill: Color(0xFF2E9D52),
  ),
  AppPalette(
    id: 'teal',
    name: 'Teal',
    page: Color(0xFF070C0B),
    card: Color(0xFF111A18),
    darkAccent: Color(0xFF4DB6AC),
    lightAccent: Color(0xFF00766A),
    lightFill: Color(0xFF00897B),
  ),
  AppPalette(
    id: 'midnight',
    name: 'Midnight',
    page: Color(0xFF080B12),
    card: Color(0xFF121826),
    darkAccent: Color(0xFF75B1FF),
    lightAccent: Color(0xFF186AB2),
  ),
  AppPalette(
    id: 'violet',
    name: 'Violet',
    page: Color(0xFF0B0910),
    card: Color(0xFF17131F),
    darkAccent: Color(0xFFA48FFF),
    lightAccent: Color(0xFF5E35B1),
  ),
  AppPalette(
    id: 'ember',
    name: 'Ember',
    page: Color(0xFF0F0A08),
    card: Color(0xFF1C1411),
    darkAccent: Color(0xFFFFA06A),
    lightAccent: Color(0xFFB93D16),
    coolBreak: true,
  ),
  AppPalette(
    id: 'rose',
    name: 'Rose',
    page: Color(0xFF0F090B),
    card: Color(0xFF1C1317),
    darkAccent: Color(0xFFFF8FA8),
    lightAccent: Color(0xFFC51858),
  ),
  AppPalette(
    id: 'mono',
    name: 'Mono',
    page: _nearBlack,
    card: Color(0xFF161616),
    darkAccent: Color(0xFFE8E8E8),
    lightAccent: Color(0xFF111113),
  ),
];

/// Null for Wallpaper, and for an id from a newer app version.
AppPalette? paletteById(String id) {
  for (final p in appPalettes) {
    if (p.id == id) return p;
  }
  return null;
}

String paletteName(String id) => paletteById(id)?.name ?? 'Wallpaper';

/// Colours [ColorScheme] has no slot for.
class AppColors extends ThemeExtension<AppColors> {
  const AppColors({required this.fill, required this.glow});

  /// Rings, bars and other solid accent shapes without text on them.
  final Color fill;

  /// Soft light around the tab bar and the add button.
  final Color glow;

  static AppColors of(BuildContext context) => Theme.of(context).extension<AppColors>()!;

  @override
  AppColors copyWith({Color? fill, Color? glow}) =>
      AppColors(fill: fill ?? this.fill, glow: glow ?? this.glow);

  @override
  AppColors lerp(AppColors? other, double t) => other == null
      ? this
      : AppColors(fill: Color.lerp(fill, other.fill, t)!, glow: Color.lerp(glow, other.glow, t)!);
}

Color _mix(Color a, Color b, double t) => Color.lerp(a, b, t)!;

/// Colours offered for habits, as stored in the database: never change or
/// remove one, because people's habits use it.
const List<int> habitColors = [
  0xFF00897B, // teal
  0xFF43A047, // green
  0xFF1E88E5, // blue
  0xFF5E35B1, // deep purple
  0xFF8E24AA, // purple
  0xFFD81B60, // pink
  0xFFE53935, // red
  0xFFF4511E, // deep orange
  0xFFFB8C00, // orange
  0xFFFDD835, // yellow
  0xFF6D4C41, // brown
  0xFF546E7A, // blue grey
  0xFFF8777D, // coral
  0xFFFFA06A, // peach
  0xFF75B1FF, // sky
  0xFFA48FFF, // lavender
  0xFFD387FF, // orchid
  0xFF7ED8A1, // mint
  0xFF68D7DD, // aqua
];

/// The older colours are too dark on a black card, so dark mode shows these.
const Map<int, int> _shownInDark = {
  0xFF00897B: 0xFF4CACA3,
  0xFF43A047: 0xFF5DAD61,
  0xFF1E88E5: 0xFF50A2EB,
  0xFF5E35B1: 0xFFA892D5,
  0xFF8E24AA: 0xFFC289D1,
  0xFFD81B60: 0xFFE87BA3,
  0xFFE53935: 0xFFED7876,
  0xFFF4511E: 0xFFF67750,
  0xFF6D4C41: 0xFFAA9791,
  0xFF546E7A: 0xFF8E9FA7,
};

/// The bright colours are too pale on a light card. `WidgetIcons.kt` has the
/// same table; `test/widget_icons_test.dart` fails if they differ.
const Map<int, int> shownInLight = {
  0xFFF8777D: 0xFFDF5A60,
  0xFFFFA06A: 0xFFDA631F,
  0xFF75B1FF: 0xFF3F86E4,
  0xFFA48FFF: 0xFF8973EB,
  0xFFD387FF: 0xFFB55EE8,
  0xFF7ED8A1: 0xFF409662,
  0xFF68D7DD: 0xFF369297,
};

/// How a stored habit colour looks on this background. The stored value
/// never changes.
Color displayColor(int stored, Brightness b) =>
    Color((b == Brightness.dark ? _shownInDark : shownInLight)[stored] ?? stored);

double contrast(Color a, Color b) {
  final la = a.computeLuminance(), lb = b.computeLuminance();
  return la > lb ? (la + 0.05) / (lb + 0.05) : (lb + 0.05) / (la + 0.05);
}

/// Green for a survived day and red for a relapse, in every theme and for
/// every habit colour. Widgets have the same ones in widget_colors.xml.
Color survivedColor(Brightness b) => Color(b == Brightness.dark ? 0xFF63D471 : 0xFF2E7D32);
Color relapsedColor(Brightness b) => Color(b == Brightness.dark ? 0xFFFF6B6B : 0xFFC62828);

/// Check-mark colour on a solid habit colour: white while it is clear enough
/// (3:1, the minimum for icons), otherwise near-black.
Color onHabitColor(Color c) => contrast(Colors.white, c) >= 3 ? Colors.white : _nearBlack;
