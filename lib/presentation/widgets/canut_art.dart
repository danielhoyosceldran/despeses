import 'package:flutter/material.dart';

/// The app's own figures. A "canut" is the little tube Catalans used to keep
/// coins in. They are images rendered by `tool/figures/render.py`.
enum CanutScene {
  /// A standing tube, a coin on its way in: nothing here yet.
  empty('assets/figures/empty.webp', Size(240, 205)),

  /// A tube lying down, a coin that rolled away: the search found nothing.
  noMatch('assets/figures/no_match.webp', Size(240, 130));

  const CanutScene(this.asset, this.size);
  final String asset;
  final Size size;
}

/// Purely decorative, so screen readers skip it.
class CanutArt extends StatelessWidget {
  const CanutArt(this.scene, {super.key});

  final CanutScene scene;

  @override
  Widget build(BuildContext context) => Image.asset(
        scene.asset,
        width: scene.size.width,
        height: scene.size.height,
        filterQuality: FilterQuality.medium,
        excludeFromSemantics: true,
        // The screens work without it.
        errorBuilder: (_, _, _) => const SizedBox.shrink(),
      );
}
