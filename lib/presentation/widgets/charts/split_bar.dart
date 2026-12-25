import 'package:flutter/material.dart';

/// A whole as one bar cut into its parts, in their order. Purely visual: the
/// rows under it carry the names and the figures.
class SplitBar extends StatelessWidget {
  const SplitBar(this.parts, {super.key});

  final List<(int, Color)> parts;

  static const height = 16.0;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
        child: CustomPaint(size: const Size(double.infinity, height), painter: _SplitPainter(parts)),
      );
}

class _SplitPainter extends CustomPainter {
  const _SplitPainter(this.parts);

  final List<(int, Color)> parts;

  static const _gap = 2.0;

  /// The smallest parts still show.
  static const _least = 3.0;

  @override
  void paint(Canvas canvas, Size size) {
    final shown = parts.where((p) => p.$1 > 0).toList();
    final total = shown.fold<int>(0, (sum, p) => sum + p.$1);
    if (total == 0) return;
    final room = size.width - _gap * (shown.length - 1) - _least * shown.length;
    canvas.save();
    canvas.clipRRect(RRect.fromRectAndRadius(Offset.zero & size, const Radius.circular(5)));
    var x = 0.0;
    for (final (value, color) in shown) {
      final width = _least + room * value / total;
      canvas.drawRRect(
        RRect.fromRectAndRadius(Rect.fromLTWH(x, 0, width, size.height), const Radius.circular(2)),
        Paint()..color = color,
      );
      x += width + _gap;
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_SplitPainter old) => old.parts != parts;
}
