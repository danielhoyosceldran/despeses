import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';
import 'empty_state.dart';

/// Single-select list sheet (payment method / event / project): tapping an
/// item selects it and closes immediately (auto-advance, plan §3.1).
Future<T?> showSimplePickerSheet<T>(
  BuildContext context, {
  required String title,
  required List<T> items,
  required String Function(T) labelOf,
}) {
  return showModalBottomSheet<T>(
    context: context,
    isScrollControlled: true,
    builder: (context) => SafeArea(
      child: SizedBox(
        height: MediaQuery.of(context).size.height * 0.6,
        child: SimplePickerContent<T>(
          title: title,
          items: items,
          labelOf: labelOf,
          onSelected: (item) => Navigator.of(context).pop(item),
        ),
      ),
    ),
  );
}

/// Embeddable body of the simple picker, usable inside a [BottomActionPanel]
/// or a modal sheet.
class SimplePickerContent<T> extends StatelessWidget {
  const SimplePickerContent({
    super.key,
    required this.title,
    required this.items,
    required this.labelOf,
    required this.onSelected,
    this.isSelected,
    this.emptyMessage,
    this.clearLabel,
    this.onCleared,
  });

  final String title;
  final List<T> items;
  final String Function(T) labelOf;
  final ValueChanged<T> onSelected;

  /// Marks the current selection with a check.
  final bool Function(T)? isSelected;

  /// Shown instead of a blank panel when there is nothing to pick.
  final String? emptyMessage;

  /// Leading row that removes the current selection. Only for optional fields;
  /// hidden while [onCleared] is null.
  final String? clearLabel;
  final VoidCallback? onCleared;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final leadingRows = onCleared == null ? 0 : 1;
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.all(AppSpacing.md),
          child: Text(title, style: Theme.of(context).textTheme.titleMedium),
        ),
        Expanded(
          child: items.isEmpty && emptyMessage != null
              ? EmptyState(emptyMessage!)
              : ListView.builder(
                  itemCount: items.length + leadingRows,
                  itemBuilder: (context, index) {
                    if (index < leadingRows) {
                      return ListTile(
                        title: Text(clearLabel ?? '', style: TextStyle(color: colors.textMuted)),
                        onTap: onCleared,
                      );
                    }
                    final item = items[index - leadingRows];
                    final selected = isSelected?.call(item) ?? false;
                    return ListTile(
                      title: Text(labelOf(item)),
                      selected: selected,
                      selectedColor: colors.text,
                      trailing: selected ? Icon(LucideIcons.check300, size: 18, color: colors.accent) : null,
                      onTap: () => onSelected(item),
                    );
                  },
                ),
        ),
      ],
    );
  }
}
