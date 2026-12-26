import '../../../data/database.dart';

/// How far through its period a budget is, and where its spending is heading.
class BudgetPace {
  BudgetPace(Budget budget, this.spentCents, {DateTime? asOf})
      : timeFraction = _timeFraction(budget, asOf ?? DateTime.now());

  final int spentCents;

  /// Elapsed fraction of the budget period (0..1). For `monthly` budgets this
  /// is how far through the current month we are; for `range` budgets, elapsed
  /// days over the total days of the window (both day-level, today counted as
  /// elapsed).
  final double? timeFraction;

  /// Projected end-of-period spend at the current pace (null when it cannot be
  /// projected: no time bound or nothing elapsed yet).
  int? get projectedEndCents {
    if (timeFraction == null || timeFraction! <= 0) return null;
    return (spentCents / timeFraction!).round();
  }

  static double? _timeFraction(Budget budget, DateTime asOf) {
    switch (budget.budgetType) {
      case 'monthly':
        // Fraction of the current month elapsed (day-level).
        final daysInMonth = DateTime(asOf.year, asOf.month + 1, 0).day;
        return asOf.day / daysInMonth;
      case 'range':
        // Day-level over [first day of startsMonth, last day of endsMonth].
        // UTC dates so a DST change can't make a day 23h and skew inDays.
        final s = budget.startsMonth!.split('-');
        final e = budget.endsMonth!.split('-');
        final start = DateTime.utc(int.parse(s[0]), int.parse(s[1]));
        final endExclusive = DateTime.utc(int.parse(e[0]), int.parse(e[1]) + 1);
        final total = endExclusive.difference(start).inDays;
        if (total <= 0) return null;
        final today = DateTime.utc(asOf.year, asOf.month, asOf.day);
        final elapsed = (today.difference(start).inDays + 1).clamp(0, total);
        return elapsed / total;
      default:
        return null;
    }
  }
}
