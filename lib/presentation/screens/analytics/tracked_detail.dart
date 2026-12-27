import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/format/date.dart';
import '../../../core/i18n/translations.dart';
import '../../../core/navigation/bottom_up_route.dart';
import '../../../core/providers/app_providers.dart';
import '../../../core/theme/app_theme.dart';
import '../../../data/database.dart';
import '../../../domain/repositories/analytics/analytics_math.dart';
import '../../../domain/repositories/budget_repository.dart' show BudgetMovements;
import '../../widgets/app_top_bar.dart';
import '../../widgets/charts/analytics_widgets.dart';
import '../../widgets/charts/breakdown_row.dart';
import '../../widgets/error_retry.dart';
import '../../widgets/thin_progress_bar.dart';
import '../budget_entry/budget_entry_screen.dart';
import '../goal_entry/goal_entry_screen.dart';
import 'analytics_data_providers.dart';
import 'analytics_detail.dart';

/// Analytics details of what a budget or a goal tracks: exactly the
/// transactions its figure adds up, with a pencil to its editor.

const _listPadding = EdgeInsets.fromLTRB(AppSpacing.md, 0, AppSpacing.md, AppSpacing.xxl);

Widget _editButton(BuildContext context, Translations? t, String name, Widget Function() editor) => TopBarCircleButton(
      icon: LucideIcons.pencil300,
      semanticLabel: (t?.t('a11y.edit_named') ?? 'Edit {{name}}').replaceAll('{{name}}', name),
      onTap: () => Navigator.of(context, rootNavigator: true).push<bool>(bottomUpRoute(editor())),
    );

/// How far the total above it is from its limit or target.
Widget _progress(double ratio, Color color) => Padding(
      padding: const EdgeInsets.fromLTRB(AppSpacing.sm, AppSpacing.xs, AppSpacing.sm, AppSpacing.sm),
      child: ThinProgressBar(value: ratio, fillColor: color),
    );

/// Budget detail ---------------------------------------------------------------

/// One budget: what was spent against its limit and every transaction that
/// counts in it. A monthly one goes from month to month; a range one shows its
/// whole period.
class BudgetDetailScreen extends ConsumerStatefulWidget {
  const BudgetDetailScreen({super.key, required this.budget});

  /// As it was when opened; the screen follows its changes.
  final Budget budget;

  static void push(BuildContext context, Budget budget) =>
      Navigator.of(context).push(CupertinoPageRoute(builder: (_) => BudgetDetailScreen(budget: budget)));

  @override
  ConsumerState<BudgetDetailScreen> createState() => _BudgetDetailScreenState();
}

class _BudgetDetailScreenState extends ConsumerState<BudgetDetailScreen> {
  DateTime _month = DateTime(DateTime.now().year, DateTime.now().month);

  /// Last figures shown, kept while another month loads.
  BudgetMovements? _last;

  @override
  Widget build(BuildContext context) {
    final t = ref.watch(translationsProvider).asData?.value;
    final provider = budgetMovementsProvider((id: widget.budget.id, month: _month));
    final async = ref.watch(provider);
    final data = async.hasValue ? async.value : _last;
    _last = data;
    final budget = data?.budget ?? widget.budget;

    final Widget body;
    if (async.hasError) {
      body = ErrorRetry(
        onRetry: () => ref.invalidate(provider),
        message: t?.t('analytics.error_section') ?? 'Could not load this section.',
      );
    } else if (data != null) {
      body = _content(context, t, data);
    } else if (async.hasValue) {
      // Deleted meanwhile, from another tab.
      body = TransactionsByDay(expenses: const [], currency: budget.currency, translations: t);
    } else {
      body = const Center(child: CircularProgressIndicator());
    }
    return detailScaffold(
      title: budget.name,
      actions: [if (data != null) _editButton(context, t, budget.name, () => BudgetEntryScreen(budget: budget))],
      body: body,
    );
  }

  Widget _content(BuildContext context, Translations? t, BudgetMovements data) {
    final budget = data.budget;
    final currency = budget.currency;
    final (start, end) = data.period;
    final last = DateTime(end.year, end.month - 1);
    final spent = data.spent;
    final left = budget.amount - spent;
    final finished = !end.isAfter(DateTime.now());
    final accent = context.appColors.accent;
    final limit = switch ((left < 0, finished)) {
      (true, _) => t?.t('budgets.detail_over') ?? 'Limit of {{total}}, {{amount}} over',
      (_, true) => t?.t('budgets.detail_unspent') ?? 'Limit of {{total}}, {{amount}} unspent',
      _ => t?.t('budgets.detail_left') ?? 'Limit of {{total}}, {{amount}} left',
    };
    final history = data.monthTotals.isEmpty
        ? null
        : ref.watch(spendingHistoryProvider((month: start, currency: currency))).valueOrNull;

    return ListView(
      padding: _listPadding,
      children: [
        DetailSummary(
          label: '${t?.t('analytics.spent_label') ?? 'Spent'} · '
              '${[monthTitle(start), if (last != start) monthTitle(last)].join(' – ')}',
          totalCents: spent,
          currency: currency,
          lines: [
            if (data.active)
              limit
                  .replaceAll('{{total}}', formatAmount(budget.amount, currency))
                  .replaceAll('{{amount}}', formatAmount(left.abs(), currency)),
          ],
        ),
        if (data.active)
          _progress(spent / budget.amount, left < 0 ? context.semanticColors.over : accent),
        if (data.monthTotals.isNotEmpty)
          MonthByMonth(
            totals: data.monthTotals,
            average: history?.monthlyAverage(data.monthTotals),
            month: start,
            currency: currency,
            color: accent,
            translations: t,
            onMonth: (m) => setState(() => _month = m),
          ),
        ..._movements(ref, t, data.expenses, currency),
      ],
    );
  }
}

/// Goal detail -----------------------------------------------------------------

/// One savings goal: what is saved toward its target and every transaction
/// that counts, since the day the goal was created.
class GoalDetailScreen extends ConsumerWidget {
  const GoalDetailScreen({super.key, required this.goal});

  /// As it was when opened; the screen follows its changes.
  final SavingsGoal goal;

  static void push(BuildContext context, SavingsGoal goal) =>
      Navigator.of(context).push(CupertinoPageRoute(builder: (_) => GoalDetailScreen(goal: goal)));

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = ref.watch(translationsProvider).asData?.value;
    final provider = goalMovementsProvider(goal.id);
    final async = ref.watch(provider);
    final data = async.valueOrNull;
    final current = data?.$1 ?? goal;

    final Widget body;
    if (async.hasError) {
      body = ErrorRetry(
        onRetry: () => ref.invalidate(provider),
        message: t?.t('analytics.error_section') ?? 'Could not load this section.',
      );
    } else if (data != null) {
      body = _content(context, ref, t, current, data.$2);
    } else if (async.hasValue) {
      // Deleted meanwhile, from another tab.
      body = TransactionsByDay(expenses: const [], currency: current.currency, translations: t);
    } else {
      body = const Center(child: CircularProgressIndicator());
    }
    return detailScaffold(
      title: current.name,
      actions: [if (data != null) _editButton(context, t, current.name, () => GoalEntryScreen(goal: current))],
      body: body,
    );
  }

  Widget _content(BuildContext context, WidgetRef ref, Translations? t, SavingsGoal goal, List<Expense> expenses) {
    final saved = savingsSetAside(expenses);
    final left = goal.targetAmount - saved;
    return ListView(
      padding: _listPadding,
      children: [
        DetailSummary(
          label: (t?.t('goals.saved_since') ?? 'Saved since {{date}}')
              .replaceAll('{{date}}', formatMediumDate(goal.createdAt)),
          totalCents: saved,
          currency: goal.currency,
          lines: [
            (left > 0
                    ? t?.t('goals.detail_left') ?? 'Target of {{total}}, {{amount}} to go'
                    : t?.t('goals.detail_reached') ?? 'Target of {{total}}, reached')
                .replaceAll('{{total}}', formatAmount(goal.targetAmount, goal.currency))
                .replaceAll('{{amount}}', formatAmount(left, goal.currency)),
          ],
        ),
        _progress(saved / goal.targetAmount, context.semanticColors.savings),
        ..._movements(ref, t, expenses, goal.currency),
      ],
    );
  }
}

/// The [expenses] by category, when there are several, and one by one.
List<Widget> _movements(WidgetRef ref, Translations? t, List<Expense> expenses, String currency) {
  final labels = ref.watch(categoryLabelsProvider);
  final amounts = <String?, int>{};
  final counts = <String?, int>{};
  // Refunds have categories of their own.
  for (final e in expenses.where((e) => e.type != 'refund')) {
    amounts[e.categoryId] = (amounts[e.categoryId] ?? 0) + e.amount;
    counts[e.categoryId] = (counts[e.categoryId] ?? 0) + 1;
  }
  final total = amounts.values.fold<int>(0, (sum, cents) => sum + cents);
  final byCategory = amounts.entries.toList()..sort((a, b) => b.value.compareTo(a.value));
  return [
    if (byCategory.length > 1) ...[
      DetailSectionHeader(t?.t('analytics.by_category') ?? 'By category'),
      for (final MapEntry(key: id, value: cents) in byCategory)
        BreakdownRow(
          label: labels[id] ?? t?.t('analytics.no_category') ?? 'Uncategorized',
          amount: formatAmount(cents, currency),
          share: total == 0 ? 0 : cents / total,
          meta: transactionCountLabel(t, counts[id]!),
        ),
    ],
    DetailSectionHeader(t?.t('analytics.transactions') ?? 'Transactions', trailing: '${expenses.length}'),
    TransactionsByDay(expenses: expenses, currency: currency, translations: t),
  ];
}
