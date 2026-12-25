import 'package:flutter/material.dart';

/// The hero's forest green ground: a gradient lit from the top right and one
/// soft diagonal reflection. The only place in the app with light on it.
///
/// Plain gradients, no blur and no offscreen layers. The light belongs to the
/// screen, not to the widget: every piece paints its own slice of one virtual
/// [lightHeight]-high surface, [top] px down from its start, so pieces side by
/// side read as a single one. With a [controller], a piece sliding in a
/// [PageView] as page [page] keeps its slice still under it.
class ForestSurface extends StatelessWidget {
  const ForestSurface({
    super.key,
    required this.child,
    required this.lightHeight,
    this.top = 0,
    this.bottomRadius = 0,
    this.controller,
    this.page = 0,
  });

  final Widget child;
  final double lightHeight;
  final double top;
  final double bottomRadius;
  final PageController? controller;
  final int page;

  @override
  Widget build(BuildContext context) => CustomPaint(
        painter: _ForestPainter(
          lightHeight: lightHeight,
          top: top,
          bottomRadius: bottomRadius,
          controller: controller,
          page: page,
        ),
        child: child,
      );
}

class _ForestPainter extends CustomPainter {
  _ForestPainter({
    required this.lightHeight,
    required this.top,
    required this.bottomRadius,
    required this.controller,
    required this.page,
  }) : super(repaint: controller);

  final double lightHeight;
  final double top;
  final double bottomRadius;
  final PageController? controller;
  final int page;

  static const _ground = LinearGradient(
    begin: Alignment(-0.3, -1),
    end: Alignment(0.3, 1),
    colors: [Color(0xFF1F5C40), Color(0xFF12402B)],
  );
  static const _light = RadialGradient(
    center: Alignment(0.9, -1),
    radius: 1.05,
    colors: [Color(0xFF2F6F50), Color(0x002F6F50)],
  );
  static const _reflection = LinearGradient(
    begin: Alignment(-0.7, -0.6),
    end: Alignment(0.7, 0.6),
    colors: [Color(0x00FFFFFF), Color(0x14FFFFFF), Color(0x00FFFFFF)],
    stops: [0.3, 0.52, 0.76],
  );

  /// How far this piece has slid from its place, in px.
  double _slide(double width) {
    final controller = this.controller;
    if (controller == null || !controller.hasClients || !controller.position.haveDimensions) return 0;
    return (page - (controller.page ?? page.toDouble())) * width;
  }

  @override
  void paint(Canvas canvas, Size size) {
    // A square-bottomed piece has another one below it: overlap them, or the
    // rounding of fractional pixels leaves a hairline between.
    final height = bottomRadius == 0 ? size.height + 1 : size.height;
    final shape = RRect.fromRectAndCorners(
      Rect.fromLTWH(0, 0, size.width, height),
      bottomLeft: Radius.circular(bottomRadius),
      bottomRight: Radius.circular(bottomRadius),
    );
    final lit = Rect.fromLTWH(-_slide(size.width), -top, size.width, lightHeight);
    for (final gradient in const <Gradient>[_ground, _light, _reflection]) {
      canvas.drawRRect(shape, Paint()..shader = gradient.createShader(lit));
    }
  }

  @override
  bool shouldRepaint(_ForestPainter old) =>
      old.lightHeight != lightHeight ||
      old.top != top ||
      old.bottomRadius != bottomRadius ||
      old.controller != controller ||
      old.page != page;
}
