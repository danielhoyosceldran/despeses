import 'package:flutter/material.dart';

import '../../core/i18n/translations.dart';
import '../../core/theme/app_theme.dart';

/// Body of the short create/edit forms opened as bottom sheets: title, name,
/// the rest of the fields, and "Save" always in view above the keyboard. An
/// item needs a name, so without one it can't be saved.
class FormSheet extends StatelessWidget {
  const FormSheet({
    super.key,
    required this.title,
    required this.translations,
    required this.nameController,
    required this.autofocus,
    required this.onSave,
    this.leading,
    this.children = const [],
  });

  final String title;
  final Translations translations;
  final TextEditingController nameController;

  /// Opens with the keyboard on the name: for new items.
  final bool autofocus;
  final VoidCallback onSave;

  /// Beside the name field.
  final Widget? leading;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final nameField = FormSheetField(
      label: translations.t('common.name'),
      controller: nameController,
      autofocus: autofocus,
    );
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Flexible(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(AppSpacing.lg, 0, AppSpacing.lg, AppSpacing.md),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(title, style: Theme.of(context).textTheme.titleLarge),
                    const SizedBox(height: AppSpacing.lg),
                    if (leading == null)
                      nameField
                    else
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Padding(padding: const EdgeInsets.only(bottom: AppSpacing.sm), child: leading),
                          const SizedBox(width: AppSpacing.smMd),
                          Expanded(child: nameField),
                        ],
                      ),
                    for (final child in children) ...[const SizedBox(height: AppSpacing.md), child],
                  ],
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(AppSpacing.lg, AppSpacing.sm, AppSpacing.lg, AppSpacing.md),
              child: ValueListenableBuilder(
                valueListenable: nameController,
                builder: (context, value, _) => FilledButton(
                  onPressed: value.text.trim().isEmpty ? null : onSave,
                  child: Text(translations.t('common.save')),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Text field with its label above.
class FormSheetField extends StatelessWidget {
  const FormSheetField({
    super.key,
    required this.label,
    required this.controller,
    this.autofocus = false,
    this.maxLength,
    this.maxLines = 1,
  });

  final String label;
  final TextEditingController controller;
  final bool autofocus;
  final int? maxLength;
  final int maxLines;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ExcludeSemantics(child: Text(label, style: appHeaderStyle(context.appColors))),
        const SizedBox(height: AppSpacing.sm),
        Semantics(
          label: label,
          child: TextField(
            controller: controller,
            autofocus: autofocus,
            maxLength: maxLength,
            minLines: 1,
            maxLines: maxLines,
            textCapitalization: TextCapitalization.sentences,
            decoration: InputDecoration(counterText: '', fillColor: context.appColors.mutedFill(0.6)),
          ),
        ),
      ],
    );
  }
}
