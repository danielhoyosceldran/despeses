import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/theme/app_theme.dart';

/// Short list of options, as tall as it needs, with the current one checked.
/// Tapping one closes the sheet with it; dismissing it gives null.
Future<T?> showChoiceSheet<T extends Object>(
  BuildContext context, {
  required String title,
  required List<(T, String)> options,
  required T selected,
}) {
  return showModalBottomSheet<T>(
    context: context,
    isScrollControlled: true,
    useRootNavigator: true,
    useSafeArea: true,
    builder: (context) {
      final colors = context.appColors;
      final textTheme = Theme.of(context).textTheme;
      return SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.only(bottom: AppSpacing.md),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(AppSpacing.lg, 0, AppSpacing.lg, AppSpacing.sm),
                child: Text(title, style: textTheme.titleLarge),
              ),
              for (final (value, label) in options)
                Semantics(
                  button: true,
                  selected: value == selected,
                  child: InkWell(
                    onTap: () => Navigator.of(context).pop(value),
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(minHeight: 56),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg, vertical: AppSpacing.sm),
                        child: Row(
                          children: [
                            Expanded(
                              child: Text(label, style: value == selected ? textTheme.labelLarge : textTheme.bodyMedium),
                            ),
                            if (value == selected) Icon(LucideIcons.check300, size: 20, color: colors.accent),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      );
    },
  );
}
