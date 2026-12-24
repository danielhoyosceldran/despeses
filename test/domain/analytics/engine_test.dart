import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:uuid/uuid.dart';
import 'package:despeses/data/database.dart';
import 'package:despeses/domain/repositories/analytics/analytics_math.dart';
import 'package:despeses/domain/repositories/analytics/analytics_tags.dart';

const _uuid = Uuid();

void main() {
  late AppDatabase db;

  setUp(() => db = AppDatabase(NativeDatabase.memory()));
  tearDown(() async => db.close());

  Future<void> add(
    int amount,
    String type,
    DateTime date, {
    List<String> tagIds = const [],
  }) async {
    final id = _uuid.v4();
    await db.into(db.expenses).insert(ExpensesCompanion.insert(
          id: id,
          amount: amount,
          currency: 'EUR',
          type: type,
          date: date,
        ));
    for (final t in tagIds) {
      await db.into(db.expenseTags).insert(ExpenseTagsCompanion.insert(expenseId: id, tagId: t));
    }
  }

  group('tags', () {
    test('coverageGap is the fraction of untagged spend transactions', () async {
      final tags = await db.select(db.tags).get();
      await add(100, 'expense', DateTime(2026, 3, 1), tagIds: [tags.first.id]);
      await add(100, 'expense', DateTime(2026, 3, 2)); // untagged
      final t = TagAnalytics(db);
      expect(await t.coverageGap(DateRange.month(DateTime(2026, 3)), 'EUR'), closeTo(0.5, 1e-9));
    });

    test('byTag counts a multi-tag expense fully in each tag', () async {
      final tags = await db.select(db.tags).get();
      await add(500, 'expense', DateTime(2026, 3, 1), tagIds: [tags[0].id, tags[1].id]);
      final t = TagAnalytics(db);
      final slices = await t.byTag(DateRange.month(DateTime(2026, 3)), 'EUR');
      final byId = {for (final s in slices) s.tagId: s.amountCents};
      expect(byId[tags[0].id], 500);
      expect(byId[tags[1].id], 500);
    });
  });
}
