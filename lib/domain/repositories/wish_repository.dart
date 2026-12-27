import 'package:drift/drift.dart';
import 'package:uuid/uuid.dart';

import '../../data/database.dart';

const _uuid = Uuid();

/// A wish with its tags and links. Its photo is read apart
/// ([WishRepository.watchPhoto]).
class WishEntry {
  const WishEntry(this.wish, {this.tagIds = const [], this.links = const []});

  final Wish wish;
  final List<String> tagIds;
  final List<String> links;

  bool get isBought => wish.boughtAt != null;

  /// Without a price there is nothing to preview.
  bool get isPreviewed => wish.previewed && !isBought && wish.price != null;
}

/// What the user fills in for a wish.
class WishDraft {
  const WishDraft({
    required this.title,
    required this.currency,
    this.priceCents,
    this.description,
    this.categoryId,
    this.tagIds = const [],
    this.links = const [],
    this.previewed = false,
  });

  final String title;
  final String currency;
  final int? priceCents;
  final String? description;
  final String? categoryId;
  final List<String> tagIds;
  final List<String> links;
  final bool previewed;
}

class WishRepository {
  WishRepository(this._db);

  final AppDatabase _db;

  Future<List<WishEntry>> listAll() async {
    final wishes = await (_db.select(_db.wishes)
          ..orderBy([(w) => OrderingTerm.desc(w.createdAt), (w) => OrderingTerm.desc(w.id)]))
        .get();
    if (wishes.isEmpty) return const [];
    final tagIds = <String, List<String>>{};
    for (final row in await _db.select(_db.wishTags).get()) {
      tagIds.putIfAbsent(row.wishId, () => []).add(row.tagId);
    }
    final links = <String, List<String>>{};
    for (final row in await (_db.select(_db.wishLinks)..orderBy([(l) => OrderingTerm.asc(l.position)])).get()) {
      links.putIfAbsent(row.wishId, () => []).add(row.url);
    }
    return [
      for (final w in wishes) WishEntry(w, tagIds: tagIds[w.id] ?? const [], links: links[w.id] ?? const []),
    ];
  }

  Stream<List<WishEntry>> watchAll() => _db
      // Drift shares one stream between queries with the same SQL, tables
      // included: this one needs its own text. Deleting a tag or a category
      // changes the wishes that had it.
      .customSelect('SELECT 1 AS wishes', readsFrom: {_db.wishes, _db.wishTags, _db.wishLinks, _db.tags, _db.categories})
      .watch()
      .asyncMap((_) => listAll());

  Stream<Uint8List?> watchPhoto(String wishId) =>
      (_db.select(_db.wishPhotos)..where((p) => p.wishId.equals(wishId)))
          .watchSingleOrNull()
          .map((row) => row?.bytes);

  Future<String> create(WishDraft draft, {Uint8List? photo}) => _db.transaction(() async {
        final id = _uuid.v4();
        await _db.into(_db.wishes).insert(WishesCompanion.insert(
              id: id,
              title: draft.title,
              currency: draft.currency,
              price: Value(draft.priceCents),
              description: Value(draft.description),
              categoryId: Value(draft.categoryId),
              previewed: Value(draft.previewed && draft.priceCents != null),
            ));
        await _writeDetails(id, draft);
        await _writePhoto(id, photo);
        return id;
      });

  /// Replaces everything but the photo, which is only written with
  /// [photoChanged]: null then removes it.
  Future<void> update(String id, WishDraft draft, {bool photoChanged = false, Uint8List? photo}) =>
      _db.transaction(() async {
        await (_db.update(_db.wishes)..where((w) => w.id.equals(id))).write(WishesCompanion(
          title: Value(draft.title),
          currency: Value(draft.currency),
          price: Value(draft.priceCents),
          description: Value(draft.description),
          categoryId: Value(draft.categoryId),
          previewed: Value(draft.previewed && draft.priceCents != null),
          updatedAt: Value(DateTime.now()),
        ));
        await (_db.delete(_db.wishTags)..where((t) => t.wishId.equals(id))).go();
        await (_db.delete(_db.wishLinks)..where((l) => l.wishId.equals(id))).go();
        await _writeDetails(id, draft);
        if (photoChanged) await _writePhoto(id, photo);
      });

  Future<void> _writeDetails(String id, WishDraft draft) => _db.batch((batch) {
        batch.insertAll(_db.wishTags, [
          for (final tagId in draft.tagIds.toSet()) WishTagsCompanion.insert(wishId: id, tagId: tagId),
        ]);
        batch.insertAll(_db.wishLinks, [
          for (final (i, url) in draft.links.indexed) WishLinksCompanion.insert(wishId: id, position: i, url: url),
        ]);
      });

  Future<void> _writePhoto(String id, Uint8List? photo) async {
    if (photo == null) {
      await (_db.delete(_db.wishPhotos)..where((p) => p.wishId.equals(id))).go();
    } else {
      await _db.into(_db.wishPhotos).insertOnConflictUpdate(WishPhotosCompanion.insert(wishId: id, bytes: photo));
    }
  }

  Future<void> setPreviewed(Iterable<String> ids, bool previewed) =>
      (_db.update(_db.wishes)..where((w) => w.id.isIn(ids))).write(WishesCompanion(previewed: Value(previewed)));

  /// Records the purchase with [saveExpense] and archives the wish, both or
  /// neither: its preview ends just as the real expense starts to count.
  Future<void> buy(String id, Future<void> Function() saveExpense) => _db.transaction(() async {
        await saveExpense();
        await (_db.update(_db.wishes)..where((w) => w.id.equals(id))).write(WishesCompanion(
          boughtAt: Value(DateTime.now()),
          previewed: const Value(false),
          updatedAt: Value(DateTime.now()),
        ));
      });

  /// Back to the list. The expense recorded when it was bought stays.
  Future<void> undoBought(String id) => (_db.update(_db.wishes)..where((w) => w.id.equals(id)))
      .write(WishesCompanion(boughtAt: const Value(null), updatedAt: Value(DateTime.now())));

  Future<void> deleteMany(Iterable<String> ids) => (_db.delete(_db.wishes)..where((w) => w.id.isIn(ids))).go();
}

/// What buying the previewed wishes would add to the month in progress. Always
/// shown beside the real figures, never mixed into them.
class WishPreview {
  const WishPreview._(this.wishIds, this._items);

  /// [categories] places each wish under every category above its own.
  factory WishPreview.of(List<WishEntry> wishes, {required List<Category> categories, required String currency}) {
    final parentOf = {for (final c in categories) c.id: c.parentId};
    Set<String> lineage(String? id) {
      final ids = <String>{};
      for (var c = id; c != null && ids.add(c);) {
        c = parentOf[c];
      }
      return ids;
    }

    final active = [for (final w in wishes) if (w.isPreviewed) w];
    return WishPreview._([for (final w in active) w.wish.id], [
      for (final w in active)
        if (w.wish.currency == currency)
          (cents: w.wish.price!, categories: lineage(w.wish.categoryId), tags: w.tagIds.toSet()),
    ]);
  }

  static const none = WishPreview._([], []);

  /// Every previewed wish, also those of a currency no longer in use.
  final List<String> wishIds;
  final List<({int cents, Set<String> categories, Set<String> tags})> _items;

  int get count => _items.length;
  bool get isEmpty => _items.isEmpty;
  int get total => _items.fold(0, (sum, i) => sum + i.cents);

  /// Of the wishes in [categoryId] or below it.
  int inCategory(String categoryId) =>
      _items.fold(0, (sum, i) => i.categories.contains(categoryId) ? sum + i.cents : sum);

  int get uncategorized => _items.fold(0, (sum, i) => i.categories.isEmpty ? sum + i.cents : sum);

  int withTag(String tagId) => _items.fold(0, (sum, i) => i.tags.contains(tagId) ? sum + i.cents : sum);

  Set<String> get tagIds => {for (final i in _items) ...i.tags};

  /// Of the wishes that would count toward [budget]. Wishes have no project or
  /// event.
  ({int cents, int count}) forBudget(Budget budget) {
    final categoryId = budget.categoryId;
    final tagId = budget.tagId;
    final matching = _items.where((i) =>
        (categoryId != null && i.categories.contains(categoryId)) || (tagId != null && i.tags.contains(tagId)));
    return (cents: matching.fold(0, (sum, i) => sum + i.cents), count: matching.length);
  }

  /// Wishes would be bought now, so any month but the current one has none.
  WishPreview inMonth(DateTime month, {DateTime? now}) {
    final today = now ?? DateTime.now();
    return month.year == today.year && month.month == today.month ? this : none;
  }
}
