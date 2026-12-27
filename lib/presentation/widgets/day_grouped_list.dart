import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../core/format/date.dart';
import '../../core/format/money.dart';
import '../../core/i18n/translations.dart';
import '../../core/theme/app_theme.dart';
import '../../data/database.dart';

/// Shared pieces of the "transactions grouped by day" lists (Dashboard month
/// pages, Transactions tab): the flattened lazy-list items, the per-day header
/// and the results summary header.

/// One day of transactions; [total] is the signed net in the profile currency.
class DayGroup {
  DayGroup(this.label);
  final String label;
  final List<Expense> items = [];
  int total = 0;
}

/// Marker item: vertical gap after the last row of a day group.
const dayGroupGap = Object();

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

/// "Today" / "Yesterday" / "Wed, Oct 1". With [yearIfNotCurrent], days of
/// another year also carry the year, for lists that span several years.
String dayLabel(DateTime date, Translations? translations, {bool yearIfNotCurrent = false}) {
  final now = DateTime.now();
  final d = DateTime(date.year, date.month, date.day);
  final today = DateTime(now.year, now.month, now.day);
  final diff = today.difference(d).inDays;
  if (diff == 0) return translations?.t('dashboard.today') ?? 'Today';
  if (diff == 1) return translations?.t('dashboard.yesterday') ?? 'Yesterday';
  final pattern = yearIfNotCurrent && date.year != now.year
      ? DateFormat.YEAR_ABBR_MONTH_WEEKDAY_DAY
      : DateFormat.ABBR_MONTH_WEEKDAY_DAY;
  return toBeginningOfSentenceCase(cachedDateFormat(pattern).format(date));
}

/// Groups [expenses] (already sorted newest first) by calendar day.
List<DayGroup> groupByDay(
  List<Expense> expenses,
  String currency,
  Translations? translations, {
  bool yearIfNotCurrent = false,
}) {
  final groups = <DayGroup>[];
  final index = <String, int>{};
  for (final e in expenses) {
    final key = '${e.date.year}-${e.date.month}-${e.date.day}';
    var i = index[key];
    if (i == null) {
      i = groups.length;
      index[key] = i;
      groups.add(DayGroup(dayLabel(e.date, translations, yearIfNotCurrent: yearIfNotCurrent)));
    }
    groups[i].items.add(e);
    if (e.currency == currency) groups[i].total += signedCents(e);
  }
  return groups;
}

/// Flattened items for a lazy list: per day, its [DayGroup] header, then its
/// [Expense] rows, then [dayGroupGap].
List<Object> dayGroupedItems(
  List<Expense> expenses,
  String currency,
  Translations? translations, {
  bool yearIfNotCurrent = false,
}) {
  final items = <Object>[];
  for (final group in groupByDay(expenses, currency, translations, yearIfNotCurrent: yearIfNotCurrent)) {
    items
      ..add(group)
      ..addAll(group.items)
      ..add(dayGroupGap);
  }
  return items;
}

/// Per-day header: day label (left) and, with [showTotal], the signed day total
/// (right). The Dashboard leaves the total out to keep its list quiet.
class DayGroupHeader extends StatelessWidget {
  const DayGroupHeader({super.key, required this.group, required this.currency, this.showTotal = true});

  final DayGroup group;
  final String currency;
  final bool showTotal;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    return Padding(
      padding: const EdgeInsets.fromLTRB(AppSpacing.sm, AppSpacing.md, AppSpacing.sm, AppSpacing.xs),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Text(group.label, style: appSectionStyle(colors)),
          if (showTotal)
            Text(
              formatSigned(group.total, currency),
              style: Theme.of(context).textTheme.labelSmall!.copyWith(
                    fontSize: 14,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
            ),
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
