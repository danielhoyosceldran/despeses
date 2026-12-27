import 'package:drift/drift.dart';

import '../../../data/database.dart';
import 'analytics_math.dart';

/// Every figure of an event, worked out from a single read of its
/// counted transactions.
class EventSummary {
  const EventSummary({
    required this.total,
    required this.savings,
    required this.perDay,
    required this.timeline,
    required this.outOfRange,
    required this.expenses,
  });

  /// A6.1 — signed total cost (expense − refund). Savings are not a cost; see
  /// [savings].
  final int total;

  /// Savings (`ahorro`) set aside under the event, shown apart from
  /// [total].
  final int savings;

  /// A6.3 — [total] / duration in days (inclusive). Null without both dates.
  final double? perDay;

  /// A6.5 — cumulative spend after each transaction, oldest first.
  final List<(DateTime, int)> timeline;

  /// A6.6 — data quality: how many transactions are dated outside the
  /// event's dates. 0 without both dates.
  final int outOfRange;

  /// Every counted transaction (any type), newest first.
  final List<Expense> expenses;
}

/// Event spend analytics (Analytics › Eventos, section A6).
class EventAnalytics {
  EventAnalytics(this._db);

  final AppDatabase _db;

  /// All the figures of the event; [startsAt] and [endsAt] are its dates, if it
  /// has them.
  Future<EventSummary> summary({
    required String eventId,
    DateTime? startsAt,
    DateTime? endsAt,
  }) async {
    final query = _db.select(_db.expenses)
      ..where((e) => e.eventId.equals(eventId))
      // Scheduled (future-dated) rows don't count until their day.
      ..where((e) => e.date.isSmallerThanValue(scheduledFrom()));
    final expenses = await query.get()
      ..sort((a, b) => b.date.compareTo(a.date));
    final total = expenseOutflow(expenses);

    double? perDay;
    var outOfRange = 0;
    if (startsAt != null && endsAt != null) {
      final days = endsAt.difference(startsAt).inDays + 1;
      if (days > 0) perDay = total / days;
      outOfRange = expenses.where((e) => e.date.isBefore(startsAt) || e.date.isAfter(endsAt)).length;
    }

    var spent = 0;
    return EventSummary(
      total: total,
      savings: savingsSetAside(expenses),
      perDay: perDay,
      timeline: [for (final e in expenses.reversed) (e.date, spent += spentContribution(e.type, e.amount))],
      outOfRange: outOfRange,
      expenses: expenses,
    );
  }
}
