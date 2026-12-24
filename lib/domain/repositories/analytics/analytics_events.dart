import 'package:drift/drift.dart';

import '../../../data/database.dart';
import 'analytics_category.dart';
import 'analytics_math.dart';

/// Every figure of an event/project, worked out from a single read of its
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

  /// Savings (`ahorro`) set aside under the event/project, shown apart from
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

/// Event/Project spend analytics (Analytics › Eventos y Proyectos, section A6).
/// A "scope" is exactly one of an event or a project id.
class EventAnalytics {
  EventAnalytics(this._db);

  final AppDatabase _db;

  Future<List<Expense>> _scopeExpenses({String? eventId, String? projectId}) {
    // Scheduled (future-dated) rows don't count until their day.
    final q = _db.select(_db.expenses)..where((e) => e.date.isSmallerThanValue(scheduledFrom()));
    if (eventId != null) {
      q.where((e) => e.eventId.equals(eventId));
    } else if (projectId != null) {
      q.where((e) => e.projectId.equals(projectId));
    }
    return q.get();
  }

  /// All the figures of the event/project; [startsAt] and [endsAt] are its
  /// dates, if it has them.
  Future<EventSummary> summary({
    String? eventId,
    String? projectId,
    DateTime? startsAt,
    DateTime? endsAt,
  }) async {
    final expenses = await _scopeExpenses(eventId: eventId, projectId: projectId)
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

  /// A6.4 — spend by (expense) category within the event/project.
  Future<List<CategorySlice>> categoryBreakdown({String? eventId, String? projectId}) async {
    final expenses = (await _scopeExpenses(eventId: eventId, projectId: projectId))
        .where((e) => e.type == 'expense')
        .toList();
    final byCategory = <String?, int>{};
    final countByCategory = <String?, int>{};
    for (final e in expenses) {
      byCategory[e.categoryId] = (byCategory[e.categoryId] ?? 0) + e.amount;
      countByCategory[e.categoryId] = (countByCategory[e.categoryId] ?? 0) + 1;
    }
    return [
      for (final entry in byCategory.entries)
        if (entry.key != null && entry.value != 0)
          CategorySlice(categoryId: entry.key!, amountCents: entry.value, count: countByCategory[entry.key] ?? 0),
    ];
  }
}
