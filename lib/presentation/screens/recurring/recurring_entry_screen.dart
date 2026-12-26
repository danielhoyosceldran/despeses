import 'dart:developer' as developer;

import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/format/date.dart';
import '../../../core/haptics/haptics.dart';
import '../../../core/i18n/display_name.dart';
import '../../../core/i18n/translations.dart';
import '../../../core/providers/app_providers.dart';
import '../../../core/theme/app_theme.dart';
import '../../../data/database.dart';
import '../../widgets/amount_input_field.dart';
import '../../widgets/app_toast.dart';
import '../../widgets/drag_up_fab.dart';
import '../../widgets/entry_scaffold.dart';
import '../../widgets/field_row.dart';
import '../../widgets/calendar_panel.dart';
import '../../widgets/category_picker_sheet.dart';
import '../../widgets/simple_picker_sheet.dart';
import '../../widgets/tag_picker_sheet.dart';
import '../../widgets/type_tabs.dart';
import '../../widgets/unsaved_changes_guard.dart';

/// Create/edit a recurring-transaction template (feature 3.13). Reuses the
/// transaction entry pattern (amount field + bottom panels), adding a schedule block
/// (frequency + start/end date). Unlike budgets, every field stays editable in
/// edit mode; changing the start date re-anchors the next fire.
class RecurringEntryScreen extends ConsumerStatefulWidget {
  const RecurringEntryScreen({super.key, this.recurring, this.onClose});

  final Recurring? recurring;

  /// Overlay-mode close hook (see the transaction/budget entry screens).
  final void Function(Object? result)? onClose;

  @override
  ConsumerState<RecurringEntryScreen> createState() => _RecurringEntryScreenState();
}

class _RecurringEntryScreenState extends ConsumerState<RecurringEntryScreen> {
  bool get _isEdit => widget.recurring != null;

  String _type = 'expense';
  int _amountCents = 0;
  String _frequency = 'monthly';
  DateTime _startDate = DateTime.now();
  DateTime? _endDate;
  String? _categoryId;
  String? _paymentMethodId;
  String? _eventId;
  String? _projectId;
  List<String> _tagIds = [];
  final _descriptionController = TextEditingController();
  final _notesController = TextEditingController();
  final _descriptionFocus = FocusNode();
  final _notesFocus = FocusNode();
  final _amountFocus = FocusNode();

  /// Field values as hydrated/initialized; closing with different values asks
  /// before discarding them (null while an edited template is hydrating).
  List<Object?>? _initialSnapshot;
  bool _confirmingClose = false;

  _FieldLabels _labels = const _FieldLabels();

  String? _openPanel;
  Widget? _panelContent;
  GlobalKey<TagPickerContentState>? _tagPickerKey;

  /// Locates each field row, to keep the one being filled in view.
  final Map<String, GlobalKey> _rowKeys = {};

  /// Whether event, project and notes have their own rows, instead of the one
  /// that stands for them. Once shown they stay.
  bool _showsMore = false;

  @override
  void initState() {
    super.initState();
    _descriptionFocus.addListener(_dismissPanelOnTextFocus);
    _notesFocus.addListener(_dismissPanelOnTextFocus);
    _amountFocus.addListener(_dismissPanelOnTextFocus);
    _descriptionController.addListener(() {
      if (_showProblem) setState(() {});
    });
    if (widget.recurring != null) {
      _hydrate(widget.recurring!);
    } else {
      _initialSnapshot = _snapshot();
      SheetOpening.whenOpened(context, _openAmountPanel);
    }
  }

  List<Object?> _snapshot() => [
        _type,
        _amountCents,
        _frequency,
        _startDate,
        _endDate,
        _categoryId,
        _paymentMethodId,
        _eventId,
        _projectId,
        ([..._tagIds]..sort()).join(','),
        _descriptionController.text.trim(),
        _notesController.text.trim(),
      ];

  bool get _isDirty => _initialSnapshot != null && !listEquals(_snapshot(), _initialSnapshot);

  /// Every user-initiated close (chevron, swipe down, system back) goes
  /// through here: with unsaved changes it asks before discarding them.
  Future<void> _requestClose() async {
    if (_confirmingClose) return;
    if (_isDirty) {
      _confirmingClose = true;
      final discard = await confirmDiscardChanges(context, ref.read(translationsProvider).asData?.value);
      _confirmingClose = false;
      if (!discard || !mounted) return;
    }
    _close();
  }

  @override
  void dispose() {
    _descriptionController.dispose();
    _notesController.dispose();
    _descriptionFocus.dispose();
    _notesFocus.dispose();
    _amountFocus.dispose();
    super.dispose();
  }

  Future<void> _hydrate(Recurring r) async {
    setState(() {
      _type = r.type;
      _amountCents = r.amount;
      _frequency = r.frequency;
      _startDate = r.startDate;
      _endDate = r.endDate;
      _categoryId = r.categoryId;
      _paymentMethodId = r.paymentMethodId;
      _eventId = r.eventId;
      _projectId = r.projectId;
      _descriptionController.text = r.description ?? '';
      _notesController.text = r.notes ?? '';
      _showsMore = _eventId != null || _projectId != null || _notesController.text.isNotEmpty;
    });
    final tagIds = await ref.read(recurringRepositoryProvider).tagIdsOf(r.id);
    if (mounted) {
      setState(() {
        _tagIds = tagIds;
        _initialSnapshot = _snapshot();
      });
    }
    _refreshLabels();
  }

  Future<void> _refreshLabels() async {
    final labels = await _resolveLabels();
    if (mounted) setState(() => _labels = labels);
  }

  void _closePanel() => setState(() {
        _openPanel = null;
        _panelContent = null;
      });

  void _dismissPanelOnTextFocus() {
    if ((_descriptionFocus.hasFocus || _notesFocus.hasFocus || _amountFocus.hasFocus) && _openPanel != null) {
      _closePanel();
    }
  }

  void _dismissKeyboard() => FocusManager.instance.primaryFocus?.unfocus();

  void _openAmountPanel() {
    // Focus the amount field (system keyboard); its focus listener closes
    // any open bottom panel.
    _amountFocus.requestFocus();
  }

  void _openDatePanel({required bool isEnd}) {
    _dismissKeyboard();
    setState(() {
      _openPanel = isEnd ? 'endDate' : 'startDate';
      _panelContent = CalendarPanel(
        initial: (isEnd ? _endDate : _startDate) ?? DateTime.now(),
        onSelected: (picked) {
          ref.read(hapticsProvider).selection();
          setState(() {
            if (isEnd) {
              _endDate = picked;
            } else {
              _startDate = picked;
            }
          });
          _closePanel();
        },
      );
    });
  }

  /// Steps with a "Next" button: the ones that can be passed over.
  static const _stepsWithNextButton = {'tags', 'event', 'project'};

  /// Opens the optional field that follows [afterStep], skipping those with
  /// nothing to pick; the notes come last.
  Future<void> _openNextStep(String afterStep) async {
    final cache = ref.read(referenceDataCacheProvider);
    if (afterStep == 'tags' && (await cache.events()).isNotEmpty) return _openStep('event');
    if (afterStep != 'project' && (await cache.projects()).isNotEmpty) return _openStep('project');
    if (!mounted) return;
    _showsMore = true;
    _closePanel();
    _notesFocus.requestFocus();
  }

  /// After picking an event: on to the project if a new template has none yet.
  Future<void> _afterEventPicked() async {
    if (!_isEdit && _projectId == null) {
      final projects = await ref.read(referenceDataCacheProvider).projects();
      if (projects.isNotEmpty) return _openStep('project');
    }
    if (mounted) _closePanel();
  }

  Future<void> _openStep(String step) async {
    final translations = await ref.read(translationsProvider.future);
    if (!mounted) return;
    _dismissKeyboard();
    switch (step) {
      case 'frequency':
        setState(() {
          _openPanel = 'frequency';
          _panelContent = SimplePickerContent<String>(
            title: translations.t('recurring.schedule'),
            items: const ['monthly', 'weekly', 'yearly'],
            labelOf: (f) => translations.t('recurring.freq_$f'),
            isSelected: (f) => f == _frequency,
            onSelected: (selected) {
              ref.read(hapticsProvider).selection();
              setState(() => _frequency = selected);
              _closePanel();
            },
          );
        });
      case 'startDate' || 'endDate':
        _openDatePanel(isEnd: step == 'endDate');
      case 'category':
        setState(() {
          _openPanel = 'category';
          _panelContent = CategoryPickerContent(
            key: ValueKey(_type),
            repository: ref.read(categoryRepositoryProvider),
            translations: translations,
            type: _type,
            selectedId: _categoryId,
            onSelected: (selected) {
              ref.read(hapticsProvider).selection();
              setState(() => _categoryId = selected.id);
              _refreshLabels();
              _closePanel();
            },
          );
        });
      case 'paymentMethod':
        final methods = await ref.read(referenceDataCacheProvider).paymentMethods();
        if (!mounted) return;
        setState(() {
          _openPanel = 'paymentMethod';
          _panelContent = SimplePickerContent<PaymentMethod>(
            title: translations.t('expenses.payment_method'),
            items: methods,
            labelOf: (m) => displayNameFor(translations, name: m.name, isDefault: m.isDefault),
            onSelected: (selected) {
              ref.read(hapticsProvider).selection();
              setState(() => _paymentMethodId = selected.id);
              _refreshLabels();
              _closePanel();
            },
          );
        });
      case 'tags':
        final groups = await ref.read(referenceDataCacheProvider).tagGroups();
        final tags = await ref.read(referenceDataCacheProvider).tags();
        if (!mounted) return;
        _tagPickerKey = GlobalKey<TagPickerContentState>();
        setState(() {
          _openPanel = 'tags';
          _panelContent = TagPickerContent(
            key: _tagPickerKey,
            groups: groups,
            tags: tags,
            initialSelectedIds: _tagIds,
            translations: translations,
            onChanged: (selected) {
              setState(() => _tagIds = selected);
              _refreshLabels();
            },
            onDone: (selected) {
              ref.read(hapticsProvider).selection();
              setState(() => _tagIds = selected);
              _openNextStep('tags');
            },
          );
        });
      case 'event':
        final events = await ref.read(referenceDataCacheProvider).events();
        if (!mounted) return;
        setState(() {
          _showsMore = true;
          _openPanel = 'event';
          _panelContent = SimplePickerContent<Event>(
            title: translations.t('expenses.event'),
            items: events,
            labelOf: (e) => e.name,
            onSelected: (selected) {
              ref.read(hapticsProvider).selection();
              setState(() => _eventId = selected.id);
              _refreshLabels();
              _afterEventPicked();
            },
          );
        });
      case 'project':
        final projects = await ref.read(referenceDataCacheProvider).projects();
        if (!mounted) return;
        setState(() {
          _showsMore = true;
          _openPanel = 'project';
          _panelContent = SimplePickerContent<Project>(
            title: translations.t('expenses.project'),
            items: projects,
            labelOf: (p) => p.name,
            onSelected: (selected) {
              ref.read(hapticsProvider).selection();
              setState(() => _projectId = selected.id);
              _refreshLabels();
              _closePanel();
            },
          );
        });
    }
  }

  bool get _endsBeforeStart => _endDate != null && _endDate!.isBefore(DateUtils.dateOnly(_startDate));

  /// Set once a save was attempted that couldn't go through: what is wrong
  /// shows above the button until it is fixed.
  bool _showProblem = false;

  String? _problem(Translations? t) {
    final missing = EntryScaffold.missing(t, [
      if (_amountCents <= 0) t?.t('expenses.amount') ?? 'Amount',
      if (_descriptionController.text.trim().isEmpty) t?.t('common.description') ?? 'Description',
    ]);
    if (missing != null) return missing;
    return _endsBeforeStart ? t?.t('recurring.ends_before_start') ?? 'It ends before it starts.' : null;
  }

  void _showWhatIsWrong() {
    ref.read(hapticsProvider).medium();
    setState(() => _showProblem = true);
    if (_amountCents <= 0) {
      _openAmountPanel();
    } else if (_descriptionController.text.trim().isEmpty) {
      _descriptionFocus.requestFocus();
    } else {
      _openStep('endDate');
    }
  }

  bool _saving = false;

  Future<void> _save() async {
    if (_saving) return;
    if (_problem(null) != null) return _showWhatIsWrong();
    setState(() => _saving = true);
    try {
      await _doSave();
    } catch (e, st) {
      developer.log('save failed', name: 'RecurringEntryScreen', error: e, stackTrace: st);
      if (mounted) {
        final t = ref.read(translationsProvider).asData?.value;
        showAppToast(context, t?.t('common.error_save') ?? 'Could not save.', variant: ToastVariant.error);
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _doSave() async {
    final repo = ref.read(recurringRepositoryProvider);
    final description = _descriptionController.text.trim();
    final notes = _notesController.text.trim().isEmpty ? null : _notesController.text.trim();

    if (_isEdit) {
      await repo.update(
        widget.recurring!.id,
        amountCents: _amountCents,
        type: _type,
        frequency: _frequency,
        startDate: _startDate,
        endDate: _endDate,
        clearEndDate: _endDate == null,
        description: description,
        notes: notes,
        categoryId: _categoryId,
        paymentMethodId: _paymentMethodId,
        eventId: _eventId,
        projectId: _projectId,
        tagIds: _tagIds,
      );
    } else {
      final profile = await ref.read(profileRepositoryProvider).get();
      await repo.create(
        amountCents: _amountCents,
        currency: profile.currency,
        type: _type,
        frequency: _frequency,
        startDate: _startDate,
        endDate: _endDate,
        description: description,
        notes: notes,
        categoryId: _categoryId,
        paymentMethodId: _paymentMethodId,
        eventId: _eventId,
        projectId: _projectId,
        tagIds: _tagIds,
      );
    }
    // Surface any dates already due immediately (start date in the past/today)
    // so the new template's first occurrence appears in the inbox right away.
    // The template is already saved at this point, so a materialization failure
    // must not turn a successful save into an error — the next app start or
    // dashboard refresh retries it.
    try {
      await repo.materializeDue();
    } catch (_) {
      // Ignored on purpose; see above.
    }
    if (!mounted) return;
    _close(true);
  }

  void _close([Object? result]) {
    final onClose = widget.onClose;
    if (onClose != null) {
      onClose(result);
    } else if (mounted) {
      Navigator.of(context).pop(result);
    }
  }

  @override
  Widget build(BuildContext context) {
    final translations = ref.watch(translationsProvider).asData?.value;
    final currency = ref.watch(profileStreamProvider).asData?.value.currency ?? 'EUR';
    final step = _openPanel;

    return EntryScaffold(
      overlayMode: widget.onClose != null,
      onRequestClose: _requestClose,
      translations: translations,
      title: _isEdit
          ? (translations?.t('recurring.edit') ?? 'Edit recurring')
          : (translations?.t('recurring.new') ?? 'New recurring'),
      problem: _showProblem ? _problem(translations) : null,
      onSave: _saving ? null : _save,
      onNext: _stepsWithNextButton.contains(step)
          ? () => step == 'tags' ? _tagPickerKey?.currentState?.confirm() : _openNextStep(step!)
          : null,
      panel: _panelContent,
      tallPanel: step == 'startDate' || step == 'endDate',
      activeRow: _rowKeys[step],
      children: [
        TypeTabs(selected: _type, onSelected: _selectType, translations: translations),
        const SizedBox(height: AppSpacing.md),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.sm),
          child: Align(
            alignment: Alignment.centerLeft,
            child: AmountInputField(
              amountCents: _amountCents,
              focusNode: _amountFocus,
              currency: currency,
              fontSize: 48,
              onAmountChanged: (v) => setState(() => _amountCents = v),
              onSubmitted: () => _descriptionFocus.requestFocus(),
            ),
          ),
        ),
        const SizedBox(height: AppSpacing.lg),
        FieldRows([
          TextFieldRow(
            label: translations?.t('common.description') ?? 'Description',
            controller: _descriptionController,
            focusNode: _descriptionFocus,
          ),
          _fieldRow('frequency', translations?.t('recurring.schedule') ?? 'Schedule',
              translations?.t('recurring.freq_$_frequency') ?? _frequency),
          _fieldRow('startDate', translations?.t('recurring.starts') ?? 'Starts', formatMediumDate(_startDate)),
          _fieldRow(
            'endDate',
            translations?.t('recurring.ends') ?? 'Ends',
            _endDate == null ? null : formatMediumDate(_endDate!),
            placeholder: translations?.t('recurring.no_end') ?? 'No end date',
            clearLabel: translations?.t('common.delete') ?? 'Delete',
            onClear: () => setState(() => _endDate = null),
          ),
          _fieldRow('category', translations?.t('expenses.category') ?? 'Category', _labels.category),
          _fieldRow('paymentMethod', translations?.t('expenses.payment_method') ?? 'Payment method',
              _labels.paymentMethod),
          _fieldRow('tags', translations?.t('expenses.tags') ?? 'Tags', _labels.tags),
          if (!_showsMore)
            MoreFieldsRow(
              label: translations?.t('expenses.more_fields') ?? 'Event, project and notes',
              onTap: () => setState(() => _showsMore = true),
            )
          else ...[
            _fieldRow('event', translations?.t('expenses.event') ?? 'Event', _labels.event),
            _fieldRow('project', translations?.t('expenses.project') ?? 'Project', _labels.project),
          ],
        ]),
        if (_showsMore) ...[
          const SizedBox(height: AppSpacing.md),
          NotesField(
            label: translations?.t('expenses.notes') ?? 'Notes',
            controller: _notesController,
            focusNode: _notesFocus,
          ),
        ],
      ],
    );
  }

  /// Row that opens the panel of [step].
  Widget _fieldRow(
    String step,
    String label,
    String? value, {
    String placeholder = '',
    String? clearLabel,
    VoidCallback? onClear,
  }) =>
      FieldRow(
        key: _rowKeys.putIfAbsent(step, GlobalKey.new),
        label: label,
        value: value,
        placeholder: placeholder,
        clearLabel: clearLabel,
        onClear: onClear,
        inset: AppSpacing.sm,
        active: _openPanel == step,
        onTap: () => _openStep(step),
      );

  void _selectType(String newType) {
    if (newType == _type) return;
    setState(() {
      _type = newType;
      _categoryId = null; // category trees differ per type
    });
    // An open picker still lists the categories of the previous type.
    if (_openPanel == 'category') _openStep('category');
    _refreshLabels();
  }

  Future<_FieldLabels> _resolveLabels() async {
    final translations = await ref.read(translationsProvider.future);
    final cache = ref.read(referenceDataCacheProvider);

    String? categoryLabel;
    if (_categoryId != null) {
      final categories = await cache.categories();
      final byId = {for (final c in categories) c.id: c};
      final chain = <Category>[];
      var current = byId[_categoryId];
      while (current != null) {
        chain.insert(0, current);
        current = current.parentId == null ? null : byId[current.parentId];
      }
      if (chain.isNotEmpty) {
        categoryLabel =
            chain.map((c) => displayNameFor(translations, name: c.name, isDefault: c.isDefault)).join(' > ');
      }
    }

    String? paymentMethodLabel;
    if (_paymentMethodId != null) {
      final match = (await cache.paymentMethods()).where((m) => m.id == _paymentMethodId);
      if (match.isNotEmpty) {
        paymentMethodLabel = displayNameFor(translations, name: match.first.name, isDefault: match.first.isDefault);
      }
    }

    String? eventLabel;
    if (_eventId != null) {
      final match = (await cache.events()).where((e) => e.id == _eventId);
      if (match.isNotEmpty) eventLabel = match.first.name;
    }

    String? projectLabel;
    if (_projectId != null) {
      final match = (await cache.projects()).where((p) => p.id == _projectId);
      if (match.isNotEmpty) projectLabel = match.first.name;
    }

    String? tagsLabel;
    if (_tagIds.isNotEmpty) {
      final selected = _tagIds.toSet();
      final names = (await cache.tags())
          .where((t) => selected.contains(t.id))
          .map((t) => displayNameFor(translations, name: t.name, isDefault: t.isDefault));
      if (names.isNotEmpty) tagsLabel = names.join(', ');
    }

    return _FieldLabels(
      category: categoryLabel,
      paymentMethod: paymentMethodLabel,
      event: eventLabel,
      project: projectLabel,
      tags: tagsLabel,
    );
  }
}

class _FieldLabels {
  const _FieldLabels({this.category, this.paymentMethod, this.event, this.project, this.tags});

  final String? category;
  final String? paymentMethod;
  final String? event;
  final String? project;
  final String? tags;
}
