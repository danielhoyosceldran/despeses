import 'dart:math' as math;

import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/format/money.dart';
import '../../core/navigation/bottom_up_route.dart';
import '../../core/providers/app_providers.dart';
import '../../core/theme/app_theme.dart';
import '../../data/database.dart';
import '../../domain/repositories/budget_repository.dart' show monthKeyOf;
import '../widgets/app_top_bar.dart';
import '../widgets/canut_art.dart';
import '../widgets/category_mark.dart';
import '../widgets/confirm_dialog.dart';
import '../widgets/drag_up_fab.dart';
import '../widgets/empty_state.dart';
import '../widgets/error_retry.dart';
import '../widgets/search_field.dart';
import '../widgets/section_surface.dart';
import '../widgets/target_row.dart';
import 'budget_entry/budget_entry_screen.dart';
import 'goal_entry/goal_entry_screen.dart';

/// Which of the two goal-like collections is showing.
enum _Tab { budgets, goals }

/// Budgets & goals: a `SegmentedButton` switches between the spend-limit budget
/// list (progress bar filling toward a cap) and the savings-goal list (progress
/// bar filling toward a target). Both live here because they are the same
/// mental model — a target on a category — read in opposite directions.
class BudgetsScreen extends ConsumerStatefulWidget {
  const BudgetsScreen({super.key});

  @override
  ConsumerState<BudgetsScreen> createState() => _BudgetsScreenState();
}

class _BudgetsScreenState extends ConsumerState<BudgetsScreen> {
  _Tab _tab = _Tab.budgets;

  bool _showActiveOnly = true;
  final _searchController = TextEditingController();

  final Set<String> _selectedIds = {};

  // Both tabs live in a horizontal PageView (swipe budgets ↔ goals, mirroring
  // the Dashboard's month swipe), kept in sync with the SegmentedButton.
  late final PageController _pageController;

  bool get _selectionMode => _selectedIds.isNotEmpty;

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

  Future<void> _deleteSelected(String Function(String) tr) async {
    final count = _selectedIds.length;
    final confirmed = await showConfirmDialog(
      context,
      title: _tab == _Tab.budgets ? tr('budgets.delete_title') : tr('goals.delete_title'),
      message: (_tab == _Tab.budgets ? tr('budgets.delete_message') : tr('goals.delete_message'))
          .replaceAll('{{count}}', '$count'),
      confirmLabel: tr('common.delete'),
      cancelLabel: tr('common.cancel'),
      destructive: true,
    );
    if (!confirmed) return;
    if (_tab == _Tab.budgets) {
      final repo = ref.read(budgetRepositoryProvider);
      for (final id in _selectedIds) {
        await repo.delete(id);
      }
    } else {
      final repo = ref.read(savingsGoalRepositoryProvider);
      for (final id in _selectedIds) {
        await repo.delete(id);
      }
    }
    if (!mounted) return;
    setState(() => _selectedIds.clear());
  }

  @override
  Widget build(BuildContext context) {
    final t = ref.watch(translationsProvider).asData?.value;
    String tr(String k) => t?.t(k) ?? k;
    final honey = _honeyOf(context);

    return Scaffold(
      floatingActionButton: DragUpFab(
        // One per tab: a sheet built for one must not open for the other.
        key: ValueKey(_tab),
        label: tr('common.add'),
        pageBuilder: (_, close) => _tab == _Tab.budgets
            ? BudgetEntryScreen(onClose: close)
            : GoalEntryScreen(onClose: close),
        child: const Icon(LucideIcons.plus300, size: 24),
      ),
      body: Column(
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
                          segments: [
                            ButtonSegment(value: _Tab.budgets, label: Text(tr('budgets.tab_budgets'))),
                            ButtonSegment(value: _Tab.goals, label: Text(tr('budgets.tab_goals'))),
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
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// What the archive button does next, on the active tab.
  String _archiveLabel(String Function(String) tr) => tr(switch ((_tab, _showActiveOnly)) {
        (_Tab.budgets, true) => 'budgets.show_expired',
        (_Tab.budgets, false) => 'budgets.show_active',
        (_Tab.goals, true) => 'goals.show_completed',
        (_Tab.goals, false) => 'goals.show_in_progress',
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
                hint: tr(_tab == _Tab.budgets ? 'budgets.search' : 'goals.search'),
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
    final progress = async.valueOrNull;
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
    final pace = ref.read(budgetAnalyticsProvider);

    final marks = ref.watch(categoryMarksProvider);
    Color colorOf(Budget b) => marks[b.categoryId]?.colorIn(context) ?? context.appColors.accent;
    double ratioOf(Budget b) => b.amount == 0 ? 0 : (progress.spent[b.id] ?? 0) / b.amount;

    return _page(
      tr,
      total: inTab.length,
      count: visible.length,
      empty: tr(_showActiveOnly ? 'budgets.empty' : 'budgets.no_expired'),
      emptyHint: _showActiveOnly ? tr('budgets.empty_hint') : null,
      noMatch: tr('budgets.no_match'),
      summary: () => _Summary(
        figure: _showActiveOnly
            ? tr('budgets.within_of')
                .replaceAll('{{count}}', '${inTab.where((b) => (progress.spent[b.id] ?? 0) <= b.amount).length}')
                .replaceAll('{{total}}', '${inTab.length}')
            : '${inTab.length}',
        caption: tr(_showActiveOnly ? 'budgets.within' : 'budgets.expired'),
        fills: _fullest([for (final b in inTab) (ratioOf(b), ratioOf(b) > 1 ? over : colorOf(b))]),
      ),
      row: (index) {
        final budget = visible[index];
        final spent = progress.spent[budget.id] ?? 0;
        final left = budget.amount - spent;
        final projected = _showActiveOnly && spent > 0 ? pace.paceOf(budget, spent, asOf: now).projectedEndCents : null;
        return TargetRow(
          name: budget.name,
          detail: tr('budgets.spent_of')
              .replaceAll('{{amount}}', formatMoney(spent, budget.currency))
              .replaceAll('{{total}}', formatMoney(budget.amount, budget.currency)),
          figure: formatMoney(left.abs(), budget.currency),
          caption: tr(left < 0 ? 'budgets.over' : (_showActiveOnly ? 'budgets.left' : 'budgets.unspent')),
          figureColor: left < 0 ? over : null,
          ratio: ratioOf(budget),
          barColor: left < 0 ? over : colorOf(budget),
          leading: BudgetMark(budget),
          // Where it is heading at this pace; on the last day, it is there.
          note: projected == null || projected == spent
              ? null
              : tr(budget.budgetType == 'monthly' ? 'budgets.projected_month' : 'budgets.projected_end')
                  .replaceAll('{{amount}}', formatMoney(projected, budget.currency)),
          noteColor: projected != null && projected > budget.amount ? over : null,
          selectionMode: _selectionMode,
          selected: _selectedIds.contains(budget.id),
          onLongPress: () => _toggleSelection(budget.id),
          onTap: () => _selectionMode ? _toggleSelection(budget.id) : _openBudgetEntry(budget),
        );
      },
    );
  }

  Widget _buildGoalList(String Function(String) tr) {
    final now = DateTime.now();
    final provider = goalProgressProvider(DateTime(now.year, now.month, now.day));
    final async = ref.watch(provider);
    final goals = async.valueOrNull;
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

    final marks = ref.watch(categoryMarksProvider);
    Color colorOf(SavingsGoal g) => marks[g.categoryId]?.colorIn(context) ?? savings;

    return _page(
      tr,
      total: inTab.length,
      count: visible.length,
      empty: tr(_showActiveOnly ? 'goals.empty' : 'goals.no_completed'),
      emptyHint: _showActiveOnly ? tr('goals.empty_hint') : null,
      noMatch: tr('goals.no_match'),
      summary: () => _Summary(
        figure: '${inTab.length}',
        caption: tr(_showActiveOnly
            ? (inTab.length == 1 ? 'goals.in_progress_one' : 'goals.in_progress_other')
            : 'goals.completed'),
        fills: _fullest([for (final (goal, progress) in inTab) (progress.ratio, colorOf(goal))]),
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
          barColor: progress.reached ? savings : colorOf(goal),
          leading: CategoryMark(marks[goal.categoryId]),
          // How much per month is still needed to hit the deadline.
          note: perMonth == null || progress.reached
              ? null
              : tr('goals.per_month').replaceAll('{{amount}}', formatMoney(perMonth, goal.currency)),
          selectionMode: _selectionMode,
          selected: _selectedIds.contains(goal.id),
          onLongPress: () => _toggleSelection(goal.id),
          onTap: () => _selectionMode ? _toggleSelection(goal.id) : _openGoalEntry(goal),
        );
      },
    );
  }
}

AppColors _honeyOf(BuildContext context) =>
    Theme.of(context).brightness == Brightness.dark ? AppColors.onHoneyDark : AppColors.onHoneyLight;

/// The three nearest their target, for the header's tubes.
List<(double, Color)> _fullest(List<(double, Color)> fills) =>
    (fills..sort((a, b) => b.$1.compareTo(a.$1))).take(3).toList();

/// How a tab is doing, on its header.
class _Summary {
  const _Summary({required this.figure, required this.caption, required this.fills});

  final String figure;
  final String caption;
  final List<(double, Color)> fills;
}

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
        // A large text needs the whole width.
        showTubes: scale <= 1.3,
        // Figure and a caption of up to two lines, or the tubes.
        height: summary == null ? 0 : math.max(CanutTubes.size.height + AppSpacing.sm, AppSpacing.lg + scale * 86),
      ),
    );
  }
}

class _HoneyHeaderDelegate extends SliverPersistentHeaderDelegate {
  const _HoneyHeaderDelegate({
    required this.summary,
    required this.colors,
    required this.showTubes,
    required this.height,
  });

  final _Summary? summary;
  final AppColors colors;
  final bool showTubes;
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
                      child: Row(
                        children: [
                          Expanded(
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
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: Theme.of(context).textTheme.bodySmall!.copyWith(color: colors.textMuted),
                                ),
                              ],
                            ),
                          ),
                          if (showTubes) ...[
                            const SizedBox(width: AppSpacing.md),
                            CanutTubes(summary.fills),
                          ],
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
      old.summary != summary || old.colors != colors || old.showTubes != showTubes || old.height != height;
}
