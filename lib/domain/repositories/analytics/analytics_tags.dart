import '../../../data/database.dart';
import 'analytics_math.dart';
import 'analytics_query.dart';

class TagSlice {
  const TagSlice({required this.tagId, required this.amountCents, this.savingsCents = 0, this.count = 0});
  final String tagId;

  /// Number of transactions carrying the tag (any type).
  final int count;

  /// Spent under the tag ([expenseOutflow]).
  final int amountCents;

  /// Savings set aside under the tag ([savingsSetAside]), shown apart.
  final int savingsCents;
}

/// Tag / tag-group analytics (Analytics › Tags y grupos, section A4). Amounts
/// are spent ([expenseOutflow]; savings reported separately); a multi-tag expense counts fully in each tag, so
/// slice sums can exceed the period total.
class TagAnalytics {
  TagAnalytics(this._db);

  final AppDatabase _db;

  /// Aggregated groups per tag id, summed in SQL (BL-062).
  Future<Map<String, List<AmountGroup>>> _groupsByTag(DateRange range, String currency) async {
    final groups = await aggregateInRange(_db, range, currency, groupBy: const {AggregateBy.tag});
    final byTag = <String, List<AmountGroup>>{};
    for (final g in groups) {
      byTag.putIfAbsent(g.tagId!, () => []).add(g);
    }
    return byTag;
  }

  /// A4 base — spent per tag, plus each tag's savings. Only tags with spending
  /// are returned (a tag with only savings has no slice).
  Future<List<TagSlice>> byTag(DateRange range, String currency) async {
    final grouped = await _groupsByTag(range, currency);
    return [
      for (final entry in grouped.entries)
        if (entry.value.spent != 0)
          TagSlice(
            tagId: entry.key,
            amountCents: entry.value.spent,
            savingsCents: entry.value.savings,
            count: entry.value.count,
          ),
    ];
  }
}
