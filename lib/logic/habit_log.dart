import 'units.dart';

/// Why a day has no tick: a planned day off, or a slip on a quit habit.
enum DayMark { rest, slip }

/// What is stored for one habit on one day.
class DayEntry {
  const DayEntry({this.done = false, this.amount, this.mark});

  /// The day counts for the streak.
  final bool done;

  /// The amount, or how many times. Null for a plain tick.
  final double? amount;
  final DayMark? mark;

  static const none = DayEntry();
  bool get isEmpty => !done && amount == null && mark == null;

  Map<String, Object?> toMap(int habitId, String date) => {
        'habitId': habitId,
        'date': date,
        'done': done ? 1 : 0,
        'value': amount,
        'state': mark?.name,
      };
}

/// Every logged day of one habit, by `yyyy-MM-dd` key.
class HabitLog {
  HabitLog({Set<String>? done, Map<String, double>? amounts, Set<String>? rest, Set<String>? slips})
      : done = done ?? {},
        amounts = amounts ?? {},
        rest = rest ?? {},
        slips = slips ?? {};

  final Set<String> done;
  final Map<String, double> amounts;
  final Set<String> rest;
  final Set<String> slips;

  DayEntry operator [](String key) => DayEntry(
        done: done.contains(key),
        amount: amounts[key],
        mark: rest.contains(key)
            ? DayMark.rest
            : slips.contains(key)
                ? DayMark.slip
                : null,
      );

  void operator []=(String key, DayEntry e) {
    e.done ? done.add(key) : done.remove(key);
    e.amount == null ? amounts.remove(key) : amounts[key] = e.amount!;
    e.mark == DayMark.rest ? rest.add(key) : rest.remove(key);
    e.mark == DayMark.slip ? slips.add(key) : slips.remove(key);
  }

  void addRow(Map<String, Object?> row) => this[row['date'] as String] = DayEntry(
        done: row['done'] == 1,
        amount: (row['value'] as num?)?.toDouble(),
        mark: DayMark.values.asNameMap()[row['state']],
      );

  bool get isEmpty => done.isEmpty && amounts.isEmpty && rest.isEmpty && slips.isEmpty;

  bool has(String key) =>
      done.contains(key) || amounts.containsKey(key) || rest.contains(key) || slips.contains(key);

  double get total => roundAmount(amounts.values.fold(0, (a, b) => a + b));

  /// First day with anything that can count, or null.
  String? get firstDay {
    String? first;
    for (final k in done.followedBy(amounts.keys)) {
      if (first == null || k.compareTo(first) < 0) first = k;
    }
    return first;
  }
}
