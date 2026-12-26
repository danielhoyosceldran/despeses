import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/format/money.dart';
import '../../core/i18n/transaction_title.dart';
import '../../core/i18n/translations.dart';
import '../../core/providers/app_providers.dart';
import '../../core/theme/app_theme.dart';
import '../../data/database.dart';
import '../../domain/repositories/analytics/analytics_math.dart';

/// Transaction row, without a box: title over a quiet category line, and the
/// signed amount (income in green, savings in slate, the rest in ink).
class ExpenseRow extends ConsumerWidget {
  const ExpenseRow({
    super.key,
    required this.expense,
    required this.translations,
    required this.onTap,
    this.onLongPress,
    this.selectionMode = false,
    this.selected = false,
  });

  final Expense expense;
  final Translations? translations;
  final VoidCallback onTap;
  final VoidCallback? onLongPress;
  final bool selectionMode;
  final bool selected;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.appColors;
    final sign = switch (expense.type) {
      'income' || 'refund' => '+',
      _ => '-',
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

    return Material(
      color: selected ? colors.mutedFill(0.7) : Colors.transparent,
      borderRadius: BorderRadius.circular(AppDimens.radiusCard),
      child: InkWell(
        onTap: onTap,
        onLongPress: onLongPress,
        borderRadius: BorderRadius.circular(AppDimens.radiusCard),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 60),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.sm, vertical: AppSpacing.sm),
            child: Row(
              children: [
                if (selectionMode) ...[
                  Checkbox(value: selected, onChanged: (_) => onTap()),
                  const SizedBox(width: AppSpacing.xs),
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
