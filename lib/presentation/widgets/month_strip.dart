import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';

/// The month's income as one bar: what is spent, what is set aside and, bright,
/// what is left. When spending and savings go over the income, the last stretch
/// shows the excess instead. What [wishes] would take is a gold stretch of what
/// is left.
///
/// New amounts move the segments. Made for the forest green hero.
class MonthStrip extends StatefulWidget {
  const MonthStrip({super.key, required this.income, required this.spent, required this.savings, this.wishes = 0});

  final int income;
  final int spent;
  final int savings;
  final int wishes;

  static const height = 8.0;

  @override
  State<MonthStrip> createState() => _MonthStripState();
}

class _MonthStripState extends State<MonthStrip> with SingleTickerProviderStateMixin {
  late final _controller = AnimationController(vsync: this, duration: const Duration(milliseconds: 600));
  late StripShares _from = _target;
  late StripShares _to = _target;

  StripShares get _target => StripShares.of(
        income: widget.income,
        spent: widget.spent,
        savings: widget.savings,
        wishes: widget.wishes,
      );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_controller.isDismissed) _run();
  }

  @override
  void didUpdateWidget(MonthStrip old) {
    super.didUpdateWidget(old);
    final target = _target;
    if (target == _to) return;
    _from = StripShares.lerp(_from, _to, _StripPainter.travel(_controller.value));
    _to = target;
    _run();
  }

  void _run() {
    if (MediaQuery.disableAnimationsOf(context)) {
      _controller.value = 1;
    } else {
      _controller.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => RepaintBoundary(
        child: CustomPaint(
          size: const Size(double.infinity, MonthStrip.height),
          painter: _StripPainter(_controller, _from, _to),
        ),
      );
}

/// Shares of the bar, adding up to 1 (or all 0 in a month without amounts).
@immutable
class StripShares {
  const StripShares(this.spent, this.savings, this.left, this.over, [this.wishes = 0]);

  factory StripShares.of({required int income, required int spent, required int savings, int wishes = 0}) {
    // Refunds can outweigh the month's expenses.
    final s = math.max(0, spent);
    final a = math.max(0, savings);
    final total = math.max(math.max(0, income), s + a);
    if (total == 0) return const StripShares(0, 0, 0, 0);
    final over = math.max(0, s + a - math.max(0, income));
    // The excess is taken from the spent stretch first, then from the savings.
    final overSpent = math.min(over, s);
    final left = total - s - a;
    final wished = math.min(left, wishes);
    return StripShares(
      (s - overSpent) / total,
      (a - (over - overSpent)) / total,
      (left - wished) / total,
      over / total,
      wished / total,
    );
  }

  final double spent;
  final double savings;
  final double left;
  final double over;
  final double wishes;

  static StripShares lerp(StripShares a, StripShares b, double t) => StripShares(
        a.spent + (b.spent - a.spent) * t,
        a.savings + (b.savings - a.savings) * t,
        a.left + (b.left - a.left) * t,
        a.over + (b.over - a.over) * t,
        a.wishes + (b.wishes - a.wishes) * t,
      );

  @override
  bool operator ==(Object other) =>
      other is StripShares &&
      other.spent == spent &&
      other.savings == savings &&
      other.left == left &&
      other.over == over &&
      other.wishes == wishes;

  @override
  int get hashCode => Object.hash(spent, savings, left, over, wishes);
}

class _StripPainter extends CustomPainter {
  _StripPainter(this.animation, this.from, this.to) : super(repaint: animation);

  final Animation<double> animation;
  final StripShares from;
  final StripShares to;

  static const _gap = 3.0;
  static const _radius = Radius.circular(4);
  static double travel(double t) => Curves.easeOutExpo.transform(t);

  @override
  void paint(Canvas canvas, Size size) {
    final shares = StripShares.lerp(from, to, travel(animation.value));
    final parts = [
      (shares.spent, AppStripColors.spent),
      (shares.savings, AppStripColors.savings),
      (shares.wishes, AppWishColors.onForest.fill),
      (shares.left, AppStripColors.left),
      (shares.over, AppStripColors.over),
    ].where((p) => p.$1 > 0.001).toList();
    if (parts.isEmpty) {
      canvas.drawRRect(RRect.fromRectAndRadius(Offset.zero & size, _radius), Paint()..color = AppStripColors.empty);
      return;
    }
    final width = size.width - _gap * (parts.length - 1);
    var x = 0.0;
    for (final (share, color) in parts) {
      final rect = Rect.fromLTWH(x, 0, share * width, size.height);
      canvas.drawRRect(RRect.fromRectAndRadius(rect, _radius), Paint()..color = color);
      x += rect.width + _gap;
    }
  }

  @override
  bool shouldRepaint(_StripPainter old) => old.from != from || old.to != to;
}
