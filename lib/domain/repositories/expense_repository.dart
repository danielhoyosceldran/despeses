import 'dart:async';
import 'dart:math';

import 'package:drift/drift.dart';
import 'package:uuid/uuid.dart';

import '../../data/database.dart';
import '../../data/tables.dart' show SearchableExpense;

const _uuid = Uuid();

/// Why a refund-link rule (BL-071) rejected a save. See
/// [ExpenseRepository.create] and [ExpenseRepository.update].
enum RefundLinkViolation {
  /// A linked expense is dated in another calendar month than its refund.
  monthMismatch,

  /// A linked id is missing or not of type 'expense'.
  notAnExpense,

  /// An expense with linked refunds can't change to another type.
  expenseHasRefunds,
}

class RefundLinkException implements Exception {
  const RefundLinkException(this.violation);

  final RefundLinkViolation violation;

  @override
  String toString() => 'RefundLinkException(${violation.name})';
}

/// Whether [a] and [b] fall in the same calendar month — the only expenses a
/// refund may be linked to (BL-071: the app reviews movements month by month).
bool isSameMonth(DateTime a, DateTime b) => a.year == b.year && a.month == b.month;

class ExpenseFilters {
  const ExpenseFilters({
    this.types = const {},
    this.categoryIds = const {},
    this.tagIds = const {},
    this.paymentMethodIds = const {},
    this.eventIds = const {},
    this.projectIds = const {},
    this.amountMin,
    this.amountMax,
    this.dateFrom,
    this.dateTo,
  });

  /// Each set is a multi-select: a transaction matches when it has *any* of
  /// the selected values (OR within a dimension, AND across dimensions). An
  /// empty set doesn't filter that dimension.
  final Set<String> types;

  /// Picking a parent category matches its whole subtree.
  final Set<String> categoryIds;

  /// Matches transactions carrying at least one of these tags.
  final Set<String> tagIds;
  final Set<String> paymentMethodIds;
  final Set<String> eventIds;
  final Set<String> projectIds;

  /// Inclusive bounds on the (always positive) amount, in cents.
  final int? amountMin;
  final int? amountMax;

  /// Inclusive day bounds: only the calendar day counts, the time of day is
  /// ignored. A transaction at 18:00 on [dateTo]'s day is included.
  final DateTime? dateFrom;
  final DateTime? dateTo;

  /// Whether both date bounds are set and [dateFrom]'s day is after [dateTo]'s.
  bool get hasInvertedDates {
    if (dateFrom == null || dateTo == null) return false;
    return DateTime(dateFrom!.year, dateFrom!.month, dateFrom!.day)
        .isAfter(DateTime(dateTo!.year, dateTo!.month, dateTo!.day));
  }

  /// Whether both amount bounds are set and [amountMin] exceeds [amountMax].
  bool get hasInvertedAmounts => amountMin != null && amountMax != null && amountMin! > amountMax!;

  ExpenseFilters copyWith({
    Set<String>? types,
    Set<String>? categoryIds,
    Set<String>? tagIds,
    Set<String>? paymentMethodIds,
    Set<String>? eventIds,
    Set<String>? projectIds,
    int? Function()? amountMin,
    int? Function()? amountMax,
    DateTime? Function()? dateFrom,
    DateTime? Function()? dateTo,
  }) =>
      ExpenseFilters(
        types: types ?? this.types,
        categoryIds: categoryIds ?? this.categoryIds,
        tagIds: tagIds ?? this.tagIds,
        paymentMethodIds: paymentMethodIds ?? this.paymentMethodIds,
        eventIds: eventIds ?? this.eventIds,
        projectIds: projectIds ?? this.projectIds,
        amountMin: amountMin != null ? amountMin() : this.amountMin,
        amountMax: amountMax != null ? amountMax() : this.amountMax,
        dateFrom: dateFrom != null ? dateFrom() : this.dateFrom,
        dateTo: dateTo != null ? dateTo() : this.dateTo,
      );

  /// A copy with [dateFrom] and [dateTo] exchanged.
  ExpenseFilters withSwappedDates() => copyWith(dateFrom: () => dateTo, dateTo: () => dateFrom);

  /// A copy with [amountMin] and [amountMax] exchanged.
  ExpenseFilters withSwappedAmounts() => copyWith(amountMin: () => amountMax, amountMax: () => amountMin);
}

/// Count and signed net of a set of transactions (see
/// [ExpenseRepository.watchSummary]).
class ExpenseSummary {
  const ExpenseSummary({required this.count, required this.net});

  final int count;
  final int net;
}

/// The newest rows matching some filters, live and loaded a page at a time.
///
/// [loadMore] reads only the next page (keyset, see [ExpenseRepository.list])
/// and appends it, so it costs the same however long the list already is. Only
/// a write re-reads the rows loaded so far, to stay in sync with the database.
class ExpenseWindow {
  ExpenseWindow._(this._repo, this._filters);

  final ExpenseRepository _repo;
  final ExpenseFilters _filters;

  List<Expense> _rows = const [];
  int _pages = 1;
  bool _hasMore = false;

  /// Pending work, picked up by [_work]: re-read everything / add a page.
  bool _stale = false;
  bool _pageWanted = false;
  bool _working = false;
  MultiStreamController<List<Expense>>? _listener;

  /// Whether there may be rows beyond the ones last emitted.
  bool get hasMore => _hasMore;

  /// Emits the loaded rows, newest first, whenever they change. Writes are
  /// only followed while listened to; listening again re-reads the rows.
  late final Stream<List<Expense>> stream = Stream.multi((controller) {
    _listener = controller;
    void refresh() {
      _stale = true;
      _work();
    }

    final changes = _repo._changes(_filters).listen((_) => refresh());
    controller.onCancel = () {
      if (identical(_listener, controller)) _listener = null;
      return changes.cancel();
    };
    refresh();
  });

  /// Loads the next page. Ignored while one is on its way, so the several
  /// scroll notifications of a single gesture load one page.
  void loadMore() {
    if (!_hasMore || _pageWanted) return;
    _pageWanted = true;
    _work();
  }

  /// Runs the pending work one read at a time. A write that lands during a
  /// read makes its result outdated: it is dropped and everything re-read.
  Future<void> _work() async {
    if (_working) return;
    _working = true;
    try {
      while (_listener != null && (_stale || _pageWanted)) {
        final reload = _stale;
        final pages = _pages + (_pageWanted ? 1 : 0);
        _stale = false;
        final read = reload
            ? await _repo.list(filters: _filters, limit: pages * ExpenseRepository.pageSize)
            : await _repo.list(filters: _filters, after: _rows.last);
        if (_stale) continue;
        _rows = reload ? read : [..._rows, ...read];
        // A page asked for during a reload is not part of it: keep it pending.
        if (pages > _pages) _pageWanted = false;
        _pages = pages;
        _hasMore = _rows.length >= pages * ExpenseRepository.pageSize;
        if (!_hasMore) _pageWanted = false;
        _listener?.add(_rows);
      }
    } catch (error, stack) {
      _pageWanted = false;
      _listener?.addError(error, stack);
    } finally {
      _working = false;
    }
  }
}

/// A row of `expenses` as the database returned it. Turning a row into an
/// [Expense] costs far more than reading it, so a search over the whole history
/// looks at these and only builds the [expense] of its matches (TD-03).
class UnmappedExpense implements SearchableExpense {
  UnmappedExpense._(this._table, this._row);

  final $ExpensesTable _table;

  /// Raw column values, keyed `expenses.<column>`.
  final Map<String, Object?> _row;
  Expense? _expense;

  @override
  int get amount => _row['expenses.amount']! as int;
  @override
  String get type => _row['expenses.type']! as String;
  @override
  String? get description => _row['expenses.description'] as String?;
  @override
  String? get notes => _row['expenses.notes'] as String?;
  @override
  String? get categoryId => _row['expenses.category_id'] as String?;

  /// Built on first use, then kept.
  Expense get expense => _expense ??= _table.map(_row, tablePrefix: _table.aliasedName);

  /// Whether [expense] has been built.
  bool get isMapped => _expense != null;
}

class ExpenseRepository {
  ExpenseRepository(this._db);

  final AppDatabase _db;

  static const pageSize = 100;

  /// Most-recent-first with a total order: many rows share a `date` (edited
  /// ones at 00:00, recurring ones), and LIMIT/OFFSET over ties in undefined
  /// order can repeat or skip rows across pages. createdAt then id break ties.
  List<OrderingTerm> get _newestFirst => [
        OrderingTerm.desc(_db.expenses.date),
        OrderingTerm.desc(_db.expenses.createdAt),
        OrderingTerm.desc(_db.expenses.id),
      ];

  JoinedSelectStatement<HasResultSet, dynamic> _filteredQuery(ExpenseFilters filters) {
    final query = _db.select(_db.expenses).join([]);
    for (final c in _conditions(filters)) {
      query.where(c);
    }
    return query;
  }

  List<Expression<bool>> _conditions(ExpenseFilters filters) {
    final e = _db.expenses;
    final conditions = <Expression<bool>>[];
    if (filters.types.isNotEmpty) conditions.add(e.type.isIn(filters.types));
    if (filters.categoryIds.isNotEmpty) {
      conditions.add(_inCategorySubtrees(filters.categoryIds));
    }
    if (filters.tagIds.isNotEmpty) {
      // A subquery rather than a join: a row with several matching tags must
      // still be listed once.
      final t = _db.expenseTags;
      conditions.add(e.id.isInQuery(
        _db.selectOnly(t)
          ..addColumns([t.expenseId])
          ..where(t.tagId.isIn(filters.tagIds)),
      ));
    }
    if (filters.paymentMethodIds.isNotEmpty) {
      conditions.add(e.paymentMethodId.isIn(filters.paymentMethodIds));
    }
    if (filters.eventIds.isNotEmpty) conditions.add(e.eventId.isIn(filters.eventIds));
    if (filters.projectIds.isNotEmpty) conditions.add(e.projectId.isIn(filters.projectIds));
    if (filters.amountMin != null) conditions.add(e.amount.isBiggerOrEqualValue(filters.amountMin!));
    if (filters.amountMax != null) conditions.add(e.amount.isSmallerOrEqualValue(filters.amountMax!));
    if (filters.dateFrom != null) {
      final from = filters.dateFrom!;
      conditions.add(e.date.isBiggerOrEqualValue(DateTime(from.year, from.month, from.day)));
    }
    if (filters.dateTo != null) {
      // Pickers return the day at 00:00, but transactions carry a time: compare
      // against the start of the next day so the whole last day is included.
      final to = filters.dateTo!;
      conditions.add(e.date.isSmallerThanValue(DateTime(to.year, to.month, to.day + 1)));
    }
    return conditions;
  }

  /// `category_id IN {each of categoryIds + all their descendants}`. Only
  /// leaves are assigned to transactions, so filtering by a parent must match
  /// its whole subtree. Resolved in SQL (recursive CTE) to keep the query
  /// synchronous and fully DB-side; the ids are inlined as escaped string
  /// literals because [CustomExpression] has no bind variables.
  Expression<bool> _inCategorySubtrees(Set<String> categoryIds) {
    final seeds = categoryIds.map((id) => "('${id.replaceAll("'", "''")}')").join(', ');
    return CustomExpression<bool>(
      'expenses.category_id IN ('
      'WITH RECURSIVE subtree(id) AS ('
      'VALUES $seeds '
      'UNION SELECT c.id FROM categories c JOIN subtree s ON c.parent_id = s.id'
      ') SELECT id FROM subtree)',
      watchedTables: [_db.categories],
    );
  }

  /// Paginated, most-recent-first, filtered entirely in SQL (no client-side
  /// partial filtering / "filtro parcial" warning like the web app has).
  ///
  /// Keyset pagination (BL-065): pass the last row of the previous page as
  /// [after] to get the next one. Unlike LIMIT/OFFSET, page N doesn't scan and
  /// discard N×[pageSize] rows, and the `idx_expenses_order` index serves the
  /// ORDER BY directly. The cursor follows the same total order as
  /// [_newestFirst] (date, createdAt, id), so ties never repeat or skip rows.
  Future<List<Expense>> list({
    ExpenseFilters filters = const ExpenseFilters(),
    Expense? after,
    int limit = pageSize,
  }) {
    final query = _filteredQuery(filters)
      ..orderBy(_newestFirst)
      ..limit(limit);
    if (after != null) {
      final e = _db.expenses;
      // `date <= cursor` up front lets SQLite seek the index instead of
      // filtering from the newest row.
      query.where(e.date.isSmallerOrEqualValue(after.date) &
          (e.date.isSmallerThanValue(after.date) |
              (e.date.equals(after.date) &
                  (e.createdAt.isSmallerThanValue(after.createdAt) |
                      (e.createdAt.equals(after.createdAt) & e.id.isSmallerThanValue(after.id))))));
    }

    return query.map((row) => row.readTable(_db.expenses)).get();
  }

  /// Unpaginated — used by the Dashboard/Analytics month views, which need the
  /// full month's data (never more than a few hundred rows) rather than a
  /// fixed-size page.
  Future<List<Expense>> listAll({ExpenseFilters filters = const ExpenseFilters()}) {
    final query = _filteredQuery(filters)..orderBy(_newestFirst);
    return query.map((row) => row.readTable(_db.expenses)).get();
  }

  /// Live, growing window over the newest rows matching [filters], for lists
  /// that load a page at a time. See [ExpenseWindow].
  ExpenseWindow watchWindow(ExpenseFilters filters) => ExpenseWindow._(this, filters);

  /// Fires after every write that can change which rows match [filters].
  Stream<void> _changes(ExpenseFilters filters) => _db.tableUpdates(TableUpdateQuery.onAllTables([
        _db.expenses,
        if (filters.tagIds.isNotEmpty) _db.expenseTags,
        if (filters.categoryIds.isNotEmpty) _db.categories,
      ]));

  /// Live variant of [listAll] — emits again on any write to `expenses` (or
  /// `expenseTags` when [ExpenseFilters.tagIds] is set), so callers never need
  /// to manually cache/invalidate (e.g. after confirming a recurring
  /// occurrence, which inserts directly into `expenses`).
  ///
  /// Every write re-reads all the matching rows: use [watchWindow] for a list
  /// that can span the whole history.
  Stream<List<Expense>> watchAll({ExpenseFilters filters = const ExpenseFilters()}) {
    final query = _filteredQuery(filters)..orderBy(_newestFirst);
    return query.map((row) => row.readTable(_db.expenses)).watch();
  }

  /// Same rows and order as [watchAll], left as read: for a client-side search
  /// that goes through every row and needs few of them. See [UnmappedExpense].
  Stream<List<UnmappedExpense>> watchUnmapped({ExpenseFilters filters = const ExpenseFilters()}) {
    final query = (_filteredQuery(filters)..orderBy(_newestFirst)).constructQuery();
    return _db
        .customSelect(query.sql, variables: query.introducedVariables, readsFrom: {...query.watchedTables})
        .map((row) => UnmappedExpense._(_db.expenses, row.data))
        .watch();
  }

  /// Live count and signed net (income and refunds add, the rest subtract) of
  /// everything matching [filters], computed in SQL: the totals of a result
  /// list that only holds a window of its rows. Only [currency] rows count
  /// towards the net; the count covers every currency.
  Stream<ExpenseSummary> watchSummary(ExpenseFilters filters, String currency) {
    final e = _db.expenses;
    final inCurrency = e.currency.equals(currency);
    final adds = e.type.isIn(const ['income', 'refund']);
    final plus = e.amount.sum(filter: inCurrency & adds);
    final minus = e.amount.sum(filter: inCurrency & adds.not());
    final query = _db.selectOnly(e)..addColumns([e.id.count(), plus, minus]);
    for (final c in _conditions(filters)) {
      query.where(c);
    }
    return query
        .map((row) => ExpenseSummary(
              count: row.read(e.id.count()) ?? 0,
              net: (row.read(plus) ?? 0) - (row.read(minus) ?? 0),
            ))
        .watchSingle();
  }

  Future<Expense?> byId(String id) {
    return (_db.select(_db.expenses)..where((e) => e.id.equals(id))).getSingleOrNull();
  }

  Future<List<String>> tagIdsOf(String expenseId) async {
    final rows = await (_db.select(_db.expenseTags)
          ..where((t) => t.expenseId.equals(expenseId)))
        .get();
    return rows.map((r) => r.tagId).toList();
  }

  /// Tag ids of many expenses at once: expense id → its tag ids (expenses
  /// without tags are absent). One query per [_inChunk] ids instead of one per
  /// expense (BL-018); chunked to stay under SQLite's bound-variable limit.
  Future<Map<String, List<String>>> tagIdsByExpense(Iterable<String> expenseIds) async {
    final ids = expenseIds.toList();
    final result = <String, List<String>>{};
    for (var i = 0; i < ids.length; i += _inChunk) {
      final chunk = ids.sublist(i, min(i + _inChunk, ids.length));
      final rows = await (_db.select(_db.expenseTags)..where((t) => t.expenseId.isIn(chunk))).get();
      for (final r in rows) {
        (result[r.expenseId] ??= []).add(r.tagId);
      }
    }
    return result;
  }

  static const _inChunk = 900;

  /// Ids of the expenses [refundId] is linked to (BL-071).
  Future<List<String>> linkedExpenseIdsOf(String refundId) async {
    final l = _db.expenseRefundLinks;
    final rows = await (_db.select(l)..where((r) => r.refundId.equals(refundId))).get();
    return rows.map((r) => r.expenseId).toList();
  }

  /// The expenses [refundId] is linked to, newest first.
  Future<List<Expense>> linkedExpensesOf(String refundId) => _linkedRows(
        _db.expenseRefundLinks.expenseId,
        _db.expenseRefundLinks.refundId.equals(refundId),
      );

  /// The refunds linked to [expenseId], newest first.
  Future<List<Expense>> refundsLinkedTo(String expenseId) => _linkedRows(
        _db.expenseRefundLinks.refundId,
        _db.expenseRefundLinks.expenseId.equals(expenseId),
      );

  /// Expense rows whose id is in [idColumn] of the links matching [where].
  Future<List<Expense>> _linkedRows(Expression<String> idColumn, Expression<bool> where) {
    final l = _db.expenseRefundLinks;
    final query = _db.select(_db.expenses)
      ..where((e) => e.id.isInQuery(_db.selectOnly(l)
        ..addColumns([idColumn])
        ..where(where)))
      ..orderBy([(e) => OrderingTerm.desc(e.date), (e) => OrderingTerm.desc(e.createdAt)]);
    return query.get();
  }

  /// Expenses a refund dated in [month]'s calendar month can be linked to:
  /// every 'expense' row of that month, newest first.
  Future<List<Expense>> refundLinkCandidates(DateTime month) {
    final start = DateTime(month.year, month.month);
    final end = DateTime(month.year, month.month + 1);
    final query = _db.select(_db.expenses)
      ..where((e) =>
          e.type.equals('expense') & e.date.isBiggerOrEqualValue(start) & e.date.isSmallerThanValue(end))
      ..orderBy([(e) => OrderingTerm.desc(e.date), (e) => OrderingTerm.desc(e.createdAt)]);
    return query.get();
  }

  /// Linked expenses of many refunds at once: refund id → its expenses, oldest
  /// first (unlinked refunds are absent). Chunked like [tagIdsByExpense].
  Future<Map<String, List<Expense>>> linkedExpensesByRefund(Iterable<String> refundIds) async {
    final ids = refundIds.toList();
    final l = _db.expenseRefundLinks;
    final result = <String, List<Expense>>{};
    for (var i = 0; i < ids.length; i += _inChunk) {
      final chunk = ids.sublist(i, min(i + _inChunk, ids.length));
      final rows = await (_db.select(l).join([innerJoin(_db.expenses, _db.expenses.id.equalsExp(l.expenseId))])
            ..where(l.refundId.isIn(chunk))
            ..orderBy([OrderingTerm.asc(_db.expenses.date)]))
          .get();
      for (final row in rows) {
        (result[row.readTable(l).refundId] ??= []).add(row.readTable(_db.expenses));
      }
    }
    return result;
  }

  /// How many refunds outside [expenseIds] are linked to any of them, i.e.
  /// would be left unlinked if those rows were deleted.
  Future<int> refundsUnlinkedByDeleting(Iterable<String> expenseIds) async {
    final ids = expenseIds.toSet();
    final list = ids.toList();
    final l = _db.expenseRefundLinks;
    final refundIds = <String>{};
    for (var i = 0; i < list.length; i += _inChunk) {
      final chunk = list.sublist(i, min(i + _inChunk, list.length));
      final rows = await (_db.select(l)..where((r) => r.expenseId.isIn(chunk))).get();
      refundIds.addAll(rows.map((r) => r.refundId));
    }
    return refundIds.difference(ids).length;
  }

  /// Enforces the refund-link rules (BL-071) for a row about to be saved as
  /// [type] on [date]:
  /// - a refund's [linkedExpenseIds] must all be expenses of [date]'s month;
  /// - an expense with linked refunds must stay an expense, in their month.
  /// Throws a [RefundLinkException] otherwise. [id] is null on create.
  Future<void> _checkRefundLinks({
    String? id,
    required String type,
    required DateTime date,
    required Set<String> linkedExpenseIds,
  }) async {
    if (type == 'refund' && linkedExpenseIds.isNotEmpty) {
      if (id != null && linkedExpenseIds.contains(id)) {
        throw const RefundLinkException(RefundLinkViolation.notAnExpense);
      }
      final targets = await (_db.select(_db.expenses)..where((e) => e.id.isIn(linkedExpenseIds))).get();
      if (targets.length != linkedExpenseIds.length || targets.any((e) => e.type != 'expense')) {
        throw const RefundLinkException(RefundLinkViolation.notAnExpense);
      }
      if (targets.any((e) => !isSameMonth(e.date, date))) {
        throw const RefundLinkException(RefundLinkViolation.monthMismatch);
      }
    }
    if (id == null) return;
    final refunds = await refundsLinkedTo(id);
    if (refunds.isEmpty) return;
    if (type != 'expense') throw const RefundLinkException(RefundLinkViolation.expenseHasRefunds);
    if (refunds.any((r) => !isSameMonth(r.date, date))) {
      throw const RefundLinkException(RefundLinkViolation.monthMismatch);
    }
  }

  Future<void> _replaceRefundLinks(String refundId, Set<String> expenseIds) async {
    final l = _db.expenseRefundLinks;
    await (_db.delete(l)..where((r) => r.refundId.equals(refundId))).go();
    for (final expenseId in expenseIds) {
      await _db.into(l).insert(ExpenseRefundLinksCompanion.insert(refundId: refundId, expenseId: expenseId));
    }
  }

  /// [amountCents] is always stored positive; the sign is derived from [type]
  /// at display/aggregation time, never in storage.
  ///
  /// [linkedExpenseIds] only applies to refunds (ignored otherwise): the
  /// expenses this refund refunds, all from [date]'s month (BL-071), else a
  /// [RefundLinkException] is thrown and nothing is saved.
  Future<String> create({
    required int amountCents,
    required String currency,
    required String type,
    required DateTime date,
    String? description,
    String? notes,
    String? categoryId,
    String? paymentMethodId,
    String? eventId,
    String? projectId,
    List<String> tagIds = const [],
    List<String> linkedExpenseIds = const [],
  }) async {
    final id = _uuid.v4();
    final links = type == 'refund' ? linkedExpenseIds.toSet() : <String>{};
    await _db.transaction(() async {
      await _checkRefundLinks(type: type, date: date, linkedExpenseIds: links);
      await _db.into(_db.expenses).insert(
            ExpensesCompanion.insert(
              id: id,
              amount: amountCents,
              currency: currency,
              type: type,
              date: date,
              description: Value(description),
              notes: Value(notes),
              categoryId: Value(categoryId),
              paymentMethodId: Value(paymentMethodId),
              eventId: Value(eventId),
              projectId: Value(projectId),
            ),
          );
      // Dedup: `expense_tags` PK is {expenseId, tagId}, so a repeated tagId
      // would raise a UNIQUE violation and roll back the whole insert.
      for (final tagId in tagIds.toSet()) {
        await _db.into(_db.expenseTags).insert(
              ExpenseTagsCompanion.insert(expenseId: id, tagId: tagId),
            );
      }
      if (links.isNotEmpty) await _replaceRefundLinks(id, links);
    });
    return id;
  }

  /// Currency is intentionally never part of the update payload — it is frozen
  /// at creation (see plan §2, "moneda inmutable").
  ///
  /// Refund links (BL-071): [linkedExpenseIds] replaces a refund's links (null
  /// keeps them). A row that stops being a refund loses its links. Throws a
  /// [RefundLinkException], saving nothing, when the result would link
  /// across months or turn an expense with refunds into another type.
  Future<void> update(
    String id, {
    int? amountCents,
    String? type,
    DateTime? date,
    String? description,
    String? notes,
    String? categoryId,
    String? paymentMethodId,
    String? eventId,
    String? projectId,
    List<String>? tagIds,
    List<String>? linkedExpenseIds,
  }) async {
    await _db.transaction(() async {
      final current = await byId(id);
      if (current == null) return;
      final newType = type ?? current.type;
      final links =
          newType == 'refund' ? (linkedExpenseIds ?? await linkedExpenseIdsOf(id)).toSet() : <String>{};
      await _checkRefundLinks(id: id, type: newType, date: date ?? current.date, linkedExpenseIds: links);
      await (_db.update(_db.expenses)..where((e) => e.id.equals(id))).write(
        ExpensesCompanion(
          amount: amountCents == null ? const Value.absent() : Value(amountCents),
          type: type == null ? const Value.absent() : Value(type),
          date: date == null ? const Value.absent() : Value(date),
          description: Value(description),
          notes: Value(notes),
          categoryId: Value(categoryId),
          paymentMethodId: Value(paymentMethodId),
          eventId: Value(eventId),
          projectId: Value(projectId),
          updatedAt: Value(DateTime.now()),
        ),
      );
      if (tagIds != null) {
        await (_db.delete(_db.expenseTags)..where((t) => t.expenseId.equals(id))).go();
        // Dedup: see `create` — repeated tagIds violate the {expenseId, tagId} PK.
        for (final tagId in tagIds.toSet()) {
          await _db.into(_db.expenseTags).insert(
                ExpenseTagsCompanion.insert(expenseId: id, tagId: tagId),
              );
        }
      }
      if (newType != 'refund' || linkedExpenseIds != null) await _replaceRefundLinks(id, links);
    });
  }

  /// Deletes every expense in [ids] in one transaction, so live queries
  /// re-run once instead of once per row. Links cascade as in [delete].
  Future<void> deleteMany(Iterable<String> ids) async {
    final list = ids.toList();
    if (list.isEmpty) return;
    await _db.transaction(() async {
      for (var i = 0; i < list.length; i += _inChunk) {
        final chunk = list.sublist(i, min(i + _inChunk, list.length));
        await (_db.delete(_db.expenses)..where((e) => e.id.isIn(chunk))).go();
      }
    });
  }

  /// Rows linked on the other side of a refund link are left unlinked (the
  /// link rows cascade, BL-071).
  Future<void> delete(String id) async {
    await (_db.delete(_db.expenses)..where((e) => e.id.equals(id))).go();
  }
}
