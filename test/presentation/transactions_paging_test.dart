import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:despeses/core/providers/app_providers.dart';
import 'package:despeses/data/database.dart';
import 'package:despeses/domain/repositories/expense_repository.dart';
import 'package:despeses/main.dart';
import 'package:despeses/presentation/screens/expenses_screen.dart';
import 'package:despeses/presentation/widgets/day_grouped_list.dart';

/// Characterization of the Transactions tab over a long history: what it does
/// today, pinned before its paging and search are optimized (see the Safety
/// Net Map in docs/TESTING.md).
void main() {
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

  /// Opens the Transactions tab with the "This month" range lifted.
  Future<void> openWholeHistory(WidgetTester tester) async {
    await tester.pumpWidget(ProviderScope(
      overrides: [databaseProvider.overrideWithValue(db)],
      child: const DespesesApp(),
    ));
    await settle(tester);
    await tester.tap(find.text('Transactions').first);
    await settle(tester);
    await tester.tap(find.descendant(of: screen, matching: find.byType(FilterChip)));
    await settle(tester);
  }

  Future<void> unmount(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 1));
  }

  setUp(() async {
    db = AppDatabase(NativeDatabase.memory());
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
