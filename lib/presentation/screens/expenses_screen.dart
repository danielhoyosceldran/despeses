import 'dart:async';

import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/format/date.dart';
import '../../core/format/money.dart';
import '../../core/i18n/display_name.dart';
import '../../core/i18n/transaction_title.dart';
import '../../core/i18n/translations.dart';
import '../../core/navigation/bottom_up_route.dart';
import '../../core/providers/app_providers.dart';
import '../../core/theme/app_theme.dart';
import '../../data/database.dart';
import '../../data/tables.dart' show SearchableExpense;
import '../../domain/repositories/expense_repository.dart';
import '../../domain/search/transaction_search.dart';
import '../widgets/app_toast.dart';
import '../widgets/app_top_bar.dart';
import '../widgets/canut_art.dart';
import '../widgets/empty_state.dart';
import '../widgets/confirm_dialog.dart';
import '../widgets/day_grouped_list.dart';
import '../widgets/drag_up_fab.dart';
import '../widgets/error_retry.dart';
import '../widgets/expense_filter_sheet.dart';
import '../widgets/expense_row.dart';
import '../widgets/search_field.dart';
import 'expense_entry/expense_entry_screen.dart';

/// Transactions tab: free-text search + advanced filters over every
/// transaction, listed grouped by day like the Dashboard. Opens limited to the
/// current month; the "This month" chip toggles that range.
///
/// SQL applies the [ExpenseFilters]; the search box ([TransactionQuery]) then
/// narrows the result client-side, since its accent-insensitive text match
/// has no SQL equivalent. The list is live and built lazily.
class ExpensesScreen extends ConsumerStatefulWidget {
  const ExpensesScreen({super.key});

  /// Branch index of this tab in the shell (see `appRouter`).
  static const tabIndex = 1;

  @override
  ConsumerState<ExpensesScreen> createState() => _ExpensesScreenState();
}

class _ExpensesScreenState extends ConsumerState<ExpensesScreen> {
  late ExpenseFilters _filters = _withThisMonth(const ExpenseFilters());
  late Stream<List<SearchableExpense>> _stream = _watch();

  /// The newest rows, loaded a page at a time, that [_stream] follows; null
  /// while a search is active: it is client-side, so it needs every row.
  ExpenseWindow? _window;

  /// Identifies the result set on screen. Changing the filters or starting or
  /// ending a search bumps it, so the list starts again from the top; loading
  /// more pages doesn't, so it keeps its scroll position.
  int _resultSet = 0;
  Stream<ExpenseSummary>? _summaryStream;
  String? _summaryCurrency;
  final TextEditingController _searchController = TextEditingController();
  TransactionQuery? _query;
  final Set<String> _selectedIds = {};

  /// Names of what the filter sheet offered, by id: filters are only set there.
  Map<String, String> _filterNames = const {};

  bool get _selectionMode => _selectedIds.isNotEmpty;

  /// Typing pauses this long before the (whole-list) search re-runs.
  static const _searchDebounce = Duration(milliseconds: 150);
  Timer? _searchTimer;

  @override
  void dispose() {
    _searchTimer?.cancel();
    _searchController.dispose();
    super.dispose();
  }

  static (DateTime, DateTime) _thisMonthBounds() {
    final now = DateTime.now();
    return (DateTime(now.year, now.month, 1), DateTime(now.year, now.month + 1, 0));
  }

  static ExpenseFilters _withThisMonth(ExpenseFilters filters) {
    final (from, to) = _thisMonthBounds();
    return filters.copyWith(dateFrom: () => from, dateTo: () => to);
  }

  /// Whether the date range is exactly the current calendar month.
  bool get _isThisMonth {
    final (from, to) = _thisMonthBounds();
    return _filters.dateFrom == from && _filters.dateTo == to;
  }

  /// Whether anything beyond the "This month" range is filtering, which tints
  /// the filter action.
  bool get _hasAdvancedFilters {
    final f = _filters;
    return f.types.isNotEmpty ||
        f.categoryIds.isNotEmpty ||
        f.tagIds.isNotEmpty ||
        f.paymentMethodIds.isNotEmpty ||
        f.eventIds.isNotEmpty ||
        f.projectIds.isNotEmpty ||
        f.amountMin != null ||
        f.amountMax != null ||
        (!_isThisMonth && (f.dateFrom != null || f.dateTo != null));
  }

  /// Points [_window] at the current filters and search.
  Stream<List<SearchableExpense>> _watch() {
    final repo = ref.read(expenseRepositoryProvider);
    if (_query != null) {
      _window = null;
      return repo.watchUnmapped(filters: _filters);
    }
    return (_window = repo.watchWindow(_filters)).stream;
  }

  /// Totals of every row matching the filters, for the header while the list
  /// only holds a window of them. Recreated when the filters or currency change.
  Stream<ExpenseSummary> _summary(String currency) {
    if (_summaryStream == null || _summaryCurrency != currency) {
      _summaryCurrency = currency;
      _summaryStream = ref.read(expenseRepositoryProvider).watchSummary(_filters, currency);
    }
    return _summaryStream!;
  }

  void _setFilters(ExpenseFilters filters) {
    setState(() {
      _filters = filters;
      _resultSet++;
      _summaryStream = null;
      _stream = _watch();
    });
  }

  void _toggleThisMonth() {
    _setFilters(_isThisMonth
        ? _filters.copyWith(dateFrom: () => null, dateTo: () => null)
        : _withThisMonth(_filters));
  }

  void _onQueryChanged(String text) {
    _searchTimer?.cancel();
    // Clearing the box applies at once; typing waits for a pause.
    if (text.trim().isEmpty) return _applyQuery(text);
    _searchTimer = Timer(_searchDebounce, () => _applyQuery(text));
  }

  void _applyQuery(String text) {
    if (!mounted) return;
    final parsed = TransactionQuery.parse(text);
    final query = parsed.isEmpty ? null : parsed;
    setState(() {
      final windowChanged = (_query == null) != (query == null);
      _query = query;
      if (windowChanged) {
        _resultSet++;
        _stream = _watch();
      }
    });
  }

  void _toggleSelection(Expense expense) {
    setState(() {
      if (_selectedIds.contains(expense.id)) {
        _selectedIds.remove(expense.id);
      } else {
        _selectedIds.add(expense.id);
      }
    });
  }

  Future<void> _openFilters() async {
    final translations = await ref.read(translationsProvider.future);
    final cache = ref.read(referenceDataCacheProvider);
    final categories = await cache.categories();
    final tags = await cache.tags();
    final paymentMethods = await cache.paymentMethods();
    final events = await cache.events();
    final projects = await cache.projects();
    if (!mounted) return;
    String name(String name, bool isDefault) => displayNameFor(translations, name: name, isDefault: isDefault);
    _filterNames = {
      for (final type in const ['expense', 'income', 'refund', 'ahorro']) type: translations.t('expenses.type_$type'),
      for (final x in categories) x.id: name(x.name, x.isDefault),
      for (final x in tags) x.id: name(x.name, x.isDefault),
      for (final x in paymentMethods) x.id: name(x.name, x.isDefault),
      for (final x in events) x.id: x.name,
      for (final x in projects) x.id: x.name,
    };
    final result = await showExpenseFilterSheet(
      context,
      initial: _filters,
      categories: categories,
      tags: tags,
      paymentMethods: paymentMethods,
      events: events,
      projects: projects,
      translations: translations,
    );
    if (result == null) return;
    // An inverted range would silently match nothing: swap it and say so.
    var filters = result;
    final swapDates = filters.hasInvertedDates;
    if (swapDates) filters = filters.withSwappedDates();
    final swapAmounts = filters.hasInvertedAmounts;
    if (swapAmounts) filters = filters.withSwappedAmounts();
    _setFilters(filters);
    if (!mounted) return;
    if (swapDates) showAppToast(context, translations.t('common.dates_swapped'), variant: ToastVariant.warning);
    if (swapAmounts) showAppToast(context, translations.t('common.amounts_swapped'), variant: ToastVariant.warning);
  }

  /// What is narrowing the list: the "This month" toggle, then one removable
  /// chip per filter in use. Tapping a filter opens the sheet.
  Widget _filterChips(Translations? t, String currency) {
    return SizedBox(
      height: 56,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
        children: [
          Center(
            child: FilterChip(
              label: Text(t?.t('transactions.this_month') ?? 'This month'),
              selected: _isThisMonth,
              onSelected: (_) => _toggleThisMonth(),
            ),
          ),
          for (final (label, without) in _activeFilters(t, currency))
            Padding(
              padding: const EdgeInsets.only(left: AppSpacing.sm),
              child: Center(
                child: InputChip(
                  label: Text(label),
                  onPressed: _openFilters,
                  onDeleted: () => _setFilters(without),
                  deleteIcon: const Icon(LucideIcons.x300, size: 16),
                  deleteButtonTooltipMessage: t?.t('a11y.remove_filter') ?? 'Remove filter',
                ),
              ),
            ),
        ],
      ),
    );
  }

  /// Every filter in use beyond "This month": what it asks for, and the filters
  /// that remain without it.
  List<(String, ExpenseFilters)> _activeFilters(Translations? t, String currency) {
    final f = _filters;
    String names(Set<String> ids) {
      final first = _filterNames[ids.first] ?? '';
      return ids.length == 1 ? first : '$first +${ids.length - 1}';
    }

    String range(String? from, String? to, String fromWord, String toWord) =>
        from != null && to != null ? '$from – $to' : (from != null ? '$fromWord $from' : '$toWord $to');

    String? money(int? cents) => cents == null ? null : formatMoney(cents, currency);
    String? day(DateTime? date) => date == null ? null : formatDate(date);

    return [
      if (!_isThisMonth && (f.dateFrom != null || f.dateTo != null))
        (
          range(day(f.dateFrom), day(f.dateTo), t?.t('expenses.date_from') ?? 'From',
              t?.t('expenses.date_to') ?? 'To'),
          f.copyWith(dateFrom: () => null, dateTo: () => null),
        ),
      if (f.types.isNotEmpty) (names(f.types), f.copyWith(types: const {})),
      if (f.amountMin != null || f.amountMax != null)
        (
          range(money(f.amountMin), money(f.amountMax), '≥', '≤'),
          f.copyWith(amountMin: () => null, amountMax: () => null),
        ),
      if (f.categoryIds.isNotEmpty) (names(f.categoryIds), f.copyWith(categoryIds: const {})),
      if (f.tagIds.isNotEmpty) (names(f.tagIds), f.copyWith(tagIds: const {})),
      if (f.paymentMethodIds.isNotEmpty) (names(f.paymentMethodIds), f.copyWith(paymentMethodIds: const {})),
      if (f.eventIds.isNotEmpty) (names(f.eventIds), f.copyWith(eventIds: const {})),
      if (f.projectIds.isNotEmpty) (names(f.projectIds), f.copyWith(projectIds: const {})),
    ];
  }

  /// Drops the search and every filter, "This month" included.
  void _clearAll() {
    _searchTimer?.cancel();
    _searchController.clear();
    _query = null;
    _setFilters(const ExpenseFilters());
  }

  Future<void> _openEntry({String? expenseId}) async {
    await Navigator.of(context, rootNavigator: true).push<bool>(
      bottomUpRoute(ExpenseEntryScreen(expenseId: expenseId)),
    );
  }

  Future<void> _deleteSelected() async {
    final count = _selectedIds.length;
    final t = ref.read(translationsProvider).asData?.value;
    final unlinked = await ref.read(expenseRepositoryProvider).refundsUnlinkedByDeleting(_selectedIds);
    if (!mounted) return;
    final confirmed = await showConfirmDialog(
      context,
      title: t?.t('dashboard.delete_title') ?? 'Delete transactions',
      message: (t?.t('dashboard.delete_message') ?? 'Delete {{count}} selected transaction(s)?')
              .replaceAll('{{count}}', '$count') +
          (unlinked == 0
              ? ''
              : ' ${(t?.t('dashboard.delete_unlinks_refunds') ?? '{{count}} linked refund(s) will be left unlinked.').replaceAll('{{count}}', '$unlinked')}'),
      destructive: true,
    );
    if (!confirmed) return;
    final repo = ref.read(expenseRepositoryProvider);
    await repo.deleteMany(_selectedIds);
    setState(() => _selectedIds.clear());
  }

  @override
  Widget build(BuildContext context) {
    final t = ref.watch(translationsProvider).asData?.value;
    final currency = ref.watch(profileStreamProvider).asData?.value.currency ?? 'EUR';
    // Kept mounted by the shell while other tabs show: detach the live query
    // then, so writes elsewhere don't re-query and rebuild a hidden list.
    final visible = ref.watch(currentTabIndexProvider.select((index) => index == ExpensesScreen.tabIndex));
    final categoryLabels = ref.watch(categoryLabelsProvider);
    final colors = context.appColors;

    return Scaffold(
      floatingActionButton: DragUpFab(
        tooltip: t?.t('expenses.add') ?? 'Add transaction',
        label: t?.t('common.add') ?? 'Add',
        pageBuilder: (_, close) => ExpenseEntryScreen(onClose: close),
        child: const Icon(LucideIcons.plus300, size: 24),
      ),
      body: Column(
        children: [
          AppTopBar(
            title: t?.t('nav.expenses') ?? 'Transactions',
            selectionCount: _selectedIds.length,
            onClearSelection: () => setState(() => _selectedIds.clear()),
            onDeleteSelection: _deleteSelected,
            actions: [
              TopBarCircleButton(
                icon: LucideIcons.filter300,
                color: _hasAdvancedFilters ? colors.accent : null,
                onTap: _openFilters,
                semanticLabel: t?.t('a11y.filter') ?? 'Filter',
              ),
            ],
          ),
          if (!_selectionMode) ...[
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
              child: SearchField(
                controller: _searchController,
                hint: t?.t('transactions.search_hint') ?? 'Search (text, >50, <20…)',
                clearLabel: t?.t('a11y.clear_search') ?? 'Clear search',
                onChanged: _onQueryChanged,
              ),
            ),
            _filterChips(t, currency),
          ],
          Expanded(
            child: StreamBuilder<List<SearchableExpense>>(
              stream: visible ? _stream : null,
              builder: (context, snapshot) {
                if (snapshot.hasError) {
                  return ErrorRetry(
                    onRetry: () => setState(() => _stream = _watch()),
                    retryLabel: t?.t('common.retry') ?? 'Retry',
                  );
                }
                if (!snapshot.hasData) return const Center(child: CircularProgressIndicator());
                final derived = _ListDerived.of(snapshot.data!, _query, currency, t, categoryLabels);
                final window = _window;
                final list = _TransactionList(
                  derived: derived,
                  currency: currency,
                  translations: t,
                  filtering: _query != null || _hasAdvancedFilters || _isThisMonth,
                  selectionMode: _selectionMode,
                  selectedIds: _selectedIds,
                  onTap: (e) => _selectionMode ? _toggleSelection(e) : _openEntry(expenseId: e.id),
                  onLongPress: _toggleSelection,
                  onClearAll: _clearAll,
                  summary: window == null ? null : _summary(currency),
                  active: visible,
                );
                // Always wrapped, also when there is nothing left to load:
                // adding or removing the wrapper would rebuild the list from
                // scratch and lose its scroll position (TD-01).
                return NotificationListener<ScrollNotification>(
                  key: ValueKey(_resultSet),
                  onNotification: (n) {
                    if (n.metrics.extentAfter < 800) window?.loadMore();
                    return false;
                  },
                  child: list,
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

/// The searched transactions and their flattened lazy-list items, memoized
/// per stream snapshot so rebuilds that don't change the data (selection,
/// typing the same query) don't re-filter and re-group the whole list.
class _ListDerived {
  _ListDerived._(this.query, this.currency, this.translations, this.categoryLabels, this.today, this.expenses, this.items);

  final TransactionQuery? query;
  final String currency;
  final Translations? translations;
  final Map<String, String> categoryLabels;

  /// Day the "Today"/"Yesterday" labels were computed for.
  final DateTime today;
  final List<Expense> expenses;

  /// [DayGroup] header, then its [Expense] rows, then [dayGroupGap]; per day.
  final List<Object> items;

  static final _cache = Expando<_ListDerived>('transactionsDerived');

  static _ListDerived of(List<SearchableExpense> source, TransactionQuery? query, String currency,
      Translations? translations, Map<String, String> categoryLabels) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final cached = _cache[source];
    if (cached != null &&
        identical(cached.query, query) &&
        cached.currency == currency &&
        identical(cached.translations, translations) &&
        identical(cached.categoryLabels, categoryLabels) &&
        cached.today == today) {
      return cached;
    }
    final List<Expense> expenses;
    if (query == null && source is List<Expense>) {
      expenses = source;
    } else {
      final matches = query != null
          ? source.where((e) => query.matches(e, fallbackTitle: transactionTitle(e, categoryLabels, translations)))
          // Search just cleared: its rows stay up until the window's first
          // page arrives, so that many are enough.
          : source.take(ExpenseRepository.pageSize);
      expenses = [for (final e in matches) e is UnmappedExpense ? e.expense : e as Expense];
    }
    final items = dayGroupedItems(expenses, currency, translations, yearIfNotCurrent: true);
    final derived = _ListDerived._(query, currency, translations, categoryLabels, today, expenses, items);
    _cache[source] = derived;
    return derived;
  }
}

class _TransactionList extends StatelessWidget {
  const _TransactionList({
    required this.derived,
    required this.currency,
    required this.translations,
    required this.filtering,
    required this.selectionMode,
    required this.selectedIds,
    required this.onTap,
    required this.onLongPress,
    required this.onClearAll,
    required this.active,
    this.summary,
  });

  /// Totals of all matching rows when [derived] holds only a window of them.
  final Stream<ExpenseSummary>? summary;

  /// False while the tab is hidden: the totals stop following writes too.
  final bool active;
  final _ListDerived derived;
  final String currency;
  final Translations? translations;

  /// Whether a search or filter is narrowing the list (picks the empty text).
  final bool filtering;
  final bool selectionMode;
  final Set<String> selectedIds;
  final ValueChanged<Expense> onTap;
  final ValueChanged<Expense> onLongPress;
  final VoidCallback onClearAll;

  @override
  Widget build(BuildContext context) {
    final expenses = derived.expenses;
    final items = derived.items;
    return CustomScrollView(
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      slivers: [
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(AppSpacing.md, AppSpacing.smMd, AppSpacing.md, AppSpacing.fabClearance),
          sliver: SliverMainAxisGroup(
            slivers: [
              SliverToBoxAdapter(
                child: summary == null
                    ? ResultsSummaryHeader(expenses: expenses, currency: currency, translations: translations)
                    : StreamBuilder<ExpenseSummary>(
                        stream: active ? summary : null,
                        builder: (context, snapshot) => ResultsSummaryHeader(
                          expenses: expenses,
                          currency: currency,
                          translations: translations,
                          count: snapshot.data?.count,
                          net: snapshot.data?.net,
                        ),
                      ),
              ),
              if (expenses.isEmpty)
                SliverToBoxAdapter(
                  child: EmptyState(
                    filtering
                        ? translations?.t('transactions.no_results') ?? 'No matching transactions'
                        : translations?.t('dashboard.no_transactions') ?? 'No transactions',
                    scene: filtering ? CanutScene.noMatch : CanutScene.empty,
                    action: filtering
                        ? TextButton(
                            style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
                            onPressed: onClearAll,
                            child: Text(translations?.t('expenses.clear_filters') ?? 'Clear filters'),
                          )
                        : null,
                  ),
                ),
              // Built lazily: only the day headers and rows on screen exist.
              SliverList.builder(
                itemCount: items.length,
                itemBuilder: (context, index) {
                  final item = items[index];
                  if (item is Expense) {
                    return ExpenseRow(
                      key: ValueKey(item.id),
                      expense: item,
                      translations: translations,
                      selectionMode: selectionMode,
                      selected: selectedIds.contains(item.id),
                      onTap: () => onTap(item),
                      onLongPress: () => onLongPress(item),
                    );
                  }
                  if (item is DayGroup) return DayGroupHeader(group: item, currency: currency);
                  // dayGroupGap: spacing after a day's last row.
                  return const SizedBox(height: AppSpacing.smMd);
                },
              ),
            ],
          ),
        ),
      ],
    );
  }
}
