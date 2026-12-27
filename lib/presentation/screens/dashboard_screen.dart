import 'dart:ui' show lerpDouble;

import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/format/money.dart';
import '../../core/haptics/haptics.dart';
import '../../core/navigation/bottom_up_route.dart';
import '../../core/i18n/translations.dart';
import '../../core/providers/app_providers.dart';
import '../../core/theme/app_theme.dart';
import '../../data/database.dart';
import '../../domain/repositories/analytics/analytics_math.dart';
import '../../domain/repositories/budget_repository.dart' show BudgetMonthProgress, monthKeyOf;
import '../../domain/repositories/expense_repository.dart';
import '../../domain/repositories/wish_repository.dart';
import '../widgets/amount_text.dart';
import '../widgets/app_top_bar.dart';
import '../widgets/app_toast.dart';
import '../widgets/canut_art.dart';
import '../widgets/confirm_dialog.dart';
import '../widgets/day_grouped_list.dart';
import '../widgets/drag_up_fab.dart';
import '../widgets/empty_state.dart';
import '../widgets/error_retry.dart';
import '../widgets/expense_row.dart';
import '../widgets/forest_surface.dart';
import '../widgets/month_strip.dart';
import '../widgets/scaled_from_top_left.dart';
import '../widgets/thin_progress_bar.dart';
import '../widgets/wish_preview.dart';
import 'expense_entry/expense_entry_screen.dart';
import 'settings/backup_screen.dart' show RestoreNotice;

/// Month-scoped overview. Hybrid dashboard: a shared collapsing balance hero
/// (what is left of the month's income) sits above a swipeable month [PageView] whose
/// pages list the month's transactions grouped by day. The active page's inner
/// scroll drives the hero collapse.
class DashboardScreen extends ConsumerStatefulWidget {
  const DashboardScreen({super.key});

  @override
  ConsumerState<DashboardScreen> createState() => _DashboardScreenState();
}

/// Large enough that the user can't scroll past either edge in a session;
/// each page index maps to a calendar month offset from [_baseMonth].
const int _kInitialPage = 6000;

class _DashboardScreenState extends ConsumerState<DashboardScreen> {
  late final DateTime _baseMonth;
  late final PageController _pageController;
  DateTime _month = DateTime(DateTime.now().year, DateTime.now().month);

  final Set<String> _selectedIds = {};

  bool get _selectionMode => _selectedIds.isNotEmpty;

  void _toggleSelection(Expense expense) {
    setState(() {
      if (_selectedIds.contains(expense.id)) {
        _selectedIds.remove(expense.id);
      } else {
        _selectedIds.add(expense.id);
      }
    });
  }

  @override
  void initState() {
    super.initState();
    _baseMonth = DateTime(_month.year, _month.month);
    _pageController = PageController(initialPage: _kInitialPage);
    // Show the backup-restore result (R18): the screen that triggered it is
    // gone by the time the provider tree finishes rebuilding, so the message
    // is picked up here instead.
    final pendingMessage = RestoreNotice.pendingMessage;
    if (pendingMessage != null) {
      final variant = RestoreNotice.pendingVariant;
      RestoreNotice.pendingMessage = null;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) showAppToast(context, pendingMessage, variant: variant);
      });
    }
  }

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  DateTime _monthForPage(int page) => DateTime(_baseMonth.year, _baseMonth.month + (page - _kInitialPage));

  DateTime _monthBounds(DateTime month) => DateTime(month.year, month.month + 1, 0);

  /// Cached per month key so rebuilds (selection, month change, budgets)
  /// don't hand `StreamBuilder` a new stream instance and force a
  /// cancel/re-subscribe (loading flicker + redundant Drift query). Bounded
  /// to a handful of entries so paging through many months doesn't leak.
  final Map<String, Stream<List<Expense>>> _monthStreamCache = {};
  static const int _maxCachedMonthStreams = 12;

  Stream<List<Expense>> _watchMonth(DateTime month) {
    final key = monthKeyOf(month);
    final cached = _monthStreamCache[key];
    if (cached != null) return cached;

    // Drift's watch streams are already multi-listener and replay the latest
    // result to each new subscriber. Don't wrap in `asBroadcastStream()`: it
    // doesn't replay, so a page rebuilt after paging away would never get data.
    final repo = ref.read(expenseRepositoryProvider);
    final stream = repo.watchAll(
      filters: ExpenseFilters(dateFrom: DateTime(month.year, month.month, 1), dateTo: _monthBounds(month)),
    );

    if (_monthStreamCache.length >= _maxCachedMonthStreams) {
      _monthStreamCache.remove(_monthStreamCache.keys.first);
    }
    _monthStreamCache[key] = stream;
    return stream;
  }

  Future<void> _onRefresh() async {
    ref.read(hapticsProvider).light();
    // Materialization is a side task: if it fails, the pull-to-refresh must
    // still reload the dashboard rather than abort with no feedback.
    try {
      await ref.read(recurringRepositoryProvider).materializeDue();
    } catch (_) {
      // Ignored on purpose; the next refresh/app start retries.
    }
  }

  void _changeMonth(int delta) {
    final target = (_pageController.page ?? _kInitialPage.toDouble()).round() + delta;
    _pageController.animateToPage(target, duration: const Duration(milliseconds: 280), curve: Curves.easeOut);
  }

  void _onPageChanged(int page) {
    setState(() => _month = _monthForPage(page));
  }

  /// Drops the cached stream for [month] and rebuilds so `StreamBuilder`
  /// picks up a fresh subscription instead of replaying the same error.
  void _retryMonth(DateTime month) {
    _monthStreamCache.remove(monthKeyOf(month));
    setState(() {});
  }

  Future<void> _openEntry({String? expenseId}) async {
    await Navigator.of(context, rootNavigator: true).push<bool>(
      bottomUpRoute(ExpenseEntryScreen(expenseId: expenseId)),
    );
  }

  Future<void> _deleteSelected() async {
    final translations = ref.read(translationsProvider).asData?.value;
    final count = _selectedIds.length;
    final unlinked = await ref.read(expenseRepositoryProvider).refundsUnlinkedByDeleting(_selectedIds);
    if (!mounted) return;
    final confirmed = await showConfirmDialog(
      context,
      title: translations?.t('dashboard.delete_title') ?? 'Delete transactions',
      message: (translations?.t('dashboard.delete_message') ?? 'Delete {{count}} selected transaction(s)?')
              .replaceAll('{{count}}', '$count') +
          (unlinked == 0
              ? ''
              : ' ${(translations?.t('dashboard.delete_unlinks_refunds') ?? '{{count}} linked refund(s) will be left unlinked.').replaceAll('{{count}}', '$unlinked')}'),
      destructive: true,
    );
    if (!confirmed) return;
    final repo = ref.read(expenseRepositoryProvider);
    await repo.deleteMany(_selectedIds);
    setState(() {
      _selectedIds.clear();
    });
  }

  @override
  Widget build(BuildContext context) {
    final translationsAsync = ref.watch(translationsProvider);
    final translations = translationsAsync.asData?.value;
    final profileAsync = ref.watch(profileStreamProvider);
    // The shell keeps this tab mounted (IndexedStack) while others are shown.
    // Its month stream is paused then, so writes made elsewhere don't rebuild
    // and re-lay out a hidden dashboard on every save (BL-068); the stream is
    // resumed (and re-queried) when the tab becomes visible again.
    final visible = ref.watch(currentTabIndexProvider.select((index) => index == 0));
    final currency = profileAsync.asData?.value.currency ?? 'EUR';
    final metrics = _HeroMetrics.of(context);

    return Scaffold(
      floatingActionButton: DragUpFab(
        pageBuilder: (_, close) => ExpenseEntryScreen(onClose: close),
        tooltip: translations?.t('expenses.add') ?? 'Add transaction',
        label: translations?.t('common.add') ?? 'Add',
        child: const Icon(LucideIcons.plus300, size: 24),
      ),
      body: WithWishPreviewButton(
        child: Column(
        children: [
          AnnotatedRegion<SystemUiOverlayStyle>(
            value: SystemUiOverlayStyle.light,
            child: ForestSurface(
              lightHeight: metrics.lightHeight,
              child: Theme(
                data: AppTheme.onHero(Theme.of(context), AppColors.onForest),
                child: AppTopBar(
                  month: _month,
                  onChangeMonth: _changeMonth,
                  pageController: _pageController,
                  monthForPage: _monthForPage,
                  selectionCount: _selectedIds.length,
                  onClearSelection: () => setState(() => _selectedIds.clear()),
                  onDeleteSelection: _deleteSelected,
                ),
              ),
            ),
          ),
          Expanded(
            child: PageView.builder(
              controller: _pageController,
              onPageChanged: _onPageChanged,
              itemBuilder: (context, index) {
                final month = _monthForPage(index);
                return _MonthPage(
                  key: ValueKey(monthKeyOf(month)),
                  month: month,
                  watchExpenses: _watchMonth,
                  active: visible,
                  onRetry: _retryMonth,
                  currency: currency,
                  translations: translations,
                  onOpenEntry: _openEntry,
                  selectionMode: _selectionMode,
                  selectedIds: _selectedIds,
                  onToggleSelection: _toggleSelection,
                  onRefresh: _onRefresh,
                  controller: _pageController,
                  page: index,
                );
              },
            ),
          ),
        ],
      ),
      ),
    );
  }
}

/// One row with how many recurring occurrences wait for the user's review
/// (feature 3.13); opens the Recurring screen, where they are confirmed or
/// skipped. Nothing when there are none.
class _RecurringDueRow extends ConsumerWidget {
  const _RecurringDueRow({required this.translations});

  final Translations? translations;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final count = ref.watch(pendingRecurringProvider.select((v) => v.asData?.value.length ?? 0));
    if (count == 0) return const SizedBox.shrink();
    final colors = context.appColors;
    final label = count == 1
        ? translations?.t('dashboard.recurring_one') ?? '1 recurring to review'
        : (translations?.t('dashboard.recurring_many') ?? '{{count}} recurring to review')
            .replaceAll('{{count}}', '$count');
    return Padding(
      padding: const EdgeInsets.fromLTRB(AppSpacing.sm, 0, AppSpacing.sm, AppSpacing.lg),
      child: Material(
        color: colors.mutedFill(0.6),
        borderRadius: BorderRadius.circular(AppDimens.radiusCard),
        child: InkWell(
          borderRadius: BorderRadius.circular(AppDimens.radiusCard),
          onTap: () => context.push('/settings/recurring'),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 56),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
              child: Row(
                children: [
                  Expanded(child: Text(label, style: Theme.of(context).textTheme.labelLarge)),
                  Icon(LucideIcons.chevronRight300, size: 20, color: colors.textMuted),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Monthly totals in the profile currency, per the shared definition in
/// analytics_math.dart: spent = expense − refund; savings (ahorro) are shown
/// apart, not as spending, but still reduce the balance.
class _Totals {
  const _Totals({required this.spent, required this.savings, required this.income});
  final int spent;
  final int savings;
  final int income;
  int get balance => income - spent - savings;

  factory _Totals.of(List<Expense> expenses, String currency) {
    // Scheduled (future-dated) rows are listed but don't count until their day.
    final inCurrency = expenses.where((e) => e.currency == currency && !isScheduled(e)).toList();
    return _Totals(
      spent: expenseOutflow(inCurrency),
      savings: savingsSetAside(inCurrency),
      income: sumOfType(inCurrency, 'income'),
    );
  }
}

/// Collapsing hero. [t] 0→1: the figure shrinks and everything under it folds
/// away, leaving a slim green band.
///
/// Rebuilt on every scroll frame, so it only composes cheap per-frame wrappers
/// (scale, fold, fade, padding) around children built once per data change by
/// [_HeroHeaderDelegate] (BL-058): the texts are laid out once at their full
/// size and then scaled at paint time, never re-measured per frame.
class _BalanceHeader extends StatelessWidget {
  const _BalanceHeader({required this.t, required this.amount, required this.details});

  final double t;
  final Widget amount;
  final Widget details;
  /// The details finish fading in the first half of the collapse; from there on
  /// opacity is 0 (nothing painted) and the fold alone hides them, so the
  /// offscreen layer an intermediate opacity needs only exists half the time.
  static const _fade = Interval(0, 0.5);

  @override
  Widget build(BuildContext context) {
    return ClipRect(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(AppSpacing.lg, AppSpacing.sm, AppSpacing.lg, 0),
        child: OverflowBox(
          alignment: Alignment.topLeft,
          maxHeight: double.infinity,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              ScaledFromTopLeft(
                scale: lerpDouble(1, _HeroHeaderDelegate.amountMinSize / _HeroHeaderDelegate.amountMaxSize, t)!,
                child: amount,
              ),
              Opacity(opacity: 1 - _fade.transform(t), child: details),
            ],
          ),
        ),
      ),
    );
  }
}

/// What the figure is made of: the income it is left from, what the previewed
/// wishes would leave of it, the month strip, and the spent and saved amounts.
class _HeroDetails extends StatelessWidget {
  const _HeroDetails({
    required this.totals,
    required this.wishes,
    required this.currency,
    required this.translations,
  });

  final _Totals totals;
  final WishPreview wishes;
  final String currency;
  final Translations? translations;

  String get _caption {
    final t = translations;
    if (totals.income <= 0) return t?.t('dashboard.no_income') ?? 'no income this month';
    final text = totals.balance < 0
        ? t?.t('dashboard.over_income') ?? 'over the {{amount}} earned'
        : t?.t('dashboard.left_of_income') ?? 'left of {{amount}} earned';
    return text.replaceAll('{{amount}}', formatMoney(totals.income, currency));
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: AppSpacing.sm),
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(_caption, maxLines: 1, style: Theme.of(context).textTheme.bodySmall),
        ),
        if (!wishes.isEmpty)
          WishPreviewLine(
            amountCents: totals.balance - wishes.total,
            count: wishes.count,
            currency: currency,
            translations: translations,
            color: AppWishColors.onForest.text,
            amountColor: totals.balance < wishes.total ? AppStripColors.over : null,
          ),
        const SizedBox(height: AppSpacing.md),
        MonthStrip(
          income: totals.income,
          spent: totals.spent,
          savings: totals.savings,
          wishes: wishes.total,
        ),
        const SizedBox(height: AppSpacing.smMd),
        Row(
          children: [
            Flexible(
              child: _HeroFigure(
                label: translations?.t('analytics.spent') ?? 'Spent',
                amountCents: totals.spent,
                currency: currency,
                color: AppStripColors.spent,
              ),
            ),
            const SizedBox(width: AppSpacing.lg),
            Flexible(
              child: _HeroFigure(
                label: translations?.t('expenses.type_ahorro') ?? 'Savings',
                amountCents: totals.savings,
                currency: currency,
                color: AppStripColors.savings,
              ),
            ),
          ],
        ),
      ],
    );
  }
}

/// A labelled amount, keyed to its stretch of the strip by a dot.
class _HeroFigure extends StatelessWidget {
  const _HeroFigure({required this.label, required this.amountCents, required this.currency, required this.color});

  final String label;
  final int amountCents;
  final String currency;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 8,
              height: 8,
              decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(3)),
            ),
            const SizedBox(width: AppSpacing.sm),
            Flexible(
              child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: textTheme.bodySmall),
            ),
          ],
        ),
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            formatMoney(amountCents, currency),
            style: textTheme.labelLarge!.copyWith(fontFeatures: const [FontFeature.tabularFigures()]),
          ),
        ),
      ],
    );
  }
}

class _MonthPage extends ConsumerWidget {
  const _MonthPage({
    required super.key,
    required this.month,
    required this.watchExpenses,
    required this.active,
    required this.onRetry,
    required this.currency,
    required this.translations,
    required this.onOpenEntry,
    required this.selectionMode,
    required this.selectedIds,
    required this.onToggleSelection,
    required this.onRefresh,
    required this.controller,
    required this.page,
  });

  final DateTime month;
  final Stream<List<Expense>> Function(DateTime month) watchExpenses;

  /// False while the dashboard tab is hidden: the stream is detached and the
  /// last snapshot keeps being shown (StreamBuilder retains its data).
  final bool active;
  final void Function(DateTime month) onRetry;
  final String currency;
  final Translations? translations;
  final Future<void> Function({String? expenseId}) onOpenEntry;
  final bool selectionMode;
  final Set<String> selectedIds;
  final void Function(Expense expense) onToggleSelection;
  final Future<void> Function() onRefresh;

  /// The month pager and this month's place in it (see [ForestSurface]).
  final PageController controller;
  final int page;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (active) {
      // Asked for along with the transactions, not once they are listed: the
      // budgets push the list down and the categories name its rows.
      ref.listen(budgetProgressProvider(DateTime(month.year, month.month)), (_, _) {});
      ref.listen(categoriesListProvider, (_, _) {});
    }
    final wishes = ref.watch(wishPreviewProvider).inMonth(month);
    final metrics = _HeroMetrics.of(context, withWishes: !wishes.isEmpty);
    Widget hero(_Totals? totals) => SliverPersistentHeader(
          pinned: true,
          delegate: _HeroHeaderDelegate(
            totals: totals,
            wishes: wishes,
            currency: currency,
            translations: translations,
            metrics: metrics,
            controller: controller,
            page: page,
          ),
        );
    // Without data the green header is still there: swiping to a month that
    // hasn't loaded must not flash white.
    Widget bare(Widget child) => CustomScrollView(
          physics: const NeverScrollableScrollPhysics(),
          slivers: [hero(null), SliverFillRemaining(hasScrollBody: false, child: child)],
        );
    return StreamBuilder<List<Expense>>(
      stream: active ? watchExpenses(month) : null,
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return bare(ErrorRetry(
            onRetry: () => onRetry(month),
            message: translations?.t('dashboard.error_load_month') ?? 'Could not load this month.',
          ));
        }
        if (!snapshot.hasData) return bare(const Center(child: CircularProgressIndicator()));
        final monthExpenses = snapshot.data!;
        final derived = _MonthDerived.of(monthExpenses, currency, translations);
        final expenses = derived.expenses;

        // Fixed sections above the transaction list (a handful of widgets).
        final header = <Widget>[
          if (!selectionMode) _RecurringDueRow(translations: translations),
          _ActiveBudgets(month: month, active: active, translations: translations),
          if (expenses.isEmpty)
            EmptyState(
              translations?.t('dashboard.no_transactions') ?? 'No transactions',
              scene: CanutScene.empty,
            ),
        ];

        // The transaction list is built lazily (BL-057): only the day headers
        // and rows on screen are created, instead of every row of the month.
        final items = derived.items;
        Widget buildItem(BuildContext context, int index) {
          final item = items[index];
          if (item is Expense) {
            return ExpenseRow(
              key: ValueKey(item.id),
              expense: item,
              translations: translations,
              selectionMode: selectionMode,
              selected: selectedIds.contains(item.id),
              onTap: () => selectionMode ? onToggleSelection(item) : onOpenEntry(expenseId: item.id),
              onLongPress: () => onToggleSelection(item),
            );
          }
          if (item is DayGroup) return DayGroupHeader(group: item, currency: currency, showTotal: false);
          // dayGroupGap: spacing after a day's last row.
          return const SizedBox(height: AppSpacing.smMd);
        }

        return RefreshIndicator(
          onRefresh: onRefresh,
          edgeOffset: metrics.max,
          color: context.appColors.accent,
          backgroundColor: context.appColors.surface,
          child: CustomScrollView(
          // Always scrollable so the hero can collapse even on short months.
          physics: const AlwaysScrollableScrollPhysics(),
          slivers: [
            // Scroll-driven collapsing hero: shrinkOffset (0 → maxExtent-minExtent)
            // is the animation clock — the scroll position IS the value.
            hero(derived.totals),
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(AppSpacing.md, AppSpacing.lg, AppSpacing.md, AppSpacing.fabClearance),
              sliver: SliverMainAxisGroup(
                slivers: [
                  SliverList.list(children: header),
                  SliverList.builder(itemCount: items.length, itemBuilder: buildItem),
                ],
              ),
            ),
          ],
          ),
        );
      },
    );
  }
}

/// Everything [_MonthPage] derives from one stream snapshot: the
/// transactions, the flattened lazy-list items (day headers, rows, gaps) and
/// the hero totals. Memoized per snapshot list (BL-057), so rebuilds that
/// don't change the data — selection, budgets reload, tab switches — don't
/// re-filter, re-group and re-total the whole month.
class _MonthDerived {
  _MonthDerived._(this.currency, this.translations, this.today, this.expenses, this.items, this.totals);

  final String currency;
  final Translations? translations;

  /// Day the "Today"/"Yesterday" labels were computed for.
  final DateTime today;
  final List<Expense> expenses;

  /// [DayGroup] header, then its [Expense] rows, then [dayGroupGap]; per day.
  final List<Object> items;
  final _Totals totals;

  static final _cache = Expando<_MonthDerived>('monthDerived');

  static _MonthDerived of(
    List<Expense> monthExpenses,
    String currency,
    Translations? translations,
  ) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final cached = _cache[monthExpenses];
    if (cached != null &&
        cached.currency == currency &&
        identical(cached.translations, translations) &&
        cached.today == today) {
      return cached;
    }
    final items = dayGroupedItems(monthExpenses, currency, translations);
    final derived = _MonthDerived._(
        currency, translations, today, monthExpenses, items, _Totals.of(monthExpenses, currency));
    _cache[monthExpenses] = derived;
    return derived;
  }
}

/// Pinned collapsing hero. [shrinkOffset] maps linearly to t (0 = expanded,
/// 1 = collapsed), 1:1 with the finger.
///
/// [build] runs on every scroll frame. The amount and the details are built
/// once per delegate (i.e. per data change) and handed to [_BalanceHeader] as
/// the *same* widget instances each frame, so Flutter skips rebuilding them:
/// no money formatting and no text layout while scrolling (BL-058).
class _HeroHeaderDelegate extends SliverPersistentHeaderDelegate {
  _HeroHeaderDelegate({
    required this.totals,
    required this.wishes,
    required this.currency,
    required this.translations,
    required this.metrics,
    required this.controller,
    required this.page,
  });

  /// Null while the month loads: the green stays, without figures.
  final _Totals? totals;
  final WishPreview wishes;
  final String currency;
  final Translations? translations;
  final _HeroMetrics metrics;
  final PageController controller;
  final int page;

  /// Font sizes at t = 0 / t = 1. The figure is laid out at the max size and
  /// scaled down at paint time.
  static const double amountMaxSize = 48;
  static const double amountMinSize = 28;

  ThemeData? _builtForTheme;
  late ThemeData _theme;
  Widget _amount = const SizedBox.shrink();
  Widget _details = const SizedBox.shrink();

  void _ensureChildren(BuildContext context) {
    final theme = Theme.of(context);
    if (identical(theme, _builtForTheme)) return;
    _builtForTheme = theme;
    // Text styles carry the page's colors: take the dark theme's, light on dark.
    _theme = AppTheme.onHero(theme, AppColors.onForest);
    final totals = this.totals;
    if (totals == null) return;
    _amount = FittedBox(
      fit: BoxFit.scaleDown,
      alignment: Alignment.topLeft,
      child: AmountText(
        amountCents: totals.balance,
        currency: currency,
        quietDecimals: false,
        style: appDisplay(
          AppColors.onForest,
          fontSize: amountMaxSize,
          color: totals.balance < 0 ? AppStripColors.over : null,
        ),
      ),
    );
    _details = RepaintBoundary(
      child: _HeroDetails(totals: totals, wishes: wishes, currency: currency, translations: translations),
    );
  }

  @override
  double get minExtent => metrics.min;
  @override
  double get maxExtent => metrics.max;

  @override
  Widget build(BuildContext context, double shrinkOffset, bool overlapsContent) {
    _ensureChildren(context);
    final t = (shrinkOffset / (maxExtent - minExtent)).clamp(0.0, 1.0);
    return RepaintBoundary(
      child: ForestSurface(
        top: metrics.top,
        lightHeight: metrics.lightHeight,
        bottomRadius: AppDimens.radiusHero,
        controller: controller,
        page: page,
        child: Theme(
          data: _theme,
          child: SizedBox.expand(child: _BalanceHeader(t: t, amount: _amount, details: _details)),
        ),
      ),
    );
  }

  @override
  bool shouldRebuild(_HeroHeaderDelegate old) =>
      old.totals?.spent != totals?.spent ||
      old.totals?.savings != totals?.savings ||
      old.totals?.income != totals?.income ||
      old.wishes.total != wishes.total ||
      old.wishes.count != wishes.count ||
      old.currency != currency ||
      old.translations != translations ||
      old.metrics != metrics;
}

/// Heights of the green header. Its text grows with the system font size, so
/// its extents do too.
@immutable
class _HeroMetrics {
  const _HeroMetrics({required this.top, required this.textScale, required this.withWishes});

  factory _HeroMetrics.of(BuildContext context, {bool withWishes = false}) => _HeroMetrics(
        // The top bar: status bar, its row and the padding around it.
        top: MediaQuery.paddingOf(context).top + AppTopBar.height + AppSpacing.sm * 2,
        textScale: MediaQuery.textScalerOf(context).scale(100) / 100,
        withWishes: withWishes,
      );

  final double top;
  final double textScale;

  /// Whether there is a line for the previewed wishes.
  final bool withWishes;

  // Gaps and strip, then the text lines: figure, caption, label and amount.
  double get _plain => 8 + 8 + 16 + MonthStrip.height + 12 + 24 + textScale * (48 + 21 + 21 + 22);
  double get max => _plain + (withWishes ? WishPreviewLine.heightFor(textScale) : 0);

  /// The same for every month, so that the light doesn't jump between them.
  double get lightHeight => top + _plain;
  double get min => 8 + 20 + textScale * _HeroHeaderDelegate.amountMinSize;

  @override
  bool operator ==(Object other) =>
      other is _HeroMetrics && other.top == top && other.textScale == textScale && other.withWishes == withWishes;

  @override
  int get hashCode => Object.hash(top, textScale, withWishes);
}

/// The month's active budgets, or nothing when there
/// are none. Live via [budgetProgressProvider] (BL-063): saving or deleting a
/// transaction anywhere updates it without manual reloads. While the dashboard
/// tab is hidden ([active] false) it stops listening and keeps showing the
/// last value, so writes on other tabs don't rebuild it (BL-068); the
/// provider's cache makes resuming instant.
class _ActiveBudgets extends ConsumerStatefulWidget {
  const _ActiveBudgets({required this.month, required this.active, required this.translations});

  final DateTime month;
  final bool active;
  final Translations? translations;

  @override
  ConsumerState<_ActiveBudgets> createState() => _ActiveBudgetsState();
}

class _ActiveBudgetsState extends ConsumerState<_ActiveBudgets> with AutomaticKeepAliveClientMixin {
  BudgetMonthProgress? _last;

  /// Scrolled away, they are still there when scrolling back up, instead of
  /// loading again and pushing the list down.
  @override
  bool get wantKeepAlive => true;

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final month = DateTime(widget.month.year, widget.month.month);
    if (widget.active) {
      _last = ref.watch(budgetProgressProvider(month)).valueOrNull ?? _last;
    }
    final progress = _last;
    if (progress == null) return const SizedBox.shrink();
    final budgetRepo = ref.read(budgetRepositoryProvider);
    final monthKey = monthKeyOf(month);
    final active = progress.budgets.where((b) => budgetRepo.isActiveForMonth(b, monthKey)).toList();
    if (active.isEmpty) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          container: true,
          label: widget.translations?.t('dashboard.active_budgets') ?? 'Active budgets',
          child: _BudgetGrid(
            budgets: active.take(4).toList(),
            progress: progress.spent,
            wishes: ref.watch(wishPreviewProvider).inMonth(month),
          ),
        ),
        const SizedBox(height: AppSpacing.md),
      ],
    );
  }
}

/// The dashboard's active-budgets preview: up to 4 budgets in two columns.
/// Every one taps through to the Budgets tab.
class _BudgetGrid extends StatelessWidget {
  const _BudgetGrid({required this.budgets, required this.progress, required this.wishes});

  final List<Budget> budgets;
  final Map<String, int> progress;
  final WishPreview wishes;

  @override
  Widget build(BuildContext context) {
    Widget cell(int i) => Expanded(
          child: i < budgets.length
              ? _BudgetProgressTile(
                  budget: budgets[i],
                  spent: progress[budgets[i].id] ?? 0,
                  wished: wishes.forBudget(budgets[i]).cents,
                )
              : const SizedBox.shrink(),
        );
    return Column(
      children: [
        for (var i = 0; i < budgets.length; i += 2)
          Row(
            children: [
              cell(i),
              if (budgets.length > 1) ...[const SizedBox(width: AppSpacing.sm), cell(i + 1)],
            ],
          ),
      ],
    );
  }
}

class _BudgetProgressTile extends StatelessWidget {
  const _BudgetProgressTile({required this.budget, required this.spent, required this.wished});

  final Budget budget;
  final int spent;

  /// What its previewed wishes would add.
  final int wished;

  @override
  Widget build(BuildContext context) {
    final ratio = budget.amount == 0 ? 0.0 : (spent / budget.amount).clamp(0.0, 1.0);
    final over = spent > budget.amount;
    final semantic = context.semanticColors;
    final colors = context.appColors;
    final textTheme = Theme.of(context).textTheme;
    return InkWell(
      onTap: () => context.go('/budgets'),
      borderRadius: BorderRadius.circular(AppDimens.radiusCard),
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.sm),
        child: Column(
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(budget.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: textTheme.labelLarge),
                ),
                const SizedBox(width: AppSpacing.xs),
                Text(
                  '${budget.amount == 0 ? 0 : (spent / budget.amount * 100).round()} %',
                  style: textTheme.bodySmall!.copyWith(
                    color: over ? semantic.over : colors.textMuted,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.sm),
            ThinProgressBar(
              value: ratio,
              fillColor: over ? semantic.over : colors.accent,
              preview: budget.amount == 0 ? 0 : wished / budget.amount,
            ),
          ],
        ),
      ),
    );
  }
}
