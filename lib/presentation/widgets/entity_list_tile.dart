import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/theme/app_theme.dart';

/// Round mark of a catalog item: its [icon] (a free-text emoji) or its
/// initial, over its color.
class EntityAvatar extends StatelessWidget {
  const EntityAvatar({super.key, required this.title, this.icon, this.color});

  final String title;
  final String? icon;

  /// Null leaves it neutral.
  final Color? color;

  static const double size = 40;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final emoji = icon?.trim() ?? '';
    final name = title.trim();
    return ExcludeSemantics(
      child: Container(
        width: size,
        height: size,
        padding: const EdgeInsets.all(AppSpacing.sm),
        alignment: Alignment.center,
        decoration: BoxDecoration(color: color?.withValues(alpha: 0.28) ?? colors.surfaceAlt, shape: BoxShape.circle),
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            emoji.isNotEmpty ? emoji : (name.isEmpty ? '?' : name.characters.first.toUpperCase()),
            maxLines: 1,
            textScaler: TextScaler.noScaling,
            // The initial stays in ink: picked colors are too light for text.
            style: emoji.isNotEmpty
                ? const TextStyle(fontSize: 20)
                : Theme.of(context).textTheme.labelLarge,
          ),
        ),
      ),
    );
  }
}

/// Row of a Manage catalog, without a box: mark, name, and what a tap does.
///
/// A long press starts selecting. While [selectionMode] is on, the mark swaps
/// to a checkbox, a tap toggles it, and the trailing side shows the edit
/// pencil ([onEdit]) and the drag handle ([reorderIndex]).
class EntityListTile extends StatelessWidget {
  const EntityListTile({
    super.key,
    required this.title,
    required this.onTap,
    required this.onToggleSelected,
    this.subtitle,
    this.color,
    this.icon,
    this.mark,
    this.opens = false,
    this.onEdit,
    this.editLabel,
    this.favoriteLabel,
    this.selectionMode = false,
    this.selected = false,
    this.reorderIndex,
  });

  final String title;
  final String? subtitle;
  final Color? color;
  final String? icon;

  /// Replaces the avatar made of [icon] and [color].
  final Widget? mark;

  final VoidCallback? onTap;

  /// Null for an item that can't be selected.
  final VoidCallback? onToggleSelected;

  /// Whether a tap goes one level down, which the row marks with a chevron.
  final bool opens;

  /// For rows whose tap doesn't edit them.
  final VoidCallback? onEdit;
  final String? editLabel;

  /// Marks the row as the favorite, with this accessible name.
  final String? favoriteLabel;

  final bool selectionMode;
  final bool selected;

  /// Index in the enclosing `ReorderableListView`; null when it can't move.
  final int? reorderIndex;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final textTheme = Theme.of(context).textTheme;
    final radius = BorderRadius.circular(AppDimens.radiusCard);
    final toggle = onToggleSelected;
    return Material(
      color: selected ? colors.mutedFill(0.7) : Colors.transparent,
      borderRadius: radius,
      child: InkWell(
        onTap: selectionMode ? toggle : onTap,
        onLongPress: selectionMode ? null : toggle,
        borderRadius: radius,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 60),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.sm, vertical: AppSpacing.sm),
            child: Row(
              children: [
                SizedBox(
                  width: EntityAvatar.size,
                  child: selectionMode
                      ? Checkbox(value: selected, onChanged: toggle == null ? null : (_) => toggle())
                      : mark ?? EntityAvatar(title: title, icon: icon, color: color),
                ),
                const SizedBox(width: AppSpacing.smMd),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, style: textTheme.labelLarge),
                      if (subtitle != null && subtitle!.isNotEmpty)
                        Text(subtitle!, maxLines: 1, overflow: TextOverflow.ellipsis, style: textTheme.bodySmall),
                    ],
                  ),
                ),
                if (favoriteLabel != null) ...[
                  const SizedBox(width: AppSpacing.sm),
                  Icon(LucideIcons.star300, size: 20, color: colors.accent, semanticLabel: favoriteLabel),
                ],
                if (selectionMode) ...[
                  if (onEdit != null)
                    IconButton(icon: const Icon(LucideIcons.pencil300, size: 20), tooltip: editLabel, onPressed: onEdit),
                  if (reorderIndex != null)
                    ReorderableDragStartListener(
                      index: reorderIndex!,
                      child: SizedBox.square(
                        dimension: 44,
                        child: Icon(LucideIcons.gripVertical300, size: 20, color: colors.textMuted),
                      ),
                    ),
                ] else if (opens) ...[
                  const SizedBox(width: AppSpacing.sm),
                  Icon(LucideIcons.chevronRight300, size: 16, color: colors.textMuted),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
