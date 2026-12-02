import '../models/models.dart';
import '../utils/dates.dart';

class ChoreResetPlan {
  ChoreResetPlan({
    required this.newWeekKey,
    required this.summaries,
    required this.clearFlags,
  });

  /// Value to store as `lastResetWeek`.
  final String newWeekKey;

  /// Summary rows to write before ticks are cleared.
  final List<ChoreWeekSummary> summaries;

  /// Whether every `doneThisWeek` flag should be cleared.
  final bool clearFlags;
}

/// Decides what the weekly reset must do. Returns null when nothing changes.
///
/// Compares the start of the current week with `lastResetWeek`. If they
/// differ, the ticks belong to the week in `lastResetWeek`: a summary is
/// written for it, plus a 0-done summary for the week just before the current
/// one when one or more weeks were skipped (app not opened), so "Last week"
/// is always right. Works however many weeks have passed.
ChoreResetPlan? planChoreReset({
  required String? lastResetWeek,
  required DateTime now,
  required int weekStartDay,
  required List<ChoreList> lists,
  required List<Chore> chores,
}) {
  final current = weekStartOf(now, weekStartDay);
  final currentKey = dateKey(current);
  if (lastResetWeek == currentKey) return null;
  if (lastResetWeek == null) {
    return ChoreResetPlan(newWeekKey: currentKey, summaries: const [], clearFlags: false);
  }

  final last = parseDateKey(lastResetWeek);
  if (!last.isBefore(current)) {
    // Clock moved backwards or week start changed: just adopt the new week.
    return ChoreResetPlan(newWeekKey: currentKey, summaries: const [], clearFlags: false);
  }

  final summaries = <ChoreWeekSummary>[];
  final previousWeekKey = dateKey(addDays(current, -7));
  for (final list in lists) {
    final items = chores.where((c) => c.listId == list.id).toList();
    if (items.isEmpty) continue;
    summaries.add(ChoreWeekSummary(
      listId: list.id!,
      weekStartDate: lastResetWeek,
      done: items.where((c) => c.doneThisWeek).length,
      total: items.length,
    ));
    if (lastResetWeek != previousWeekKey) {
      summaries.add(ChoreWeekSummary(
        listId: list.id!,
        weekStartDate: previousWeekKey,
        done: 0,
        total: items.length,
      ));
    }
  }
  return ChoreResetPlan(newWeekKey: currentKey, summaries: summaries, clearFlags: true);
}
