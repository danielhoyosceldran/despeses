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
import '../../../domain/repositories/savings_goal_repository.dart';
import '../../widgets/amount_input_field.dart';
import '../../widgets/app_toast.dart';
import '../../widgets/drag_up_fab.dart';
import '../../widgets/entry_scaffold.dart';
import '../../widgets/field_row.dart';
import '../../widgets/calendar_panel.dart';
import '../../widgets/category_picker_sheet.dart';
import '../../widgets/unsaved_changes_guard.dart';

/// Create/edit a savings goal (feature 3.14). Reuses the budget entry pattern
/// (amount field + panels). The linked savings category and currency are locked once
/// the goal exists — only name, target and deadline stay editable — mirroring
/// how a budget's dimension is frozen after creation.
class GoalEntryScreen extends ConsumerStatefulWidget {
  const GoalEntryScreen({super.key, this.goal, this.onClose});

  final SavingsGoal? goal;

  /// Overlay-mode close hook (see the other entry screens).
  final void Function(Object? result)? onClose;

  @override
  ConsumerState<GoalEntryScreen> createState() => _GoalEntryScreenState();
}

class _GoalEntryScreenState extends ConsumerState<GoalEntryScreen> {
  bool get _isEdit => widget.goal != null;

  final _nameController = TextEditingController();
  final _nameFocus = FocusNode();
  final _amountFocus = FocusNode();
  int _targetCents = 0;
  String? _categoryId;
  String? _categoryLabel;
  DateTime? _deadline;

  String? _openPanel;
  Widget? _panelContent;

  /// Locates each field row, to keep the one being filled in view.
  final _categoryRow = GlobalKey();
  final _deadlineRow = GlobalKey();

  /// Field values as hydrated/initialized; closing with different values asks
  /// before discarding them.
  late List<Object?> _initialSnapshot;
  bool _confirmingClose = false;

  @override
  void initState() {
    super.initState();
    if (widget.goal != null) {
      _hydrate(widget.goal!);
      _resolveCategoryLabel();
    } else {
      SheetOpening.whenOpened(context, _openAmountPanel);
    }
    _initialSnapshot = _snapshot();
    _nameController.addListener(() {
      if (_showMissing) setState(() {});
    });
    _nameFocus.addListener(() {
      if (_nameFocus.hasFocus && _openPanel != null) _closePanel();
    });
    _amountFocus.addListener(() {
      if (_amountFocus.hasFocus && _openPanel != null) _closePanel();
    });
  }

  @override
  void dispose() {
    _nameController.dispose();
    _nameFocus.dispose();
    _amountFocus.dispose();
    super.dispose();
  }

  void _hydrate(SavingsGoal goal) {
    _nameController.text = goal.name;
    _targetCents = goal.targetAmount;
    _categoryId = goal.categoryId;
    _deadline = goal.deadline;
  }

  List<Object?> _snapshot() => [_nameController.text.trim(), _targetCents, _categoryId, _deadline];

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

  Future<void> _resolveCategoryLabel() async {
    final translations = await ref.read(translationsProvider.future);
    final match = (await ref.read(referenceDataCacheProvider).categories())
        .where((c) => c.id == _categoryId);
    if (match.isNotEmpty && mounted) {
      setState(() => _categoryLabel =
          displayNameFor(translations, name: match.first.name, isDefault: match.first.isDefault));
    }
  }

  void _closePanel() => setState(() {
        _openPanel = null;
        _panelContent = null;
      });

  void _dismissKeyboard() => FocusManager.instance.primaryFocus?.unfocus();

  void _openAmountPanel() {
    // Focus the amount field (system keyboard); its focus listener closes
    // any open bottom panel.
    _amountFocus.requestFocus();
  }

  Future<void> _openCategoryPanel() async {
    final translations = await ref.read(translationsProvider.future);
    if (!mounted) return;
    _dismissKeyboard();
    setState(() {
      _openPanel = 'category';
      _panelContent = CategoryPickerContent(
        repository: ref.read(categoryRepositoryProvider),
        translations: translations,
        // Goals track savings, so they scope over the `ahorro` category tree.
        type: 'ahorro',
        selectedId: _categoryId,
        onSelected: (selected) {
          ref.read(hapticsProvider).selection();
          setState(() {
            _categoryId = selected.id;
            _categoryLabel =
                displayNameFor(translations, name: selected.name, isDefault: selected.isDefault);
          });
          _closePanel();
        },
      );
    });
  }

  void _openDeadlinePanel() {
    _dismissKeyboard();
    setState(() {
      _openPanel = 'deadline';
      _panelContent = CalendarPanel(
        initial: _deadline ?? DateTime.now(),
        onSelected: (picked) {
          ref.read(hapticsProvider).selection();
          setState(() => _deadline = picked);
          _closePanel();
        },
      );
    });
  }

  /// Set once a save was attempted with fields missing: they are listed above
  /// the button until filled.
  bool _showMissing = false;

  String? _missing(Translations? t) => EntryScaffold.missing(t, [
        if (_targetCents <= 0) t?.t('goals.target') ?? 'Target',
        if (_nameController.text.trim().isEmpty) t?.t('common.name') ?? 'Name',
        if (_categoryId == null) t?.t('goals.category') ?? 'Savings category',
      ]);

  void _showWhatIsMissing() {
    ref.read(hapticsProvider).medium();
    setState(() => _showMissing = true);
    if (_targetCents <= 0) {
      _openAmountPanel();
    } else if (_nameController.text.trim().isEmpty) {
      _nameFocus.requestFocus();
    } else {
      _openCategoryPanel();
    }
  }

  bool _saving = false;

  Future<void> _save() async {
    if (_saving) return;
    if (_missing(null) != null) return _showWhatIsMissing();
    setState(() => _saving = true);
    try {
      await _doSave();
    } on GoalCategoryInUseException catch (e) {
      if (mounted) {
        final t = ref.read(translationsProvider).asData?.value;
        showAppToast(
          context,
          (t?.t('goals.category_in_use') ??
                  'The goal "{{name}}" already counts savings in this category (or a related one). Choose another category.')
              .replaceAll('{{name}}', e.conflictingGoalName),
          variant: ToastVariant.error,
        );
      }
    } catch (e, st) {
      developer.log('save failed', name: 'GoalEntryScreen', error: e, stackTrace: st);
      if (mounted) {
        final t = ref.read(translationsProvider).asData?.value;
        showAppToast(context, t?.t('common.error_save') ?? 'Could not save.', variant: ToastVariant.error);
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _doSave() async {
    final repo = ref.read(savingsGoalRepositoryProvider);
    final name = _nameController.text.trim();
    if (_isEdit) {
      await repo.update(
        widget.goal!.id,
        name: name,
        targetCents: _targetCents,
        deadline: _deadline,
        clearDeadline: _deadline == null,
      );
    } else {
      final profile = await ref.read(profileRepositoryProvider).get();
      await repo.create(
        name: name,
        categoryId: _categoryId!,
        targetCents: _targetCents,
        currency: profile.currency,
        deadline: _deadline,
      );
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

    return EntryScaffold(
      overlayMode: widget.onClose != null,
      onRequestClose: _requestClose,
      translations: translations,
      title: _isEdit ? (translations?.t('goals.edit') ?? 'Edit goal') : (translations?.t('goals.new') ?? 'New goal'),
      problem: _showMissing ? _missing(translations) : null,
      onSave: _saving ? null : _save,
      panel: _panelContent,
      tallPanel: _openPanel == 'deadline',
      activeRow: switch (_openPanel) { 'category' => _categoryRow, 'deadline' => _deadlineRow, _ => null },
      children: [
        LabelledAmount(
          label: translations?.t('goals.target') ?? 'Target',
          child: AmountInputField(
            amountCents: _targetCents,
            focusNode: _amountFocus,
            currency: currency,
            fontSize: 48,
            onAmountChanged: (v) => setState(() => _targetCents = v),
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
          FieldRow(
            key: _categoryRow,
            label: translations?.t('goals.category') ?? 'Savings category',
            value: _categoryLabel,
            inset: AppSpacing.sm,
            active: _openPanel == 'category',
            // Locked once the goal exists.
            onTap: _isEdit ? null : _openCategoryPanel,
          ),
          FieldRow(
            key: _deadlineRow,
            label: translations?.t('goals.deadline') ?? 'Deadline',
            value: _deadline == null ? null : formatMediumDate(_deadline!),
            placeholder: translations?.t('goals.no_deadline') ?? 'No deadline',
            clearLabel: translations?.t('common.delete') ?? 'Delete',
            onClear: () => setState(() => _deadline = null),
            inset: AppSpacing.sm,
            active: _openPanel == 'deadline',
            onTap: _openDeadlinePanel,
          ),
        ]),
      ],
    );
  }
}
