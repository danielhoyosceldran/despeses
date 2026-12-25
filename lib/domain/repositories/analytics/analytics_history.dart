import 'dart:math' as math;

import '../../../data/database.dart';
import 'analytics_math.dart';
import 'analytics_query.dart';

/// The months shown together with [month]: six in a row, the last block ending
/// at the current one and the older ones going back from it. Every month of a
/// block shows the same six, so moving between them only moves the highlight.
/// A month still to come closes its own block.
List<DateTime> monthBlock(DateTime month, {DateTime? now}) {
  final today = now ?? DateTime.now();
  final ago = (today.year - month.year) * 12 + today.month - month.month;
  final end = ago < 0 ? month : DateTime(today.year, today.month - 6 * (ago ~/ 6));
  return [for (var i = 5; i >= 0; i--) DateTime(end.year, end.month - i)];
}

/// What a month's spending looks like next to the ones before it.
///
/// Comparisons are like for like: a month in progress is measured against the
/// same days of the earlier ones, and a finished one against whole months.
class SpendingHistory {
  SpendingHistory._(this.month, this.months, this.inProgress, this._whole, this._sameDays);

  final DateTime month;

  /// The [monthBlock] of [month].
  final List<DateTime> months;

  /// Whether [month] is the current one.
  final bool inProgress;

  // Per month, what each category adds to the spent figure; under null, what
  // has none (refunds included: they never carry an expense category).
  final Map<DateTime, _Spending> _whole;

  /// [_whole], up to the day of the month [month] is at.
  final Map<DateTime, _Spending> _sameDays;

  /// Months an average looks back at.
  static const lookBack = 5;

  int spentIn(DateTime month) => _whole[month]?.total ?? 0;

  /// Refunds of [month], as a positive amount.
  int get refunds => _whole[month]?.refunds ?? 0;

  /// Expenses of [month] without a category.
  int get uncategorized => _whole[month]?.byCategory[null] ?? 0;

  /// Expenses of [month] in any of [categoryIds].
  int categoriesIn(DateTime month, Set<String> categoryIds) => _whole[month]?.of(categoryIds) ?? 0;

  /// Earlier months to compare with, newest first, leaving out those before
  /// the first one with any spending: the app wasn't in use yet.
  late final List<DateTime> _earlier = () {
    final before = [for (var i = 1; i <= lookBack; i++) DateTime(month.year, month.month - i)];
    while (before.isNotEmpty && _isBeforeUse(before.last)) {
      before.removeLast();
    }
    return before;
  }();

  bool _isBeforeUse(DateTime month) => !_whole.entries.any((e) => !e.key.isAfter(month) && e.value.any);

  /// Spent in the month before [month]; null when there is nothing to compare
  /// with.
  int? get previous => _earlier.isEmpty ? null : _sameDays[_earlier.first]?.total ?? 0;

  /// Average of the earlier months for [categoryIds]; null with fewer than two.
  int? averageOf(Set<String> categoryIds) {
    if (_earlier.length < 2) return null;
    final sum = _earlier.fold<int>(0, (sum, m) => sum + (_sameDays[m]?.of(categoryIds) ?? 0));
    return (sum / _earlier.length).round();
  }

  /// Average of the finished months of the block for [categoryIds]; null with
  /// fewer than two.
  int? monthlyAverageOf(Set<String> categoryIds, {DateTime? now}) =>
      monthlyAverage([for (final m in months) (m, categoriesIn(m, categoryIds))], now: now);

  /// Average of the finished ones among [totals], from the app's first month on.
  int? monthlyAverage(List<(DateTime, int)> totals, {DateTime? now}) {
    final today = now ?? DateTime.now();
    final finished = [
      for (final (m, cents) in totals)
        if (m.isBefore(DateTime(today.year, today.month)) && !_isBeforeUse(m)) cents,
    ];
    return finished.length < 2 ? null : (finished.fold<int>(0, (a, b) => a + b) / finished.length).round();
  }

  /// The groups of categories that moved the most from their average, largest
  /// change first. Small ones, in money or next to what is usual, are left out.
  List<(String, int)> changes(Map<String, Set<String>> groups, {int limit = 3}) {
    final moved = <(String, int)>[];
    for (final MapEntry(key: id, value: ids) in groups.entries) {
      final average = averageOf(ids);
      if (average == null) return const [];
      final change = categoriesIn(month, ids) - average;
      if (change.abs() >= math.max(2000, average * 0.25)) moved.add((id, change));
    }
    moved.sort((a, b) => b.$2.abs().compareTo(a.$2.abs()));
    return moved.take(limit).toList();
  }
}

class _Spending {
  final byCategory = <String?, int>{};
  int refunds = 0;

  void add(AmountGroup group) {
    if (group.type == 'refund') {
      refunds += group.total;
    } else {
      byCategory[group.categoryId] = (byCategory[group.categoryId] ?? 0) + group.total;
    }
  }

  int get total => byCategory.values.fold(0, (sum, cents) => sum + cents) - refunds;
  bool get any => byCategory.isNotEmpty || refunds != 0;
  int of(Set<String> ids) => ids.fold(0, (sum, id) => sum + (byCategory[id] ?? 0));
}

/// Reads [SpendingHistory] in a single query.
class HistoryAnalytics {
  HistoryAnalytics(this._db);

  final AppDatabase _db;

  Future<SpendingHistory> of(DateTime month, String currency, {DateTime? now}) async {
    final today = now ?? DateTime.now();
    final selected = DateTime(month.year, month.month);
    final months = monthBlock(selected, now: today);
    final inProgress = selected.year == today.year && selected.month == today.month;

    // From the earliest month either the block or the averages need.
    final back = DateTime(selected.year, selected.month - SpendingHistory.lookBack);
    final loaded = monthsIn(DateRange(back.isBefore(months.first) ? back : months.first, months.last));

    // Two stretches per month when only part of each one counts.
    final buckets = <DateTime>[];
    final ofBucket = <(DateTime, bool)>[];
    for (final m in loaded) {
      buckets.add(m);
      ofBucket.add((m, true));
      final rest = DateTime(m.year, m.month, today.day + 1);
      if (inProgress && rest.month == m.month) {
        buckets.add(rest);
        ofBucket.add((m, false));
      }
    }
    final groups = await aggregateExpenses(
      _db,
      currency: currency,
      from: loaded.first,
      before: DateTime(loaded.last.year, loaded.last.month + 1),
      buckets: buckets,
      groupBy: const {AggregateBy.category},
      types: spendTypes,
    );

    final whole = {for (final m in loaded) m: _Spending()};
    final sameDays = {for (final m in loaded) m: _Spending()};
    for (final g in groups) {
      final (m, counts) = ofBucket[g.bucket];
      whole[m]!.add(g);
      if (counts) sameDays[m]!.add(g);
    }
    return SpendingHistory._(selected, months, inProgress, whole, sameDays);
  }

  /// Spent under a tag in each month of the block of [month].
  Future<List<(DateTime, int)>> ofTag(String tagId, DateTime month, String currency, {DateTime? now}) async {
    final months = monthBlock(month, now: now);
    final groups = await aggregateExpenses(
      _db,
      currency: currency,
      from: months.first,
      before: DateTime(months.last.year, months.last.month + 1),
      buckets: months,
      groupBy: const {AggregateBy.tag},
      types: spendTypes,
      tagIds: [tagId],
    );
    return [for (final (i, m) in months.indexed) (m, groups.where((g) => g.bucket == i).spent)];
  }
}
