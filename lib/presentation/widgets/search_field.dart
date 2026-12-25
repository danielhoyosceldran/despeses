import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/theme/app_theme.dart';

/// Search field of the list screens: leading search icon, and a clear button
/// once there is text.
class SearchField extends StatelessWidget {
  const SearchField({
    super.key,
    required this.controller,
    required this.hint,
    required this.clearLabel,
    required this.onChanged,
  });

  final TextEditingController controller;
  final String hint;

  /// Localized accessible name of the clear button.
  final String clearLabel;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    return TextField(
      controller: controller,
      onChanged: onChanged,
      textInputAction: TextInputAction.search,
      style: Theme.of(context).textTheme.bodyMedium,
      decoration: InputDecoration(
        hintText: hint,
        hintMaxLines: 1,
        isDense: true,
        filled: true,
        fillColor: colors.mutedFill(0.6),
        prefixIcon: Icon(LucideIcons.search300, size: 20, color: colors.textMuted),
        prefixIconConstraints: const BoxConstraints(minWidth: 48, minHeight: 48),
        suffixIcon: ListenableBuilder(
          listenable: controller,
          builder: (context, _) => controller.text.isEmpty
              ? const SizedBox.shrink()
              : IconButton(
                  icon: Icon(LucideIcons.circleX300, size: 18, color: colors.textMuted),
                  tooltip: clearLabel,
                  onPressed: () {
                    controller.clear();
                    onChanged('');
                  },
                ),
        ),
        contentPadding: const EdgeInsets.symmetric(vertical: AppSpacing.smMd),
      ),
    );
  }
}
