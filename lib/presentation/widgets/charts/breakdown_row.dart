import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/format/money.dart';
import '../../../core/theme/app_theme.dart';
import '../thin_progress_bar.dart';

/// Row of a spending breakdown, without a box: name and amount, then an
/// optional [meta] and the [share]. Led by a [leading] mark or by a dot in
/// [color] that matches it to its part of the bar above; without either, a bar
/// of its own shows the share. A chevron shows when [onTap] is set (opens the
/// item's detail).
class BreakdownRow extends StatelessWidget {
  const BreakdownRow({
    super.key,
    this.leading,
    this.color,
    required this.label,
    required this.amount,
    this.share,
    this.meta,
    this.onTap,
  });

  final Widget? leading;
  final Color? color;
  final String label;
  final String amount;

  /// 0..1 of the breakdown total; null when it isn't a part of it.
  final double? share;
  final String? meta;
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
    final marked = leading != null || color != null;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(AppDimens.radiusCard),
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.sm),
        child: Row(
          children: [
            if (leading != null) ...[leading!, const SizedBox(width: AppSpacing.smMd)],
            if (color != null) ...[
              Container(width: 10, height: 10, decoration: BoxDecoration(color: color, shape: BoxShape.circle)),
              const SizedBox(width: AppSpacing.smMd),
            ],
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(label, style: text.labelLarge, maxLines: 1, overflow: TextOverflow.ellipsis),
                      ),
                      const SizedBox(width: AppSpacing.md),
                      Text(amount, style: text.labelLarge!.copyWith(fontFeatures: tabular)),
                    ],
                  ),
                  if (meta != null || share != null)
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(child: Text(meta ?? '', style: text.bodySmall!.copyWith(fontFeatures: tabular))),
                        const SizedBox(width: AppSpacing.sm),
                        if (share != null)
                          Text(percent(share), style: text.bodySmall!.copyWith(fontFeatures: tabular)),
                      ],
                    ),
                  if (!marked && share != null) ...[
                    const SizedBox(height: AppSpacing.sm),
                    ThinProgressBar(value: share, fillColor: colors.text),
                  ],
                ],
              ),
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
