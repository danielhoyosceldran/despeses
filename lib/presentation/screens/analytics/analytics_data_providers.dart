import 'dart:developer' as developer;

import 'package:drift/drift.dart' show BooleanExpressionOperators, TableUpdateQuery;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/i18n/display_name.dart';
import '../../../core/i18n/translations.dart';
import '../../../core/providers/app_providers.dart';
import '../../../core/providers/keep_alive.dart';
import '../../../data/database.dart';
import '../../../domain/repositories/analytics/analytics_category.dart';
import '../../../domain/repositories/analytics/analytics_events.dart';
import '../../../domain/repositories/analytics/analytics_history.dart';
import '../../../domain/repositories/analytics/analytics_math.dart';
import '../../../domain/repositories/analytics/analytics_query.dart';
import '../../../domain/repositories/analytics/analytics_tags.dart';

/// Analytics section data, keyed by the section's inputs (month/currency/…).
/// Moving the per-section `_load` off `build` and into a `FutureProvider.family`
/// (R1) means Riverpod caches each result by its arguments: a rebuild
/// with the same arguments — e.g. the ~60fps rebuilds while dragging the
/// section FAB — is a cache hit, not a fresh query. Only a real input change
/// (month swipe, drill, event switch) runs a query, exactly once.
///
/// These are `autoDispose` + [_keepAliveFor] rather than plain `autoDispose`:
/// the Analytics screen stays mounted across tabs (IndexedStack), and the
/// month PageView lets the user swipe through unlimited months (R26), so a
/// bare non-autoDispose family would cache every visited month forever. Each
/// entry instead survives for [keepAliveTtl] after its last watcher drops
/// (e.g. leaving the Analytics tab or swiping to another month) and is then
/// evicted, capping memory while still surviving quick tab switches. Freshness
/// after a mutation on another tab is handled by [invalidateAnalyticsSections],
/// which the screen calls when the Analytics tab regains focus.

void _keepAliveFor(Ref ref) => keepAliveFor(ref);

typedef MonthCurrency = ({DateTime month, String currency});
typedef CategoryArgs = ({DateTime month, String currency, String? parentId});
typedef CategoryDetailArgs = ({DateTime month, String currency, String categoryId});
typedef TagDetailArgs = ({DateTime month, String currency, String tagId});
typedef EventArgs = ({String eventId, DateTime? startsAt, DateTime? endsAt, String currency});

/// Every section family provider, so the screen can drop cached results in one
/// call when the tab regains focus (data may have changed elsewhere).
void invalidateAnalyticsSections(WidgetRef ref) {
  developer.log('invalidating all analytics section providers', name: 'Analytics');
  ref.invalidate(categorySectionProvider);
  ref.invalidate(tagSectionProvider);
  ref.invalidate(categoryTransactionsProvider);
  ref.invalidate(tagDetailProvider);
  ref.invalidate(spendingHistoryProvider);
  ref.invalidate(tagHistoryProvider);
  ref.invalidate(eventTotalsProvider);
  ref.invalidate(eventSectionProvider);
}

/// Whether any table the analytics sections read from has been written since
/// the sections were last refreshed. Returning to the Analytics tab used to
/// invalidate (and recompute) every section unconditionally; now it only does
/// so when this reports a write (BL-061).
class AnalyticsStaleness {
  bool _dirty = false;

  /// Returns whether data changed since the last call, and resets the flag.
  bool consume() {
    final dirty = _dirty;
    _dirty = false;
    return dirty;
  }
}

/// Kept alive for the app's lifetime once read (the Analytics screen reads it
/// on first build), so writes made on other tabs are always recorded.
final analyticsStalenessProvider = Provider<AnalyticsStaleness>((ref) {
  final db = ref.watch(databaseProvider);
  final staleness = AnalyticsStaleness();
  final sub = db
      .tableUpdates(TableUpdateQuery.onAllTables([
        db.expenses,
        db.expenseTags,
        db.categories,
        db.tags,
        db.events,
      ]))
      .listen((_) => staleness._dirty = true);
  ref.onDispose(sub.cancel);
  return staleness;
});

/// Month to month --------------------------------------------------------------

/// The month's spending next to the earlier ones, for the header of its page
/// and for the averages of its categories.
final spendingHistoryProvider =
    FutureProvider.autoDispose.family<SpendingHistory, MonthCurrency>((ref, a) {
  _keepAliveFor(ref);
  return ref.watch(historyAnalyticsProvider).of(a.month, a.currency);
});

final tagHistoryProvider =
    FutureProvider.autoDispose.family<List<(DateTime, int)>, TagDetailArgs>((ref, a) {
  _keepAliveFor(ref);
  return ref.watch(historyAnalyticsProvider).ofTag(a.tagId, a.month, a.currency);
});

/// Category ------------------------------------------------------------------

class CategorySectionData {
  CategorySectionData(this.slices, this.labels, this.subtrees, this.categoryById, this.translations);
  final List<CategorySlice> slices;
  final Map<String, String> labels;

  /// Every category of this level → itself and all the ones under it. Has also
  /// the ones without spending this month.
  final Map<String, Set<String>> subtrees;
  final Map<String, Category> categoryById;
  final Translations translations;
}

final categorySectionProvider =
    FutureProvider.autoDispose.family<CategorySectionData, CategoryArgs>((ref, a) async {
  _keepAliveFor(ref);
  final analytics = ref.watch(categoryAnalyticsProvider);
  final translations = await ref.watch(translationsProvider.future);
  final allCategories = await ref.watch(referenceDataCacheProvider).categories();
  final slices = await analytics.breakdown(
    DateRange.month(a.month),
    parentId: a.parentId,
    type: 'expense',
    currency: a.currency,
  )
    ..sort((x, y) => y.amountCents.compareTo(x.amountCents));
  final byId = {for (final c in allCategories) c.id: c};
  final labels = <String, String>{};
  final subtrees = <String, Set<String>>{};
  for (final c in allCategories) {
    if (c.type != 'expense' || c.parentId != a.parentId) continue;
    labels[c.id] = displayNameFor(translations, name: c.name, isDefault: c.isDefault);
    subtrees[c.id] = categorySubtree(c.id, allCategories);
  }
  return CategorySectionData(slices, labels, subtrees, byId, translations);
});

/// Tags ----------------------------------------------------------------------

class TagSectionData {
  TagSectionData(this.slices, this.labels, this.translations);
  final List<TagSlice> slices;
  final Map<String, String> labels;
  final Translations translations;
}

final tagSectionProvider =
    FutureProvider.autoDispose.family<TagSectionData, MonthCurrency>((ref, a) async {
  _keepAliveFor(ref);
  final analytics = ref.watch(tagAnalyticsProvider);
  final translations = await ref.watch(translationsProvider.future);
  final allTags = await ref.watch(referenceDataCacheProvider).tags();
  final slices = await analytics.byTag(DateRange.month(a.month), a.currency)
    ..sort((x, y) => y.amountCents.compareTo(x.amountCents));
  final byId = {for (final t in allTags) t.id: t};
  final labels = {
    for (final s in slices)
      if (byId[s.tagId] != null)
        s.tagId: displayNameFor(translations, name: byId[s.tagId]!.name, isDefault: byId[s.tagId]!.isDefault),
  };
  return TagSectionData(slices, labels, translations);
});

/// Detail drill-downs ---------------------------------------------------------

/// Newest first, with a stable tie-break (many rows share a date).
int _newestFirst(Expense a, Expense b) {
  final byDate = b.date.compareTo(a.date);
  return byDate != 0 ? byDate : b.createdAt.compareTo(a.createdAt);
}

/// [rootId] plus every descendant id in [all].
Set<String> categorySubtree(String rootId, List<Category> all) {
  final ids = {rootId};
  var frontier = {rootId};
  while (frontier.isNotEmpty) {
    frontier = {for (final c in all) if (c.parentId != null && frontier.contains(c.parentId)) c.id}..removeAll(ids);
    ids.addAll(frontier);
  }
  return ids;
}

/// The month's counted transactions in a category's whole subtree (the same
/// rows the category slice aggregates), newest first.
final categoryTransactionsProvider =
    FutureProvider.autoDispose.family<List<Expense>, CategoryDetailArgs>((ref, a) async {
  _keepAliveFor(ref);
  final db = ref.watch(databaseProvider);
  final ids = categorySubtree(a.categoryId, await ref.watch(referenceDataCacheProvider).categories());
  final all = await expensesInRange(db, DateRange.month(a.month), a.currency);
  return all.where((e) => e.categoryId != null && ids.contains(e.categoryId)).toList()..sort(_newestFirst);
});

class TagDetailData {
  TagDetailData(this.expenses, this.byCategory, this.labels, this.spent, this.savings);

  /// Every counted transaction carrying the tag (any type), newest first.
  final List<Expense> expenses;

  /// Expense-type spend under the tag per category, largest first. The key is
  /// the category id, or '' for uncategorized rows.
  final List<CategorySlice> byCategory;
  final Map<String, String> labels;
  final int spent;
  final int savings;
}

final tagDetailProvider = FutureProvider.autoDispose.family<TagDetailData, TagDetailArgs>((ref, a) async {
  _keepAliveFor(ref);
  final db = ref.watch(databaseProvider);
  final translations = await ref.watch(translationsProvider.future);
  final categories = await ref.watch(referenceDataCacheProvider).categories();
  final all = await expensesInRange(db, DateRange.month(a.month), a.currency);
  final ids = all.map((e) => e.id).toSet();
  final tagged = ids.isEmpty
      ? <String>{}
      : (await (db.select(db.expenseTags)
                ..where((t) => t.tagId.equals(a.tagId) & t.expenseId.isIn(ids)))
              .get())
          .map((l) => l.expenseId)
          .toSet();
  final expenses = all.where((e) => tagged.contains(e.id)).toList()..sort(_newestFirst);

  final amounts = <String, int>{};
  final counts = <String, int>{};
  for (final e in expenses.where((e) => e.type == 'expense')) {
    final key = e.categoryId ?? '';
    amounts[key] = (amounts[key] ?? 0) + e.amount;
    counts[key] = (counts[key] ?? 0) + 1;
  }
  final byCategory = [
    for (final entry in amounts.entries)
      CategorySlice(categoryId: entry.key, amountCents: entry.value, count: counts[entry.key] ?? 0),
  ]..sort((x, y) => y.amountCents.compareTo(x.amountCents));

  final byId = {for (final c in categories) c.id: c};
  final labels = {
    for (final key in amounts.keys)
      key: byId[key] == null
          ? translations.t('analytics.no_category')
          : displayNameFor(translations, name: byId[key]!.name, isDefault: byId[key]!.isDefault),
  };
  return TagDetailData(expenses, byCategory, labels, expenseOutflow(expenses), savingsSetAside(expenses));
});

/// Events --------------------------------------------------------------------

/// Live, so it is not one of the sections [invalidateAnalyticsSections] drops.
final eventListProvider = StreamProvider<List<Event>>(
    (ref) => ref.watch(eventRepositoryProvider).watchAll());

final eventSectionProvider =
    FutureProvider.autoDispose.family<EventSummary, EventArgs>((ref, a) async {
  _keepAliveFor(ref);
  return ref
      .watch(eventAnalyticsProvider)
      .summary(eventId: a.eventId, startsAt: a.startsAt, endsAt: a.endsAt);
});

/// Event id → what it cost, over all its transactions.
final eventTotalsProvider = FutureProvider.autoDispose.family<Map<String, int>, String>((ref, currency) async {
  _keepAliveFor(ref);
  final groups = await aggregateExpenses(
    ref.watch(databaseProvider),
    currency: currency,
    from: DateTime(1970),
    before: DateTime(9999),
    groupBy: const {AggregateBy.event},
    types: spendTypes,
  );
  final totals = <String, int>{};
  for (final g in groups) {
    if (g.eventId case final id?) totals[id] = (totals[id] ?? 0) + spentContribution(g.type, g.total);
  }
  return totals;
});
