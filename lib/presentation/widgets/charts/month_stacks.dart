import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../../core/format/date.dart';
import '../../../core/format/money.dart';
import '../../../core/theme/app_theme.dart';
import '../canut_art.dart';

/// Months side by side, each a stack of coins as high as its amount. The
/// [selected] one stands out; tapping another one goes to it.
class MonthStacks extends StatelessWidget {
  const MonthStacks({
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

  /// Coins of the selected month, and of the others.
  final Color color;
  final Color restColor;
  final ValueChanged<DateTime> onTap;

  /// Raises the stacks, one after another.
  final Animation<double> growth;

  /// Of the coins, without the month names.
  static const stackHeight = 80.0;

  static double heightFor(double textScale) => stackHeight + AppSpacing.xs + 20 * textScale;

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
                        size: const Size(double.infinity, stackHeight),
                        painter: _StackPainter(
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

class _StackPainter extends CustomPainter {
  _StackPainter({required this.share, required this.color, required this.growth, required this.start})
      : super(repaint: Listenable.merge([growth, CanutImages.instance]));

  final double share;
  final Color color;
  final Animation<double> growth;

  /// Moment of [growth] this stack starts to rise.
  final double start;

  static const _width = 38.0;

  // Measures of the coin image, for a width of 1.
  static const _imageHeight = 0.5;
  static const _edge = 0.136;
  static const _top = 0.05;
  static const _bottom = 0.044;

  @override
  void paint(Canvas canvas, Size size) {
    final width = math.min(_width, size.width - 4);
    final left = (size.width - width) / 2;
    final edge = _edge * width;
    final coin = Size(width, width * _imageHeight);
    final ground = size.height + _bottom * width;
    if (share == 0) {
      // Nothing spent: only the place of its stack.
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromCenter(center: Offset(size.width / 2, size.height - 3), width: width * 0.6, height: 3),
          const Radius.circular(2),
        ),
        Paint()..color = color,
      );
      return;
    }
    final face = coin.height - (_top + _bottom) * width - edge;
    final time = Interval(start, start + 0.6, curve: Curves.easeOutExpo).transform(growth.value);
    final height = math.max(edge, share * (size.height - face) * time);
    // Whole coins from the ground up, and the last one exactly at the height:
    // the stack is as exact as a plain bar.
    void draw(double base) => CanutImages.instance.paint(
          canvas,
          'token',
          Rect.fromLTWH(left, ground - base - coin.height, coin.width, coin.height),
          tint: color,
        );
    final under = ((height - edge) / edge).floor();
    for (var i = 0; i <= under; i++) {
      draw(i * edge);
    }
    if (height - edge - under * edge > 0.5) draw(height - edge);
  }

  @override
  bool shouldRepaint(_StackPainter old) =>
      old.share != share || old.color != color || old.growth != growth || old.start != start;
}
