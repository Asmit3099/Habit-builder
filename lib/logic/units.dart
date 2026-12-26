import 'dart:ui' show PlatformDispatcher;

import 'package:intl/intl.dart';

/// A unit offered for measurable habits. [id] is what the database stores;
/// any other stored text is the user's own unit and shown as it is.
class HabitUnit {
  const HabitUnit(this.id, this.step, {this.one});

  final String id;

  /// The first amount on offer until the user picks another amount.
  final double step;

  /// The word for exactly 1.
  final String? one;
}

const String moneyUnit = 'money';

/// `WidgetLogic.kt` has the same table; `test/widget_icons_test.dart` fails if
/// they differ.
const List<HabitUnit> habitUnits = [
  HabitUnit('min', 15),
  HabitUnit('hr', 0.5),
  HabitUnit('sec', 30),
  HabitUnit('km', 1),
  HabitUnit('mi', 1),
  HabitUnit('steps', 1000, one: 'step'),
  HabitUnit('pages', 5, one: 'page'),
  HabitUnit('words', 100, one: 'word'),
  HabitUnit('reps', 10, one: 'rep'),
  HabitUnit('glasses', 1, one: 'glass'),
  HabitUnit('kcal', 100),
  HabitUnit(moneyUnit, 10),
];

HabitUnit? _unit(String? id) {
  for (final u in habitUnits) {
    if (u.id == id) return u;
  }
  return null;
}

double defaultStep(String? unit) => _unit(unit)?.step ?? 1;

/// How the unit is written, for a chip or next to a number field.
String unitLabel(String? unit) => unit == moneyUnit ? currencySign : (unit ?? '');

final String currencySign = _currencySign();

String _currencySign() {
  final locale = Intl.verifiedLocale(
    PlatformDispatcher.instance.locale.toString(),
    NumberFormat.localeExists,
    onFailure: (_) => 'en_US',
  );
  return NumberFormat.simpleCurrency(locale: locale).currencySymbol;
}

/// Floating point dust ("0.30000000000000004") never reaches the database.
double roundAmount(double v) => (v * 1000).roundToDouble() / 1000;

/// "1,000", "2.5": at most two decimals, none when they are zero.
String formatNumber(double v) => NumberFormat('#,##0.##').format(v);

/// "30 min", "1 page", "₹250".
String formatAmount(double v, String? unit) {
  final n = formatNumber(v);
  if (unit == null || unit.isEmpty) return n;
  if (unit == moneyUnit) return '$currencySign$n';
  return '$n ${v == 1 ? (_unit(unit)?.one ?? unit) : unit}';
}

/// Fits in a day circle or a table cell: "0.5", "45", "1.2k", "12k".
String compactAmount(double v) {
  String short(double x, double whole) => NumberFormat(x < whole ? '0.#' : '0').format(x);
  return v >= 999.5 ? '${short(v / 1000, 10)}k' : short(v, 100);
}

/// Reads "2.5", "2,5" and "1,000". Null when it isn't a number above zero.
double? parseAmount(String text) {
  final t = text.trim();
  final grouped = RegExp(r'^\d{1,3}(,\d{3})+(\.\d*)?$').hasMatch(t);
  final v = double.tryParse(t.replaceAll(',', grouped ? '' : '.'));
  return v == null || !v.isFinite || v <= 0 || v > 9999999 ? null : roundAmount(v);
}

/// The text a number field starts with. No grouping, so it can be read back.
String editableAmount(double v) => NumberFormat('0.###', 'en_US').format(v);

/// Focus minutes in a habit's own unit, or null when it doesn't measure time.
double? focusAmount(int minutes, String? unit) => switch (unit) {
      'min' => minutes.toDouble(),
      'hr' => roundAmount(minutes / 60),
      'sec' => minutes * 60.0,
      _ => null,
    };
