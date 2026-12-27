import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:image/image.dart' as img;

/// [source] as a JPEG of at most [maxSide] pixels a side, small enough to keep
/// in the database; null when it isn't an image the phone can read. See-through
/// parts turn white.
Future<Uint8List?> shrinkPhoto(Uint8List source, {int maxSide = 800}) async {
  final ui.Image image;
  try {
    final buffer = await ui.ImmutableBuffer.fromUint8List(source);
    // The system decodes it straight to its final size, turned the right way.
    final codec = await ui.instantiateImageCodecWithSize(buffer, getTargetSize: (width, height) {
      final scale = math.min(1.0, maxSide / math.max(width, height));
      return ui.TargetImageSize(
        width: math.max(1, (width * scale).round()),
        height: math.max(1, (height * scale).round()),
      );
    });
    try {
      image = (await codec.getNextFrame()).image;
    } finally {
      codec.dispose();
    }
  } catch (_) {
    // The engine throws plain strings and exceptions alike for unreadable data.
    return null;
  }
  try {
    final pixels = await image.toByteData(format: ui.ImageByteFormat.rawStraightRgba);
    if (pixels == null) return null;
    return await compute(_encode, (pixels.buffer.asUint8List(), image.width, image.height));
  } finally {
    image.dispose();
  }
}

Uint8List _encode((Uint8List, int, int) input) {
  final (rgba, width, height) = input;
  for (var i = 0; i < rgba.length; i += 4) {
    final alpha = rgba[i + 3];
    if (alpha == 255) continue;
    for (var c = i; c < i + 3; c++) {
      rgba[c] = (rgba[c] * alpha + 255 * (255 - alpha)) ~/ 255;
    }
    rgba[i + 3] = 255;
  }
  final image = img.Image.fromBytes(width: width, height: height, bytes: rgba.buffer, numChannels: 4);
  return img.encodeJpg(image, quality: 82);
}
