import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:despeses/core/providers/app_providers.dart';
import 'package:despeses/data/database.dart';
import 'package:despeses/domain/repositories/analytics/analytics_events.dart';
import 'package:despeses/presentation/screens/analytics/analytics_data_providers.dart';

/// Rows returned by each SELECT on `expenses`.
class _ReadLog extends QueryInterceptor {
  final reads = <int>[];

  @override
  Future<List<Map<String, Object?>>> runSelect(QueryExecutor executor, String statement, List<Object?> args) async {
    final rows = await super.runSelect(executor, statement, args);
    if (statement.contains('FROM "expenses"')) reads.add(rows.length);
    return rows;
  }
}

/// Characterization of everything the Analytics event section shows, pinned at
/// the provider so its queries can be merged without changing the figures.
void main() {
  late _ReadLog log;
  late AppDatabase db;
  late ProviderContainer container;

  Future<void> add(String id, int amount, String type, DateTime date, {String? eventId = 'trip'}) =>
      db.into(db.expenses).insert(ExpensesCompanion.insert(
            id: id,
            amount: amount,
            currency: 'EUR',
            type: type,
            date: date,
            eventId: Value(eventId),
          ));

  Future<EventSummary> read({DateTime? startsAt, DateTime? endsAt}) => container.read(
      eventSectionProvider((eventId: 'trip', startsAt: startsAt, endsAt: endsAt, currency: 'EUR')).future);

  setUp(() async {
    log = _ReadLog();
    db = AppDatabase(NativeDatabase.memory().interceptWith(log));
    container = ProviderContainer(overrides: [databaseProvider.overrideWithValue(db)]);
    await db.into(db.events).insert(EventsCompanion.insert(id: 'trip', name: 'Trip'));
    await db.into(db.events).insert(EventsCompanion.insert(id: 'other', name: 'Other'));
    await add('late', 100, 'expense', DateTime(2025, 6, 20));
    await add('first', 600, 'expense', DateTime(2025, 6, 2));
    await add('refund', 150, 'refund', DateTime(2025, 6, 3));
    await add('saving', 300, 'ahorro', DateTime(2025, 6, 4));
    await add('income', 50, 'income', DateTime(2025, 6, 5));
    await add('elsewhere', 999, 'expense', DateTime(2025, 6, 2), eventId: 'other');
    await add('scheduled', 777, 'expense', DateTime(DateTime.now().year + 1, 6, 2));
  });

  tearDown(() async {
    container.dispose();
    await db.close();
  });

  test('an event with dates', () async {
    final data = await read(startsAt: DateTime(2025, 6, 1), endsAt: DateTime(2025, 6, 5));

    expect(data.total, 550, reason: 'expense minus refund; savings and income are not a cost');
    expect(data.savings, 300);
    expect(data.perDay, closeTo(110, 1e-9));
    expect(data.outOfRange, 1);
    expect(data.expenses.map((e) => e.id), ['late', 'income', 'saving', 'refund', 'first']);
    expect(data.timeline, [
      (DateTime(2025, 6, 2), 600),
      (DateTime(2025, 6, 3), 450),
      (DateTime(2025, 6, 4), 450),
      (DateTime(2025, 6, 5), 450),
      (DateTime(2025, 6, 20), 550),
    ]);
  });

  test('an event without dates has no cost per day and nothing out of range', () async {
    final data = await read();

    expect(data.total, 550);
    expect(data.perDay, isNull);
    expect(data.outOfRange, 0);
  });

  test('reads the transactions of the event once (TD-04)', () async {
    await read(startsAt: DateTime(2025, 6, 1), endsAt: DateTime(2025, 6, 5));

    expect(log.reads, [5]);
  });
}
