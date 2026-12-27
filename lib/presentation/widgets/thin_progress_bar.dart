import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';

/// Rounded progress bar used for budget progress — [fillColor] is normally
/// the budget's category color, overridden to the semantic "over" color by
/// the caller once spent exceeds the target. Animates to its value on mount.
class ThinProgressBar extends StatelessWidget {
  const ThinProgressBar({super.key, required this.value, required this.fillColor, this.height = 6, this.preview = 0});

  final double value;
  final Color fillColor;
  final double height;

  /// Fraction the previewed wishes would add, in gold after the fill.
  final double preview;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    // The fill is a full-width pill slid left by the missing fraction and
    // clipped by the track: animating it only moves paint, where animating a
    // width factor would re-layout the bar every frame. No LayoutBuilder, so
    // the bar can still report intrinsic dimensions (needed when a parent
    // IntrinsicHeight measures it, e.g. the dashboard budget grid).
    final filled = value.clamp(0.0, 1.0);
    return TweenAnimationBuilder<Offset>(
      // The end of the fill, and that of the gold behind it.
      tween: Tween(begin: Offset.zero, end: Offset(filled, (filled + preview).clamp(filled, 1.0))),
      duration: AppDimens.animNormal,
      curve: AppDimens.animCurve,
      builder: (context, ends, _) => ClipRRect(
        borderRadius: BorderRadius.circular(AppDimens.radiusPill),
        child: Container(
          height: height,
          width: double.infinity,
          color: colors.surfaceAlt,
          child: preview <= 0
              ? _Fill(end: ends.dx, color: fillColor)
              : Stack(
                  fit: StackFit.expand,
                  children: [
                    _Fill(end: ends.dy, color: context.wishColors.fill),
                    // Cut straight, with a gap: the gold goes on from here.
                    FractionalTranslation(
                      translation: Offset(ends.dx - 1, 0),
                      child: Container(
                        color: colors.bg,
                        padding: const EdgeInsets.only(right: 2),
                        child: ColoredBox(color: fillColor),
                      ),
                    ),
                  ],
                ),
        ),
      ),
    );
  }
}

class _Fill extends StatelessWidget {
  const _Fill({required this.end, required this.color});

  final double end;
  final Color color;

  @override
  Widget build(BuildContext context) => FractionalTranslation(
        translation: Offset(end - 1, 0),
        child: DecoratedBox(
          decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(AppDimens.radiusPill)),
        ),
      );
}
