import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../../core/format/date.dart';
import '../../../core/format/money.dart';
import '../../../core/theme/app_theme.dart';

/// Months side by side, each a bar as high as its amount. The
/// [selected] one stands out; tapping another one goes to it.
class MonthBars extends StatelessWidget {
  const MonthBars({
    super.key,
    required this.totals,
    required this.selected,
    required this.currency,
    required this.color,
    required this.restColor,
    required this.onTap,
    this.growth = kAlwaysCompleteAnimation,
    this.preview,
  });

  final List<(DateTime, int)> totals;
  final DateTime selected;
  final String currency;

  /// Bar of the selected month, and of the others.
  final Color color;
  final Color restColor;
  final ValueChanged<DateTime> onTap;

  /// Raises the bars, one after another.
  final Animation<double> growth;

  /// What the previewed wishes would add to a month, in gold on its bar.
  final (DateTime, int, Color)? preview;

  /// Without the month names.
  static const barHeight = 64.0;

  static double heightFor(double textScale) => barHeight + AppSpacing.xs + 20 * textScale;

  @override
  Widget build(BuildContext context) {
    final style = Theme.of(context).textTheme.labelSmall!;
    final colors = context.appColors;
    int extraOf(DateTime month) => preview?.$1 == month ? preview!.$2 : 0;
    final highest = totals.fold<int>(0, (max, t) => math.max(max, math.max(0, t.$2) + extraOf(t.$1)));
    return RepaintBoundary(
      child: Row(
        children: [
          for (final (i, (month, cents)) in totals.indexed)
            Expanded(
              child: Semantics(
                button: true,
                selected: month == selected,
                excludeSemantics: true,
                onTap: () => onTap(month),
                label: '${cachedDateFormat(DateFormat.YEAR_MONTH).format(month)}, ${formatMoney(cents, currency)}',
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: month == selected ? null : () => onTap(month),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      CustomPaint(
                        size: const Size(double.infinity, barHeight),
                        painter: _BarPainter(
                          share: highest == 0 ? 0 : math.max(0, cents) / highest,
                          color: month == selected ? color : restColor,
                          extra: highest == 0 ? 0 : extraOf(month) / highest,
                          extraColor: preview?.$3 ?? color,
                          growth: growth,
                          start: i * 0.08,
                        ),
                      ),
                      const SizedBox(height: AppSpacing.xs),
                      Text(
                        cachedDateFormat(DateFormat.ABBR_STANDALONE_MONTH).format(month).replaceAll('.', ''),
                        maxLines: 1,
                        softWrap: false,
                        style: style.copyWith(
                          color: month == selected ? colors.text : colors.textMuted,
                          fontWeight: month == selected ? FontWeight.w700 : FontWeight.w500,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _BarPainter extends CustomPainter {
  _BarPainter({
    required this.share,
    required this.color,
    required this.extra,
    required this.extraColor,
    required this.growth,
    required this.start,
  }) : super(repaint: growth);

  final double share;
  final Color color;

  /// Stacked on the bar.
  final double extra;
  final Color extraColor;
  final Animation<double> growth;

  /// Moment of [growth] this bar starts to rise.
  final double start;

  static const _width = 28.0;

  /// A month without spending still shows its place.
  static const _least = 3.0;

  @override
  void paint(Canvas canvas, Size size) {
    final time = Interval(start, start + 0.6, curve: Curves.easeOutExpo).transform(growth.value);
    final width = math.min(_width, size.width - 4);
    final height = math.max(_least, share * size.height * time);
    void bar(double bottom, double height, Color color) => canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH((size.width - width) / 2, bottom - height, width, height),
            Radius.circular(math.min(6, height / 2)),
          ),
          Paint()..color = color,
        );
    if (extra <= 0) return bar(size.height, height, color);
    const gap = 2.0;
    final top = math.max(_least, extra * size.height * time);
    // The gap comes out of the bar, so that both fit in the height.
    final base = math.max(_least, math.min(height, size.height - top - gap));
    bar(size.height, base, color);
    bar(size.height - base - gap, top, extraColor);
  }

  @override
  bool shouldRepaint(_BarPainter old) =>
      old.share != share ||
      old.color != color ||
      old.extra != extra ||
      old.extraColor != extraColor ||
      old.growth != growth || old.start != start;
}
