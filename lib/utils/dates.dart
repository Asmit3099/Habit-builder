import 'package:intl/intl.dart';

/// Dates are stored as local `yyyy-MM-dd` keys; times as minutes from midnight.

DateTime dateOnly(DateTime d) => DateTime(d.year, d.month, d.day);

String dateKey(DateTime d) {
  final m = d.month.toString().padLeft(2, '0');
  final day = d.day.toString().padLeft(2, '0');
  return '${d.year}-$m-$day';
}

DateTime parseDateKey(String key) {
  final p = key.split('-');
  return DateTime(int.parse(p[0]), int.parse(p[1]), int.parse(p[2]));
}

String todayKey([DateTime? now]) => dateKey(now ?? DateTime.now());

/// Adds days using calendar arithmetic (safe across DST changes).
DateTime addDays(DateTime d, int days) => DateTime(d.year, d.month, d.day + days);

/// Start of the week containing [d]. [weekStartDay] uses DateTime.weekday
/// numbering: 1 = Monday ... 7 = Sunday.
DateTime weekStartOf(DateTime d, int weekStartDay) {
  final x = dateOnly(d);
  final diff = (x.weekday - weekStartDay + 7) % 7;
  return addDays(x, -diff);
}

/// Bitmask helpers: bit (weekday - 1) is set when that weekday is selected.
bool hasWeekday(int mask, int weekday) => (mask & (1 << (weekday - 1))) != 0;
int toggleWeekday(int mask, int weekday) => mask ^ (1 << (weekday - 1));
const int everyDayMask = 0x7F;
const int weekendMask = (1 << 5) | (1 << 6); // Saturday, Sunday

const List<String> weekdayShort = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
const List<String> weekdayLetter = ['M', 'T', 'W', 'T', 'F', 'S', 'S'];
const List<String> weekdayLong = [
  'Monday',
  'Tuesday',
  'Wednesday',
  'Thursday',
  'Friday',
  'Saturday',
  'Sunday',
];

/// Weekdays in display order starting from [weekStartDay].
List<int> orderedWeekdays(int weekStartDay) =>
    List.generate(7, (i) => ((weekStartDay - 1 + i) % 7) + 1);

String weekdaysLabel(int mask, int weekStartDay) {
  if (mask == everyDayMask) return 'Every day';
  if (mask == weekendMask) return 'Weekends';
  if (mask == 0x1F) return 'Weekdays';
  return orderedWeekdays(weekStartDay)
      .where((w) => hasWeekday(mask, w))
      .map((w) => weekdayShort[w - 1])
      .join(', ');
}

/// The moment of a reminder on the day [key].
DateTime reminderAt(String key, int minutesFromMidnight) {
  final d = parseDateKey(key);
  return DateTime(d.year, d.month, d.day, minutesFromMidnight ~/ 60, minutesFromMidnight % 60);
}

String formatMinutes(int minutesFromMidnight) {
  final dt = DateTime(2000, 1, 1, minutesFromMidnight ~/ 60, minutesFromMidnight % 60);
  return DateFormat.jm().format(dt);
}

String friendlyDate(String key, {DateTime? now}) {
  final d = parseDateKey(key);
  final today = dateOnly(now ?? DateTime.now());
  final diff = d.difference(today).inDays;
  if (diff == 0) return 'Today';
  if (diff == 1) return 'Tomorrow';
  if (diff == -1) return 'Yesterday';
  if (d.year == today.year) return DateFormat('EEE, d MMM').format(d);
  return DateFormat('d MMM yyyy').format(d);
}

String formatDuration(int totalSeconds) {
  final s = totalSeconds < 0 ? 0 : totalSeconds;
  final h = s ~/ 3600;
  final m = (s % 3600) ~/ 60;
  final sec = s % 60;
  final mm = m.toString().padLeft(2, '0');
  final ss = sec.toString().padLeft(2, '0');
  return h > 0 ? '$h:$mm:$ss' : '$mm:$ss';
}
