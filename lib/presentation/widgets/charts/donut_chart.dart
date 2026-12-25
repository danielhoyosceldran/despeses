import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/format/money.dart';
import '../../../core/theme/app_theme.dart';
import '../thin_progress_bar.dart';

/// One donut slice: a color, its (absolute) value and identity for tap-through.
class DonutSlice {
  const DonutSlice({required this.color, required this.value, this.drillable = false});

  final Color color;
  final double value;
  final bool drillable;
}

/// Reusable donut (extracted from the old analytics pie). Optional [center]
/// widget sits in the hole; [onTap] fires with the touched slice index when
/// that slice is [DonutSlice.drillable] (i.e. opens a detail).
class DonutChart extends StatelessWidget {
  const DonutChart({super.key, required this.slices, this.center, this.onTap, this.size = 232});

  final List<DonutSlice> slices;
  final Widget? center;
  final void Function(int index)? onTap;
  final double size;

  static const _thickness = 18.0;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: size,
      child: Stack(
        alignment: Alignment.center,
        children: [
          // Own layer for the (animated) chart painting (BL-070).
          RepaintBoundary(
            child: PieChart(
            PieChartData(
              // From the top, clockwise: the order of the rows below.
              startDegreeOffset: -90,
              centerSpaceRadius: size / 2 - _thickness,
              sectionsSpace: slices.length > 1 ? 3 : 0,
              sections: [
                for (var i = 0; i < slices.length; i++)
                  PieChartSectionData(
                    value: slices[i].value.abs(),
                    color: slices[i].color,
                    title: '',
                    radius: _thickness,
                  ),
              ],
              pieTouchData: PieTouchData(
                touchCallback: (event, response) {
                  // Only a finished tap: a scroll that starts on the ring isn't one.
                  if (onTap == null || event is! FlTapUpEvent) return;
                  final index = response?.touchedSection?.touchedSectionIndex;
                  if (index == null || index < 0 || index >= slices.length) return;
                  if (slices[index].drillable) onTap!(index);
                },
              ),
            ),
          ),
          ),
          if (center != null)
            // The widest box that stays inside the ring; larger text shrinks.
            SizedBox(
              width: (size - 2 * _thickness) * 0.8,
              child: FittedBox(fit: BoxFit.scaleDown, child: center),
            ),
        ],
      ),
    );
  }
}

/// Slices for amounts sorted largest first: one per colour of the palette, and
/// whatever comes after them together in the last, neutral one.
List<DonutSlice> donutSlices(BuildContext context, List<int> amounts) {
  final palette = context.dataColors;
  final own = palette.series.length;
  final rest = amounts.skip(own).fold<int>(0, (sum, a) => sum + a.abs());
  return [
    for (final (i, amount) in amounts.take(own).indexed)
      DonutSlice(color: palette.series[i], value: amount.toDouble(), drillable: true),
    if (rest > 0) DonutSlice(color: palette.rest, value: rest.toDouble()),
  ];
}

/// Row of a spending breakdown, without a box: name and amount, then an
/// optional [meta] (transaction count, savings…) and the [share]. Either a
/// [color] dot matches it to its donut slice, or a bar shows the share. A
/// chevron shows when [onTap] is set (opens the item's detail).
class BreakdownRow extends StatelessWidget {
  const BreakdownRow({
    super.key,
    this.color,
    required this.label,
    required this.amount,
    required this.share,
    this.meta,
    this.onTap,
  });

  /// Dot of the donut slice; null draws the share as a bar instead.
  final Color? color;
  final String label;
  final String amount;

  /// 0..1 of the breakdown total.
  final double share;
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
                  Row(
                    children: [
                      Expanded(
                        child: Text(label, style: text.labelLarge, maxLines: 1, overflow: TextOverflow.ellipsis),
                      ),
                      const SizedBox(width: AppSpacing.md),
                      Text(amount, style: text.labelLarge!.copyWith(fontFeatures: tabular)),
                    ],
                  ),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(child: Text(meta ?? '', style: text.bodySmall)),
                      const SizedBox(width: AppSpacing.sm),
                      Text(percent(share), style: text.bodySmall!.copyWith(fontFeatures: tabular)),
                    ],
                  ),
                  if (color == null) ...[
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
