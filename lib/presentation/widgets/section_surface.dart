import 'package:flutter/material.dart';

/// Flat ground of a section's own color. A square-bottomed piece continues in
/// the one below it.
class SectionSurface extends StatelessWidget {
  const SectionSurface({super.key, required this.color, required this.child, this.bottomRadius = 0});

  final Color color;
  final double bottomRadius;
  final Widget child;

  @override
  Widget build(BuildContext context) =>
      CustomPaint(painter: _SectionPainter(color, bottomRadius), child: child);
}

class _SectionPainter extends CustomPainter {
  const _SectionPainter(this.color, this.bottomRadius);

  final Color color;
  final double bottomRadius;

  @override
  void paint(Canvas canvas, Size size) {
    // Overlaps the piece below: the rounding of fractional pixels would leave
    // a hairline between them.
    final height = bottomRadius == 0 ? size.height + 1 : size.height;
    canvas.drawRRect(
      RRect.fromRectAndCorners(
        Rect.fromLTWH(0, 0, size.width, height),
        bottomLeft: Radius.circular(bottomRadius),
        bottomRight: Radius.circular(bottomRadius),
      ),
      Paint()..color = color,
    );
  }

  @override
  bool shouldRepaint(_SectionPainter old) => old.color != color || old.bottomRadius != bottomRadius;
}
