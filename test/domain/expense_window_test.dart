import 'dart:async';

import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:despeses/data/database.dart';
import 'package:despeses/domain/repositories/category_repository.dart';
import 'package:despeses/domain/repositories/expense_repository.dart';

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

/// The live, page-by-page window behind the Transactions tab (TD-02).
void main() {
  const page = ExpenseRepository.pageSize;
  late _ReadLog log;
  late AppDatabase db;
  late ExpenseRepository repo;
  late ExpenseWindow window;
  late StreamSubscription<List<Expense>> sub;
  late List<List<Expense>> emissions;

  Future<void> seed(int count, {String? categoryId}) => db.batch((batch) {
        for (var i = 0; i < count; i++) {
          batch.insert(
            db.expenses,
            ExpensesCompanion.insert(
              id: 'row$i',
              amount: 100,
              currency: 'EUR',
              type: 'expense',
              // Many rows share a date, so pages split ties.
              date: DateTime(2025, 1, 1 + i ~/ 30),
              categoryId: Value(categoryId),
            ),
          );
        }
      });

  void listen([ExpenseFilters filters = const ExpenseFilters()]) {
    emissions = [];
    window = repo.watchWindow(filters);
    sub = window.stream.listen(emissions.add);
  }

  Future<List<String>> newest(int count) async => [for (final e in (await repo.listAll()).take(count)) e.id];
  List<String> shown() => [for (final e in emissions.last) e.id];

  setUp(() {
    log = _ReadLog();
    db = AppDatabase(NativeDatabase.memory().interceptWith(log));
    repo = ExpenseRepository(db);
  });

  tearDown(() async {
    await sub.cancel();
    await db.close();
  });

  test('each page reads only its own rows, however many are loaded', () async {
    await seed(4 * page + 50);
    listen();
    await pumpEventQueue();
    for (var i = 0; i < 4; i++) {
      expect(window.hasMore, isTrue);
      window.loadMore();
      await pumpEventQueue();
    }

    expect(log.reads, [page, page, page, page, 50]);
    expect(shown(), await newest(4 * page + 50));
    expect(window.hasMore, isFalse);

    log.reads.clear();
    window.loadMore();
    await pumpEventQueue();
    expect(log.reads, isEmpty, reason: 'nothing left to load');
  });

  test('several requests at once load a single page', () async {
    await seed(5 * page);
    listen();
    await pumpEventQueue();
    window
      ..loadMore()
      ..loadMore()
      ..loadMore();
    await pumpEventQueue();

    expect(shown().length, 2 * page);
  });

  test('a write that lands while a page loads is not lost', () async {
    await seed(5 * page);
    listen();
    await pumpEventQueue();
    window.loadMore();
    await repo.delete('row${5 * page - 1}');
    await pumpEventQueue();

    expect(shown(), await newest(2 * page));
  });

  test('deleting everything while a page loads leaves an empty list', () async {
    await seed(2 * page);
    listen();
    await pumpEventQueue();
    final deleting = repo.deleteMany([for (var i = 0; i < 2 * page; i++) 'row$i']);
    window.loadMore();
    await deleting;
    await pumpEventQueue();

    expect(shown(), isEmpty);
    expect(window.hasMore, isFalse);
  });

  test('writes are not followed while nobody listens, and are read on return', () async {
    await seed(3 * page);
    listen();
    await pumpEventQueue();
    window.loadMore();
    await pumpEventQueue();
    await sub.cancel();
    log.reads.clear();

    await repo.delete('row${3 * page - 1}');
    await pumpEventQueue();
    expect(log.reads, isEmpty);

    sub = window.stream.listen(emissions.add);
    await pumpEventQueue();
    expect(shown(), await newest(2 * page));
  });

  test('follows the category it filters by', () async {
    final category = (await db.select(db.categories).get()).firstWhere((c) => c.name == 'category.expense.hygiene');
    await seed(10, categoryId: category.id);
    listen(ExpenseFilters(categoryIds: {category.id}));
    await pumpEventQueue();
    expect(shown().length, 10);

    await CategoryRepository(db).delete(category.id);
    await pumpEventQueue();
    expect(shown(), isEmpty);
  });
}
