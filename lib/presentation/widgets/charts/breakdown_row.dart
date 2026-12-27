import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/format/money.dart';
import '../../../core/theme/app_theme.dart';

/// Row of a spending breakdown, without a box: name over its [share] and an
/// optional [meta], and the amount. A dot in [color] matches it to its part of
/// the bar above, if there is one. A chevron shows when [onTap] is set (opens
/// the item's detail).
class BreakdownRow extends StatelessWidget {
  const BreakdownRow({
    super.key,
    this.color,
    required this.label,
    required this.amount,
    this.share,
    this.meta,
    this.preview,
    this.onTap,
  });

  final Color? color;
  final String label;
  final String amount;

  /// 0..1 of the breakdown total; null when it isn't a part of it.
  final double? share;
  final String? meta;

  /// What the previewed wishes would add, in gold under the amount.
  final String? preview;
  final VoidCallback? onTap;

  /// "12 %", "4,9 %": one decimal under 10.
  static String percent(double share) {
    final text = (share * 100).toStringAsFixed(share < 0.1 ? 1 : 0);
    return '${text.replaceFirst('.', decimalSeparatorFor())} %';
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final text = Theme.of(context).textTheme;
    const tabular = [FontFeature.tabularFigures()];
    final share = this.share;
    final details = [if (share != null) percent(share), ?meta].join(' · ');
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(AppDimens.radiusCard),
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.sm),
        child: Row(
          children: [
            if (color != null) ...[
              Container(width: 10, height: 10, decoration: BoxDecoration(color: color, shape: BoxShape.circle)),
              const SizedBox(width: AppSpacing.smMd),
            ],
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(label, style: text.labelLarge, maxLines: 1, overflow: TextOverflow.ellipsis),
                  if (details.isNotEmpty) Text(details, style: text.bodySmall!.copyWith(fontFeatures: tabular)),
                ],
              ),
            ),
            const SizedBox(width: AppSpacing.md),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(amount, style: text.labelLarge!.copyWith(fontFeatures: tabular)),
                if (preview != null)
                  Text(
                    preview!,
                    style: text.bodySmall!.copyWith(
                      color: context.wishColors.text,
                      fontWeight: FontWeight.w600,
                      fontFeatures: tabular,
                    ),
                  ),
              ],
            ),
            if (onTap != null) ...[
              const SizedBox(width: AppSpacing.sm),
              Icon(LucideIcons.chevronRight300, size: 16, color: colors.textMuted),
            ],
          ],
        ),
      ),
    );
  }
}
