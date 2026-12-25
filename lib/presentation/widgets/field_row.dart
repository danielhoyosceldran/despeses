import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/theme/app_theme.dart';

/// Field name left and its value right, like the entry screen's rows. Without
/// a [value] it shows the muted [placeholder]; with [onClear], a set value can
/// be removed.
class FieldRow extends StatelessWidget {
  const FieldRow({
    super.key,
    required this.label,
    required this.value,
    required this.onTap,
    this.placeholder = '',
    this.onClear,
    this.clearLabel,
  });

  final String label;
  final String? value;
  final String placeholder;
  final VoidCallback? onTap;
  final VoidCallback? onClear;
  final String? clearLabel;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final textTheme = Theme.of(context).textTheme;
    final muted = textTheme.bodyMedium!.copyWith(color: colors.textMuted);
    return InkWell(
      onTap: onTap,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 56),
        child: Row(
          children: [
            Expanded(child: Text(label, style: muted)),
            const SizedBox(width: AppSpacing.sm),
            Text(value ?? placeholder, style: value == null ? muted : textTheme.labelLarge),
            if (value != null && onClear != null)
              IconButton(
                icon: Icon(LucideIcons.x300, size: 18, color: colors.textMuted),
                tooltip: clearLabel,
                onPressed: onClear,
              )
            else ...[
              const SizedBox(width: AppSpacing.sm),
              Icon(LucideIcons.chevronRight300, size: 16, color: colors.textMuted),
            ],
          ],
        ),
      ),
    );
  }
}
