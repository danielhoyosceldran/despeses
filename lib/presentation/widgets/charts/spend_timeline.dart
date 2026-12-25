import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';

import '../../../core/format/date.dart';
import '../../../core/format/money.dart';
import '../../../core/theme/app_theme.dart';

/// Running total over time: one point per day, placed by date, with the first
/// and last dates under the line. Touching the chart reads out a day.
class SpendTimeline extends StatelessWidget {
  const SpendTimeline({super.key, required this.points, required this.currency, this.height = 160});

  /// Running total after each transaction, oldest first; the last one of a day
  /// stands for it.
  final List<(DateTime, int)> points;
  final String currency;
  final double height;

  @override
  Widget build(BuildContext context) {
    if (points.isEmpty) return const SizedBox.shrink();
    final colors = context.appColors;
    final textTheme = Theme.of(context).textTheme;
    // UTC days: a daylight saving change must not shift them.
    final byDay = {for (final (date, cents) in points) DateTime.utc(date.year, date.month, date.day): cents};
    final days = byDay.keys.toList();
    final spots = [
      for (final day in days) FlSpot(day.difference(days.first).inDays.toDouble(), byDay[day]! / 100),
    ];
    final values = [for (final s in spots) s.y];
    final lo = values.fold<double>(0, (a, b) => b < a ? b : a);
    final hi = values.fold<double>(0, (a, b) => b > a ? b : a);
    final headroom = hi == lo ? 1.0 : (hi - lo) * 0.12;
    final lastX = spots.last.x == 0 ? 1.0 : spots.last.x;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(
          height: height,
          // Own layer for the (animated) chart painting (BL-070).
          child: RepaintBoundary(
            child: LineChart(
              LineChartData(
                minX: -lastX * 0.01,
                maxX: lastX * 1.01,
                minY: lo - (lo < 0 ? headroom : 0),
                maxY: hi + headroom,
                borderData: FlBorderData(show: true, border: Border(bottom: BorderSide(color: colors.border))),
                gridData: const FlGridData(show: false),
                titlesData: const FlTitlesData(show: false),
                lineTouchData: LineTouchData(
                  touchTooltipData: LineTouchTooltipData(
                    fitInsideHorizontally: true,
                    fitInsideVertically: true,
                    getTooltipColor: (_) => colors.surfaceAlt,
                    getTooltipItems: (touched) => [
                      for (final spot in touched)
                        LineTooltipItem(
                          '${formatMoney((spot.y * 100).round(), currency)}\n',
                          textTheme.labelLarge!,
                          children: [
                            TextSpan(text: formatDate(days[spot.spotIndex]), style: textTheme.bodySmall),
                          ],
                        ),
                    ],
                  ),
                ),
                lineBarsData: [
                  LineChartBarData(
                    spots: spots,
                    color: colors.accent,
                    barWidth: 2,
                    isStrokeJoinRound: true,
                    // A single day has no line to draw.
                    dotData: FlDotData(show: spots.length == 1),
                    belowBarData: BarAreaData(show: true, color: colors.accent.withValues(alpha: 0.08)),
                  ),
                ],
              ),
            ),
          ),
        ),
        const SizedBox(height: AppSpacing.xs),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(formatDate(days.first), style: textTheme.labelSmall),
            if (days.length > 1) Text(formatDate(days.last), style: textTheme.labelSmall),
          ],
        ),
      ],
    );
  }
}
