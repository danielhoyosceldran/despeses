import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../core/format/date.dart';
import '../../core/format/money.dart';
import '../../core/i18n/translations.dart';
import '../../core/theme/app_theme.dart';
import '../../data/database.dart';
import '../../domain/repositories/analytics/analytics_math.dart';

/// Shared pieces of the "transactions grouped by day" lists (Dashboard month
/// pages, Transactions tab): the flattened lazy-list items, the per-day header
/// and the results summary header.

/// One day of transactions.
class DayGroup {
  DayGroup(this.label);
  final String label;
  final List<Expense> items = [];

  /// Spent that day (see [expenseOutflow]); null when nothing counts as
  /// spending, or the day is still to come and doesn't count yet.
  int? get spent => items.any((e) => spendTypes.contains(e.type) && !isScheduled(e)) ? expenseOutflow(items) : null;
}

/// A transaction and its place in its day's card.
typedef DayRow = ({Expense expense, bool first, bool last});

/// Signed contribution to a net: income and refunds add, the rest subtracts.
int signedCents(Expense e) => switch (e.type) {
      'income' => e.amount,
      'refund' => e.amount,
      _ => -e.amount,
    };

/// [cents] with an explicit `+` when positive.
String formatSigned(int cents, String currency) {
  final sign = cents > 0 ? '+' : '';
  return '$sign${formatMoney(cents, currency)}';
}

/// "Today, Sunday 27" / "Yesterday, Saturday 26" / "Wednesday 23". Days of
/// another month also carry it, and the year when it isn't the current one,
/// unless the list is of a [singleMonth] that the screen already names.
String dayLabel(DateTime date, Translations? translations, {bool singleMonth = false}) {
  final now = DateTime.now();
  final d = DateTime(date.year, date.month, date.day);
  final today = DateTime(now.year, now.month, now.day);
  final diff = today.difference(d).inDays;
  final weekday = cachedDateFormat('EEEE d').format(date);
  if (diff == 0) return '${translations?.t('dashboard.today') ?? 'Today'}, $weekday';
  if (diff == 1) return '${translations?.t('dashboard.yesterday') ?? 'Yesterday'}, $weekday';
  if (singleMonth || (date.year == now.year && date.month == now.month)) return toBeginningOfSentenceCase(weekday);
  final pattern = date.year == now.year ? DateFormat.MONTH_WEEKDAY_DAY : DateFormat.YEAR_MONTH_WEEKDAY_DAY;
  return toBeginningOfSentenceCase(cachedDateFormat(pattern).format(date));
}

/// Groups [expenses] (already sorted newest first) by calendar day.
List<DayGroup> groupByDay(
  List<Expense> expenses,
  Translations? translations, {
  bool singleMonth = false,
}) {
  final groups = <DayGroup>[];
  final index = <String, int>{};
  for (final e in expenses) {
    final key = '${e.date.year}-${e.date.month}-${e.date.day}';
    var i = index[key];
    if (i == null) {
      i = groups.length;
      index[key] = i;
      groups.add(DayGroup(dayLabel(e.date, translations, singleMonth: singleMonth)));
    }
    groups[i].items.add(e);
  }
  return groups;
}

/// Flattened items for a lazy list: per day, its [DayGroup] header, then its
/// [DayRow]s.
List<Object> dayGroupedItems(
  List<Expense> expenses,
  Translations? translations, {
  bool singleMonth = false,
}) {
  final items = <Object>[];
  for (final group in groupByDay(expenses, translations, singleMonth: singleMonth)) {
    items
      ..add(group)
      ..addAll(dayRows(group));
  }
  return items;
}

/// The rows of [group]'s card.
Iterable<DayRow> dayRows(DayGroup group) => group.items.indexed
    .map((item) => (expense: item.$2, first: item.$1 == 0, last: item.$1 == group.items.length - 1));

/// Per-day header, over the day's card: the day, and what was spent on it.
class DayGroupHeader extends StatelessWidget {
  const DayGroupHeader({super.key, required this.group});

  final DayGroup group;

  @override
  Widget build(BuildContext context) {
    final style = appHeaderStyle(context.appColors);
    final currency = group.items.first.currency;
    return Padding(
      padding: const EdgeInsets.fromLTRB(AppSpacing.xs, AppSpacing.md, AppSpacing.xs, AppSpacing.sm),
      child: Row(
        children: [
          Expanded(child: Text(group.label, style: style)),
          if (group.spent case final spent?) ...[
            const SizedBox(width: AppSpacing.md),
            Text(
              // More refunded than spent: money that came back.
              spent < 0 ? formatSigned(-spent, currency) : formatMoney(spent, currency),
              style: style.copyWith(fontFeatures: const [FontFeature.tabularFigures()]),
            ),
          ],
        ],
      ),
    );
  }
}

/// Results header: the signed net of [expenses] in the profile currency, large,
/// over the result count.
///
/// When the list only holds a window of the results, [count] and [net] carry
/// the totals of all of them and override the ones derived from [expenses].
class ResultsSummaryHeader extends StatelessWidget {
  const ResultsSummaryHeader({
    super.key,
    required this.expenses,
    required this.currency,
    required this.translations,
    this.count,
    this.net,
  });

  final List<Expense> expenses;
  final int? count;
  final int? net;
  final String currency;
  final Translations? translations;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final net = this.net ??
        expenses.where((e) => e.currency == currency).fold<int>(0, (sum, e) => sum + signedCents(e));
    final count = this.count ?? expenses.length;
    final countText = count == 1
        ? translations?.t('transactions.results_one') ?? '1 result'
        : (translations?.t('transactions.results') ?? '{{count}} results').replaceAll('{{count}}', '$count');
    return Padding(
      padding: const EdgeInsets.fromLTRB(AppSpacing.sm, 0, AppSpacing.sm, AppSpacing.sm),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (count > 0) ...[
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(formatSigned(net, currency), maxLines: 1, style: appDisplay(colors, fontSize: 34)),
            ),
            const SizedBox(height: AppSpacing.xs),
          ],
          Text(countText, style: appHeaderStyle(colors)),
        ],
      ),
    );
  }
}
