import 'dart:developer' as developer;
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show rootBundle;

/// The app's own figures: tubes, coins and tokens. A "canut" is the little tube
/// Catalans used to keep coins in.
///
/// They are images rendered by `tool/figures/render.py`. The ones that take a
/// color come in two: a white matte one, tinted here, and its reflections
/// (`*_shine`), laid over it untinted.
enum CanutScene {
  /// An ivory tube letting coins go. Lies on the green hero.
  month('month', Size(138, 109)),

  /// A standing tube, a coin on its way in: nothing here yet.
  empty('empty', Size(240, 205)),

  /// A tube lying down, a coin that rolled away: the search found nothing.
  noMatch('no_match', Size(240, 130));

  const CanutScene(this.image, this.size);
  final String image;
  final Size size;
}

/// The shapes of the category marks, in the order they are given out.
const canutShapes = ['pill', 'ring', 'arch', 'cube', 'flower'];

/// The figures' images, decoded once and kept: together they are about 5 MB.
/// Notifies when they are ready to paint; until then nothing is drawn.
class CanutImages extends ChangeNotifier {
  CanutImages._();

  static final instance = CanutImages._();

  static final _names = [
    for (final scene in CanutScene.values) scene.image,
    'glass',
    for (final name in ['token', ...canutShapes]) ...[name, '${name}_shine'],
  ];

  final _images = <String, ui.Image>{};
  Future<void>? _loading;

  /// Loads them the first time it is called.
  Future<void> load() => _loading ??= _load();

  Future<void> _load() async {
    try {
      await Future.wait(_names.map((name) async {
        final data = await rootBundle.load('assets/figures/$name.webp');
        final codec = await ui.instantiateImageCodec(data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes));
        _images[name] = (await codec.getNextFrame()).image;
        codec.dispose();
      }));
    } catch (e, st) {
      // Decoration only: the screens work without it. The next one retries.
      developer.log('figures not loaded', name: 'CanutImages', error: e, stackTrace: st);
      _loading = null;
    }
    notifyListeners();
  }

  /// Draws [name] in [rect]. With a [tint], as the pair of matte and shine.
  void paint(Canvas canvas, String name, Rect rect, {Color? tint, double opacity = 1}) {
    void draw(String name, Paint paint) {
      final image = _images[name];
      if (image == null) return;
      final source = Rect.fromLTWH(0, 0, image.width.toDouble(), image.height.toDouble());
      canvas.drawImageRect(image, source, rect, paint..filterQuality = FilterQuality.medium);
    }

    final paint = Paint()..color = Colors.white.withValues(alpha: opacity);
    if (tint == null) return draw(name, paint);
    draw(name, Paint()..colorFilter = ColorFilter.mode(tint.withValues(alpha: opacity), BlendMode.modulate));
    draw('${name}_shine', paint);
  }
}

/// Paints figures, again once their images are ready. Purely decorative, so
/// screen readers skip it.
class _Figure extends StatelessWidget {
  const _Figure({required this.size, required this.painter});

  final Size size;
  final CustomPainter painter;

  @override
  Widget build(BuildContext context) {
    CanutImages.instance.load();
    return ExcludeSemantics(
      child: RepaintBoundary(child: CustomPaint(size: size, painter: painter)),
    );
  }
}

class CanutArt extends StatelessWidget {
  const CanutArt(this.scene, {super.key});

  final CanutScene scene;

  @override
  Widget build(BuildContext context) => _Figure(size: scene.size, painter: _ImagePainter(scene.image));
}

/// One of [canutShapes] in [color].
class CanutShape extends StatelessWidget {
  const CanutShape(this.index, {super.key, required this.color, required this.size});

  final int index;
  final Color color;
  final double size;

  @override
  Widget build(BuildContext context) => _Figure(
        size: Size.square(size),
        painter: _ImagePainter(canutShapes[index % canutShapes.length], tint: color),
      );
}

class _ImagePainter extends CustomPainter {
  _ImagePainter(this.image, {this.tint}) : super(repaint: CanutImages.instance);

  final String image;
  final Color? tint;

  @override
  void paint(Canvas canvas, Size size) => CanutImages.instance.paint(canvas, image, Offset.zero & size, tint: tint);

  @override
  bool shouldRepaint(_ImagePainter old) => old.image != image || old.tint != tint;
}

/// Up to three glass tubes, each with as many of its nine tokens as its target
/// is along. One past its target has a tenth token that doesn't fit. The tokens
/// drop in once, when the tubes first appear.
class CanutTubes extends StatelessWidget {
  const CanutTubes(this.fills, {super.key});

  /// How far each one is (1 = the whole target) and its color.
  final List<(double, Color)> fills;

  static const size = Size(170, 96);

  /// Tokens inside a full tube.
  static const capacity = 9;

  /// Tokens for a [ratio] of the target: some as soon as there is anything, and
  /// all of them only once it is reached.
  static int tokensFor(double ratio) {
    if (ratio <= 0) return 0;
    if (ratio > 1) return capacity + 1;
    if (ratio == 1) return capacity;
    return (ratio * capacity).round().clamp(1, capacity - 1);
  }

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
        tween: Tween(begin: MediaQuery.disableAnimationsOf(context) ? 1 : 0, end: 1),
        duration: const Duration(milliseconds: 900),
        builder: (context, time, _) => _Figure(size: size, painter: _TubesPainter(fills, time)),
      );
}

class _TubesPainter extends CustomPainter {
  _TubesPainter(this.fills, this.time) : super(repaint: CanutImages.instance);

  final List<(double, Color)> fills;
  final double time;

  // Measures of the glass and token images, in glass pixels at its render size.
  static const _glass = Size(272, 480);
  static const _token = Size(240, 120);
  static const _firstToken = 373.0;
  static const _pitch = 32.5;
  static const _onTheLip = 52.0;

  @override
  void paint(Canvas canvas, Size size) {
    final images = CanutImages.instance;
    final scale = size.height / _glass.height;
    final width = _glass.width * scale;
    const slot = 57.0;
    for (final (i, (ratio, color)) in fills.take(3).indexed) {
      final left = size.width - width - i * slot;

      void token(int n) {
        // Each one leaves a little after the one below, and speeds up.
        final start = n * 0.06;
        final fallen = ((time - start) / 0.4).clamp(0.0, 1.0);
        if (fallen == 0) return;
        final rest = n < CanutTubes.capacity ? _firstToken - n * _pitch : _onTheLip;
        final center = rest - (1 - fallen * fallen) * (n < CanutTubes.capacity ? rest - 40 : 60);
        images.paint(
          canvas,
          'token',
          Rect.fromCenter(
            center: Offset(left + width / 2, center * scale),
            width: _token.width * scale,
            height: _token.height * scale,
          ),
          tint: color,
          opacity: math.min(1, fallen * 4),
        );
      }

      final count = CanutTubes.tokensFor(ratio);
      for (var n = 0; n < math.min(count, CanutTubes.capacity); n++) {
        token(n);
      }
      images.paint(canvas, 'glass', Rect.fromLTWH(left, 0, width, size.height));
      if (count > CanutTubes.capacity) token(CanutTubes.capacity);
    }
  }

  @override
  bool shouldRepaint(_TubesPainter old) => old.time != time || !identical(old.fills, fills);
}
