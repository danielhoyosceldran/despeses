import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';
import 'canut_art.dart';

/// Centered "nothing here" placeholder (C9) — one widget for the empty states
/// that were re-implemented per screen (analytics sections, lists).
///
/// Whole screens pass a [scene]; without one it is only the text, for the
/// pickers that open while adding a transaction.
class EmptyState extends StatelessWidget {
  const EmptyState(this.text, {super.key, this.scene, this.hint, this.action});

  final String text;
  final CanutScene? scene;

  /// What to do about it.
  final String? hint;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final scene = this.scene;
    if (scene == null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.xl),
          child: Text(text, textAlign: TextAlign.center),
        ),
      );
    }
    return Center(
      // Scrolls when the keyboard or a large text leaves too little room.
      child: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xl, vertical: AppSpacing.lg),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            CanutArt(scene),
            const SizedBox(height: AppSpacing.lg),
            Text(text, textAlign: TextAlign.center, style: textTheme.titleMedium),
            if (hint != null) ...[
              const SizedBox(height: AppSpacing.xs),
              Text(hint!, textAlign: TextAlign.center, style: textTheme.bodySmall),
            ],
            if (action != null) ...[const SizedBox(height: AppSpacing.sm), action!],
          ],
        ),
      ),
    );
  }
}
