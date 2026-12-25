import 'dart:io';

import 'package:despeses/presentation/widgets/canut_art.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('a tube only looks full once its target is reached', () {
    expect(CanutTubes.tokensFor(0), 0);
    expect(CanutTubes.tokensFor(0.01), 1);
    expect(CanutTubes.tokensFor(0.5), 5);
    expect(CanutTubes.tokensFor(0.99), 8);
    expect(CanutTubes.tokensFor(1), 9);
    expect(CanutTubes.tokensFor(1.01), 10);
  });

  test('every figure has its image', () {
    for (final name in [
      for (final scene in CanutScene.values) scene.image,
      'glass',
      for (final shape in ['token', ...canutShapes]) ...[shape, '${shape}_shine'],
    ]) {
      expect(File('assets/figures/$name.webp').existsSync(), isTrue, reason: name);
    }
  });
}
