import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/theme/app_theme.dart';

/// Field name left and its value right. Without a [value] it shows the muted
/// [placeholder]; with [onClear], a set value can be removed. Without [onTap]
/// it is read-only and loses the chevron.
class FieldRow extends StatelessWidget {
  const FieldRow({
    super.key,
    required this.label,
    required this.value,
    required this.onTap,
    this.placeholder = '',
    this.onClear,
    this.clearLabel,
    this.active = false,
    this.inset = 0,
  });

  final String label;
  final String? value;
  final String placeholder;
  final VoidCallback? onTap;
  final VoidCallback? onClear;
  final String? clearLabel;

  /// Tints the row: its panel is open.
  final bool active;

  /// Space at both sides, inside the tint.
  final double inset;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final textTheme = Theme.of(context).textTheme;
    final muted = textTheme.bodyMedium!.copyWith(color: colors.textMuted);
    final clearable = value != null && onClear != null;
    return LayoutBuilder(
      builder: (context, constraints) => _RowFrame(
        onTap: onTap,
        active: active,
        inset: inset,
        children: [
          ConstrainedBox(
            constraints: BoxConstraints(maxWidth: constraints.maxWidth * 0.6),
            child: Text(label, style: muted),
          ),
          const SizedBox(width: AppSpacing.md),
          Expanded(
            child: Text(
              value ?? placeholder,
              textAlign: TextAlign.end,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: value == null ? muted : textTheme.labelLarge,
            ),
          ),
          if (clearable)
            IconButton(
              icon: Icon(LucideIcons.x300, size: 18, color: colors.textMuted),
              tooltip: clearLabel,
              onPressed: onClear,
            )
          else if (onTap != null) ...[
            const SizedBox(width: AppSpacing.sm),
            Icon(LucideIcons.chevronRight300, size: 16, color: colors.textMuted),
          ],
        ],
      ),
    );
  }
}

/// A [FieldRow] whose value is typed in place.
class TextFieldRow extends StatelessWidget {
  const TextFieldRow({
    super.key,
    required this.label,
    required this.controller,
    required this.focusNode,
    this.placeholder,
    this.fieldKey,
    this.textInputAction,
    this.onSubmitted,
    this.inset = AppSpacing.sm,
    this.maxLines = 1,
    this.maxLength = 300,
  });

  final String label;
  final TextEditingController controller;
  final FocusNode focusNode;
  final String? placeholder;
  final Key? fieldKey;
  final TextInputAction? textInputAction;
  final VoidCallback? onSubmitted;
  final double inset;

  /// Grows up to these as it fills; from then on it scrolls.
  final int maxLines;
  final int maxLength;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final textTheme = Theme.of(context).textTheme;
    final muted = textTheme.bodyMedium!.copyWith(color: colors.textMuted);
    return _RowFrame(
      onTap: focusNode.requestFocus,
      inset: inset,
      children: [
        // The field carries the name for screen readers.
        ExcludeSemantics(child: Text(label, style: muted)),
        const SizedBox(width: AppSpacing.md),
        Expanded(
          child: Semantics(
            label: label,
            child: TextField(
              key: fieldKey,
              controller: controller,
              focusNode: focusNode,
              maxLength: maxLength,
              minLines: 1,
              maxLines: maxLines,
              textAlign: TextAlign.end,
              textInputAction: textInputAction,
              onSubmitted: onSubmitted == null ? null : (_) => onSubmitted!(),
              style: textTheme.labelLarge,
              decoration: InputDecoration(
                isDense: true,
                filled: false,
                border: InputBorder.none,
                enabledBorder: InputBorder.none,
                focusedBorder: InputBorder.none,
                contentPadding: EdgeInsets.zero,
                hintText: placeholder,
                hintStyle: muted,
                counterText: '',
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// One row standing for several optional fields, which a tap brings out.
class MoreFieldsRow extends StatelessWidget {
  const MoreFieldsRow({super.key, required this.label, required this.onTap});

  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    return _RowFrame(
      onTap: onTap,
      inset: AppSpacing.sm,
      children: [
        Expanded(
          child: Text(label, style: Theme.of(context).textTheme.bodyMedium!.copyWith(color: colors.textMuted)),
        ),
        Icon(LucideIcons.chevronDown300, size: 16, color: colors.textMuted),
      ],
    );
  }
}

/// The free notes that close an entry form.
class NotesField extends StatelessWidget {
  const NotesField({super.key, required this.label, required this.controller, required this.focusNode});

  final String label;
  final TextEditingController controller;
  final FocusNode focusNode;

  @override
  Widget build(BuildContext context) => TextField(
        controller: controller,
        focusNode: focusNode,
        maxLength: 1000,
        maxLines: 3,
        decoration: InputDecoration(
          labelText: label,
          // Floating, it would straddle the borderless field's edge.
          floatingLabelBehavior: FloatingLabelBehavior.never,
          alignLabelWithHint: true,
          counterText: '',
        ),
      );
}

/// [rows] split by hairlines.
class FieldRows extends StatelessWidget {
  const FieldRows(this.rows, {super.key});

  final List<Widget> rows;

  @override
  Widget build(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final (i, row) in rows.indexed) ...[
            if (i > 0)
              Divider(
                height: 1,
                indent: AppSpacing.sm,
                endIndent: AppSpacing.sm,
                color: context.appColors.divider,
              ),
            row,
          ],
        ],
      );
}

class _RowFrame extends StatelessWidget {
  const _RowFrame({required this.onTap, required this.children, required this.inset, this.active = false});

  final VoidCallback? onTap;
  final List<Widget> children;
  final double inset;
  final bool active;

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(AppDimens.radiusCard);
    return InkWell(
      onTap: onTap,
      borderRadius: radius,
      child: AnimatedContainer(
        duration: AppDimens.animFast,
        curve: AppDimens.animCurve,
        decoration: BoxDecoration(color: context.appColors.mutedFill(active ? 0.8 : 0), borderRadius: radius),
        constraints: const BoxConstraints(minHeight: 56),
        padding: EdgeInsets.symmetric(horizontal: inset, vertical: inset == 0 ? 0 : AppSpacing.sm),
        child: Row(children: children),
      ),
    );
  }
}
