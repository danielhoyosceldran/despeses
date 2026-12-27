import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/format/money.dart';
import '../../core/haptics/haptics.dart';
import '../../core/navigation/bottom_up_route.dart';
import '../../core/providers/app_providers.dart';
import '../../core/theme/app_theme.dart';
import '../../data/database.dart';
import '../../domain/repositories/analytics/analytics_budgets.dart';
import '../../domain/repositories/budget_repository.dart' show monthKeyOf, BudgetMonthProgress;
import '../../domain/repositories/savings_goal_repository.dart' show GoalProgress;
import '../../domain/repositories/wish_repository.dart';
import '../widgets/app_top_bar.dart';
import '../widgets/canut_art.dart';
import '../widgets/confirm_dialog.dart';
import '../widgets/drag_up_fab.dart';
import '../widgets/empty_state.dart';
import '../widgets/error_retry.dart';
import '../widgets/search_field.dart';
import '../widgets/section_surface.dart';
import '../widgets/target_row.dart';
import '../widgets/wish_preview.dart';
import '../widgets/wish_row.dart';
import 'analytics/tracked_detail.dart';
import 'budget_entry/budget_entry_screen.dart';
import 'goal_entry/goal_entry_screen.dart';
import 'wish_entry/wish_entry_screen.dart';

/// Which of the collections is showing.
enum _Tab { budgets, goals, wishes }

/// Budgets, goals and wishes: a `SegmentedButton` switches between the
/// spend-limit budget list (progress bar filling toward a cap), the
/// savings-goal list (progress bar filling toward a target) and the wishlist,
/// whose previewed wishes show in gold on those caps.
class BudgetsScreen extends ConsumerStatefulWidget {
  const BudgetsScreen({super.key});

  /// Its place in the bottom bar (see [currentTabIndexProvider]).
  static const tabIndex = 2;

  @override
  ConsumerState<BudgetsScreen> createState() => _BudgetsScreenState();
}

class _BudgetsScreenState extends ConsumerState<BudgetsScreen> {
  _Tab _tab = _Tab.budgets;

  bool _showActiveOnly = true;
  final _searchController = TextEditingController();

  final Set<String> _selectedIds = {};

  // The tabs live in a horizontal PageView (swiped like the Dashboard's months), kept in sync with the SegmentedButton.
  late final PageController _pageController;

  bool get _selectionMode => _selectedIds.isNotEmpty;

  /// What was last shown. While another tab is on screen it stays as it is and
  /// nothing is watched, so writes made there don't recompute budgets and goals
  /// nor rebuild this screen; the last figures are shown until the new ones
  /// arrive when coming back.
  Widget? _shown;
  BudgetMonthProgress? _lastBudgets;
  List<(SavingsGoal, GoalProgress)>? _lastGoals;

  String get _currentMonthKey => monthKeyOf(DateTime.now());

  @override
  void initState() {
    super.initState();
    _pageController = PageController(initialPage: _tab.index);
  }

  @override
  void dispose() {
    _pageController.dispose();
    _searchController.dispose();
    super.dispose();
  }

  void _toggleSelection(String id) {
    setState(() {
      if (_selectedIds.contains(id)) {
        _selectedIds.remove(id);
      } else {
        _selectedIds.add(id);
      }
    });
  }

  /// SegmentedButton tap → animate the PageView; [_onPageChanged] then updates
  /// the tab state (single source of truth for which tab is active).
  void _switchTab(_Tab tab) {
    if (tab == _tab) return;
    _pageController.animateToPage(
      tab.index,
      duration: const Duration(milliseconds: 300),
      curve: Curves.easeOutCubic,
    );
  }

  void _onPageChanged(int index) {
    setState(() {
      _tab = _Tab.values[index];
      _selectedIds.clear();
    });
  }

  void _openBudgetEntry(Budget budget) =>
      Navigator.of(context, rootNavigator: true).push<bool>(bottomUpRoute(BudgetEntryScreen(budget: budget)));

  void _openGoalEntry(SavingsGoal goal) =>
      Navigator.of(context, rootNavigator: true).push<bool>(bottomUpRoute(GoalEntryScreen(goal: goal)));

  void _openWishEntry(WishEntry entry) =>
      Navigator.of(context, rootNavigator: true).push<bool>(bottomUpRoute(WishEntryScreen(entry: entry)));

  Future<void> _deleteSelected(String Function(String) tr) async {
    final count = _selectedIds.length;
    final confirmed = await showConfirmDialog(
      context,
      title: tr('${_tab.name}.delete_title'),
      message: tr('${_tab.name}.delete_message').replaceAll('{{count}}', '$count'),
      confirmLabel: tr('common.delete'),
      cancelLabel: tr('common.cancel'),
      destructive: true,
    );
    if (!confirmed) return;
    switch (_tab) {
      case _Tab.budgets:
        final repo = ref.read(budgetRepositoryProvider);
        for (final id in _selectedIds) {
          await repo.delete(id);
        }
      case _Tab.goals:
        final repo = ref.read(savingsGoalRepositoryProvider);
        for (final id in _selectedIds) {
          await repo.delete(id);
        }
      case _Tab.wishes:
        await ref.read(wishRepositoryProvider).deleteMany(_selectedIds.toList());
    }
    if (!mounted) return;
    setState(() => _selectedIds.clear());
  }

  @override
  Widget build(BuildContext context) {
    final onScreen = ref.watch(currentTabIndexProvider.select((index) => index == BudgetsScreen.tabIndex));
    return onScreen ? _shown = _buildScreen(context) : _shown ??= _buildScreen(context);
  }

  Widget _buildScreen(BuildContext context) {
    final t = ref.watch(translationsProvider).asData?.value;
    String tr(String k) => t?.t(k) ?? k;
    final honey = _honeyOf(context);

    return Scaffold(
      floatingActionButton: DragUpFab(
        // One per tab: a sheet built for one must not open for the other.
        key: ValueKey(_tab),
        label: tr('common.add'),
        pageBuilder: (_, close) => switch (_tab) {
          _Tab.budgets => BudgetEntryScreen(onClose: close),
          _Tab.goals => GoalEntryScreen(onClose: close),
          _Tab.wishes => WishEntryScreen(onClose: close),
        },
        child: const Icon(LucideIcons.plus300, size: 24),
      ),
      body: WithWishPreviewButton(
        child: Column(
        children: [
          SectionSurface(
            color: honey.bg,
            child: Theme(
              data: AppTheme.onHero(Theme.of(context), honey),
              child: Column(
                children: [
                  AppTopBar(
                    title: tr('nav.budgets'),
                    selectionCount: _selectedIds.length,
                    onClearSelection: () => setState(() => _selectedIds.clear()),
                    onDeleteSelection: () => _deleteSelected(tr),
                    actions: [
                      TopBarCircleButton(
                        icon: LucideIcons.archive300,
                        color: _showActiveOnly ? null : honey.accent,
                        onTap: () => setState(() => _showActiveOnly = !_showActiveOnly),
                        semanticLabel: _archiveLabel(tr),
                      ),
                    ],
                  ),
                  if (!_selectionMode)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(AppSpacing.md, 0, AppSpacing.md, AppSpacing.sm),
                      child: SizedBox(
                        width: double.infinity,
                        child: SegmentedButton<_Tab>(
                          showSelectedIcon: false,
                          // Three names share the width: little air at their
                          // sides, and a large text shrinks before it wraps.
                          style: const ButtonStyle(
                            padding: WidgetStatePropertyAll(EdgeInsets.symmetric(horizontal: AppSpacing.sm)),
                          ),
                          segments: [
                            for (final (tab, label) in [
                              (_Tab.budgets, 'budgets.tab_budgets'),
                              (_Tab.goals, 'budgets.tab_goals'),
                              (_Tab.wishes, 'wishes.tab'),
                            ])
                              ButtonSegment(
                                value: tab,
                                label: FittedBox(fit: BoxFit.scaleDown, child: Text(tr(label), maxLines: 1)),
                              ),
                          ],
                          selected: {_tab},
                          onSelectionChanged: (s) => _switchTab(s.first),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
          Expanded(
            child: PageView(
              controller: _pageController,
              // No page swipe while selecting — the gesture would clash
              // with the row drag and mixing selections across tabs.
              physics: _selectionMode ? const NeverScrollableScrollPhysics() : null,
              onPageChanged: _onPageChanged,
              children: [
                _buildBudgetList(tr),
                _buildGoalList(tr),
                _buildWishList(tr),
              ],
            ),
          ),
        ],
      ),
      ),
    );
  }

  /// What the archive button does next, on the active tab.
  String _archiveLabel(String Function(String) tr) => tr(switch ((_tab, _showActiveOnly)) {
        (_Tab.budgets, true) => 'budgets.show_expired',
        (_Tab.budgets, false) => 'budgets.show_active',
        (_Tab.goals, true) => 'goals.show_completed',
        (_Tab.goals, false) => 'goals.show_in_progress',
        (_Tab.wishes, true) => 'wishes.show_bought',
        (_Tab.wishes, false) => 'wishes.show_pending',
      });

  bool _matches(String name) => name.toLowerCase().contains(_searchController.text.trim().toLowerCase());

  /// One tab: the end of the honey header with its [summary], which leaves as
  /// the list scrolls, then the search and the rows.
  ///
  /// [total] counts the whole tab and [count] what the search leaves of it.
  /// Without any, there is nothing to sum up or to search.
  Widget _page(
    String Function(String) tr, {
    required int total,
    required int count,
    required _Summary Function() summary,
    required String empty,
    required String noMatch,
    required String? emptyHint,
    required Widget Function(int index) row,
  }) {
    return CustomScrollView(
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      slivers: [
        _HoneyHeader(summary: total == 0 ? null : summary()),
        if (total > 0 && !_selectionMode)
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(AppSpacing.md, AppSpacing.md, AppSpacing.md, 0),
            sliver: SliverToBoxAdapter(
              child: SearchField(
                controller: _searchController,
                hint: tr('${_tab.name}.search'),
                clearLabel: tr('a11y.clear_search'),
                onChanged: (_) => setState(() {}),
              ),
            ),
          ),
        if (count == 0)
          SliverPadding(
            padding: const EdgeInsets.only(bottom: AppSpacing.xxxl),
            sliver: SliverFillRemaining(
              hasScrollBody: false,
              child: total == 0
                  ? EmptyState(empty, hint: emptyHint, scene: CanutScene.empty)
                  : EmptyState(noMatch, scene: CanutScene.noMatch),
            ),
          )
        else
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(AppSpacing.md, AppSpacing.md, AppSpacing.md, AppSpacing.fabClearance),
            sliver: SliverList.builder(
              itemCount: count,
              itemBuilder: (context, index) =>
                  Padding(padding: const EdgeInsets.only(bottom: AppSpacing.sm), child: row(index)),
            ),
          ),
      ],
    );
  }

  /// Without the list yet, or without it at all: the header doesn't blink.
  Widget _bare(Widget child) => CustomScrollView(
        physics: const NeverScrollableScrollPhysics(),
        slivers: [const _HoneyHeader(), SliverFillRemaining(hasScrollBody: false, child: child)],
      );

  Widget _buildBudgetList(String Function(String) tr) {
    final now = DateTime.now();
    final provider = budgetProgressProvider(DateTime(now.year, now.month));
    final async = ref.watch(provider);
    final progress = _lastBudgets = async.valueOrNull ?? (async.hasError ? null : _lastBudgets);
    if (progress == null) {
      return async.hasError
          ? _bare(ErrorRetry(
              onRetry: () => ref.invalidate(provider),
              message: tr('budgets.error_load'),
              retryLabel: tr('common.retry'),
            ))
          : _bare(const Center(child: CircularProgressIndicator()));
    }
    final repo = ref.read(budgetRepositoryProvider);
    final inTab = progress.budgets
        .where((b) => repo.isActiveForMonth(b, _currentMonthKey) == _showActiveOnly)
        .toList();
    final visible = inTab.where((b) => _matches(b.name)).toList();
    final over = context.semanticColors.over;
    // Bought now, a wish only counts in the budgets that are running.
    final wishes = _showActiveOnly ? ref.watch(wishPreviewProvider) : WishPreview.none;

    return _page(
      tr,
      total: inTab.length,
      count: visible.length,
      empty: tr(_showActiveOnly ? 'budgets.empty' : 'budgets.no_expired'),
      emptyHint: _showActiveOnly ? tr('budgets.empty_hint') : null,
      noMatch: tr('budgets.no_match'),
      summary: () => (
        figure: _showActiveOnly
            ? tr('budgets.within_of')
                .replaceAll('{{count}}', '${inTab.where((b) => (progress.spent[b.id] ?? 0) <= b.amount).length}')
                .replaceAll('{{total}}', '${inTab.length}')
            : '${inTab.length}',
        caption: tr(_showActiveOnly ? 'budgets.within' : 'budgets.expired'),
      ),
      row: (index) {
        final budget = visible[index];
        final spent = progress.spent[budget.id] ?? 0;
        final left = budget.amount - spent;
        final projected = _showActiveOnly && spent > 0 && left >= 0
            ? BudgetPace(budget, spent, asOf: now).projectedEndCents ?? 0
            : 0;
        final wished = wishes.forBudget(budget);
        final leftAfter = left - wished.cents;
        return TargetRow(
          name: budget.name,
          detail: tr('budgets.spent_of')
              .replaceAll('{{amount}}', formatMoney(spent, budget.currency))
              .replaceAll('{{total}}', formatMoney(budget.amount, budget.currency)),
          figure: formatMoney(left.abs(), budget.currency),
          caption: tr(left < 0 ? 'budgets.over' : (_showActiveOnly ? 'budgets.left' : 'budgets.unspent')),
          figureColor: left < 0 ? over : null,
          ratio: budget.amount == 0 ? 0 : spent / budget.amount,
          barColor: left < 0 ? over : context.appColors.accent,
          // Only as a warning: at this pace it will pass the limit.
          note: projected <= budget.amount
              ? null
              : tr(budget.budgetType == 'monthly' ? 'budgets.projected_month' : 'budgets.projected_end')
                  .replaceAll('{{amount}}', formatMoney(projected, budget.currency)),
          noteColor: over,
          previewRatio: wished.cents / budget.amount,
          previewNote: wished.count == 0
              ? null
              : tr('wishes.budget_${leftAfter < 0 ? 'over' : 'left'}_${wished.count == 1 ? 'one' : 'other'}')
                  .replaceAll('{{amount}}', formatMoney(leftAfter.abs(), budget.currency))
                  .replaceAll('{{count}}', '${wished.count}'),
          previewNoteColor: leftAfter < 0 ? over : null,
          selectionMode: _selectionMode,
          selected: _selectedIds.contains(budget.id),
          onLongPress: () => _toggleSelection(budget.id),
          onTap: () => _selectionMode ? _toggleSelection(budget.id) : BudgetDetailScreen.push(context, budget),
          tapHint: tr('a11y.view_transactions'),
          onEdit: () => _openBudgetEntry(budget),
          editLabel: tr('a11y.edit_named').replaceAll('{{name}}', budget.name),
        );
      },
    );
  }

  Widget _buildGoalList(String Function(String) tr) {
    final now = DateTime.now();
    final provider = goalProgressProvider(DateTime(now.year, now.month, now.day));
    final async = ref.watch(provider);
    final goals = _lastGoals = async.valueOrNull ?? (async.hasError ? null : _lastGoals);
    if (goals == null) {
      return async.hasError
          ? _bare(ErrorRetry(
              onRetry: () => ref.invalidate(provider),
              message: tr('goals.error_load'),
              retryLabel: tr('common.retry'),
            ))
          : _bare(const Center(child: CircularProgressIndicator()));
    }
    // The savings mirror of the budgets active/expired filter.
    final inTab = goals.where((g) => g.$2.reached != _showActiveOnly).toList();
    final visible = inTab.where((g) => _matches(g.$1.name)).toList();
    final savings = context.semanticColors.savings;

    return _page(
      tr,
      total: inTab.length,
      count: visible.length,
      empty: tr(_showActiveOnly ? 'goals.empty' : 'goals.no_completed'),
      emptyHint: _showActiveOnly ? tr('goals.empty_hint') : null,
      noMatch: tr('goals.no_match'),
      summary: () => (
        figure: '${inTab.length}',
        caption: tr(_showActiveOnly
            ? (inTab.length == 1 ? 'goals.in_progress_one' : 'goals.in_progress_other')
            : 'goals.completed'),
      ),
      row: (index) {
        final (goal, progress) = visible[index];
        final perMonth = progress.perMonthNeeded;
        return TargetRow(
          name: goal.name,
          detail: tr('goals.saved_of')
              .replaceAll('{{amount}}', formatMoney(progress.saved, goal.currency))
              .replaceAll('{{total}}', formatMoney(goal.targetAmount, goal.currency)),
          figure: formatMoney(progress.reached ? progress.saved : progress.remaining, goal.currency),
          caption: tr(progress.reached ? 'goals.reached' : 'goals.left'),
          figureColor: progress.reached ? savings : null,
          ratio: progress.ratio,
          barColor: savings,
          // How much per month is still needed to hit the deadline.
          note: perMonth == null || progress.reached
              ? null
              : tr('goals.per_month').replaceAll('{{amount}}', formatMoney(perMonth, goal.currency)),
          selectionMode: _selectionMode,
          selected: _selectedIds.contains(goal.id),
          onLongPress: () => _toggleSelection(goal.id),
          onTap: () => _selectionMode ? _toggleSelection(goal.id) : GoalDetailScreen.push(context, goal),
          tapHint: tr('a11y.view_transactions'),
          onEdit: () => _openGoalEntry(goal),
          editLabel: tr('a11y.edit_named').replaceAll('{{name}}', goal.name),
        );
      },
    );
  }

  Widget _buildWishList(String Function(String) tr) {
    final async = ref.watch(wishesProvider);
    final wishes = async.valueOrNull;
    if (wishes == null) {
      return async.hasError
          ? _bare(ErrorRetry(
              onRetry: () => ref.invalidate(wishesProvider),
              message: tr('wishes.error_load'),
              retryLabel: tr('common.retry'),
            ))
          : _bare(const Center(child: CircularProgressIndicator()));
    }
    final currency = ref.watch(profileStreamProvider).valueOrNull?.currency ?? 'EUR';
    final categoryLabels = ref.watch(categoryLabelsProvider);
    final tagLabels = ref.watch(tagLabelsProvider).valueOrNull ?? const {};
    // The archive holds the bought ones.
    final inTab = wishes.where((w) => w.isBought != _showActiveOnly).toList();
    final visible = inTab.where((w) => _matches(w.wish.title)).toList();

    return _page(
      tr,
      total: inTab.length,
      count: visible.length,
      empty: tr(_showActiveOnly ? 'wishes.empty' : 'wishes.no_bought'),
      emptyHint: _showActiveOnly ? tr('wishes.empty_hint') : null,
      noMatch: tr('wishes.no_match'),
      summary: () {
        final count = inTab.length;
        final previewed = inTab.where((w) => w.isPreviewed).length;
        return (
          figure: formatMoney(
            inTab.fold(0, (sum, w) => w.wish.currency == currency ? sum + (w.wish.price ?? 0) : sum),
            currency,
          ),
          caption: _showActiveOnly
              ? [
                  tr(count == 1 ? 'wishes.one' : 'wishes.other').replaceAll('{{count}}', '$count'),
                  if (previewed > 0) tr('wishes.previewed').replaceAll('{{count}}', '$previewed'),
                ].join(', ')
              : '$count ${tr(count == 1 ? 'wishes.bought_one' : 'wishes.bought')}',
        );
      },
      row: (index) {
        final entry = visible[index];
        final wish = entry.wish;
        return WishRow(
          key: ValueKey(wish.id),
          entry: entry,
          detail: [
            ?categoryLabels[wish.categoryId],
            for (final id in entry.tagIds) ?tagLabels[id],
          ].join(' · '),
          noPrice: tr('wishes.no_price'),
          previewLabel: tr('wishes.preview_named').replaceAll('{{name}}', wish.title),
          onPreview: entry.isBought
              ? null
              : (value) {
                  ref.read(hapticsProvider).selection();
                  ref.read(wishRepositoryProvider).setPreviewed([wish.id], value);
                },
          selectionMode: _selectionMode,
          selected: _selectedIds.contains(wish.id),
          onLongPress: () => _toggleSelection(wish.id),
          onTap: () => _selectionMode ? _toggleSelection(wish.id) : _openWishEntry(entry),
        );
      },
    );
  }
}

AppColors _honeyOf(BuildContext context) =>
    Theme.of(context).brightness == Brightness.dark ? AppColors.onHoneyDark : AppColors.onHoneyLight;

/// How a tab is doing, on its header.
typedef _Summary = ({String figure, String caption});

/// The end of the honey header. Its [summary] scrolls away under the tabs and
/// leaves only the rounded edge, pinned.
class _HoneyHeader extends StatelessWidget {
  const _HoneyHeader({this.summary});

  final _Summary? summary;

  @override
  Widget build(BuildContext context) {
    final scale = MediaQuery.textScalerOf(context).scale(100) / 100;
    return SliverPersistentHeader(
      pinned: true,
      delegate: _HoneyHeaderDelegate(
        summary: summary,
        colors: _honeyOf(context),
        // The figure and its caption.
        height: summary == null ? 0 : AppSpacing.md + scale * 62,
      ),
    );
  }
}

class _HoneyHeaderDelegate extends SliverPersistentHeaderDelegate {
  const _HoneyHeaderDelegate({
    required this.summary,
    required this.colors,
    required this.height,
  });

  final _Summary? summary;
  final AppColors colors;
  final double height;

  @override
  double get minExtent => AppSpacing.md;
  @override
  double get maxExtent => minExtent + height;

  @override
  Widget build(BuildContext context, double shrinkOffset, bool overlapsContent) {
    final summary = this.summary;
    return SectionSurface(
      color: colors.bg,
      bottomRadius: AppDimens.radiusHero,
      child: SizedBox.expand(
        child: summary == null || shrinkOffset >= height
            ? null
            : ClipRect(
                child: Stack(
                  children: [
                    // Goes up with the list, at its pace.
                    Positioned(
                      top: -shrinkOffset,
                      left: AppSpacing.lg,
                      right: AppSpacing.lg,
                      height: height,
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(summary.figure, maxLines: 1, style: appDisplay(colors, fontSize: 34)),
                          ),
                          const SizedBox(height: AppSpacing.xs),
                          Text(
                            summary.caption,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: Theme.of(context).textTheme.bodySmall!.copyWith(color: colors.textMuted),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
      ),
    );
  }

  @override
  bool shouldRebuild(_HoneyHeaderDelegate old) =>
      old.summary != summary || old.colors != colors || old.height != height;
}
