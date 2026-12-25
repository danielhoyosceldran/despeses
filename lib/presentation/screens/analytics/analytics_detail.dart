import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../core/format/date.dart';
import '../../../core/i18n/display_name.dart';
import '../../../core/i18n/translations.dart';
import '../../../core/navigation/bottom_up_route.dart';
import '../../../core/providers/app_providers.dart';
import '../../../core/theme/app_theme.dart';
import '../../../data/database.dart';
import '../../widgets/canut_art.dart';
import '../../widgets/empty_state.dart';
import '../../widgets/amount_text.dart';
import '../../widgets/app_top_bar.dart';
import '../../widgets/charts/analytics_widgets.dart';
import '../../widgets/charts/donut_chart.dart';
import '../../widgets/day_grouped_list.dart';
import '../../widgets/error_retry.dart';
import '../../widgets/expense_row.dart';
import '../expense_entry/expense_entry_screen.dart';
import 'analytics_data_providers.dart';

/// Shared detail pieces --------------------------------------------------------

/// "1 transaction" / "N transactions", translated.
String transactionCountLabel(Translations? t, int count) {
  final key = count == 1 ? 'analytics.transactions_one' : 'analytics.transactions_other';
  return (t?.t(key) ?? (count == 1 ? '{{count}} transaction' : '{{count}} transactions'))
      .replaceAll('{{count}}', '$count');
}

/// Localized "month year" label, first letter capitalized.
String _monthTitle(DateTime month) {
  final s = cachedDateFormat(DateFormat.YEAR_MONTH, locale: dateLocale).format(month);
  return s.isEmpty ? s : s[0].toUpperCase() + s.substring(1);
}

/// Opens a transaction for editing; on save the analytics caches are dropped
/// so every section and detail reflects the change.
Future<void> openAnalyticsTransaction(BuildContext context, WidgetRef ref, String expenseId) async {
  final saved = await Navigator.of(context, rootNavigator: true).push<bool>(
    bottomUpRoute(ExpenseEntryScreen(expenseId: expenseId)),
  );
  if (saved == true) invalidateAnalyticsSections(ref);
}

/// Total at the top of a detail, large, over what it stands for and any
/// [lines] about it (plus savings if any).
class DetailSummary extends StatelessWidget {
  const DetailSummary({
    super.key,
    required this.label,
    required this.totalCents,
    required this.currency,
    this.lines = const [],
    this.savingsCents = 0,
    this.translations,
    this.info,
  });

  final String label;
  final int totalCents;
  final String currency;
  final List<String> lines;
  final int savingsCents;
  final Translations? translations;

  /// Explanation of the figure, behind an info button beside it.
  final String? info;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final muted = Theme.of(context).textTheme.bodySmall!;
    return Padding(
      padding: const EdgeInsets.fromLTRB(AppSpacing.sm, AppSpacing.sm, 0, AppSpacing.sm),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: AmountText(
                    amountCents: totalCents,
                    currency: currency,
                    style: appDisplay(colors, fontSize: 34),
                    quietDecimals: false,
                  ),
                ),
              ),
              if (info != null) StatInfoButton(title: label, body: info!),
            ],
          ),
          const SizedBox(height: AppSpacing.xs),
          Text(label, style: appHeaderStyle(colors)),
          for (final line in lines) Text(line, style: muted),
          if (savingsCents > 0)
            Text(
              '${translations?.t('expenses.type_ahorro') ?? 'Savings'}: ${formatAmount(savingsCents, currency)}',
              style: muted.copyWith(color: context.semanticColors.savings),
            ),
        ],
      ),
    );
  }
}

/// "3 transactions · avg €20.00".
String _countAndAverage(Translations? t, int count, int? averageCents, String currency) => [
      transactionCountLabel(t, count),
      if (averageCents != null)
        (t?.t('analytics.average_ticket') ?? 'avg {{amount}}')
            .replaceAll('{{amount}}', formatAmount(averageCents, currency)),
    ].join(' · ');

String _spentInMonth(Translations? t, DateTime month) =>
    '${t?.t('analytics.spent_label') ?? 'Spent'} · ${_monthTitle(month)}';

/// Title of a stretch of an analytics page, with an optional [trailing] figure
/// or an info button explaining what follows.
class DetailSectionHeader extends StatelessWidget {
  const DetailSectionHeader(this.title, {super.key, this.trailing, this.info});

  final String title;
  final String? trailing;
  final String? info;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    return Padding(
      padding: EdgeInsets.fromLTRB(AppSpacing.sm, AppSpacing.md, trailing == null ? 0 : AppSpacing.sm, 0),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 48),
        child: Row(
          children: [
            Expanded(child: Text(title, style: Theme.of(context).textTheme.titleLarge)),
            if (trailing != null) Text(trailing!, style: appHeaderStyle(colors)),
            if (info != null) StatInfoButton(title: title, body: info!),
          ],
        ),
      ),
    );
  }
}

/// Transactions grouped under a per-day header (newest day first). Each row
/// opens the transaction for editing.
class TransactionsByDay extends ConsumerWidget {
  const TransactionsByDay({super.key, required this.expenses, required this.currency, required this.translations});

  /// Already sorted newest first.
  final List<Expense> expenses;
  final String currency;
  final Translations? translations;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (expenses.isEmpty) {
      return EmptyState(
        translations?.t('analytics.empty_transactions') ?? 'No transactions in this period.',
        scene: CanutScene.empty,
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final group in groupByDay(expenses, currency, translations, yearIfNotCurrent: true)) ...[
          DayGroupHeader(group: group, currency: currency),
          for (final e in group.items)
            ExpenseRow(
              expense: e,
              translations: translations,
              onTap: () => openAnalyticsTransaction(context, ref, e.id),
            ),
          const SizedBox(height: AppSpacing.md),
        ],
      ],
    );
  }
}

Widget _detailScaffold(BuildContext context, {required String title, required Widget body}) => Scaffold(
      body: Column(
        children: [
          AppTopBar(title: title, onBack: () => Navigator.of(context).maybePop(), showSettings: false),
          Expanded(child: body),
        ],
      ),
    );

/// Category detail ------------------------------------------------------------

/// One category (any depth) for one month: summary, a subcategory
/// breakdown when it has children with spend, and every transaction in its
/// subtree. Pushed as a real route so the OS back gesture steps back up the
/// tree; tapping a subcategory pushes another instance.
class CategoryDetailScreen extends ConsumerWidget {
  const CategoryDetailScreen({super.key, required this.month, required this.currency, required this.breadcrumb});

  final DateTime month;
  final String currency;

  /// Root → … → this category.
  final List<Category> breadcrumb;

  static void push(BuildContext context, {required DateTime month, required String currency, required List<Category> breadcrumb}) {
    Navigator.of(context).push(
      CupertinoPageRoute(builder: (_) => CategoryDetailScreen(month: month, currency: currency, breadcrumb: breadcrumb)),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = ref.watch(translationsProvider).asData?.value;
    String name(Category c) => t == null ? c.name : displayNameFor(t, name: c.name, isDefault: c.isDefault);
    final category = breadcrumb.last;
    final slicesArgs = (month: month, currency: currency, parentId: category.id);
    final txArgs = (month: month, currency: currency, categoryId: category.id);
    final slicesAsync = ref.watch(categorySectionProvider(slicesArgs));
    final txAsync = ref.watch(categoryTransactionsProvider(txArgs));

    Widget body;
    if (slicesAsync.hasError || txAsync.hasError) {
      body = ErrorRetry(
        onRetry: () {
          ref.invalidate(categorySectionProvider(slicesArgs));
          ref.invalidate(categoryTransactionsProvider(txArgs));
        },
        message: t?.t('analytics.error_section') ?? 'Could not load this section.',
      );
    } else if (!slicesAsync.hasValue || !txAsync.hasValue) {
      body = const Center(child: CircularProgressIndicator());
    } else {
      final data = slicesAsync.value!;
      final expenses = txAsync.value!;
      final total = expenses.fold<int>(0, (s, e) => s + e.amount);
      final sliceTotal = data.slices.fold<int>(0, (s, e) => s + e.amountCents);
      body = ListView(
        padding: const EdgeInsets.fromLTRB(AppSpacing.md, 0, AppSpacing.md, AppSpacing.xxl),
        children: [
          // Where it hangs from; the title already names it.
          if (breadcrumb.length > 1)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.sm),
              child: Text(breadcrumb.map(name).join(' › '), style: Theme.of(context).textTheme.bodySmall),
            ),
          DetailSummary(
            label: _spentInMonth(t, month),
            totalCents: total,
            currency: currency,
            lines: [
              _countAndAverage(t, expenses.length, expenses.isEmpty ? null : (total / expenses.length).round(), currency),
            ],
          ),
          if (data.slices.isNotEmpty) ...[
            DetailSectionHeader(t?.t('analytics.subcategories') ?? 'Subcategories'),
            for (final slice in data.slices)
              BreakdownRow(
                label: data.labels[slice.categoryId] ?? '',
                amount: formatAmount(slice.amountCents, currency),
                share: sliceTotal == 0 ? 0 : slice.amountCents / sliceTotal,
                meta: transactionCountLabel(t, slice.count),
                onTap: () => _open(context, data.categoryById[slice.categoryId]),
              ),
          ],
          DetailSectionHeader(
            t?.t('analytics.transactions') ?? 'Transactions',
            trailing: '${expenses.length}',
          ),
          TransactionsByDay(expenses: expenses, currency: currency, translations: t),
        ],
      );
    }
    return _detailScaffold(context, title: name(category), body: body);
  }

  void _open(BuildContext context, Category? child) {
    if (child == null) return;
    push(context, month: month, currency: currency, breadcrumb: [...breadcrumb, child]);
  }
}

/// Tag detail -----------------------------------------------------------------

/// One tag for one month: summary (spent, savings apart), spend by category
/// and every transaction carrying the tag.
class TagDetailScreen extends ConsumerWidget {
  const TagDetailScreen({super.key, required this.month, required this.currency, required this.tagId, required this.label});

  final DateTime month;
  final String currency;
  final String tagId;
  final String label;

  static void push(BuildContext context, {required DateTime month, required String currency, required String tagId, required String label}) {
    Navigator.of(context).push(
      CupertinoPageRoute(builder: (_) => TagDetailScreen(month: month, currency: currency, tagId: tagId, label: label)),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = ref.watch(translationsProvider).asData?.value;
    final args = (month: month, currency: currency, tagId: tagId);
    final body = ref.watch(tagDetailProvider(args)).when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (_, _) => ErrorRetry(
            onRetry: () => ref.invalidate(tagDetailProvider(args)),
            message: t?.t('analytics.error_section') ?? 'Could not load this section.',
          ),
          data: (d) {
            final spendCount = d.expenses.where((e) => e.type == 'expense').length;
            final byCategoryTotal = d.byCategory.fold<int>(0, (s, e) => s + e.amountCents);
            return ListView(
              padding: const EdgeInsets.fromLTRB(AppSpacing.md, 0, AppSpacing.md, AppSpacing.xxl),
              children: [
                DetailSummary(
                  label: _spentInMonth(t, month),
                  totalCents: d.spent,
                  currency: currency,
                  lines: [
                    _countAndAverage(
                        t, d.expenses.length, spendCount == 0 ? null : (d.spent / spendCount).round(), currency),
                  ],
                  savingsCents: d.savings,
                  translations: t,
                ),
                if (d.byCategory.isNotEmpty) ...[
                  DetailSectionHeader(t?.t('analytics.by_category') ?? 'By category'),
                  for (final slice in d.byCategory)
                    BreakdownRow(
                      label: d.labels[slice.categoryId] ?? '',
                      amount: formatAmount(slice.amountCents, currency),
                      share: byCategoryTotal == 0 ? 0 : slice.amountCents / byCategoryTotal,
                      meta: transactionCountLabel(t, slice.count),
                    ),
                ],
                DetailSectionHeader(
                  t?.t('analytics.transactions') ?? 'Transactions',
                  trailing: '${d.expenses.length}',
                ),
                TransactionsByDay(expenses: d.expenses, currency: currency, translations: t),
              ],
            );
          },
        );
    return _detailScaffold(context, title: label, body: body);
  }
}
