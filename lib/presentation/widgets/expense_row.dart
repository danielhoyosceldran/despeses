import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/format/money.dart';
import '../../core/i18n/transaction_title.dart';
import '../../core/i18n/translations.dart';
import '../../core/providers/app_providers.dart';
import '../../core/theme/app_theme.dart';
import '../../data/database.dart';
import '../../domain/repositories/analytics/analytics_math.dart';
import 'category_mark.dart';

/// Row of a day's card: the category's mark (when the user wants them), title
/// over a quiet category line, and the amount (income in green, savings in
/// slate, the rest in ink). Only money coming in carries a sign.
class ExpenseRow extends ConsumerWidget {
  const ExpenseRow({
    super.key,
    required this.expense,
    required this.translations,
    required this.onTap,
    this.onLongPress,
    this.selectionMode = false,
    this.selected = false,
    this.first = true,
    this.last = true,
  });

  final Expense expense;
  final Translations? translations;
  final VoidCallback onTap;
  final VoidCallback? onLongPress;
  final bool selectionMode;
  final bool selected;

  /// Whether it opens and closes its day's card, which rounds those corners.
  final bool first;
  final bool last;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.appColors;
    final sign = switch (expense.type) {
      'income' || 'refund' => '+',
      _ => '',
    };
    final color = context.amountColorForType(expense.type);
    final category = _categoryLabel(ref);
    final title = transactionTitle(expense, {?expense.categoryId: ?category}, translations);
    // Without a description the title already is the category: don't repeat it.
    final categoryLabel = title == category ? null : category;

    final textTheme = Theme.of(context).textTheme;
    final details = [
      if (categoryLabel != null && categoryLabel.isNotEmpty) categoryLabel,
      if (isScheduled(expense)) translations?.t('expenses.scheduled') ?? 'Scheduled',
    ].join(' · ');

    final withMark = ref.watch(profileStreamProvider.select((p) => p.valueOrNull?.categoryIconsEnabled ?? true));
    final mark = withMark ? ref.watch(categoryMarksProvider.select((marks) => marks[expense.categoryId])) : null;
    const corner = Radius.circular(AppDimens.radiusCard);
    final radius = BorderRadius.vertical(top: first ? corner : Radius.zero, bottom: last ? corner : Radius.zero);

    return Material(
      color: selected ? Color.alphaBlend(colors.mutedFill(0.7), colors.surface) : colors.surface,
      borderRadius: radius,
      child: InkWell(
        onTap: onTap,
        onLongPress: onLongPress,
        borderRadius: radius,
        child: Container(
          constraints: const BoxConstraints(minHeight: 64),
          decoration: last ? null : BoxDecoration(border: Border(bottom: BorderSide(color: colors.borderSoft))),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md, vertical: AppSpacing.smMd),
            child: Row(
              children: [
                if (selectionMode) ...[
                  Checkbox(value: selected, onChanged: (_) => onTap()),
                  const SizedBox(width: AppSpacing.xs),
                ],
                if (withMark) ...[
                  CategoryMark(title: category ?? title, icon: mark?.icon, color: mark?.color),
                  const SizedBox(width: AppSpacing.smMd),
                ],
                Expanded(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, style: textTheme.labelLarge),
                      if (details.isNotEmpty)
                        Text(details, maxLines: 1, overflow: TextOverflow.ellipsis, style: textTheme.bodySmall),
                    ],
                  ),
                ),
                const SizedBox(width: AppSpacing.md),
                Text(
                  '$sign${formatMoney(expense.amount, expense.currency)}',
                  style: textTheme.labelLarge!.copyWith(
                    color: color,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  String? _categoryLabel(WidgetRef ref) {
    final categoryId = expense.categoryId;
    if (categoryId == null || translations == null) return null;
    return ref.watch(categoryLabelsProvider.select((labels) => labels[categoryId]));
  }
}
