import 'package:drift/drift.dart' hide isNull, isNotNull, Column;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:despeses/core/providers/app_providers.dart';
import 'package:despeses/data/database.dart';
import 'package:despeses/main.dart';
import 'package:despeses/presentation/screens/budgets_screen.dart';

void main() {
  late AppDatabase db;
  late String food;
  late String savings;

  setUp(() async {
    // Texts cached by an earlier test never arrive in the next one.
    rootBundle.clear();
    db = AppDatabase(NativeDatabase.memory());
    await db.select(db.profile).get();
    await db.update(db.profile).write(const ProfileCompanion(language: Value('en')));
    final categories = await db.select(db.categories).get();
    food = categories.firstWhere((c) => c.type == 'expense').id;
    savings = categories.firstWhere((c) => c.type == 'ahorro').id;
  });

  tearDown(() async => db.close());

  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 15; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  Future<void> add(String id, String type, int amount, String category) =>
      db.into(db.expenses).insert(ExpensesCompanion.insert(
            id: id,
            amount: amount,
            currency: 'EUR',
            type: type,
            date: DateTime.now(),
            categoryId: Value(category),
          ));

  testWidgets('shows what is left, what is over and live goals', (tester) async {
    await db.into(db.budgets).insert(BudgetsCompanion.insert(
        id: 'b', name: 'Groceries', categoryId: Value(food), amount: 10000, currency: 'EUR', budgetType: 'monthly'));
    await db.into(db.budgets).insert(BudgetsCompanion.insert(
        id: 'old',
        name: 'Old trip',
        categoryId: Value(food),
        amount: 5000,
        currency: 'EUR',
        budgetType: 'range',
        startsMonth: const Value('2020-01'),
        endsMonth: const Value('2020-02')));
    await db.into(db.savingsGoals).insert(SavingsGoalsCompanion.insert(
        id: 'g', name: 'Japan', categoryId: savings, targetAmount: 100000, currency: 'EUR'));
    await add('e1', 'expense', 4000, food);

    await tester.pumpWidget(ProviderScope(
      overrides: [databaseProvider.overrideWithValue(db)],
      child: const DespesesApp(),
    ));
    await settle(tester);
    await tester.tap(find.text('Budgets').last);
    await settle(tester);
    final screen = find.byType(BudgetsScreen);
    Finder inScreen(String text) => find.descendant(of: screen, matching: find.text(text));

    expect(inScreen('€60.00'), findsOneWidget);
    expect(inScreen('left'), findsOneWidget);
    expect(inScreen('€40.00 of €100.00'), findsOneWidget);
    expect(inScreen('Old trip'), findsNothing);
    expect(inScreen('1 of 1'), findsOneWidget);
    expect(inScreen('within the limit'), findsOneWidget);

    await add('e2', 'expense', 8000, food);
    await settle(tester);
    expect(inScreen('€20.00'), findsOneWidget);
    expect(inScreen('over'), findsOneWidget);
    expect(inScreen('0 of 1'), findsOneWidget);

    // A search without matches says so instead of claiming there are none.
    final search = find.descendant(of: screen, matching: find.byType(TextField));
    await tester.enterText(search, 'zzz');
    await settle(tester);
    expect(inScreen('No matching budgets'), findsOneWidget);
    await tester.tap(find.byTooltip('Clear search'));
    await settle(tester);
    expect(inScreen('Groceries'), findsOneWidget);

    await tester.tap(find.byTooltip('Show expired'));
    await settle(tester);
    expect(inScreen('Expired'), findsOneWidget);
    expect(inScreen('Old trip'), findsOneWidget);
    expect(inScreen('unspent'), findsOneWidget);
    expect(inScreen('Groceries'), findsNothing);
    await tester.tap(find.byTooltip('Show active'));
    await settle(tester);

    // Goals follow new savings without a reload.
    await tester.tap(inScreen('Goals'));
    await settle(tester);
    expect(inScreen('€1,000.00'), findsOneWidget);
    expect(inScreen('to go'), findsOneWidget);
    expect(inScreen('goal in progress'), findsOneWidget);
    await add('s1', 'ahorro', 25000, savings);
    await settle(tester);
    expect(inScreen('€750.00'), findsOneWidget);
    expect(inScreen('€250.00 of €1,000.00'), findsOneWidget);
    await add('s2', 'ahorro', 75000, savings);
    await settle(tester);
    expect(inScreen('Japan'), findsNothing, reason: 'a reached goal moves to the completed ones');
    expect(inScreen('No savings goals yet.'), findsOneWidget);
    expect(find.descendant(of: screen, matching: find.byType(TextField)), findsNothing, reason: 'nothing to search');
    await tester.tap(find.byTooltip('Show completed'));
    await settle(tester);
    expect(inScreen('Japan'), findsOneWidget);
    expect(inScreen('reached'), findsOneWidget);
    expect(tester.takeException(), isNull);

    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 31));
  });

  testWidgets('hidden, it ignores writes, and is up to date when coming back', (tester) async {
    await db.into(db.budgets).insert(BudgetsCompanion.insert(
        id: 'b', name: 'Groceries', categoryId: Value(food), amount: 10000, currency: 'EUR', budgetType: 'monthly'));
    await db.into(db.savingsGoals).insert(SavingsGoalsCompanion.insert(
        id: 'g', name: 'Japan', categoryId: savings, targetAmount: 100000, currency: 'EUR'));

    await tester.pumpWidget(ProviderScope(
      overrides: [databaseProvider.overrideWithValue(db)],
      child: const DespesesApp(),
    ));
    await settle(tester);
    await tester.tap(find.text('Budgets').last);
    await settle(tester);
    Finder inScreen(String text) => find.descendant(
        of: find.byType(BudgetsScreen, skipOffstage: false), matching: find.text(text, skipOffstage: false));
    expect(inScreen('€100.00'), findsOneWidget);

    await tester.tap(find.text('Month').last);
    await settle(tester);
    await add('e1', 'expense', 4000, food);
    await add('s1', 'ahorro', 25000, savings);
    await settle(tester);
    expect(inScreen('€100.00'), findsOneWidget, reason: 'the hidden screen was rebuilt by a write');

    await tester.tap(find.text('Budgets').last);
    await tester.pump();
    expect(find.descendant(of: find.byType(BudgetsScreen), matching: find.byType(CircularProgressIndicator)),
        findsNothing);
    await settle(tester);
    expect(inScreen('€60.00'), findsOneWidget);
    await tester.tap(inScreen('Goals'));
    await settle(tester);
    expect(inScreen('€750.00'), findsOneWidget);

    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 1));
  });
}
