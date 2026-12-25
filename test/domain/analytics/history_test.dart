import 'package:drift/drift.dart' hide isNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:despeses/data/database.dart';
import 'package:despeses/domain/repositories/analytics/analytics_history.dart';

void main() {
  late AppDatabase db;
  late HistoryAnalytics history;
  var n = 0;

  setUp(() async {
    db = AppDatabase(NativeDatabase.memory());
    history = HistoryAnalytics(db);
    for (final id in ['food', 'fun', 'home']) {
      await db.into(db.categories).insert(CategoriesCompanion.insert(id: id, name: id, type: const Value('expense')));
    }
  });
  tearDown(() async => db.close());

  Future<void> add(int cents, DateTime date, {String? category = 'food', String type = 'expense', String? tag}) async {
    final id = 'e${n++}';
    await db.into(db.expenses).insert(ExpensesCompanion.insert(
        id: id, amount: cents, currency: 'EUR', type: type, date: date, categoryId: Value(category)));
    if (tag != null) await db.into(db.expenseTags).insert(ExpenseTagsCompanion.insert(expenseId: id, tagId: tag));
  }

  final now = DateTime(2025, 6, 10, 18);

  test('blocks of six months end at the current one and go back from it', () {
    List<int> block(DateTime m) => [for (final d in monthBlock(m, now: now)) d.year * 100 + d.month];
    const last = [202501, 202502, 202503, 202504, 202505, 202506];
    expect(block(DateTime(2025, 6)), last);
    expect(block(DateTime(2025, 1)), last);
    expect(block(DateTime(2024, 12)), [202407, 202408, 202409, 202410, 202411, 202412]);
    expect(block(DateTime(2025, 7)).last, 202507);
  });

  test('a month in progress is compared with the same days of the earlier ones', () async {
    await add(1000, DateTime(2025, 5, 10, 23));
    await add(5000, DateTime(2025, 5, 11));
    await add(3000, DateTime(2025, 6, 10));
    await add(400, DateTime(2025, 6, 2), type: 'refund', category: null);
    await add(9999, DateTime(2025, 6, 3), type: 'ahorro', category: null);

    final h = await history.of(DateTime(2025, 6), 'EUR', now: now);
    expect(h.inProgress, isTrue);
    expect(h.previous, 1000);
    expect(h.spentIn(DateTime(2025, 6)), 2600, reason: 'refunds subtract, savings are not spending');
    expect(h.refunds, 400);
    expect(h.spentIn(DateTime(2025, 5)), 6000, reason: 'the columns show whole months');

    final may = await history.of(DateTime(2025, 5), 'EUR', now: now);
    expect(may.inProgress, isFalse);
    expect(may.previous, isNull, reason: 'nothing was recorded before May');
  });

  test('a day the earlier month does not have compares with all of it', () async {
    await add(700, DateTime(2025, 2, 28, 12));
    final h = await history.of(DateTime(2025, 3), 'EUR', now: DateTime(2025, 3, 31));
    expect(h.previous, 700);
  });

  test('averages count empty months, but not the ones before the first use', () async {
    await add(3000, DateTime(2025, 3, 5), category: 'home');
    await add(6000, DateTime(2025, 5, 5));
    final h = await history.of(DateTime(2025, 6), 'EUR', now: now);
    expect(h.averageOf({'food'}), 2000, reason: 'March, April and May');
    expect(h.monthlyAverageOf({'food'}, now: now), 2000);

    final april = await history.of(DateTime(2025, 4), 'EUR', now: now);
    expect(april.averageOf({'food'}), isNull, reason: 'one month is not an average');
    expect(april.previous, 3000);
  });

  test('changes are the largest ones away from the average', () async {
    for (final m in [4, 5]) {
      await add(50000, DateTime(2025, m, 1), category: 'home');
      await add(10000, DateTime(2025, m, 2));
      await add(8000, DateTime(2025, m, 3), category: 'fun');
    }
    await add(55000, DateTime(2025, 6, 1), category: 'home');
    await add(19000, DateTime(2025, 6, 2));
    final h = await history.of(DateTime(2025, 6), 'EUR', now: now);
    expect(
      h.changes({'home': {'home'}, 'food': {'food'}, 'fun': {'fun'}}),
      [('food', 9000), ('fun', -8000)],
      reason: 'home moved 50 €, only a tenth of what is usual',
    );
  });

  test('spent under a tag per month', () async {
    final group = (await db.select(db.tagGroups).get()).firstOrNull?.id ?? 'g';
    if (group == 'g') await db.into(db.tagGroups).insert(TagGroupsCompanion.insert(id: 'g', name: 'g'));
    await db.into(db.tags).insert(TagsCompanion.insert(id: 't', name: 't', tagGroupId: group));
    await add(500, DateTime(2025, 5, 5), tag: 't');
    await add(900, DateTime(2025, 5, 6));
    await add(200, DateTime(2025, 5, 7), tag: 't', type: 'refund', category: null);
    final totals = await history.ofTag('t', DateTime(2025, 6), 'EUR', now: now);
    expect([for (final (_, cents) in totals) cents], [0, 0, 0, 0, 300, 0]);
  });
}
