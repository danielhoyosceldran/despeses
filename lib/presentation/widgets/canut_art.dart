import 'dart:math' as math;

import 'package:flutter/material.dart';

/// The app's own figures: tubes, coins and balls. A "canut" is the little tube
/// Catalans used to keep coins in.
///
/// Painted with plain gradients: no image files, no blur, no offscreen layers.
/// Purely decorative, so screen readers skip them.
enum CanutScene {
  /// A tube coming in from the right, letting coins go. 124 × 100.
  month(Size(124, 100)),

  /// A standing tube, a coin on its way in: nothing here yet. 220 × 176.
  empty(Size(220, 176)),

  /// A tube lying down with nothing in it: the search found nothing. 220 × 120.
  noMatch(Size(220, 120));

  const CanutScene(this.size);
  final Size size;
}

abstract final class CanutColors {
  static const green = Color(0xFF3FA673);
  static const honey = Color(0xFFE9A93A);
  static const coral = Color(0xFFEE7F5C);
  static const cream = Color(0xFFF3E6CC);
}

class CanutArt extends StatelessWidget {
  const CanutArt(this.scene, {super.key});

  final CanutScene scene;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
        child: RepaintBoundary(
          child: CustomPaint(
            size: scene.size,
            painter: _ScenePainter(scene, dark: Theme.of(context).brightness == Brightness.dark),
          ),
        ),
      );
}

/// Up to three standing tubes, each filled as far as its target is. They fill
/// up once, when they first appear.
class CanutTubes extends StatelessWidget {
  const CanutTubes(this.fills, {super.key});

  /// How full each one is (0–1) and with what.
  final List<(double, Color)> fills;

  static const size = Size(132, 104);

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
        child: RepaintBoundary(
          child: TweenAnimationBuilder<double>(
            tween: Tween(begin: MediaQuery.disableAnimationsOf(context) ? 1 : 0, end: 1),
            duration: const Duration(milliseconds: 700),
            curve: Curves.easeOutQuart,
            builder: (context, grown, _) => CustomPaint(size: size, painter: _TubesPainter(fills, grown)),
          ),
        ),
      );
}

const _ink = Color(0xFF0A1420);
Color _lighter(Color c, double t) => Color.lerp(c, Colors.white, t)!;
Color _darker(Color c, double t) => Color.lerp(c, _ink, t)!;

/// Light falling across something round, from the left.
Shader _round(Color c, double radius) => LinearGradient(
      colors: [_darker(c, 0.2), _lighter(c, 0.34), c, _darker(c, 0.4)],
      stops: const [0, 0.28, 0.55, 1],
    ).createShader(Rect.fromLTRB(-radius, 0, radius, 1));

/// Runs [paint] with the origin at [at], turned [degrees].
void _placed(Canvas canvas, Offset at, double degrees, VoidCallback paint) {
  canvas
    ..save()
    ..translate(at.dx, at.dy)
    ..rotate(degrees * math.pi / 180);
  paint();
  canvas.restore();
}

/// The side of a cylinder standing on the origin, from [bottom] up to [top].
Path _side(double radius, double ry, double top, {double bottom = 0}) => Path()
  ..moveTo(-radius, top)
  ..lineTo(-radius, bottom)
  ..arcToPoint(Offset(radius, bottom), radius: Radius.elliptical(radius, ry), clockwise: false)
  ..lineTo(radius, top)
  ..close();

Rect _disc(double y, double rx, double ry) => Rect.fromCenter(center: Offset(0, y), width: rx * 2, height: ry * 2);

/// An open tube standing on [at]; with [fill], colored up to that share of it.
void _tube(Canvas canvas, Offset at, double length, double radius, Color color,
        {double turn = 0, (double, Color)? fill}) =>
    _placed(canvas, at, turn, () {
      final ry = radius * 0.36;
      canvas.drawPath(_side(radius, ry, -length), Paint()..shader = _round(color, radius));
      if (fill case (final share, final inside) when share > 0) {
        final level = -length * share;
        final path = Path()
          ..moveTo(-radius, level)
          ..lineTo(-radius, 0)
          ..arcToPoint(Offset(radius, 0), radius: Radius.elliptical(radius, ry), clockwise: false)
          ..lineTo(radius, level)
          ..arcToPoint(Offset(-radius, level), radius: Radius.elliptical(radius, ry));
        canvas.drawPath(path, Paint()..shader = _round(inside, radius));
      }
      final hole = _disc(-length, radius * 0.8, ry * 0.76);
      canvas
        ..drawOval(_disc(-length, radius, ry), Paint()..color = _lighter(color, 0.45))
        ..drawOval(
          hole,
          Paint()..shader = LinearGradient(colors: [_darker(color, 0.65), _darker(color, 0.2)]).createShader(hole),
        );
    });

void _coin(Canvas canvas, Offset at, double radius, Color color, {double turn = 0}) => _placed(canvas, at, turn, () {
      final ry = radius * 0.42, thickness = radius * 0.28;
      final face = _disc(0, radius, ry);
      canvas
        ..drawPath(_side(radius, ry, 0, bottom: thickness), Paint()..shader = _round(color, radius))
        ..drawOval(
          face,
          Paint()
            ..shader = LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [_lighter(color, 0.5), color],
            ).createShader(face),
        );
    });

void _ball(Canvas canvas, Offset at, double radius, Color color) {
  final rect = Rect.fromCircle(center: at, radius: radius);
  canvas.drawCircle(
    at,
    radius,
    Paint()
      ..shader = RadialGradient(
        center: const Alignment(-0.32, -0.44),
        radius: 0.8,
        colors: [_lighter(color, 0.6), color, _darker(color, 0.45)],
        stops: const [0, 0.45, 1],
      ).createShader(rect),
  );
}

class _ScenePainter extends CustomPainter {
  const _ScenePainter(this.scene, {required this.dark});

  final CanutScene scene;
  final bool dark;

  @override
  void paint(Canvas canvas, Size size) {
    // Where the figures stand. Nearly invisible on dark, where it isn't needed.
    void ground(Offset center, double width) => canvas.drawOval(
          Rect.fromCenter(center: center, width: width, height: width * 0.11),
          Paint()..color = _ink.withValues(alpha: dark ? 0.35 : 0.08),
        );
    switch (scene) {
      case CanutScene.month:
        _coin(canvas, const Offset(46, 70), 13, CanutColors.honey, turn: -18);
        _coin(canvas, const Offset(26, 84), 9, CanutColors.coral, turn: 12);
        _tube(canvas, const Offset(136, 72), 88, 28, CanutColors.green, turn: -62);
      case CanutScene.empty:
        ground(const Offset(110, 164), 200);
        _tube(canvas, const Offset(82, 156), 100, 34, CanutColors.honey);
        _coin(canvas, const Offset(150, 150), 25, CanutColors.green);
        _ball(canvas, const Offset(184, 147), 14, CanutColors.coral);
        _coin(canvas, const Offset(114, 20), 15, CanutColors.cream, turn: -28);
      case CanutScene.noMatch:
        ground(const Offset(110, 108), 196);
        _tube(canvas, const Offset(168, 78), 104, 29, CanutColors.honey, turn: -90);
        _ball(canvas, const Offset(28, 94), 13, CanutColors.green);
    }
  }

  @override
  bool shouldRepaint(_ScenePainter old) => old.scene != scene || old.dark != dark;
}

class _TubesPainter extends CustomPainter {
  const _TubesPainter(this.fills, this.grown);

  final List<(double, Color)> fills;
  final double grown;

  /// Height and radius of each tube, from the right edge in.
  static const _sizes = [(66.0, 21.0), (82.0, 19.0), (48.0, 16.0)];

  @override
  void paint(Canvas canvas, Size size) {
    var right = size.width;
    for (final (i, (share, color)) in fills.take(_sizes.length).indexed) {
      final (height, radius) = _sizes[i];
      _tube(canvas, Offset(right - radius, size.height - 8), height, radius, CanutColors.cream,
          fill: (share.clamp(0.0, 1.0) * grown, color));
      right -= radius * 2 + 7;
    }
  }

  @override
  bool shouldRepaint(_TubesPainter old) => old.grown != grown || !identical(old.fills, fills);
}
