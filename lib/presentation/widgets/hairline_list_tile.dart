import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/theme/app_theme.dart';

/// Row of the Manage and Settings screens: bare icon, title and
/// chevron, optionally separated by a hairline aligned with the text.
class HairlineListTile extends StatelessWidget {
  const HairlineListTile({
    super.key,
    required this.icon,
    required this.title,
    this.subtitle,
    this.subtitleColor,
    this.iconColor,
    this.trailing,
    this.onTap,
    this.showDivider = true,
  });

  final IconData icon;
  final String title;
  final String? subtitle;

  /// For a row that warns; muted and ink when null.
  final Color? subtitleColor;
  final Color? iconColor;
  final Widget? trailing;
  final VoidCallback? onTap;
  final bool showDivider;

  static const double _iconSize = 22;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final textTheme = Theme.of(context).textTheme;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: onTap,
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 60),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md, vertical: AppSpacing.sm),
                child: Row(
                  children: [
                    Icon(icon, size: _iconSize, color: iconColor ?? colors.text),
                    const SizedBox(width: AppSpacing.md),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(title, maxLines: 2, overflow: TextOverflow.ellipsis, style: textTheme.labelLarge),
                          if (subtitle != null && subtitle!.isNotEmpty)
                            Text(
                              subtitle!,
                              maxLines: 4,
                              overflow: TextOverflow.ellipsis,
                              style: textTheme.bodySmall!.copyWith(color: subtitleColor, height: 1.35),
                            ),
                        ],
                      ),
                    ),
                    const SizedBox(width: AppSpacing.sm),
                    trailing ?? Icon(LucideIcons.chevronRight300, size: 16, color: colors.textMuted),
                  ],
                ),
              ),
            ),
          ),
        ),
        if (showDivider)
          Divider(
            color: colors.divider,
            height: 1,
            indent: AppSpacing.md + _iconSize + AppSpacing.md,
            endIndent: AppSpacing.md,
          ),
      ],
    );
  }
}
