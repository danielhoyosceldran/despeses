import 'package:drift/drift.dart' show ApplyInterceptor, QueryExecutor, QueryInterceptor, Value;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:despeses/core/providers/app_providers.dart';
import 'package:despeses/data/database.dart';
import 'package:despeses/domain/repositories/expense_repository.dart';
import 'package:despeses/main.dart';
import 'package:despeses/presentation/screens/expenses_screen.dart';
import 'package:despeses/presentation/widgets/app_top_bar.dart';
import 'package:despeses/presentation/widgets/day_grouped_list.dart';
import 'package:despeses/presentation/widgets/error_retry.dart';
import 'package:despeses/presentation/widgets/expense_row.dart';

/// Counts the SELECTs that list `expenses` rows of the whole history, and fails
/// them on demand.
class _ReadLog extends QueryInterceptor {
  var reads = 0;
  var failing = false;

  @override
  Future<List<Map<String, Object?>>> runSelect(QueryExecutor executor, String statement, List<Object?> args) {
    if (statement.contains('FROM "expenses"') && statement.contains('ORDER BY') && !statement.contains('WHERE')) {
      reads++;
      if (failing) throw StateError('read failed');
    }
    return super.runSelect(executor, statement, args);
  }
}

/// Keeps the rows last handed to a search.
class _SpyRepository extends ExpenseRepository {
  _SpyRepository(super.db);

  var searched = <UnmappedExpense>[];

  @override
  Stream<List<UnmappedExpense>> watchUnmapped({ExpenseFilters filters = const ExpenseFilters()}) =>
      super.watchUnmapped(filters: filters).map((rows) => searched = rows);
}

/// Characterization of the Transactions tab over a long history: what it does
/// today, pinned before its paging and search are optimized (see the Safety
/// Net Map in docs/TESTING.md).
void main() {
  late _ReadLog log;
  late AppDatabase db;
  final screen = find.byType(ExpensesScreen);
  final view = find.descendant(of: screen, matching: find.byType(CustomScrollView));

  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  ScrollPosition position(WidgetTester tester) => tester
      .state<ScrollableState>(find.descendant(of: view, matching: find.byType(Scrollable)).first)
      .position;

  ResultsSummaryHeader header(WidgetTester tester) =>
      tester.widget(find.descendant(of: screen, matching: find.byType(ResultsSummaryHeader, skipOffstage: false)));

  /// Items in the lazy list (rows, day headers and gaps): grows when a page
  /// is loaded. Unlike [header], it is there at any scroll offset.
  int itemCount(WidgetTester tester) => tester
      .widget<SliverList>(find.descendant(of: view, matching: find.byType(SliverList, skipOffstage: false)))
      .delegate
      .estimatedChildCount!;

  /// Ids of the rows loaded so far, in list order.
  List<String> loadedIds(WidgetTester tester) {
    final delegate = tester
        .widget<SliverList>(find.descendant(of: view, matching: find.byType(SliverList, skipOffstage: false)))
        .delegate as SliverChildBuilderDelegate;
    final context = tester.element(view);
    return [
      for (var i = 0; i < delegate.childCount!; i++)
        if (delegate.builder(context, i) case final ExpenseRow row) row.expense.id,
    ];
  }

  /// The [count] newest ids in the database.
  Future<List<String>> newest(int count) async {
    final all = await ExpenseRepository(db).listAll();
    return [for (final e in all.take(count)) e.id];
  }

  Future<void> loadNextPage(WidgetTester tester) async {
    position(tester).jumpTo(position(tester).maxScrollExtent);
    await settle(tester);
  }

  /// Opens the Transactions tab with the "This month" range lifted.
  Future<void> openWholeHistory(WidgetTester tester, {ExpenseRepository? repository}) async {
    await tester.pumpWidget(ProviderScope(
      overrides: [
        databaseProvider.overrideWithValue(db),
        if (repository != null) expenseRepositoryProvider.overrideWithValue(repository),
      ],
      child: const DespesesApp(),
    ));
    await settle(tester);
    await tester.tap(find.text('Transactions').first);
    await settle(tester);
    await tester.tap(find.descendant(of: screen, matching: find.byType(FilterChip)));
    await settle(tester);
  }

  Future<void> search(WidgetTester tester, String text) async {
    await tester.enterText(find.descendant(of: screen, matching: find.byType(TextField)), text);
    await settle(tester);
  }

  List<String> results(WidgetTester tester) => [for (final e in header(tester).expenses) e.id];

  Future<void> unmount(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 1));
  }

  setUp(() async {
    log = _ReadLog();
    db = AppDatabase(NativeDatabase.memory().interceptWith(log));
    // Row 0 is the oldest. Three rows a day, last year.
    final start = DateTime(DateTime.now().year - 1);
    await db.batch((batch) {
      for (var i = 0; i < 450; i++) {
        batch.insert(
          db.expenses,
          ExpensesCompanion.insert(
            id: 'row$i',
            amount: 100,
            currency: 'EUR',
            type: 'expense',
            date: DateTime(start.year, 1, 1 + i ~/ 3, i % 3),
            description: Value(i == 0 ? 'Oldest café' : 'Row $i'),
          ),
        );
      }
    });
  });

  tearDown(() async => db.close());

  testWidgets('opens on one page of rows, newest first, with totals of all of them', (tester) async {
    await openWholeHistory(tester);

    final h = header(tester);
    expect(h.expenses.length, ExpenseRepository.pageSize);
    expect(h.expenses.first.id, 'row449');
    expect(h.expenses.last.id, 'row350');
    expect(h.count, 450);
    expect(h.net, -45000);
    await unmount(tester);
  });

  testWidgets('a write while on the first page updates rows and totals', (tester) async {
    await openWholeHistory(tester);

    await ExpenseRepository(db).delete('row449');
    await settle(tester);

    final h = header(tester);
    expect(h.expenses.first.id, 'row448');
    expect(h.expenses.length, ExpenseRepository.pageSize);
    expect(h.count, 449);
    await unmount(tester);
  });

  testWidgets('searching looks at the whole history, and clearing goes back to one page', (tester) async {
    await openWholeHistory(tester);
    final field = find.descendant(of: screen, matching: find.byType(TextField));

    await tester.enterText(field, 'cafe');
    await settle(tester);
    expect(header(tester).expenses.map((e) => e.id), ['row0']);
    expect(header(tester).count, isNull, reason: 'a search derives its totals from the rows it holds');

    await tester.enterText(field, '');
    await settle(tester);
    expect(header(tester).expenses.length, ExpenseRepository.pageSize);
    expect(header(tester).count, 450);
    await unmount(tester);
  });

  testWidgets('a search matches titles, notes, amounts and what untitled rows are called, with their totals',
      (tester) async {
    final category = (await db.select(db.categories).get()).firstWhere((c) => c.name == 'category.expense.hygiene');
    final day = DateTime(DateTime.now().year - 1, 12);
    Future<void> insert(String id, int amount, String type,
            {String? description, String? notes, String? categoryId, int hour = 0}) =>
        db.into(db.expenses).insert(ExpensesCompanion.insert(
              id: id,
              amount: amount,
              currency: 'EUR',
              type: type,
              date: day.add(Duration(hours: hour)),
              // The same date and creation time: the id breaks the tie.
              createdAt: Value(day),
              description: Value(description),
              notes: Value(notes),
              categoryId: Value(categoryId),
            ));
    // Load the translations anew: the ones cached by an earlier test never
    // resolve in this one.
    rootBundle.clear();
    await insert('a', 1250, 'expense', description: 'Peluquería', notes: 'Col·legi Ñandú');
    await insert('b', 5000, 'income', description: 'Peluqueria 2');
    await insert('c', 300, 'expense', description: '  ', categoryId: category.id, hour: 5);
    await insert('d', 999900, 'refund');
    await openWholeHistory(tester);

    await search(tester, 'PELUQUERÍA');
    expect(results(tester), ['b', 'a']);
    expect(find.descendant(of: screen, matching: find.text('2 RESULTS')), findsOneWidget);
    // In the results header and again in their day's header.
    expect(find.descendant(of: screen, matching: find.textContaining('37.50')), findsNWidgets(2));

    for (final (text, ids) in [
      ('collegi nandu', ['a']),
      ('peluqueria >20', ['b']),
      ('12,50', ['a']),
      ('=3', ['c']),
      ('> 9000', ['d']),
      ('refund', ['d']),
      ('hygiene', ['c']),
      ('peluqueria nothing', <String>[]),
      ('row 449', ['row449']),
      ('cafe', ['row0']),
    ]) {
      await search(tester, text);
      expect(results(tester), ids, reason: text);
    }
    await unmount(tester);
  });

  testWidgets('a search over most of the history lists every match in order', (tester) async {
    await openWholeHistory(tester);
    await search(tester, 'row');
    expect(loadedIds(tester), (await newest(450)).take(449));
    expect(find.descendant(of: screen, matching: find.text('449 RESULTS')), findsOneWidget);
    await unmount(tester);
  });

  testWidgets('typing on refines the search without reading the database again', (tester) async {
    await openWholeHistory(tester);
    await search(tester, 'row 4');
    log.reads = 0;
    await search(tester, 'row 44');
    expect(results(tester).length, 14);
    await search(tester, 'row 449');
    expect(results(tester), ['row449']);
    expect(log.reads, 0);
    await unmount(tester);
  });

  testWidgets('a search only builds the rows it lists (TD-03)', (tester) async {
    final repo = _SpyRepository(db);
    int built() => repo.searched.where((row) => row.isMapped).length;
    await openWholeHistory(tester, repository: repo);

    await search(tester, 'row 44');
    expect(repo.searched.length, 450);
    expect(built(), 14);
    await search(tester, 'row 449');
    expect(built(), 14, reason: 'a narrower search reuses the ones it has');

    // A write reads the rows anew, and again builds only the matches.
    await repo.delete('row0');
    await settle(tester);
    expect(repo.searched.length, 449);
    expect(built(), 1);

    // Leaving the search does not build the whole history either.
    await search(tester, '');
    expect(built(), lessThanOrEqualTo(ExpenseRepository.pageSize + 1));
    expect(header(tester).count, 449);
    await unmount(tester);
  });

  testWidgets('writes made during a search show up without moving the list', (tester) async {
    await openWholeHistory(tester);
    final repo = ExpenseRepository(db);
    await search(tester, 'row');
    position(tester).jumpTo(2000);
    await settle(tester);

    await repo.delete('row10');
    final added = await repo.create(
        amountCents: 700, currency: 'EUR', type: 'expense', date: DateTime(DateTime.now().year - 1), description: 'Row new');
    await repo.create(
        amountCents: 700, currency: 'EUR', type: 'expense', date: DateTime(DateTime.now().year - 1), description: 'Other');
    await settle(tester);

    expect(position(tester).pixels, 2000);
    expect(loadedIds(tester).length, 449);
    expect(loadedIds(tester), contains(added));
    expect(loadedIds(tester), isNot(contains('row10')));

    await repo.update('row449', description: 'Renamed');
    await settle(tester);
    expect(loadedIds(tester), isNot(contains('row449')));
    await unmount(tester);
  });

  testWidgets('rows selected in a search are the ones deleted, and the search stays', (tester) async {
    await openWholeHistory(tester);
    await search(tester, 'row 44');
    AppTopBar bar() => tester.widget(find.descendant(of: screen, matching: find.byType(AppTopBar)));
    ExpenseRow row(String id) => tester.widget(
        find.descendant(of: screen, matching: find.byKey(ValueKey(id), skipOffstage: false)));

    row('row449').onLongPress!();
    await settle(tester);
    row('row447').onTap();
    await settle(tester);
    expect(bar().selectionCount, 2);
    bar().onDeleteSelection!();
    await settle(tester);
    await tester.tap(find.text('Confirm'));
    await settle(tester);

    expect(bar().selectionCount, 0);
    expect(results(tester).take(2), ['row448', 'row446']);
    expect(results(tester).length, 12);
    expect((await newest(450)).length, 448);
    await unmount(tester);
  });

  testWidgets('a hidden search reads nothing, and is up to date when coming back', (tester) async {
    await openWholeHistory(tester);
    await search(tester, 'row 44');
    await tester.tap(find.text('Dashboard').first);
    await settle(tester);
    log.reads = 0;
    await ExpenseRepository(db).delete('row449');
    await settle(tester);
    expect(log.reads, 0);

    await tester.tap(find.text('Transactions').first);
    await settle(tester);
    expect(results(tester).first, 'row448');
    expect(results(tester).length, 13);
    await unmount(tester);
  });

  testWidgets('a search that fails to read offers a retry that works', (tester) async {
    await openWholeHistory(tester);
    log.failing = true;
    await search(tester, 'cafe');
    expect(find.descendant(of: screen, matching: find.byType(ErrorRetry)), findsOneWidget);

    log.failing = false;
    await tester.tap(find.descendant(of: screen, matching: find.text('Retry')));
    await settle(tester);
    expect(results(tester), ['row0']);
    await unmount(tester);
  });

  testWidgets('starting and clearing a search, and changing the range, go back to the top', (tester) async {
    await openWholeHistory(tester);
    final field = find.descendant(of: screen, matching: find.byType(TextField));
    Future<void> scrollDown() async {
      position(tester).jumpTo(2000);
      await settle(tester);
      expect(position(tester).pixels, 2000);
    }

    await scrollDown();
    await tester.enterText(field, 'row');
    await settle(tester);
    expect(position(tester).pixels, 0);

    await scrollDown();
    await tester.enterText(field, '');
    await settle(tester);
    expect(position(tester).pixels, 0);

    await scrollDown();
    final chip = find.descendant(of: screen, matching: find.byType(FilterChip));
    await tester.tap(chip);
    await settle(tester);
    await tester.tap(chip);
    await settle(tester);
    expect(position(tester).pixels, 0);
    await unmount(tester);
  });

  testWidgets('pages load in order until the history ends, with no row repeated or skipped', (tester) async {
    await openWholeHistory(tester);
    var loaded = loadedIds(tester).length;
    while (loaded < 450) {
      await loadNextPage(tester);
      final ids = loadedIds(tester);
      expect(ids.length, greaterThan(loaded));
      expect(ids, await newest(ids.length));
      loaded = ids.length;
    }
    await loadNextPage(tester);
    expect(loadedIds(tester).length, 450);
    await unmount(tester);
  });

  testWidgets('writes made with several pages loaded show up, keeping pages and position', (tester) async {
    await openWholeHistory(tester);
    await loadNextPage(tester);
    final loaded = loadedIds(tester).length;
    final offset = position(tester).pixels;
    final repo = ExpenseRepository(db);

    // A deleted row leaves room for the next older one.
    await repo.delete('row300');
    await settle(tester);
    expect(loadedIds(tester), await newest(loaded));

    // A new row on top pushes the oldest one out.
    final added = await repo.create(
        amountCents: 700, currency: 'EUR', type: 'expense', date: DateTime(DateTime.now().year - 1, 12, 31));
    await settle(tester);
    expect(loadedIds(tester).first, added);
    expect(loadedIds(tester), await newest(loaded));
    expect(position(tester).pixels, closeTo(offset, 200));

    // And the page after that still follows on.
    await loadNextPage(tester);
    expect(loadedIds(tester).length, greaterThan(loaded));
    expect(loadedIds(tester), await newest(loadedIds(tester).length));
    await unmount(tester);
  });

  testWidgets('a write made while another tab is shown is there when coming back', (tester) async {
    await openWholeHistory(tester);
    await loadNextPage(tester);
    final loaded = loadedIds(tester).length;
    await tester.tap(find.text('Dashboard').first);
    await settle(tester);
    await ExpenseRepository(db).delete('row449');
    await settle(tester);

    await tester.tap(find.text('Transactions').first);
    await settle(tester);
    expect(loadedIds(tester).first, 'row448');
    expect(loadedIds(tester), await newest(loaded));
    await unmount(tester);
  });

  testWidgets('a selection survives loading pages, and deleting it removes only those rows', (tester) async {
    await openWholeHistory(tester);
    AppTopBar bar() => tester.widget(find.descendant(of: screen, matching: find.byType(AppTopBar)));
    Future<void> select(String id, {required bool first}) async {
      final row = tester.widget<ExpenseRow>(
          find.descendant(of: screen, matching: find.byKey(ValueKey(id), skipOffstage: false)));
      first ? row.onLongPress!() : row.onTap();
      await settle(tester);
    }

    await select('row449', first: true);
    await loadNextPage(tester);
    await loadNextPage(tester);
    expect(bar().selectionCount, 1);
    final last = tester.widgetList<ExpenseRow>(find.descendant(of: screen, matching: find.byType(ExpenseRow))).last;
    final other = last.expense.id;
    await select(other, first: false);
    expect(bar().selectionCount, 2);

    bar().onDeleteSelection!();
    await settle(tester);
    await tester.tap(find.text('Confirm'));
    await settle(tester);

    expect(bar().selectionCount, 0);
    final kept = await newest(450);
    expect(kept.length, 448);
    expect(kept, isNot(contains('row449')));
    expect(kept, isNot(contains(other)));
    expect(loadedIds(tester), kept.take(loadedIds(tester).length));
    await unmount(tester);
  });

  testWidgets('loading a page during a fling keeps scrolling from the same place (TD-01)', (tester) async {
    await openWholeHistory(tester);

    final onePage = itemCount(tester);
    var before = 0.0;
    var after = 0.0;
    var loading = false;
    for (var i = 0; i < 10 && !loading; i++) {
      await tester.fling(view, const Offset(0, -600), 6000);
      for (var f = 0; f < 80; f++) {
        before = position(tester).pixels;
        await tester.pump(const Duration(milliseconds: 16));
        after = position(tester).pixels;
        loading = after < before || itemCount(tester) > onePage;
        if (loading) break;
      }
    }

    expect(before, greaterThan(3000));
    expect(after, greaterThanOrEqualTo(before));

    // The fling also goes on over the new page instead of stopping dead.
    await settle(tester);
    expect(itemCount(tester), greaterThan(onePage));
    expect(position(tester).pixels, greaterThan(before));
    await unmount(tester);
  });
}
