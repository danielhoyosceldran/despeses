import 'dart:developer' as developer;

import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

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
import '../../widgets/category_picker_sheet.dart';
import '../../widgets/month_picker_dialog.dart';
import '../../widgets/simple_picker_sheet.dart';
import '../../widgets/unsaved_changes_guard.dart';

/// Rich entry for budgets (plan §4), reusing the same amount-field/panel pattern
/// as transactions (plan §3). Full-screen, closes with X (not back arrow).
///
/// In edit mode, dimension/type/value are locked — only name and amount can
/// change (plan §4.2), matching `BudgetRepository.updateNameAndAmount`.
class BudgetEntryScreen extends ConsumerStatefulWidget {
  const BudgetEntryScreen({super.key, this.budget, this.onClose});

  final Budget? budget;

  /// Overlay-mode close hook. When null the screen closes via `Navigator.pop`
  /// (pushed as a route); when set — e.g. the interactive drag-up sheet —
  /// closing is delegated so the host can animate it away.
  final void Function(Object? result)? onClose;

  @override
  ConsumerState<BudgetEntryScreen> createState() => _BudgetEntryScreenState();
}

enum _Dimension { category, tag, project, event }

enum _BudgetType { monthly, range }

class _BudgetEntryScreenState extends ConsumerState<BudgetEntryScreen> {
  bool get _isEdit => widget.budget != null;

  /// Project/event budgets have a fixed period == the entity's duration, so the
  /// user doesn't pick a period type for them.
  bool get _isEntityDimension => _dimension == _Dimension.project || _dimension == _Dimension.event;

  final _nameController = TextEditingController();
  final _nameFocus = FocusNode();
  final _amountFocus = FocusNode();
  int _amountCents = 0;
  _Dimension _dimension = _Dimension.category;
  _BudgetType _type = _BudgetType.monthly;
  String? _dimensionValueId;
  String? _dimensionValueLabel;
  YearMonth? _startsMonth;
  YearMonth? _endsMonth;

  String? _openPanel;
  Widget? _panelContent;

  /// Locates each field row, to keep the one being filled in view.
  final Map<String, GlobalKey> _rowKeys = {};

  /// Field values as hydrated/initialized; closing with different values asks
  /// before discarding them.
  late List<Object?> _initialSnapshot;
  bool _confirmingClose = false;

  @override
  void initState() {
    super.initState();
    if (widget.budget != null) {
      _hydrate(widget.budget!);
      _resolveDimensionLabel();
    } else {
      // New budget: focus the amount first so the flow starts at the amount.
      SheetOpening.whenOpened(context, _openAmountPanel);
    }
    _initialSnapshot = _snapshot();
    _nameController.addListener(() {
      if (_showProblem) setState(() {});
    });
    // Focusing the name field must dismiss any open bottom panel (month
    // picker) so the OS keyboard doesn't stack on top of it.
    _nameFocus.addListener(() {
      if (_nameFocus.hasFocus && _openPanel != null) _closePanel();
    });
    _amountFocus.addListener(() {
      if (_amountFocus.hasFocus && _openPanel != null) _closePanel();
    });
  }

  List<Object?> _snapshot() => [
        _nameController.text.trim(),
        _amountCents,
        _dimension,
        _type,
        _dimensionValueId,
        _startsMonth,
        _endsMonth,
      ];

  bool get _isDirty => !listEquals(_snapshot(), _initialSnapshot);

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

  Future<void> _resolveDimensionLabel() async {
    final translations = await ref.read(translationsProvider.future);
    final cache = ref.read(referenceDataCacheProvider);
    String? label;
    switch (_dimension) {
      case _Dimension.category:
        final match = (await cache.categories()).where((c) => c.id == _dimensionValueId);
        if (match.isNotEmpty) {
          label = displayNameFor(translations, name: match.first.name, isDefault: match.first.isDefault);
        }
      case _Dimension.tag:
        final match = (await cache.tags()).where((t) => t.id == _dimensionValueId);
        if (match.isNotEmpty) {
          label = displayNameFor(translations, name: match.first.name, isDefault: match.first.isDefault);
        }
      case _Dimension.project:
        final match = (await cache.projects()).where((p) => p.id == _dimensionValueId);
        if (match.isNotEmpty) label = match.first.name;
      case _Dimension.event:
        final match = (await cache.events()).where((e) => e.id == _dimensionValueId);
        if (match.isNotEmpty) label = match.first.name;
    }
    if (mounted) setState(() => _dimensionValueLabel = label);
  }

  @override
  void dispose() {
    _nameController.dispose();
    _nameFocus.dispose();
    _amountFocus.dispose();
    super.dispose();
  }

  void _hydrate(Budget budget) {
    _nameController.text = budget.name;
    _amountCents = budget.amount;
    if (budget.categoryId != null) _dimension = _Dimension.category;
    if (budget.tagId != null) _dimension = _Dimension.tag;
    if (budget.projectId != null) _dimension = _Dimension.project;
    if (budget.eventId != null) _dimension = _Dimension.event;
    _dimensionValueId = budget.categoryId ?? budget.tagId ?? budget.projectId ?? budget.eventId;
    _type = switch (budget.budgetType) {
      'range' => _BudgetType.range,
      _ => _BudgetType.monthly,
    };
    if (budget.startsMonth != null) {
      final parts = budget.startsMonth!.split('-');
      _startsMonth = YearMonth(int.parse(parts[0]), int.parse(parts[1]));
    }
    if (budget.endsMonth != null) {
      final parts = budget.endsMonth!.split('-');
      _endsMonth = YearMonth(int.parse(parts[0]), int.parse(parts[1]));
    }
  }

  void _closePanel() => setState(() {
        _openPanel = null;
        _panelContent = null;
      });

  /// Opening a bottom panel must drop the name field's focus so the OS keyboard
  /// hides (otherwise it stacks on top of the panel).
  void _dismissKeyboard() => FocusManager.instance.primaryFocus?.unfocus();

  void _openAmountPanel() {
    // Focus the amount field (system keyboard); its focus listener closes
    // any open bottom panel.
    _amountFocus.requestFocus();
  }

  /// What the budget follows; picking it goes on to which one.
  Future<void> _openDimensionPanel() async {
    final translations = await ref.read(translationsProvider.future);
    if (!mounted) return;
    _dismissKeyboard();
    setState(() {
      _openPanel = 'dimension';
      _panelContent = SimplePickerContent<_Dimension>(
        key: const ValueKey('dimension'),
        title: translations.t('budgets.dimension'),
        items: _Dimension.values,
        labelOf: (d) => translations.t('budgets.dim_${d.name}'),
        isSelected: (d) => d == _dimension,
        onSelected: (selected) {
          ref.read(hapticsProvider).selection();
          if (selected != _dimension) _selectDimension(selected);
          _dimensionValueId == null ? _openDimensionValuePanel() : _closePanel();
        },
      );
    });
  }

  /// Every month or a range; a range goes on to its months.
  Future<void> _openTypePanel() async {
    final translations = await ref.read(translationsProvider.future);
    if (!mounted) return;
    _dismissKeyboard();
    setState(() {
      _openPanel = 'type';
      _panelContent = SimplePickerContent<_BudgetType>(
        key: const ValueKey('type'),
        title: translations.t('budgets.type'),
        items: _BudgetType.values,
        labelOf: (type) => translations.t('budgets.type_${type.name}'),
        isSelected: (type) => type == _type,
        onSelected: (selected) {
          ref.read(hapticsProvider).selection();
          setState(() => _type = selected);
          selected == _BudgetType.range && _startsMonth == null ? _openStartsPanel() : _closePanel();
        },
      );
    });
  }

  void _openStartsPanel() => _openMonthPanel(
        'starts',
        initial: _startsMonth,
        onSelected: (picked) {
          setState(() => _startsMonth = picked);
          _endsMonth == null ? _openEndsPanel() : _closePanel();
        },
      );

  void _openEndsPanel() => _openMonthPanel(
        'ends',
        initial: _endsMonth,
        onSelected: (picked) {
          setState(() => _endsMonth = picked);
          _closePanel();
        },
      );

  /// Points to the Manage section that creates what the picker would list.
  String _emptyPickerMessage(Translations translations, String section) => translations
      .t('expenses.picker_empty')
      .replaceAll('{{path}}', '${translations.t('nav.settings')} › ${translations.t('settings_nav.$section')}');

  Future<void> _openDimensionValuePanel() async {
    final translations = await ref.read(translationsProvider.future);
    if (!mounted) return;
    _dismissKeyboard();
    switch (_dimension) {
      case _Dimension.category:
        setState(() {
          _openPanel = 'dimensionValue';
          _panelContent = CategoryPickerContent(
            repository: ref.read(categoryRepositoryProvider),
            translations: translations,
            // Budgets track spend, so they scope over the expense category tree.
            type: 'expense',
            // A budget on a parent category covers its whole subtree.
            allowBranches: true,
            selectedId: _dimensionValueId,
            onSelected: (selected) {
              ref.read(hapticsProvider).selection();
              setState(() {
                _dimensionValueId = selected.id;
                _dimensionValueLabel = displayNameFor(translations, name: selected.name, isDefault: selected.isDefault);
              });
              _closePanel();
            },
          );
        });
      case _Dimension.tag:
        final tags = await ref.read(referenceDataCacheProvider).tags();
        if (!mounted) return;
        setState(() {
          _openPanel = 'dimensionValue';
          _panelContent = SimplePickerContent<Tag>(
            title: translations.t('budgets.dim_tag'),
            items: tags,
            isSelected: (x) => x.id == _dimensionValueId,
            emptyMessage: _emptyPickerMessage(translations, 'tags'),
            labelOf: (t) => displayNameFor(translations, name: t.name, isDefault: t.isDefault),
            onSelected: (selected) {
              ref.read(hapticsProvider).selection();
              setState(() {
                _dimensionValueId = selected.id;
                _dimensionValueLabel = displayNameFor(translations, name: selected.name, isDefault: selected.isDefault);
              });
              _closePanel();
            },
          );
        });
      case _Dimension.project:
        final projects = await ref.read(referenceDataCacheProvider).projects();
        if (!mounted) return;
        setState(() {
          _openPanel = 'dimensionValue';
          _panelContent = SimplePickerContent<Project>(
            title: translations.t('budgets.dim_project'),
            items: projects,
            isSelected: (x) => x.id == _dimensionValueId,
            emptyMessage: _emptyPickerMessage(translations, 'projects'),
            labelOf: (p) => p.name,
            onSelected: (selected) {
              ref.read(hapticsProvider).selection();
              setState(() {
                _dimensionValueId = selected.id;
                _dimensionValueLabel = selected.name;
                _applyEntityPeriod(selected.startsAt, selected.endsAt);
              });
              _closePanel();
            },
          );
        });
      case _Dimension.event:
        final events = await ref.read(referenceDataCacheProvider).events();
        if (!mounted) return;
        setState(() {
          _openPanel = 'dimensionValue';
          _panelContent = SimplePickerContent<Event>(
            title: translations.t('budgets.dim_event'),
            items: events,
            isSelected: (x) => x.id == _dimensionValueId,
            emptyMessage: _emptyPickerMessage(translations, 'events'),
            labelOf: (e) => e.name,
            onSelected: (selected) {
              ref.read(hapticsProvider).selection();
              setState(() {
                _dimensionValueId = selected.id;
                _dimensionValueLabel = selected.name;
                _applyEntityPeriod(selected.startsAt, selected.endsAt);
              });
              _closePanel();
            },
          );
        });
    }
  }

  /// Project/event budgets take their period from the entity's own duration
  /// (fixed, not user-chosen). Snapshot its start/end months; leaving either
  /// null when the entity has no dates blocks the save (period is undefined).
  void _applyEntityPeriod(DateTime? startsAt, DateTime? endsAt) {
    _startsMonth = startsAt == null ? null : YearMonth(startsAt.year, startsAt.month);
    _endsMonth = endsAt == null ? null : YearMonth(endsAt.year, endsAt.month);
  }

  void _openMonthPanel(String panel, {required YearMonth? initial, required ValueChanged<YearMonth> onSelected}) {
    _dismissKeyboard();
    setState(() {
      _openPanel = panel;
      _panelContent = MonthPickerContent(
        key: ValueKey(panel),
        initial: initial,
        onSelected: (picked) {
          ref.read(hapticsProvider).selection();
          onSelected(picked);
        },
      );
    });
  }

  /// Set once a save was attempted that couldn't go through: what is wrong
  /// shows above the button until it is fixed.
  bool _showProblem = false;

  bool get _hasPeriod => _startsMonth != null && _endsMonth != null;

  bool get _isRange => !_isEntityDimension && _type == _BudgetType.range;

  /// A project or event without both dates gives the budget no period.
  bool get _entityWithoutDates => _isEntityDimension && _dimensionValueId != null && !_hasPeriod;

  String? _problem(Translations? t) {
    final missing = EntryScaffold.missing(t, [
      if (_amountCents <= 0) t?.t('budgets.limit') ?? 'Limit',
      if (_nameController.text.trim().isEmpty) t?.t('common.name') ?? 'Name',
      if (!_isEdit && _dimensionValueId == null) _dimensionLabel(t),
      if (!_isEdit && _isRange && _startsMonth == null) t?.t('budgets.starts_month') ?? 'From',
      if (!_isEdit && _isRange && _endsMonth == null) t?.t('budgets.ends_month') ?? 'Until',
    ]);
    if (missing != null) return missing;
    if (_isEdit || !_entityWithoutDates) return null;
    return t?.t('budgets.entity_no_dates') ??
        'This event or project has no start/end dates. Add them first to budget it.';
  }

  void _showWhatIsWrong() {
    ref.read(hapticsProvider).medium();
    setState(() => _showProblem = true);
    if (_amountCents <= 0) {
      _openAmountPanel();
    } else if (_nameController.text.trim().isEmpty) {
      _nameFocus.requestFocus();
    } else if (_dimensionValueId == null || _entityWithoutDates) {
      _openDimensionValuePanel();
    } else if (_startsMonth == null) {
      _openStartsPanel();
    } else {
      _openEndsPanel();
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
      developer.log('save failed', name: 'BudgetEntryScreen', error: e, stackTrace: st);
      if (mounted) {
        final t = ref.read(translationsProvider).asData?.value;
        showAppToast(context, t?.t('common.error_save') ?? 'Could not save.', variant: ToastVariant.error);
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _doSave() async {
    final repo = ref.read(budgetRepositoryProvider);
    final name = _nameController.text.trim();

    if (_isEdit) {
      await repo.updateNameAndAmount(widget.budget!.id, name: name, amountCents: _amountCents);
    } else {
      final profile = await ref.read(profileRepositoryProvider).get();
      await repo.create(
        name: name,
        categoryId: _dimension == _Dimension.category ? _dimensionValueId : null,
        tagId: _dimension == _Dimension.tag ? _dimensionValueId : null,
        projectId: _dimension == _Dimension.project ? _dimensionValueId : null,
        eventId: _dimension == _Dimension.event ? _dimensionValueId : null,
        amountCents: _amountCents,
        currency: profile.currency,
        // Project/event budgets are always a fixed range (the entity duration).
        budgetType: _isEntityDimension
            ? 'range'
            : switch (_type) {
                _BudgetType.monthly => 'monthly',
                _BudgetType.range => 'range',
              },
        startsMonth: (_isEntityDimension || _type == _BudgetType.range) ? _startsMonth?.key : null,
        endsMonth: (_isEntityDimension || _type == _BudgetType.range) ? _endsMonth?.key : null,
      );
    }
    if (!mounted) return;
    _close(true);
  }

  /// Close the screen, routing through [BudgetEntryScreen.onClose] when hosted
  /// as an overlay sheet, else popping the route.
  void _close([Object? result]) {
    final onClose = widget.onClose;
    if (onClose != null) {
      onClose(result);
    } else if (mounted) {
      Navigator.of(context).pop(result);
    }
  }

  String _dimensionLabel(Translations? t) => t?.t('budgets.dim_${_dimension.name}') ?? _dimension.name;

  static String? _monthLabel(YearMonth? month) =>
      month == null ? null : cachedDateFormat(DateFormat.YEAR_ABBR_MONTH).format(DateTime(month.year, month.month));

  void _selectDimension(_Dimension d) => setState(() {
        _dimension = d;
        _dimensionValueId = null;
        _dimensionValueLabel = null;
        // Period bounds only apply to range/entity; clear so a stale entity
        // window can't leak into a category/tag budget.
        _startsMonth = null;
        _endsMonth = null;
      });

  /// Row that opens [panel]. What the budget follows and its period are locked
  /// once it exists: the rows only say them.
  Widget _fieldRow(String panel, String label, String? value, VoidCallback open, {bool locked = false}) => FieldRow(
        key: _rowKeys.putIfAbsent(panel, GlobalKey.new),
        label: label,
        value: value,
        inset: AppSpacing.sm,
        active: _openPanel == panel,
        onTap: _isEdit || locked ? null : open,
      );

  @override
  Widget build(BuildContext context) {
    final translations = ref.watch(translationsProvider).asData?.value;
    final currency = ref.watch(profileStreamProvider).asData?.value.currency ?? 'EUR';

    return EntryScaffold(
      overlayMode: widget.onClose != null,
      onRequestClose: _requestClose,
      translations: translations,
      title: _isEdit
          ? (translations?.t('budgets.edit') ?? 'Edit budget')
          : (translations?.t('budgets.new') ?? 'New budget'),
      problem: _showProblem ? _problem(translations) : null,
      onSave: _saving ? null : _save,
      panel: _panelContent,
      tallPanel: _openPanel == 'starts' || _openPanel == 'ends',
      // Picking a range opens the months before their rows exist.
      activeRow: _openPanel == null ? null : _rowKeys.putIfAbsent(_openPanel!, GlobalKey.new),
      children: [
        LabelledAmount(
          label: translations?.t('budgets.limit') ?? 'Limit',
          child: AmountInputField(
            amountCents: _amountCents,
            focusNode: _amountFocus,
            currency: currency,
            fontSize: 48,
            onAmountChanged: (v) => setState(() => _amountCents = v),
            onSubmitted: () => _nameFocus.requestFocus(),
          ),
        ),
        const SizedBox(height: AppSpacing.lg),
        FieldRows([
          TextFieldRow(
            label: translations?.t('common.name') ?? 'Name',
            controller: _nameController,
            focusNode: _nameFocus,
          ),
          _fieldRow('dimension', translations?.t('budgets.dimension') ?? 'Tracks', _dimensionLabel(translations),
              _openDimensionPanel),
          _fieldRow('dimensionValue', _dimensionLabel(translations), _dimensionValueLabel, _openDimensionValuePanel),
          if (!_isEntityDimension)
            _fieldRow('type', translations?.t('budgets.type') ?? 'Period',
                translations?.t('budgets.type_${_type.name}') ?? _type.name, _openTypePanel),
          // A project or event lends the budget its own months.
          if (_isRange || (_isEntityDimension && _hasPeriod)) ...[
            _fieldRow('starts', translations?.t('budgets.starts_month') ?? 'From', _monthLabel(_startsMonth),
                _openStartsPanel, locked: _isEntityDimension),
            _fieldRow('ends', translations?.t('budgets.ends_month') ?? 'Until', _monthLabel(_endsMonth),
                _openEndsPanel, locked: _isEntityDimension),
          ],
        ]),
        if (_isEntityDimension && !(_showProblem && _entityWithoutDates))
          Padding(
            padding: const EdgeInsets.all(AppSpacing.sm),
            child: Text(
              _entityWithoutDates
                  ? (translations?.t('budgets.entity_no_dates') ??
                      'This event or project has no start/end dates. Add them first to budget it.')
                  : (translations?.t('budgets.period_auto_hint') ?? 'Fixed to the event or project duration.'),
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ),
      ],
    );
  }
}
