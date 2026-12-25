import 'package:flutter/material.dart';

import '../../core/i18n/translations.dart';
import '../../core/theme/app_theme.dart';

/// The transaction types as plain text tabs: the selected one in ink, the
/// rest muted. Wraps when the labels don't fit in one line.
class TypeTabs extends StatelessWidget {
  const TypeTabs({super.key, required this.selected, required this.onSelected, required this.translations});

  final String selected;
  final ValueChanged<String> onSelected;
  final Translations? translations;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final entries = [
      ('expense', translations?.t('expenses.type_expense') ?? 'Expense'),
      ('income', translations?.t('expenses.type_income') ?? 'Income'),
      ('refund', translations?.t('expenses.type_refund') ?? 'Refund'),
      ('ahorro', translations?.t('expenses.type_ahorro') ?? 'Savings'),
    ];
    return Wrap(
      children: [
        for (final (type, label) in entries)
          Semantics(
            button: true,
            selected: selected == type,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => onSelected(type),
              // The padding makes the short text a finger-sized target.
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: AppSpacing.sm, vertical: AppSpacing.smMd),
                child: AnimatedDefaultTextStyle(
                  duration: AppDimens.animFast,
                  curve: AppDimens.animCurve,
                  // Always bold so selecting an entry doesn't shift the layout.
                  style: Theme.of(context).textTheme.labelLarge!.copyWith(
                        fontWeight: FontWeight.w700,
                        color: selected == type ? colors.text : colors.textMuted,
                      ),
                  child: Text(label),
                ),
              ),
            ),
          ),
      ],
    );
  }
}
