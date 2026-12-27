import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';
import 'pressable_scale.dart';

/// Box of the Manage grid: icon above the title, or beside it when [wide].
class HubTile extends StatelessWidget {
  const HubTile({
    super.key,
    required this.icon,
    required this.title,
    this.subtitle,
    this.wide = false,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String? subtitle;

  /// For a tile that takes a whole row of the grid.
  final bool wide;
  final VoidCallback onTap;

  static const double _iconSize = 24;
  static const double _minHeight = 112;
  static const double _wideMinHeight = 72;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final textTheme = Theme.of(context).textTheme;
    final radius = BorderRadius.circular(AppDimens.radiusCard);
    final leading = Icon(icon, size: _iconSize, color: colors.text);
    final label = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        // A lone word shrinks to fit: wrapping would cut it in half.
        if (title.contains(' '))
          Text(title, maxLines: 2, overflow: TextOverflow.ellipsis, style: textTheme.labelLarge)
        else
          FittedBox(fit: BoxFit.scaleDown, child: Text(title, maxLines: 1, style: textTheme.labelLarge)),
        if (subtitle != null) Text(subtitle!, style: textTheme.bodySmall!.copyWith(height: 1.35)),
      ],
    );

    return Semantics(
      button: true,
      child: PressableScale(
        child: Material(
          color: colors.mutedFill(),
          borderRadius: radius,
          child: InkWell(
            onTap: onTap,
            borderRadius: radius,
            child: ConstrainedBox(
              constraints: BoxConstraints(minHeight: wide ? _wideMinHeight : _minHeight),
              child: Padding(
                padding: const EdgeInsets.all(AppSpacing.md),
                child: wide
                    ? Row(
                        children: [
                          leading,
                          const SizedBox(width: AppSpacing.md),
                          Expanded(child: label),
                        ],
                      )
                    : Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [leading, const SizedBox(height: AppSpacing.md), label],
                      ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
