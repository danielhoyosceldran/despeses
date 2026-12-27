import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';
import 'thin_progress_bar.dart';

/// Row of an amount moving toward a target (a budget's limit, a goal's sum),
/// without a box: name and the figure that matters now, what it stands for
/// under each, then the progress bar.
class TargetRow extends StatelessWidget {
  const TargetRow({
    super.key,
    required this.name,
    required this.detail,
    required this.figure,
    required this.caption,
    required this.ratio,
    required this.barColor,
    this.onTap,
    this.onLongPress,
    this.figureColor,
    this.note,
    this.noteColor,
    this.previewRatio = 0,
    this.previewNote,
    this.previewNoteColor,
    this.selectionMode = false,
    this.selected = false,
  });

  final String name;

  /// Under the name: how much of the target is used or saved.
  final String detail;

  /// Leading amount, and [caption] saying what it is ("left", "over").
  final String figure;
  final String caption;

  /// Tints [figure] and [caption]; ink and muted when null.
  final Color? figureColor;
  final double ratio;
  final Color barColor;

  /// Optional line under the bar.
  final String? note;
  final Color? noteColor;

  /// What the previewed wishes would add to the bar, and a line saying what
  /// would be left then; gold unless [previewNoteColor] warns.
  final double previewRatio;
  final String? previewNote;
  final Color? previewNoteColor;

  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final bool selectionMode;
  final bool selected;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    const tabular = [FontFeature.tabularFigures()];
    final radius = BorderRadius.circular(AppDimens.radiusCard);
    return Material(
      color: selected ? context.appColors.mutedFill(0.7) : Colors.transparent,
      borderRadius: radius,
      child: InkWell(
        onTap: onTap,
        onLongPress: onLongPress,
        borderRadius: radius,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.sm, vertical: AppSpacing.smMd),
          child: Row(
            children: [
              if (selectionMode) ...[
                Checkbox(value: selected, onChanged: (_) => onTap?.call()),
                const SizedBox(width: AppSpacing.xs),
              ],
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _texts(textTheme),
                    const SizedBox(height: AppSpacing.sm),
                    ThinProgressBar(value: ratio, fillColor: barColor, preview: previewRatio),
                    if (note != null) ...[
                      const SizedBox(height: AppSpacing.sm),
                      Text(note!, style: textTheme.bodySmall!.copyWith(color: noteColor, fontFeatures: tabular)),
                    ],
                    if (previewNote != null) ...[
                      const SizedBox(height: AppSpacing.sm),
                      Text(
                        previewNote!,
                        style: textTheme.bodySmall!.copyWith(
                          color: previewNoteColor ?? context.wishColors.text,
                          fontWeight: FontWeight.w600,
                          fontFeatures: tabular,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _texts(TextTheme textTheme) {
    const tabular = [FontFeature.tabularFigures()];
    return Column(
      children: [
        Row(
          children: [
            Expanded(
              child: Text(name, maxLines: 1, overflow: TextOverflow.ellipsis, style: textTheme.labelLarge),
            ),
            const SizedBox(width: AppSpacing.md),
            Text(figure, style: textTheme.labelLarge!.copyWith(color: figureColor, fontFeatures: tabular)),
          ],
        ),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(child: Text(detail, style: textTheme.bodySmall!.copyWith(fontFeatures: tabular))),
            const SizedBox(width: AppSpacing.sm),
            Text(caption, style: textTheme.bodySmall!.copyWith(color: figureColor)),
          ],
        ),
      ],
    );
  }
}
