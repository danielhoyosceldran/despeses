import 'dart:developer' as developer;

import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../core/format/date.dart';
import '../../../core/format/money.dart';
import '../../../core/i18n/display_name.dart';
import '../../../core/i18n/transaction_title.dart';
import '../../../core/i18n/translations.dart';
import '../../../core/haptics/haptics.dart';
import '../../../core/providers/app_providers.dart';
import '../../../core/theme/app_theme.dart';
import '../../../data/database.dart';
import '../../../domain/repositories/expense_repository.dart';
import '../../../domain/repositories/recurring_repository.dart';
import '../../widgets/amount_input_field.dart';
import '../../widgets/app_card.dart';
import '../../widgets/app_toast.dart';
import '../../widgets/bottom_action_panel.dart';
import '../../widgets/drag_up_fab.dart';
import '../../widgets/calendar_panel.dart';
import '../../widgets/category_picker_sheet.dart';
import '../../widgets/expense_link_picker.dart';
import '../../widgets/simple_picker_sheet.dart';
import '../../widgets/swipe_down_to_close.dart';
import '../../widgets/tag_picker_sheet.dart';
import '../../widgets/unsaved_changes_guard.dart';

/// The rich transaction entry flow (plan §3): full-screen, amount field on
/// the system numeric keyboard, field rows opening embedded bottom panels,
/// auto-advancing steps (see [_fieldStepOrder]), category drill-down, fixed save
/// bar.
/// Initial values to pre-fill a *new* transaction with — used by the recurring
/// "edit & confirm" flow (feature 3.13), which opens this screen seeded from a
/// pending occurrence so the user can tweak (e.g. the amount of a variable
/// bill) before it becomes a real expense.
class ExpenseSeed {
  const ExpenseSeed({
    required this.type,
    required this.amountCents,
    required this.date,
    this.description,
    this.notes,
    this.categoryId,
    this.paymentMethodId,
    this.eventId,
    this.projectId,
    this.tagIds = const [],
    this.occurrence,
  });

  final String type;
  final int amountCents;
  final DateTime date;
  final String? description;
  final String? notes;
  final String? categoryId;
  final String? paymentMethodId;
  final String? eventId;
  final String? projectId;
  final List<String> tagIds;

  /// The pending occurrence this seed came from. Saving then confirms it with
  /// the edited values in one transaction (see [RecurringRepository.confirm]).
  final RecurringOccurrence? occurrence;
}

class ExpenseEntryScreen extends ConsumerStatefulWidget {
  const ExpenseEntryScreen({super.key, this.expenseId, this.seed, this.onClose});

  /// When set, edits an existing transaction instead of creating a new one.
  final String? expenseId;

  /// When set (and [expenseId] is null), pre-fills a new transaction. See
  /// [ExpenseSeed].
  final ExpenseSeed? seed;

  /// Overlay-mode close hook. When null the screen closes via `Navigator.pop`
  /// (it was pushed as a route); when set — e.g. opened as the interactive
  /// drag-up sheet — closing is delegated so the host can animate it away.
  final void Function(Object? result)? onClose;

  @override
  ConsumerState<ExpenseEntryScreen> createState() => _ExpenseEntryScreenState();
}

// Auto-advance chain on "Next": amount → description → category → payment
// method → tags, then stop. The payment method step is skipped when one is
// already picked (e.g. the preselected favorite); tags only follow on a blank
// new entry without any. The optional fields after the tags are only reached by
// asking for them with the panel's "Next" button.
const _fieldStepOrder = [
  'amount',
  'description',
  'category',
  'paymentMethod',
  'tags',
  'event',
  'project',
  'refundLinks',
  'notes',
];

class _ExpenseEntryScreenState extends ConsumerState<ExpenseEntryScreen> {
  String _type = 'expense';
  int _amountCents = 0;
  DateTime? _date = DateTime.now();
  String? _categoryId;

  /// Category picked under each type, so switching the type by mistake and back
  /// doesn't lose it (category trees differ per type).
  final Map<String, String?> _categoryByType = {};
  String? _paymentMethodId;
  String? _eventId;
  String? _projectId;
  List<String> _tagIds = [];

  /// Refunds only: the expenses this refund is linked to (BL-071).
  List<String> _linkedExpenseIds = [];

  /// Expenses only (editing): the refunds linked to this expense. Read-only
  /// here; links are edited from the refund.
  List<Expense> _linkedRefunds = const [];
  final _descriptionController = TextEditingController();
  final _notesController = TextEditingController();
  final _descriptionFocus = FocusNode();
  final _notesFocus = FocusNode();
  final _amountFocus = FocusNode();

  bool _loadingExisting = false;

  /// Field values as loaded/seeded/initialized; closing with different values
  /// asks before discarding them (null while an existing row is loading).
  List<Object?>? _initialSnapshot;
  bool _confirmingClose = false;

  /// Resolved display labels for the picked category/method/event/project/tags.
  /// Resolved once when a selection changes (not inside `build`) so typing in
  /// the description no longer re-runs the lookup and flickers the tiles (R4).
  _FieldLabels _labels = const _FieldLabels();

  /// Which field currently has its panel open, if any.
  String? _openPanel;
  Widget? _panelContent;
  GlobalKey<TagPickerContentState>? _tagPickerKey;

  /// Locates each field row, to keep the one being filled in view.
  final Map<String, GlobalKey> _rowKeys = {};

  /// Whether event, project and notes have their own rows, instead of the one
  /// that stands for them. Once shown they stay.
  bool _showsMore = false;

  bool get _hasMore => _eventId != null || _projectId != null || _notesController.text.isNotEmpty;

  @override
  void initState() {
    super.initState();
    // Focusing a text field must dismiss any open bottom panel (pickers)
    // so the OS keyboard doesn't stack on top of it.
    _descriptionFocus.addListener(_dismissPanelOnTextFocus);
    _notesFocus.addListener(_dismissPanelOnTextFocus);
    _amountFocus.addListener(_dismissPanelOnTextFocus);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      // The previous entry's "saved" toast would sit on top of the Save button.
      if (mounted) ScaffoldMessenger.of(context).hideCurrentSnackBar();
    });
    if (widget.expenseId != null) {
      _loadExisting(widget.expenseId!);
    } else if (widget.seed != null) {
      _hydrateFromSeed(widget.seed!);
      _initialSnapshot = _snapshot();
    } else {
      _initialSnapshot = _snapshot();
      _preselectFavoritePaymentMethod();
      SheetOpening.whenOpened(context, _openAmountPanel);
    }
  }

  /// A blank new transaction starts with the favorite payment method (BL-024),
  /// if one is marked. Edits and seeded entries keep their own method. The
  /// preselection is folded into the initial snapshot, so on its own it never
  /// counts as an unsaved change.
  Future<void> _preselectFavoritePaymentMethod() async {
    final favoriteId = (await ref.read(profileRepositoryProvider).get()).favoritePaymentMethodId;
    if (favoriteId == null || !mounted || _paymentMethodId != null) return;
    final untouched = !_isDirty;
    setState(() => _paymentMethodId = favoriteId);
    if (untouched) _initialSnapshot = _snapshot();
    _refreshLabels();
  }

  List<Object?> _snapshot() => [
        _type,
        _amountCents,
        _date,
        _categoryId,
        _paymentMethodId,
        _eventId,
        _projectId,
        ([..._tagIds]..sort()).join(','),
        ([..._linkedExpenseIds]..sort()).join(','),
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

  /// Pre-fills a new transaction from a [ExpenseSeed] (recurring confirm flow).
  /// Unlike a blank new entry, the amount field is not auto-focused — the user is
  /// reviewing already-filled values, not starting from scratch.
  void _hydrateFromSeed(ExpenseSeed seed) {
    _type = seed.type;
    _amountCents = seed.amountCents;
    _date = seed.date;
    _categoryId = seed.categoryId;
    _paymentMethodId = seed.paymentMethodId;
    _eventId = seed.eventId;
    _projectId = seed.projectId;
    _tagIds = List.of(seed.tagIds);
    _descriptionController.text = seed.description ?? '';
    _notesController.text = seed.notes ?? '';
    _showsMore = _hasMore;
    _refreshLabels();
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

  Future<void> _loadExisting(String id) async {
    setState(() => _loadingExisting = true);
    final repo = ref.read(expenseRepositoryProvider);
    final expense = await repo.byId(id);
    if (!mounted) return;
    if (expense == null) {
      setState(() => _loadingExisting = false);
      final t = ref.read(translationsProvider).asData?.value;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(t?.t('expenses.not_found') ?? 'Transaction not found.')),
      );
      Navigator.of(context).pop();
      return;
    }
    final tagIds = await repo.tagIdsOf(id);
    final linkedExpenseIds = expense.type == 'refund' ? await repo.linkedExpenseIdsOf(id) : <String>[];
    final linkedRefunds = expense.type == 'expense' ? await repo.refundsLinkedTo(id) : const <Expense>[];
    if (!mounted) return;
    setState(() {
      _type = expense.type;
      _amountCents = expense.amount;
      _date = expense.date;
      _categoryId = expense.categoryId;
      _paymentMethodId = expense.paymentMethodId;
      _eventId = expense.eventId;
      _projectId = expense.projectId;
      _tagIds = tagIds;
      _linkedExpenseIds = linkedExpenseIds;
      _linkedRefunds = linkedRefunds;
      _descriptionController.text = expense.description ?? '';
      _notesController.text = expense.notes ?? '';
      _showsMore = _hasMore;
      _loadingExisting = false;
      _initialSnapshot = _snapshot();
    });
    _refreshLabels();
  }

  /// Recomputes [_labels] off [build]. Call after any dimension selection
  /// changes (category/method/event/project/tags) or after loading an existing row.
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

  /// Scrolls the row of the open panel into view, above the panel.
  void _revealActiveRow() {
    final rowContext = _rowKeys[_openPanel]?.currentContext;
    if (!mounted || rowContext == null) return;
    for (final policy in const [
      ScrollPositionAlignmentPolicy.keepVisibleAtEnd,
      ScrollPositionAlignmentPolicy.keepVisibleAtStart,
    ]) {
      Scrollable.ensureVisible(rowContext,
          duration: AppDimens.animFast, curve: AppDimens.animCurve, alignmentPolicy: policy);
    }
  }

  /// Opening a bottom panel must drop any text-field focus so the OS keyboard
  /// hides (otherwise it stacks on top of the panel).
  void _dismissKeyboard() => FocusManager.instance.primaryFocus?.unfocus();

  void _openAmountPanel() {
    // Focus the amount field (system keyboard); its focus listener closes
    // any open bottom panel.
    _amountFocus.requestFocus();
  }

  void _openDatePanel() {
    _dismissKeyboard();
    setState(() {
      _openPanel = 'date';
      _panelContent = CalendarPanel(
        initial: _date ?? DateTime.now(),
        onSelected: (picked) {
          ref.read(hapticsProvider).selection();
          // CalendarPanel picks a day (00:00). Keep the transaction's original
          // time of day so changing only the day doesn't move it to the end of
          // that day's list and scramble the intraday order.
          final time = _date ?? DateTime.now();
          setState(() => _date = DateTime(picked.year, picked.month, picked.day, time.hour, time.minute,
              time.second, time.millisecond, time.microsecond));
          _closePanel();
        },
      );
    });
  }

  /// Opens the step that follows [afterStep], or just closes the panel when
  /// there is none left. [requested] is a press on the "Next" button: it also
  /// leads to steps that are optional or already filled.
  Future<void> _openNextStep(String afterStep, {bool requested = false}) async {
    final afterIndex = _fieldStepOrder.indexOf(afterStep);
    if (afterIndex != -1) {
      for (final step in _fieldStepOrder.skip(afterIndex + 1)) {
        if (!await _shouldVisit(step, afterStep: afterStep, requested: requested)) continue;
        if (!mounted) return;
        if (step == 'description' || step == 'notes') {
          if (step == 'notes') _showsMore = true;
          _closePanel();
          (step == 'notes' ? _notesFocus : _descriptionFocus).requestFocus();
        } else {
          await _openStep(step);
        }
        return;
      }
    }
    if (mounted) _closePanel();
  }

  Future<bool> _shouldVisit(String step, {required String afterStep, required bool requested}) async {
    final cache = ref.read(referenceDataCacheProvider);
    // Changing a field of an existing or seeded entry must not drag the user
    // into the optional ones.
    final isBlankEntry = widget.expenseId == null && widget.seed == null;
    return switch (step) {
      'category' => (await cache.categories()).isNotEmpty,
      'paymentMethod' => _paymentMethodId == null && (await cache.paymentMethods()).isNotEmpty,
      'tags' => isBlankEntry && _tagIds.isEmpty && (await cache.tags()).isNotEmpty,
      'event' => requested && (await cache.events()).isNotEmpty,
      'project' => (requested || (afterStep == 'event' && isBlankEntry && _projectId == null)) &&
          (await cache.projects()).isNotEmpty,
      'refundLinks' => requested && _canLinkExpenses && (await _refundLinkCandidates()).isNotEmpty,
      'notes' => requested,
      _ => true,
    };
  }

  /// Points to the Manage section ([section] of `settings_nav`) that creates
  /// what the picker would list.
  String _emptyPickerMessage(Translations translations, String section) => translations
      .t('expenses.picker_empty')
      .replaceAll('{{path}}', '${translations.t('nav.settings')} › ${translations.t('settings_nav.$section')}');

  Future<void> _openStep(String step) async {
    await _showStepPanel(step);
    // Already open from the previous step: it won't report opening again.
    WidgetsBinding.instance.addPostFrameCallback((_) => _revealActiveRow());
  }

  Future<void> _showStepPanel(String step) async {
    final translations = await ref.read(translationsProvider.future);
    if (!mounted) return;
    _dismissKeyboard();
    switch (step) {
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
              _openNextStep('category');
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
            isSelected: (m) => m.id == _paymentMethodId,
            emptyMessage: _emptyPickerMessage(translations, 'payment_methods'),
            onSelected: (selected) {
              ref.read(hapticsProvider).selection();
              setState(() => _paymentMethodId = selected.id);
              _refreshLabels();
              _openNextStep('paymentMethod');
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
            emptyMessage: _emptyPickerMessage(translations, 'tags'),
            onChanged: (selected) {
              ref.read(hapticsProvider).selection();
              setState(() => _tagIds = selected);
              _refreshLabels();
            },
            onDone: (_) => _openNextStep('tags', requested: true),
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
            isSelected: (e) => e.id == _eventId,
            emptyMessage: _emptyPickerMessage(translations, 'events'),
            clearLabel: translations.t('expenses.none'),
            onCleared: _eventId == null
                ? null
                : () {
                    ref.read(hapticsProvider).selection();
                    setState(() => _eventId = null);
                    _refreshLabels();
                    _closePanel();
                  },
            onSelected: (selected) {
              ref.read(hapticsProvider).selection();
              setState(() => _eventId = selected.id);
              _refreshLabels();
              _openNextStep('event');
            },
          );
        });
      case 'refundLinks':
        final candidates = await _refundLinkCandidates();
        if (!mounted) return;
        setState(() {
          _openPanel = 'refundLinks';
          _panelContent = ExpenseLinkPickerContent(
            candidates: candidates,
            categoryLabels: ref.read(categoryLabelsProvider),
            initialSelectedIds: _linkedExpenseIds,
            translations: translations,
            onChanged: (selected) {
              ref.read(hapticsProvider).selection();
              setState(() => _linkedExpenseIds = selected);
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
            isSelected: (p) => p.id == _projectId,
            emptyMessage: _emptyPickerMessage(translations, 'projects'),
            clearLabel: translations.t('expenses.none'),
            onCleared: _projectId == null
                ? null
                : () {
                    ref.read(hapticsProvider).selection();
                    setState(() => _projectId = null);
                    _refreshLabels();
                    _closePanel();
                  },
            onSelected: (selected) {
              ref.read(hapticsProvider).selection();
              setState(() => _projectId = selected.id);
              _refreshLabels();
              _openNextStep('project');
            },
          );
        });
    }
  }

  /// Recurring confirmations can't carry links (BL-071).
  bool get _canLinkExpenses => _type == 'refund' && widget.seed?.occurrence == null;

  /// The expenses of the refund's month, plus any already-linked expense from
  /// another month (its date changed) so the user can uncheck it.
  Future<List<Expense>> _refundLinkCandidates() async {
    final repo = ref.read(expenseRepositoryProvider);
    final candidates = await repo.refundLinkCandidates(_date ?? DateTime.now());
    final listed = {for (final e in candidates) e.id};
    for (final id in _linkedExpenseIds.where((id) => !listed.contains(id))) {
      final expense = await repo.byId(id);
      if (expense != null) candidates.add(expense);
    }
    return candidates;
  }

  /// Required fields still empty, in filling order. The description is
  /// optional: without one, lists show the category as the title.
  List<String> get _missingFields => [
        if (_amountCents <= 0) 'amount',
        if (_categoryId == null) 'category',
        if (_paymentMethodId == null) 'paymentMethod',
      ];

  /// Set once a save was attempted with fields missing: they are listed above
  /// the button until filled.
  bool _showMissing = false;

  void _goToField(String field) {
    switch (field) {
      case 'amount':
        _openAmountPanel();
      default:
        _openStep(field);
    }
  }

  bool _saving = false;

  Future<void> _save() async {
    if (_saving) return;
    final missing = _missingFields;
    if (missing.isNotEmpty) {
      ref.read(hapticsProvider).medium();
      setState(() => _showMissing = true);
      _goToField(missing.first);
      return;
    }
    setState(() => _saving = true);
    try {
      await _doSave();
    } on RefundLinkException catch (e) {
      if (mounted) {
        final t = ref.read(translationsProvider).asData?.value;
        final key = switch (e.violation) {
          RefundLinkViolation.monthMismatch => 'expenses.refund_link_month_mismatch',
          RefundLinkViolation.expenseHasRefunds => 'expenses.refund_link_type_locked',
          RefundLinkViolation.notAnExpense => 'expenses.refund_link_invalid',
        };
        showAppToast(context, t?.t(key) ?? 'Could not save.', variant: ToastVariant.warning);
      }
    } catch (e, st) {
      developer.log('save failed', name: 'ExpenseEntryScreen', error: e, stackTrace: st);
      if (mounted) {
        final t = ref.read(translationsProvider).asData?.value;
        showAppToast(context, t?.t('common.error_save') ?? 'Could not save.', variant: ToastVariant.error);
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _doSave() async {
    final profile = await ref.read(profileRepositoryProvider).get();
    final repo = ref.read(expenseRepositoryProvider);
    final occurrence = widget.seed?.occurrence;
    if (widget.expenseId == null && occurrence != null) {
      final expenseId = await ref.read(recurringRepositoryProvider).confirm(
            occurrence,
            edits: OccurrenceEdits(
              amountCents: _amountCents,
              type: _type,
              date: _date!,
              description:
                  _descriptionController.text.trim().isEmpty ? null : _descriptionController.text.trim(),
              notes: _notesController.text.trim().isEmpty ? null : _notesController.text.trim(),
              categoryId: _categoryId,
              paymentMethodId: _paymentMethodId,
              eventId: _eventId,
              projectId: _projectId,
              tagIds: _tagIds,
            ),
          );
      if (!mounted) return;
      // Null: the occurrence was already confirmed/skipped elsewhere, so
      // nothing was saved here.
      if (expenseId != null) _announceSaved();
      _close(expenseId != null);
      return;
    }
    if (widget.expenseId == null) {
      await repo.create(
        amountCents: _amountCents,
        currency: profile.currency,
        type: _type,
        date: _date!,
        description: _descriptionController.text.trim().isEmpty ? null : _descriptionController.text.trim(),
        notes: _notesController.text.trim().isEmpty ? null : _notesController.text.trim(),
        categoryId: _categoryId,
        paymentMethodId: _paymentMethodId,
        eventId: _eventId,
        projectId: _projectId,
        tagIds: _tagIds,
        linkedExpenseIds: _linkedExpenseIds,
      );
    } else {
      await repo.update(
        widget.expenseId!,
        amountCents: _amountCents,
        type: _type,
        date: _date!,
        description: _descriptionController.text.trim().isEmpty ? null : _descriptionController.text.trim(),
        notes: _notesController.text.trim().isEmpty ? null : _notesController.text.trim(),
        categoryId: _categoryId,
        paymentMethodId: _paymentMethodId,
        eventId: _eventId,
        projectId: _projectId,
        tagIds: _tagIds,
        linkedExpenseIds: _type == 'refund' ? _linkedExpenseIds : null,
      );
    }
    if (!mounted) return;
    _announceSaved();
    _close(true);
  }

  /// The new row may be out of sight (another month, further down the list), so
  /// saving says so. The toast outlives this screen.
  void _announceSaved() {
    ref.read(hapticsProvider).light();
    final t = ref.read(translationsProvider).asData?.value;
    final currency = ref.read(profileStreamProvider).asData?.value.currency ?? 'EUR';
    final message = (t?.t('expenses.saved_summary') ?? 'Saved: {{amount}} · {{category}}')
        .replaceAll('{{amount}}', formatMoney(_amountCents, currency))
        .replaceAll('{{category}}', _labels.categoryName ?? '');
    showAppToast(context, message, variant: ToastVariant.success);
  }

  /// Close the screen, routing through [ExpenseEntryScreen.onClose] when hosted
  /// as an overlay sheet, else popping the route.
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
    final translationsAsync = ref.watch(translationsProvider);
    final translations = translationsAsync.asData?.value;
    final profileAsync = ref.watch(profileStreamProvider);
    final currency = profileAsync.asData?.value.currency ?? 'EUR';
    final colors = context.appColors;
    final semantic = context.semanticColors;

    if (_loadingExisting) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }

    return UnsavedChangesGuard(
      overlayMode: widget.onClose != null,
      onRequestClose: _requestClose,
      child: Scaffold(
        appBar: AppBar(
          leading: IconButton(
            icon: const Icon(LucideIcons.chevronDown300),
            onPressed: _requestClose,
          ),
          actions: [
            TextButton(
              onPressed: _openDatePanel,
              child: Text(
                _dateLabel(translations),
                style: Theme.of(context).textTheme.labelLarge,
              ),
            ),
            const SizedBox(width: AppSpacing.sm),
          ],
        ),
        body: Column(
          children: [
            Expanded(child: _buildFieldsView(translations, colors, currency)),
            _missingHint(translations, semantic),
            Padding(
              padding: const EdgeInsets.fromLTRB(AppSpacing.md, AppSpacing.sm, AppSpacing.md, AppSpacing.md),
              child: Row(
                children: [
                  Expanded(child: _saveButton(translations)),
                  AnimatedSize(
                    duration: AppDimens.animFast,
                    curve: AppDimens.animCurve,
                    alignment: Alignment.centerLeft,
                    child: _stepsWithNextButton.contains(_openPanel)
                        ? Padding(
                            padding: const EdgeInsets.only(left: AppSpacing.sm),
                            child: _nextButton(translations, colors),
                          )
                        : const SizedBox(height: AppDimens.buttonHeight),
                  ),
                ],
              ),
            ),
            BottomActionPanel(
              isOpen: _openPanel != null,
              maxHeight: switch (_openPanel) {
                    'date' => 380,
                    _ => 340,
                  } +
                  // Not `padding`: that one changes while the keyboard moves.
                  MediaQuery.viewPaddingOf(context).bottom,
              onOpened: _revealActiveRow,
              child: _panelContent,
            ),
            // The open panel covers the system bar's inset by itself.
            AnimatedContainer(
              duration: AppDimens.animNormal,
              curve: AppDimens.animCurve,
              height: _openPanel == null ? MediaQuery.paddingOf(context).bottom : 0,
            ),
          ],
        ),
      ),
    );
  }

  /// Always enabled: pressing it with required fields empty lists them and
  /// opens the first one.
  Widget _saveButton(Translations? translations) => FilledButton(
        onPressed: _saving ? null : _save,
        child: Text(translations?.t('common.save') ?? 'Save'),
      );

  /// Steps that picking an item doesn't always lead out of: the multi-select
  /// ones, and the optional ones that can be passed over.
  static const _stepsWithNextButton = {'tags', 'event', 'project', 'refundLinks'};

  /// Opens the next field. Secondary: "Save" stays the main action.
  Widget _nextButton(Translations? translations, AppColors colors) => OutlinedButton(
        style: OutlinedButton.styleFrom(
          foregroundColor: colors.text,
          minimumSize: const Size(AppSpacing.xxl * 2, AppDimens.buttonHeight),
          side: BorderSide(color: colors.border),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppDimens.radiusButton)),
          textStyle: Theme.of(context).textTheme.titleMedium,
        ),
        onPressed: () {
          final step = _openPanel;
          if (step != null) _openNextStep(step, requested: true);
        },
        child: Text(translations?.t('common.next') ?? 'Next'),
      );

  Widget _missingHint(Translations? translations, AppSemanticColors semantic) {
    final missing = _missingFields;
    if (!_showMissing || missing.isEmpty) return const SizedBox.shrink();
    final names = missing.map((field) => _requiredFieldLabel(translations, field)).join(', ');
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md, vertical: AppSpacing.sm),
      child: Semantics(
        liveRegion: true,
        child: Text(
          (translations?.t('expenses.missing_fields') ?? 'Missing: {{fields}}').replaceAll('{{fields}}', names),
          textAlign: TextAlign.center,
          style: Theme.of(context).textTheme.bodySmall?.copyWith(color: semantic.expense),
        ),
      ),
    );
  }

  String _requiredFieldLabel(Translations? translations, String field) => switch (field) {
        'amount' => translations?.t('expenses.amount') ?? 'Amount',
        'category' => translations?.t('expenses.category') ?? 'Category',
        _ => translations?.t('expenses.payment_method') ?? 'Payment method',
      };

  Widget _buildFieldsView(
    Translations? translations,
    AppColors colors,
    String currency,
  ) {
    final labels = _labels;
    return SwipeDownToClose(
          onClose: _requestClose,
          child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(AppSpacing.md, AppSpacing.sm, AppSpacing.md, AppSpacing.md),
          children: [
            _buildTypeSelector(translations, colors),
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
                  onSubmitted: () => _openNextStep('amount'),
                ),
              ),
            ),
            const SizedBox(height: AppSpacing.lg),
            _descriptionRow(translations, colors),
            _rowDivider(colors),
            _fieldTile('category', translations?.t('expenses.category') ?? 'Category', labels.category),
            _rowDivider(colors),
            _fieldTile('paymentMethod', translations?.t('expenses.payment_method') ?? 'Payment method', labels.paymentMethod),
            _rowDivider(colors),
            _fieldTile('tags', translations?.t('expenses.tags') ?? 'Tags', labels.tags),
            if (_canLinkExpenses) ...[
              _rowDivider(colors),
              _fieldTile(
                'refundLinks',
                translations?.t('expenses.linked_expenses') ?? 'Linked expenses',
                _linkedExpenseIds.isEmpty ? null : '${_linkedExpenseIds.length}',
              ),
            ],
            _rowDivider(colors),
            if (!_showsMore)
              _row(
                onTap: () => setState(() => _showsMore = true),
                children: [
                  Expanded(
                    child: Text(
                      translations?.t('expenses.more_fields') ?? 'Event, project and notes',
                      style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: colors.textMuted),
                    ),
                  ),
                  Icon(LucideIcons.chevronDown300, size: 16, color: colors.textMuted),
                ],
              )
            else ...[
              _fieldTile('event', translations?.t('expenses.event') ?? 'Event', labels.event),
              _rowDivider(colors),
              _fieldTile('project', translations?.t('expenses.project') ?? 'Project', labels.project),
              const SizedBox(height: AppSpacing.md),
              TextField(
                controller: _notesController,
                focusNode: _notesFocus,
                maxLength: 1000,
                maxLines: 3,
                decoration: InputDecoration(
                  labelText: translations?.t('expenses.notes') ?? 'Notes',
                  // Floating, it would straddle the borderless field's edge.
                  floatingLabelBehavior: FloatingLabelBehavior.never,
                  alignLabelWithHint: true,
                  counterText: '',
                ),
              ),
            ],
            if (_type == 'expense' && _linkedRefunds.isNotEmpty) ...[
              const SizedBox(height: AppSpacing.md),
              _buildLinkedRefunds(translations, colors, currency),
            ],
          ],
          ),
        );
  }

  /// Read-only summary of the refunds linked to this expense (BL-071): the
  /// refunded total and one row per refund. Links are edited from the refund.
  Widget _buildLinkedRefunds(Translations? translations, AppColors colors, String currency) {
    final categoryLabels = ref.watch(categoryLabelsProvider);
    final total = _linkedRefunds.fold<int>(0, (sum, r) => sum + r.amount);
    return AppCard(
      clip: true,
      padding: EdgeInsets.zero,
      child: Column(
        children: [
          ListTile(
            dense: true,
            title: Text(
              (translations?.t('expenses.refunded_summary') ?? 'Refunded: {{amount}} ({{count}})')
                  .replaceAll('{{amount}}', formatMoney(total, currency))
                  .replaceAll('{{count}}', '${_linkedRefunds.length}'),
              style: Theme.of(context).textTheme.titleSmall,
            ),
          ),
          for (final refund in _linkedRefunds) ...[
            Divider(height: 1, color: colors.divider),
            ListTile(
              dense: true,
              visualDensity: const VisualDensity(vertical: -2),
              title: Text(transactionTitle(refund, categoryLabels, translations)),
              subtitle: Text(formatDate(refund.date)),
              trailing: Text(formatMoney(refund.amount, refund.currency)),
            ),
          ],
        ],
      ),
    );
  }

  Widget _rowDivider(AppColors colors) =>
      Divider(height: 1, indent: AppSpacing.sm, endIndent: AppSpacing.sm, color: colors.divider);

  /// One line of the form. [active] tints it: its panel is open.
  Widget _row({Key? key, VoidCallback? onTap, bool active = false, required List<Widget> children}) {
    final radius = BorderRadius.circular(AppDimens.radiusCard);
    return InkWell(
      key: key,
      onTap: onTap,
      borderRadius: radius,
      child: AnimatedContainer(
        duration: AppDimens.animFast,
        curve: AppDimens.animCurve,
        decoration: BoxDecoration(color: context.appColors.mutedFill(active ? 0.8 : 0), borderRadius: radius),
        constraints: const BoxConstraints(minHeight: 56),
        padding: const EdgeInsets.all(AppSpacing.sm),
        child: Row(children: children),
      ),
    );
  }

  /// Typed in place, unlike the rows that open a panel.
  Widget _descriptionRow(Translations? translations, AppColors colors) {
    final textTheme = Theme.of(context).textTheme;
    return _row(
      onTap: _descriptionFocus.requestFocus,
      children: [
        // The field carries the name for screen readers.
        ExcludeSemantics(
          child: Text(
            translations?.t('common.description') ?? 'Description',
            style: textTheme.bodyMedium?.copyWith(color: colors.textMuted),
          ),
        ),
        const SizedBox(width: AppSpacing.md),
        Expanded(
          child: Semantics(
            label: translations?.t('common.description') ?? 'Description',
            child: TextField(
              key: const Key('description-field'),
              controller: _descriptionController,
              focusNode: _descriptionFocus,
              maxLength: 300,
              textAlign: TextAlign.end,
              textInputAction: TextInputAction.next,
              onSubmitted: (_) => _openNextStep('description'),
              style: textTheme.labelLarge,
              decoration: InputDecoration(
                isDense: true,
                filled: false,
                border: InputBorder.none,
                enabledBorder: InputBorder.none,
                focusedBorder: InputBorder.none,
                contentPadding: EdgeInsets.zero,
                hintText: translations?.t('common.optional') ?? 'Optional',
                hintStyle: textTheme.bodyMedium?.copyWith(color: colors.textMuted),
                counterText: '',
              ),
            ),
          ),
        ),
      ],
    );
  }

  /// Tappable field row: quiet label left, picked value right. The label stays
  /// once there is a value, so the row still says what it holds.
  Widget _fieldTile(String step, String label, String? value) {
    final colors = context.appColors;
    final textTheme = Theme.of(context).textTheme;
    return _row(
      key: _rowKeys.putIfAbsent(step, GlobalKey.new),
      onTap: () => _openStep(step),
      active: _openPanel == step,
      children: [
        Text(label, style: textTheme.bodyMedium?.copyWith(color: colors.textMuted)),
        const SizedBox(width: AppSpacing.md),
        Expanded(
          child: Text(
            value ?? '',
            textAlign: TextAlign.end,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: textTheme.labelLarge,
          ),
        ),
        const SizedBox(width: AppSpacing.sm),
        Icon(LucideIcons.chevronRight300, size: 16, color: colors.textMuted),
      ],
    );
  }

  /// "Today, 25 Dec"; the weekday instead on other days, and the year when it
  /// isn't the current one.
  String _dateLabel(Translations? translations) {
    final date = _date;
    if (date == null) return translations?.t('expenses.select') ?? 'Select';
    final now = DateTime.now();
    final daysAgo = DateTime.utc(now.year, now.month, now.day)
        .difference(DateTime.utc(date.year, date.month, date.day))
        .inDays;
    final day = cachedDateFormat(date.year == now.year ? DateFormat.ABBR_MONTH_DAY : DateFormat.YEAR_ABBR_MONTH_DAY)
        .format(date);
    final name = switch (daysAgo) {
      0 => translations?.t('dashboard.today') ?? 'Today',
      1 => translations?.t('dashboard.yesterday') ?? 'Yesterday',
      _ => toBeginningOfSentenceCase(cachedDateFormat(DateFormat.ABBR_WEEKDAY).format(date)),
    };
    return '$name, $day';
  }

  /// The transaction types as plain text tabs: the selected one in ink, the
  /// rest muted.
  Widget _buildTypeSelector(Translations? translations, AppColors colors) {
    final entries = [
      ('expense', translations?.t('expenses.type_expense') ?? 'Expense'),
      ('income', translations?.t('expenses.type_income') ?? 'Income'),
      ('refund', translations?.t('expenses.type_refund') ?? 'Refund'),
      ('ahorro', translations?.t('expenses.type_ahorro') ?? 'Savings'),
    ];
    return Wrap(
      children: [
        for (final (type, label) in entries)
          Semantics(
            button: true,
            selected: _type == type,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => _selectType(type),
              // The padding makes the short text a finger-sized target.
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: AppSpacing.sm, vertical: AppSpacing.smMd),
                child: AnimatedDefaultTextStyle(
                  duration: AppDimens.animFast,
                  curve: AppDimens.animCurve,
                  // Always bold so selecting an entry doesn't shift the layout.
                  style: Theme.of(context).textTheme.labelLarge!.copyWith(
                        fontWeight: FontWeight.w700,
                        color: _type == type ? colors.text : colors.textMuted,
                      ),
                  child: Text(label),
                ),
              ),
            ),
          ),
      ],
    );
  }

  void _selectType(String newType) {
    if (newType == _type) return;
    setState(() {
      // Category trees differ per type, so the selection can't carry over; the
      // one made under each type is kept in case the user comes back to it.
      _categoryByType[_type] = _categoryId;
      _type = newType;
      _categoryId = _categoryByType[newType];
      // Only refunds carry links to expenses (BL-071).
      if (newType != 'refund') _linkedExpenseIds = [];
    });
    // An open picker still lists what belonged to the previous type.
    if (_openPanel == 'category') {
      _openStep('category');
    } else if (_openPanel == 'refundLinks') {
      _closePanel();
    }
    _refreshLabels();
  }

  Future<_FieldLabels> _resolveLabels() async {
    final translations = await ref.read(translationsProvider.future);
    final cache = ref.read(referenceDataCacheProvider);

    String? categoryLabel;
    String? categoryName;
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
        categoryName = displayNameFor(translations, name: chain.last.name, isDefault: chain.last.isDefault);
        categoryLabel = chain.map((c) => displayNameFor(translations, name: c.name, isDefault: c.isDefault)).join(' > ');
      }
    }

    String? paymentMethodLabel;
    if (_paymentMethodId != null) {
      final methods = await cache.paymentMethods();
      final match = methods.where((m) => m.id == _paymentMethodId);
      if (match.isNotEmpty) {
        paymentMethodLabel = displayNameFor(translations, name: match.first.name, isDefault: match.first.isDefault);
      }
    }

    String? eventLabel;
    if (_eventId != null) {
      final events = await cache.events();
      final match = events.where((e) => e.id == _eventId);
      if (match.isNotEmpty) eventLabel = match.first.name;
    }

    String? projectLabel;
    if (_projectId != null) {
      final projects = await cache.projects();
      final match = projects.where((p) => p.id == _projectId);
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
      categoryName: categoryName,
      paymentMethod: paymentMethodLabel,
      event: eventLabel,
      project: projectLabel,
      tags: tagsLabel,
    );
  }
}

class _FieldLabels {
  const _FieldLabels({this.category, this.categoryName, this.paymentMethod, this.event, this.project, this.tags});

  /// Full path ("Food > Groceries").
  final String? category;

  /// The picked category alone ("Groceries").
  final String? categoryName;
  final String? paymentMethod;
  final String? event;
  final String? project;
  final String? tags;
}
