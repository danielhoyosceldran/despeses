import 'dart:typed_data';

import 'package:despeses/data/database.dart';
import 'package:despeses/domain/repositories/category_repository.dart';
import 'package:despeses/domain/repositories/expense_repository.dart';
import 'package:despeses/domain/repositories/wish_repository.dart';
import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late AppDatabase db;
  late WishRepository repo;
  late CategoryRepository categories;
  late String parent;
  late String child;
  late String tag;

  setUp(() async {
    db = AppDatabase(NativeDatabase.memory());
    repo = WishRepository(db);
    categories = CategoryRepository(db);
    parent = await categories.create(name: 'Home');
    child = await categories.create(name: 'Light', parentId: parent);
    tag = (await db.select(db.tags).get()).first.id;
  });

  tearDown(() => db.close());

  WishDraft draft({int? price = 5000, String? category, List<String> tags = const [], bool previewed = true}) =>
      WishDraft(
        title: 'Lamp',
        currency: 'EUR',
        priceCents: price,
        categoryId: category,
        tagIds: tags,
        links: const ['https://a.example', 'https://b.example'],
        previewed: previewed,
      );

  Future<WishPreview> preview() async =>
      WishPreview.of(await repo.listAll(), categories: await categories.listAll(), currency: 'EUR');

  Budget budget({String? category, String? tagId}) => Budget(
        id: 'b',
        name: 'b',
        categoryId: category,
        tagId: tagId,
        amount: 100,
        currency: 'EUR',
        budgetType: 'monthly',
        createdAt: DateTime(2026),
        updatedAt: DateTime(2026),
      );

  test('keeps tags, links in order and the photo, and replaces them', () async {
    final id = await repo.create(draft(category: child, tags: [tag]), photo: Uint8List.fromList([1, 2]));
    var wish = (await repo.listAll()).single;
    expect(wish.tagIds, [tag]);
    expect(wish.links, ['https://a.example', 'https://b.example']);
    expect(await repo.watchPhoto(id).first, [1, 2]);

    await repo.update(id, const WishDraft(title: 'Bulb', currency: 'EUR', links: ['https://c.example']));
    wish = (await repo.listAll()).single;
    expect((wish.wish.title, wish.wish.price, wish.tagIds.length), ('Bulb', null, 0));
    expect(wish.links, ['https://c.example']);
    expect(await repo.watchPhoto(id).first, [1, 2], reason: 'untouched');

    await repo.update(id, draft(), photoChanged: true);
    expect(await repo.watchPhoto(id).first, isNull);

    await repo.deleteMany([id]);
    expect(await db.select(db.wishLinks).get(), isEmpty);
  });

  test('without a price there is no preview', () async {
    await repo.create(draft(price: null));
    expect((await repo.listAll()).single.isPreviewed, isFalse);
    expect((await preview()).isEmpty, isTrue);
  });

  test('counts in its category, the ones above it and its tags', () async {
    await repo.create(draft(category: child, tags: [tag]));
    await repo.create(draft(price: 700));
    await repo.create(draft(price: 900, previewed: false));
    final wishes = await preview();
    expect((wishes.count, wishes.total, wishes.uncategorized), (2, 5700, 700));
    expect(wishes.inCategory(parent), 5000);
    expect(wishes.forBudget(budget(category: parent)), (cents: 5000, count: 1));
    expect(wishes.forBudget(budget(tagId: tag)), (cents: 5000, count: 1));
    expect(wishes.forBudget(budget(category: 'other')), (cents: 0, count: 0));
    expect(wishes.inMonth(DateTime(2026, 5), now: DateTime(2026, 5, 9)).total, 5700);
    expect(wishes.inMonth(DateTime(2026, 4), now: DateTime(2026, 5, 9)).isEmpty, isTrue);
  });

  test('buying records the expense and archives the wish, or neither', () async {
    final id = await repo.create(draft());
    await expectLater(repo.buy(id, () async => throw StateError('no')), throwsStateError);
    expect((await repo.listAll()).single.isBought, isFalse);

    await repo.buy(
      id,
      () => ExpenseRepository(db).create(amountCents: 5000, currency: 'EUR', type: 'expense', date: DateTime.now()),
    );
    final wish = (await repo.listAll()).single;
    expect((wish.isBought, wish.wish.previewed), (true, false));
    expect(await db.select(db.expenses).get(), hasLength(1));

    await repo.undoBought(id);
    expect((await repo.listAll()).single.isBought, isFalse);
  });

  test('follows its category when it gets subcategories, and loses it when deleted', () async {
    await repo.create(draft(category: child));
    final created = await categories.createSubcategory(name: 'Lamps', parentId: child, othersName: 'Others');
    expect((await repo.listAll()).single.wish.categoryId, created.movedToId);

    final emitted = repo.watchAll().map((w) => w.single.wish.categoryId);
    final cleared = expectLater(emitted, emitsThrough(isNull));
    await categories.delete(parent);
    await cleared;
  });
}
