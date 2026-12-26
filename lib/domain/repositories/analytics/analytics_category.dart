import '../../../data/database.dart';
import '../category_repository.dart';
import 'analytics_math.dart';
import 'analytics_query.dart';

/// Aggregated amount and transaction count of one category.
typedef CategoryTotal = ({int amount, int count});

/// One category slice: the category and its aggregated amount (its own leaves
/// plus every descendant). Since categorization is leaf-only, there is no
/// separate "direct" bucket anymore.
class CategorySlice {
  const CategorySlice({required this.categoryId, required this.amountCents, this.count = 0});

  final String categoryId;
  final int amountCents;

  /// Number of transactions aggregated into [amountCents].
  final int count;
}

/// Category analytics for one transaction-type forest (expense/income/refund/
/// ahorro). Every method takes the [type] whose tree + transactions to use.
/// Totals are aggregated per category in SQL (BL-062) and rolled up the
/// category tree in Dart.
class CategoryAnalytics {
  CategoryAnalytics(this._db, this._categories);

  final AppDatabase _db;
  final CategoryRepository _categories;

  /// Amount and count per category of the [type] transactions in [range].
  Future<Map<String, CategoryTotal>> _totals(DateRange range, String type, String currency) async {
    final groups = await aggregateInRange(_db, range, currency, groupBy: const {AggregateBy.category}, types: [type]);
    return totalsByCategory(groups);
  }

  /// Amount and count per category of [groups] (aggregated by category).
  /// Uncategorized groups are dropped.
  static Map<String, CategoryTotal> totalsByCategory(Iterable<AmountGroup> groups) {
    final totals = <String, CategoryTotal>{};
    for (final g in groups) {
      final id = g.categoryId;
      if (id == null) continue;
      final prev = totals[id];
      totals[id] = (amount: (prev?.amount ?? 0) + g.total, count: (prev?.count ?? 0) + g.count);
    }
    return totals;
  }

  /// Sum of [totals] over the category ids in [ids].
  static CategoryTotal _sumOver(Map<String, CategoryTotal> totals, Set<String> ids) {
    var amount = 0;
    var count = 0;
    for (final id in ids) {
      final t = totals[id];
      if (t == null) continue;
      amount += t.amount;
      count += t.count;
    }
    return (amount: amount, count: count);
  }

  /// One drill level: a slice per direct child of [parentId] (aggregating the
  /// child's whole subtree). [parentId] null = the roots of the [type] forest.
  Future<List<CategorySlice>> breakdown(
    DateRange range, {
    String? parentId,
    required String type,
    required String currency,
  }) async {
    final totals = await _totals(range, type, currency);
    final children = await _categories.listChildren(parentId, type: type);
    final descendants = await _categories.descendantMap();

    final slices = <CategorySlice>[];
    for (final child in children) {
      final sum = _sumOver(totals, {child.id, ...?descendants[child.id]});
      if (sum.amount != 0) {
        slices.add(CategorySlice(categoryId: child.id, amountCents: sum.amount, count: sum.count));
      }
    }
    return slices;
  }
}
