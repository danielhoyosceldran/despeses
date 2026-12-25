import 'package:flutter/widgets.dart';

/// Paints [child] scaled by [scale] from its top-left and occupies only the
/// scaled height. The child is laid out once at full size (same constraints
/// every frame, so layout is skipped); only the paint transform changes.
class ScaledFromTopLeft extends StatelessWidget {
  const ScaledFromTopLeft({super.key, required this.scale, required this.child});

  final double scale;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: Alignment.topLeft,
      heightFactor: scale,
      child: Transform.scale(scale: scale, alignment: Alignment.topLeft, child: child),
    );
  }
}
