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

  /// Without the month names.
  static const barHeight = 64.0;

  static double heightFor(double textScale) => barHeight + AppSpacing.xs + 20 * textScale;

  @override
  Widget build(BuildContext context) {
    final style = Theme.of(context).textTheme.labelSmall!;
    final colors = context.appColors;
    final highest = totals.fold<int>(0, (max, t) => math.max(max, t.$2));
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
  _BarPainter({required this.share, required this.color, required this.growth, required this.start})
      : super(repaint: growth);

  final double share;
  final Color color;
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
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH((size.width - width) / 2, size.height - height, width, height),
        Radius.circular(math.min(6, height / 2)),
      ),
      Paint()..color = color,
    );
  }

  @override
  bool shouldRepaint(_BarPainter old) =>
      old.share != share || old.color != color || old.growth != growth || old.start != start;
}
