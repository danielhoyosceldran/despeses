import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';

/// Surface card from the mock: `bg-card`, rounded corners, hairline translucent
/// border (`border/50`), no shadow.
class AppCard extends StatelessWidget {
  const AppCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(AppSpacing.md),
    this.clip = false,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;

  /// Clip the child to the rounded corners (needed when children draw their
  /// own dividers/fills to the card edge, e.g. the settings list).
  final bool clip;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final radius = BorderRadius.circular(AppDimens.radiusCard);
    return Container(
      padding: padding,
      clipBehavior: clip ? Clip.antiAlias : Clip.none,
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: radius,
        border: Border.all(color: colors.borderSoft, width: 1),
      ),
      // Transparent Material so ink splashes / ListTile backgrounds from tappable
      // children paint *above* this card's decoration instead of being hidden by
      // it. Only clip to the rounded corners when [clip] is set (children that
      // draw to the edge, e.g. list dividers/ink); otherwise the corner radius
      // would clip inset content such as a value sitting near a bottom corner.
      child: Material(
        type: MaterialType.transparency,
        borderRadius: radius,
        clipBehavior: clip ? Clip.antiAlias : Clip.none,
        child: child,
      ),
    );
  }
}
