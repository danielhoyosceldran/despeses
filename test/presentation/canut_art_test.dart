import 'dart:io';

import 'package:despeses/presentation/widgets/canut_art.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('every figure has its image', () {
    for (final scene in CanutScene.values) {
      expect(File(scene.asset).existsSync(), isTrue, reason: scene.asset);
    }
  });
}
