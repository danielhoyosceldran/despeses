import 'package:drift/drift.dart' hide isNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:uuid/uuid.dart';
import 'package:despeses/data/database.dart';
import 'package:despeses/domain/repositories/budget_repository.dart';
import 'package:despeses/domain/repositories/category_repository.dart';

const _uuid = Uuid();

void main() {
  late AppDatabase db;
  late CategoryRepository categories;
  late BudgetRepository budgets;

  setUp(() {
    db = AppDatabase(NativeDatabase.memory());
    categories = CategoryRepository(db);
    budgets = BudgetRepository(db, categories);
  });

  tearDown(() async => db.close());

  Future<String> addExpense({
    required int amount,
    required String type,
    required DateTime date,
    String? categoryId,
  }) async {
    final id = _uuid.v4();
    await db.into(db.expenses).insert(
          ExpensesCompanion.insert(
            id: id,
            amount: amount,
            currency: 'EUR',
            type: type,
            date: date,
            categoryId: Value(categoryId),
          ),
        );
    return id;
  }

  test('monthly budget sums expense minus refund for one month, ignores income, recurses into subcategories',
      () async {
    final root = (await categories.listAll()).first;
    final childId = await categories.create(name: 'sub', parentId: root.id);

    await addExpense(amount: 1000, type: 'expense', date: DateTime(2026, 2, 5), categoryId: root.id);
    await addExpense(amount: 500, type: 'expense', date: DateTime(2026, 2, 10), categoryId: childId);
    await addExpense(amount: 200, type: 'refund', date: DateTime(2026, 2, 6), categoryId: childId);
    await addExpense(amount: 9999, type: 'income', date: DateTime(2026, 2, 7), categoryId: root.id);
    // Other months are excluded from a monthly budget's single-month window.
    await addExpense(amount: 7777, type: 'expense', date: DateTime(2026, 1, 5), categoryId: root.id);
    await addExpense(amount: 8888, type: 'expense', date: DateTime(2026, 3, 5), categoryId: root.id);

    final budgetId = await budgets.create(
      name: 'Food monthly',
      categoryId: root.id,
      amountCents: 5000,
      currency: 'EUR',
      budgetType: 'monthly',
    );
    final budget = (await budgets.listAll()).firstWhere((b) => b.id == budgetId);

    expect((await budgets.progressFor([budget], inMonth: DateTime(2026, 2, 15)))[budget.id], 1000 + 500 - 200);
  });

  test('range budget only counts expenses within its month window', () async {
    final root = (await categories.listAll()).first;
    await addExpense(amount: 100, type: 'expense', date: DateTime(2026, 1, 15), categoryId: root.id);
    await addExpense(amount: 200, type: 'expense', date: DateTime(2026, 3, 15), categoryId: root.id);
    await addExpense(amount: 300, type: 'expense', date: DateTime(2026, 6, 15), categoryId: root.id);

    final budgetId = await budgets.create(
      name: 'Q1',
      categoryId: root.id,
      amountCents: 1000,
      currency: 'EUR',
      budgetType: 'range',
      startsMonth: '2026-01',
      endsMonth: '2026-03',
    );
    final budget = (await budgets.listAll()).firstWhere((b) => b.id == budgetId);

    expect((await budgets.progressFor([budget]))[budget.id], 300);
  });

  test('create rejects zero or multiple dimensions set', () async {
    final root = (await categories.listAll()).first;
    expect(
      () => budgets.create(name: 'x', amountCents: 100, currency: 'EUR', budgetType: 'monthly'),
      throwsArgumentError,
    );
    expect(
      () => budgets.create(
        name: 'x',
        categoryId: root.id,
        tagId: 'whatever',
        amountCents: 100,
        currency: 'EUR',
        budgetType: 'monthly',
      ),
      throwsArgumentError,
    );
  });

  test('create rejects a range budget missing either bound', () async {
    final root = (await categories.listAll()).first;
    expect(
      () => budgets.create(
        name: 'x',
        categoryId: root.id,
        amountCents: 100,
        currency: 'EUR',
        budgetType: 'range',
        startsMonth: '2026-01',
      ),
      throwsArgumentError,
    );
    expect(
      () => budgets.create(
        name: 'x',
        categoryId: root.id,
        amountCents: 100,
        currency: 'EUR',
        budgetType: 'range',
        startsMonth: '2026-03',
        endsMonth: '2026-01',
      ),
      throwsArgumentError,
    );
  });

  test('updateNameAndAmount only touches name/amount, never the dimension (locked in edit, plan §3.2)', () async {
    final root = (await categories.listAll()).first;
    final id = await budgets.create(
      name: 'Original',
      categoryId: root.id,
      amountCents: 1000,
      currency: 'EUR',
      budgetType: 'monthly',
    );

    await budgets.updateNameAndAmount(id, name: 'Renamed', amountCents: 2000);

    final updated = (await budgets.listAll()).firstWhere((b) => b.id == id);
    expect(updated.name, 'Renamed');
    expect(updated.amount, 2000);
    expect(updated.categoryId, root.id);
    expect(updated.budgetType, 'monthly');
  });

  test('monthly budgets are active from their creation month onward', () {
    final fakeBudget = Budget(
      id: 'x',
      name: 'x',
      amount: 100,
      currency: 'EUR',
      budgetType: 'monthly',
      createdAt: DateTime(2026, 3, 20, 18),
      updatedAt: DateTime(2026, 3, 20, 18),
    );
    expect(budgets.isActiveForMonth(fakeBudget, '2020-01'), isFalse);
    expect(budgets.isActiveForMonth(fakeBudget, '2026-02'), isFalse);
    expect(budgets.isActiveForMonth(fakeBudget, '2026-03'), isTrue);
    expect(budgets.isActiveForMonth(fakeBudget, '2099-12'), isTrue);
  });

  test('range budgets are active only inside their month window', () async {
    final root = (await categories.listAll()).first;
    final id = await budgets.create(
      name: 'Q1',
      categoryId: root.id,
      amountCents: 1000,
      currency: 'EUR',
      budgetType: 'range',
      startsMonth: '2026-01',
      endsMonth: '2026-03',
    );
    final budget = (await budgets.listAll()).firstWhere((b) => b.id == id);
    expect(budgets.isActiveForMonth(budget, '2025-12'), isFalse);
    expect(budgets.isActiveForMonth(budget, '2026-01'), isTrue);
    expect(budgets.isActiveForMonth(budget, '2026-03'), isTrue);
    expect(budgets.isActiveForMonth(budget, '2026-04'), isFalse);
  });

  test('the movements of a budget add up to its spent figure, whatever it tracks', () async {
    final root = (await categories.listAll()).firstWhere((c) => c.type == 'expense');
    final child = await categories.create(name: 'sub', parentId: root.id);
    await db.into(db.tagGroups).insert(TagGroupsCompanion.insert(id: 'tg', name: 'Group'));
    await db.into(db.tags).insert(TagsCompanion.insert(id: 't', name: 'Tag', tagGroupId: 'tg'));
    await db.into(db.events).insert(EventsCompanion.insert(id: 'ev', name: 'Trip'));
    await db.into(db.projects).insert(ProjectsCompanion.insert(id: 'pr', name: 'House'));
    final now = DateTime.now();
    final month = DateTime(now.year, now.month);
    final before = DateTime(now.year, now.month - 1, 10);

    Future<void> addAll(int amount, String type, DateTime date, {bool tracked = true}) async {
      final id = await addExpense(amount: amount, type: type, date: date, categoryId: tracked ? child : null);
      if (!tracked) return;
      await (db.update(db.expenses)..where((e) => e.id.equals(id)))
          .write(const ExpensesCompanion(eventId: Value('ev'), projectId: Value('pr')));
      await db.into(db.expenseTags).insert(ExpenseTagsCompanion.insert(expenseId: id, tagId: 't'));
    }

    await addAll(1000, 'expense', month);
    await addAll(300, 'refund', month);
    await addAll(5000, 'income', month);
    await addAll(400, 'ahorro', month);
    await addAll(70, 'expense', before);
    await addAll(9999, 'expense', DateTime(now.year, now.month, now.day + 1));
    await addAll(8888, 'expense', month, tracked: false);

    for (final type in ['monthly', 'range']) {
      for (final (category, tag, project, event) in [
        (root.id, null, null, null),
        (null, 't', null, null),
        (null, null, 'pr', null),
        (null, null, null, 'ev'),
      ]) {
        final id = await budgets.create(
          name: type,
          categoryId: category,
          tagId: tag,
          projectId: project,
          eventId: event,
          amountCents: 5000,
          currency: 'EUR',
          budgetType: type,
          startsMonth: monthKeyOf(before),
          endsMonth: monthKeyOf(now),
        );
        final data = (await budgets.watchMovements(id, month).first)!;
        final spent = await budgets.progressFor([data.budget], inMonth: month);
        expect(data.spent, spent[id]);
        expect(data.spent, type == 'monthly' ? 700 : 770);
        expect(data.expenses, hasLength(type == 'monthly' ? 2 : 3));
        expect(data.monthTotals.length, type == 'monthly' ? 6 : 0);
        if (type == 'monthly') expect(data.monthTotals.last, (month, 700));
        if (type == 'monthly') expect(data.monthTotals[4].$2, 70);
      }
    }
    expect(await budgets.watchMovements('gone', month).first, isNull);
  });
}
