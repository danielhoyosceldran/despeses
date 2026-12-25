import 'package:flutter/material.dart';

import '../../core/format/date.dart';
import '../../core/i18n/translations.dart';
import '../../core/theme/app_theme.dart';
import 'field_row.dart';
import 'form_sheet.dart';

class EventProjectFormResult {
  const EventProjectFormResult({
    required this.name,
    this.description,
    this.startsAt,
    this.endsAt,
  });

  final String name;
  final String? description;
  final DateTime? startsAt;
  final DateTime? endsAt;
}

/// Shared create/edit sheet for events and projects.
Future<EventProjectFormResult?> showEventProjectFormSheet(
  BuildContext context, {
  required String title,
  required Translations translations,
  String initialName = '',
  String? initialDescription,
  DateTime? initialStartsAt,
  DateTime? initialEndsAt,
}) {
  return showModalBottomSheet<EventProjectFormResult>(
    context: context,
    isScrollControlled: true,
    useRootNavigator: true,
    useSafeArea: true,
    builder: (context) => _EventProjectForm(
      title: title,
      translations: translations,
      initialName: initialName,
      initialDescription: initialDescription,
      initialStartsAt: initialStartsAt,
      initialEndsAt: initialEndsAt,
    ),
  );
}

/// Line under an event or project in its list: its dates, then what it is.
String eventProjectSubtitle(
  Translations? translations, {
  required DateTime? startsAt,
  required DateTime? endsAt,
  required String? description,
}) {
  final dates = switch ((startsAt, endsAt)) {
    (final from?, final to?) => '${formatDate(from)} – ${formatDate(to)}',
    (final from?, null) => '${translations?.t('common.starts_at') ?? 'Starts'}: ${formatDate(from)}',
    (null, final to?) => '${translations?.t('common.ends_at') ?? 'Ends'}: ${formatDate(to)}',
    _ => null,
  };
  return [?dates, if (description != null && description.isNotEmpty) description].join(' · ');
}

class _EventProjectForm extends StatefulWidget {
  const _EventProjectForm({
    required this.title,
    required this.translations,
    required this.initialName,
    required this.initialDescription,
    required this.initialStartsAt,
    required this.initialEndsAt,
  });

  final String title;
  final Translations translations;
  final String initialName;
  final String? initialDescription;
  final DateTime? initialStartsAt;
  final DateTime? initialEndsAt;

  @override
  State<_EventProjectForm> createState() => _EventProjectFormState();
}

class _EventProjectFormState extends State<_EventProjectForm> {
  late final _name = TextEditingController(text: widget.initialName);
  late final _description = TextEditingController(text: widget.initialDescription ?? '');
  late DateTime? _startsAt = widget.initialStartsAt;
  late DateTime? _endsAt = widget.initialEndsAt;

  @override
  void dispose() {
    _name.dispose();
    _description.dispose();
    super.dispose();
  }

  void _save() {
    final description = _description.text.trim();
    Navigator.of(context).pop(EventProjectFormResult(
      name: _name.text.trim(),
      description: description.isEmpty ? null : description,
      startsAt: _startsAt,
      endsAt: _endsAt,
    ));
  }

  /// The calendar only offers days between [first] and [last], so the end
  /// can't be set before the start.
  Future<DateTime?> _pick(DateTime? current, {DateTime? first, DateTime? last}) {
    FocusScope.of(context).unfocus();
    final from = first ?? DateTime(2000);
    final to = last ?? DateTime(2100);
    var initial = current ?? DateTime.now();
    if (initial.isBefore(from)) initial = from;
    if (initial.isAfter(to)) initial = to;
    return showDatePicker(context: context, initialDate: initial, firstDate: from, lastDate: to);
  }

  @override
  Widget build(BuildContext context) {
    final t = widget.translations;
    return FormSheet(
      title: widget.title,
      translations: t,
      nameController: _name,
      autofocus: widget.initialName.isEmpty,
      onSave: _save,
      children: [
        FormSheetField(
          label: t.t('common.description_optional'),
          controller: _description,
          maxLength: 500,
          maxLines: 3,
        ),
        Column(
          children: [
            FieldRow(
              label: t.t('common.starts_at'),
              value: _startsAt == null ? null : formatDate(_startsAt!),
              placeholder: t.t('common.optional'),
              clearLabel: t.t('common.delete'),
              onTap: () async {
                final picked = await _pick(_startsAt, last: _endsAt);
                if (picked != null && mounted) setState(() => _startsAt = picked);
              },
              onClear: () => setState(() => _startsAt = null),
            ),
            Divider(height: 1, color: context.appColors.divider),
            FieldRow(
              label: t.t('common.ends_at'),
              value: _endsAt == null ? null : formatDate(_endsAt!),
              placeholder: t.t('common.optional'),
              clearLabel: t.t('common.delete'),
              onTap: () async {
                final picked = await _pick(_endsAt, first: _startsAt);
                if (picked != null && mounted) setState(() => _endsAt = picked);
              },
              onClear: () => setState(() => _endsAt = null),
            ),
          ],
        ),
      ],
    );
  }
}
