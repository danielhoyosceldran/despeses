import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';

/// The month's income as one bar: what is spent, what is set aside and, bright,
/// what is left. When spending and savings go over the income, the last stretch
/// shows the excess instead.
///
/// New amounts move the segments, then a glint crosses what is left. Made for
/// the forest green hero.
class MonthStrip extends StatefulWidget {
  const MonthStrip({super.key, required this.income, required this.spent, required this.savings});

  final int income;
  final int spent;
  final int savings;

  static const height = 20.0;

  @override
  State<MonthStrip> createState() => _MonthStripState();
}

class _MonthStripState extends State<MonthStrip> with SingleTickerProviderStateMixin {
  late final _controller = AnimationController(vsync: this, duration: const Duration(milliseconds: 1100));
  late StripShares _from = _target;
  late StripShares _to = _target;

  StripShares get _target => StripShares.of(income: widget.income, spent: widget.spent, savings: widget.savings);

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
  const StripShares(this.spent, this.savings, this.left, this.over);

  factory StripShares.of({required int income, required int spent, required int savings}) {
    // Refunds can outweigh the month's expenses.
    final s = math.max(0, spent);
    final a = math.max(0, savings);
    final total = math.max(math.max(0, income), s + a);
    if (total == 0) return const StripShares(0, 0, 0, 0);
    final over = math.max(0, s + a - math.max(0, income));
    // The excess is taken from the spent stretch first, then from the savings.
    final overSpent = math.min(over, s);
    return StripShares(
      (s - overSpent) / total,
      (a - (over - overSpent)) / total,
      (total - s - a) / total,
      over / total,
    );
  }

  final double spent;
  final double savings;
  final double left;
  final double over;

  static StripShares lerp(StripShares a, StripShares b, double t) => StripShares(
        a.spent + (b.spent - a.spent) * t,
        a.savings + (b.savings - a.savings) * t,
        a.left + (b.left - a.left) * t,
        a.over + (b.over - a.over) * t,
      );

  @override
  bool operator ==(Object other) =>
      other is StripShares &&
      other.spent == spent &&
      other.savings == savings &&
      other.left == left &&
      other.over == over;

  @override
  int get hashCode => Object.hash(spent, savings, left, over);
}

class _StripPainter extends CustomPainter {
  _StripPainter(this.animation, this.from, this.to) : super(repaint: animation);

  final Animation<double> animation;
  final StripShares from;
  final StripShares to;

  static const _gap = 3.0;
  static const _radius = Radius.circular(5);
  static const _left = LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    colors: [Color(0xFFFFFFFF), Color(0xFFC6ECD5), Color(0xFFA5DCBC)],
    stops: [0, 0.6, 1],
  );

  /// The segments settle in the first part; the glint takes the rest.
  static double travel(double t) => const Interval(0, 0.55, curve: Curves.easeOutExpo).transform(t);
  static double _glint(double t) => const Interval(0.3, 1, curve: Curves.easeInOutCubic).transform(t);

  @override
  void paint(Canvas canvas, Size size) {
    final shares = StripShares.lerp(from, to, travel(animation.value));
    final parts = [
      (shares.spent, AppStripColors.spent),
      (shares.savings, AppStripColors.savings),
      (shares.left, null),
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
      final shape = RRect.fromRectAndRadius(rect, _radius);
      if (color != null) {
        canvas.drawRRect(shape, Paint()..color = color);
      } else {
        canvas.drawRRect(shape, Paint()..shader = _left.createShader(rect));
        _paintGlint(canvas, shape, rect);
      }
      x += rect.width + _gap;
    }
  }

  void _paintGlint(Canvas canvas, RRect shape, Rect rect) {
    final t = _glint(animation.value);
    if (t <= 0 || t >= 1) return;
    final band = math.max(24.0, rect.width * 0.5);
    final start = rect.left - band + (rect.width + band) * t;
    final sweep = Rect.fromLTWH(start, 0, band, rect.height);
    canvas.drawRRect(
      shape,
      Paint()
        ..shader = const LinearGradient(
          // Dark enough to show on the bright stretch.
          colors: [Color(0x002C7450), Color(0x662C7450), Color(0x00FFFFFF)],
          stops: [0, 0.35, 1],
        ).createShader(sweep),
    );
  }

  @override
  bool shouldRepaint(_StripPainter old) => old.from != from || old.to != to;
}
