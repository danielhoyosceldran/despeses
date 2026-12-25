import 'dart:developer' as developer;

import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/format/date.dart';
import '../../../core/format/money.dart';
import '../../../core/navigation/bottom_up_route.dart';
import '../../../core/providers/app_providers.dart';
import '../../../core/theme/app_theme.dart';
import '../../../data/database.dart';
import '../../../domain/repositories/recurring_repository.dart';
import '../../widgets/app_switch.dart';
import '../../widgets/app_toast.dart';
import '../../widgets/app_top_bar.dart';
import '../../widgets/confirm_dialog.dart';
import '../../widgets/drag_up_fab.dart';
import '../../widgets/canut_art.dart';
import '../../widgets/empty_state.dart';
import '../expense_entry/expense_entry_screen.dart';
import 'recurring_entry_screen.dart';

/// Recurring transactions (feature 3.13). Two stacked sections:
/// - **Pending** — occurrences the materializer produced, awaiting the user's
///   confirm/edit/skip (the "confirm" model chosen for this feature).
/// - **Templates** — the recurring definitions themselves; tap to edit, toggle
///   the switch to pause/resume, long-press to select for deletion.
class RecurringScreen extends ConsumerStatefulWidget {
  const RecurringScreen({super.key});

  @override
  ConsumerState<RecurringScreen> createState() => _RecurringScreenState();
}

class _RecurringScreenState extends ConsumerState<RecurringScreen> {
  List<Recurring> _templates = [];
  bool _loading = true;
  final Set<String> _selectedIds = {};
  // Occurrences with an action in flight, plus a flag for "confirm all": their
  // buttons stay disabled until it finishes so a double tap can't re-fire it.
  final Set<String> _busyOccIds = {};
  bool _confirmingAll = false;

  bool _isOccBusy(String id) => _confirmingAll || _busyOccIds.contains(id);

  /// Runs [action] for [occ] with its buttons disabled; ignores re-entry.
  Future<void> _guardOcc(RecurringOccurrence occ, Future<void> Function() action) async {
    if (_isOccBusy(occ.id)) return;
    setState(() => _busyOccIds.add(occ.id));
    try {
      await action();
    } finally {
      if (mounted) setState(() => _busyOccIds.remove(occ.id));
    }
  }

  bool get _selectionMode => _selectedIds.isNotEmpty;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    // Only flash the spinner on the initial load; refreshes after a toggle,
    // delete, or entry save keep the current list on screen to avoid a flicker.
    if (_templates.isEmpty) setState(() => _loading = true);
    final templates = await ref.read(recurringRepositoryProvider).listTemplates();
    if (!mounted) return;
    setState(() {
      _templates = templates;
      _loading = false;
    });
  }

  void _toggleSelection(Recurring r) {
    setState(() {
      if (_selectedIds.contains(r.id)) {
        _selectedIds.remove(r.id);
      } else {
        _selectedIds.add(r.id);
      }
    });
  }

  Future<void> _openEntry({Recurring? recurring}) async {
    final saved = await Navigator.of(context, rootNavigator: true).push<bool>(
      bottomUpRoute(RecurringEntryScreen(recurring: recurring)),
    );
    if (saved == true) _load();
  }

  Future<void> _deleteSelected(String Function(String) tr) async {
    final count = _selectedIds.length;
    final confirmed = await showConfirmDialog(
      context,
      title: tr('recurring.delete_title'),
      message: tr('recurring.delete_message').replaceAll('{{count}}', '$count'),
      confirmLabel: tr('common.delete'),
      cancelLabel: tr('common.cancel'),
      destructive: true,
    );
    if (!confirmed) return;
    final repo = ref.read(recurringRepositoryProvider);
    for (final id in _selectedIds) {
      await repo.delete(id);
    }
    setState(() => _selectedIds.clear());
    _load();
  }

  Future<void> _confirmOccurrence(RecurringOccurrence occ, String Function(String) tr) =>
      _guardOcc(occ, () async {
        final expenseId = await ref.read(recurringRepositoryProvider).confirm(occ);
        if (expenseId != null && mounted) showAppToast(context, tr('recurring.confirmed'), variant: ToastVariant.success);
      });

  Future<void> _editOccurrence(RecurringOccurrence occ) => _guardOcc(occ, () => _doEditOccurrence(occ));

  Future<void> _doEditOccurrence(RecurringOccurrence occ) async {
    final repo = ref.read(recurringRepositoryProvider);
    final tagIds = await repo.tagIdsOf(occ.recurringId);
    if (!mounted) return;
    await Navigator.of(context, rootNavigator: true).push<bool>(
      bottomUpRoute(ExpenseEntryScreen(
        seed: ExpenseSeed(
          type: occ.type,
          amountCents: occ.amount,
          date: occ.dueDate,
          description: occ.description,
          notes: occ.notes,
          categoryId: occ.categoryId,
          paymentMethodId: occ.paymentMethodId,
          eventId: occ.eventId,
          projectId: occ.projectId,
          tagIds: tagIds,
          occurrence: occ,
        ),
      )),
    );
    // Saving confirms the occurrence atomically (seed.occurrence), so there is
    // nothing left to clear here.
  }

  Future<void> _skipOccurrence(RecurringOccurrence occ, String Function(String) tr) =>
      _guardOcc(occ, () async {
        await ref.read(recurringRepositoryProvider).skip(occ.id);
        if (mounted) showAppToast(context, tr('recurring.skipped'));
      });

  Future<void> _confirmAll(List<RecurringOccurrence> pending, String Function(String) tr) async {
    if (_confirmingAll) return;
    setState(() => _confirmingAll = true);
    try {
      // Leave out ones a single confirm/edit/skip is already handling.
      final batch = pending.where((o) => !_busyOccIds.contains(o.id)).toList();
      // All-or-nothing: one failure rolls the whole batch back.
      final created = await ref.read(recurringRepositoryProvider).confirmAll(batch);
      if (created > 0 && mounted) showAppToast(context, tr('recurring.confirmed'), variant: ToastVariant.success);
    } catch (e, st) {
      developer.log('confirmAll failed', name: 'RecurringScreen', error: e, stackTrace: st);
      if (mounted) showAppToast(context, tr('recurring.confirm_all_failed'), variant: ToastVariant.error);
    } finally {
      if (mounted) setState(() => _confirmingAll = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = ref.watch(translationsProvider).asData?.value;
    String tr(String k) => t?.t(k) ?? k;
    final pending = ref.watch(pendingRecurringProvider).asData?.value ?? const [];

    return Scaffold(
      floatingActionButton: DragUpFab(
        label: tr('common.add'),
        pageBuilder: (_, close) => RecurringEntryScreen(onClose: close),
        onResult: (saved) {
          if (saved == true) _load();
        },
        child: const Icon(LucideIcons.plus300),
      ),
      body: Column(
        children: [
          AppTopBar(
            title: tr('recurring.title'),
            onBack: () => Navigator.of(context).maybePop(),
            showSettings: false,
            selectionCount: _selectedIds.length,
            onClearSelection: () => setState(() => _selectedIds.clear()),
            onDeleteSelection: () => _deleteSelected(tr),
          ),
          Expanded(
            child: _loading
                ? const Center(child: CircularProgressIndicator())
                : ListView(
                    padding: const EdgeInsets.fromLTRB(
                        AppSpacing.md, AppSpacing.sm, AppSpacing.md, AppSpacing.fabClearance),
                    children: [
                      if (pending.isNotEmpty) ...[
                        Row(
                          children: [
                            Expanded(child: _SectionTitle(tr('recurring.pending'))),
                            if (pending.length > 1)
                              TextButton(
                                onPressed: _confirmingAll ? null : () => _confirmAll(pending, tr),
                                child: Text(tr('recurring.confirm_all')),
                              ),
                          ],
                        ),
                        for (final occ in pending)
                          _PendingRow(
                            occ: occ,
                            skipLabel: tr('recurring.skip'),
                            editLabel: tr('common.edit'),
                            confirmLabel: tr('recurring.confirm'),
                            busy: _isOccBusy(occ.id),
                            onConfirm: () => _confirmOccurrence(occ, tr),
                            onEdit: () => _editOccurrence(occ),
                            onSkip: () => _skipOccurrence(occ, tr),
                          ),
                        const SizedBox(height: AppSpacing.lg),
                      ],
                      _SectionTitle(tr('recurring.templates')),
                      if (_templates.isEmpty)
                        Padding(
                          padding: const EdgeInsets.only(top: AppSpacing.xl),
                          child: EmptyState(tr('recurring.empty'), scene: CanutScene.empty),
                        )
                      else
                        for (final r in _templates)
                          _TemplateRow(
                            key: ValueKey(r.id),
                            recurring: r,
                            selected: _selectedIds.contains(r.id),
                            selectionMode: _selectionMode,
                            frequencyLabel: tr('recurring.freq_${r.frequency}'),
                            nextLabel: tr('recurring.next'),
                            pausedLabel: tr('recurring.paused'),
                            finishedLabel: tr('recurring.finished'),
                            reactivateLabel: tr('recurring.reactivate'),
                            onReactivate: () => _openEntry(recurring: r),
                            onTap: () => _selectionMode
                                ? _toggleSelection(r)
                                : _openEntry(recurring: r),
                            onLongPress: () => _toggleSelection(r),
                            onToggleActive: (v) async {
                              // Reflect the toggle immediately so the switch
                              // animates on tap instead of waiting for the DB
                              // write + reload round-trip.
                              setState(() {
                                final i = _templates.indexWhere((t) => t.id == r.id);
                                if (i != -1) _templates[i] = _templates[i].copyWith(active: v);
                              });
                              await ref.read(recurringRepositoryProvider).setActive(r.id, v);
                              // Resuming moves nextDate past the paused period.
                              if (v) _load();
                            },
                            onCheckbox: () => _toggleSelection(r),
                          ),
                    ],
                  ),
          ),
        ],
      ),
    );
  }
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Container(
        constraints: const BoxConstraints(minHeight: 48),
        padding: const EdgeInsets.symmetric(horizontal: AppSpacing.sm),
        alignment: Alignment.centerLeft,
        child: Text(text, style: appSectionStyle(context.appColors)),
      );
}

/// Signed amount, colored as in the transaction lists.
class _Amount extends StatelessWidget {
  const _Amount(this.cents, this.currency, this.type, {this.color});

  final int cents;
  final String currency;
  final String type;
  final Color? color;

  @override
  Widget build(BuildContext context) => Text(
        '${type == 'income' || type == 'refund' ? '+' : '-'}${formatMoney(cents, currency)}',
        style: Theme.of(context).textTheme.labelLarge!.copyWith(
              color: color ?? context.amountColorForType(type),
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
      );
}

/// A pending occurrence: what, when and how much, over confirm / edit / skip.
class _PendingRow extends StatelessWidget {
  const _PendingRow({
    required this.occ,
    required this.skipLabel,
    required this.editLabel,
    required this.confirmLabel,
    required this.busy,
    required this.onConfirm,
    required this.onEdit,
    required this.onSkip,
  });

  final RecurringOccurrence occ;
  final String skipLabel;
  final String editLabel;
  final String confirmLabel;
  // Disables the actions while one is in flight for this occurrence.
  final bool busy;
  final VoidCallback onConfirm;
  final VoidCallback onEdit;
  final VoidCallback onSkip;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final textTheme = Theme.of(context).textTheme;
    const compact = ButtonStyle(
      minimumSize: WidgetStatePropertyAll(Size(48, 44)),
      padding: WidgetStatePropertyAll(EdgeInsets.symmetric(horizontal: AppSpacing.md)),
      textStyle: WidgetStatePropertyAll(TextStyle(fontFamily: 'Inter', fontSize: 15, fontWeight: FontWeight.w600)),
    );
    return Padding(
      padding: const EdgeInsets.fromLTRB(AppSpacing.sm, AppSpacing.sm, AppSpacing.sm, AppSpacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(occ.description ?? '—', maxLines: 1, overflow: TextOverflow.ellipsis, style: textTheme.labelLarge),
                    Text(formatMediumDate(occ.dueDate), style: textTheme.bodySmall),
                  ],
                ),
              ),
              const SizedBox(width: AppSpacing.md),
              _Amount(occ.amount, occ.currency, occ.type),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
          Wrap(
            alignment: WrapAlignment.end,
            spacing: AppSpacing.xs,
            children: [
              TextButton(
                onPressed: busy ? null : onSkip,
                style: compact.merge(TextButton.styleFrom(foregroundColor: colors.textMuted)),
                child: Text(skipLabel),
              ),
              TextButton(onPressed: busy ? null : onEdit, style: compact, child: Text(editLabel)),
              FilledButton(
                onPressed: busy ? null : onConfirm,
                // Tonal: several of these can be stacked.
                style: compact.merge(FilledButton.styleFrom(
                  backgroundColor: pillBackground(colors.accent),
                  foregroundColor: colors.accent,
                )),
                child: Text(confirmLabel),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// A recurring template: name and amount over its schedule, and the switch
/// that pauses it (or, once finished, the way to start it again).
class _TemplateRow extends StatelessWidget {
  const _TemplateRow({
    super.key,
    required this.recurring,
    required this.selected,
    required this.selectionMode,
    required this.frequencyLabel,
    required this.nextLabel,
    required this.pausedLabel,
    required this.finishedLabel,
    required this.reactivateLabel,
    required this.onReactivate,
    required this.onTap,
    required this.onLongPress,
    required this.onToggleActive,
    required this.onCheckbox,
  });

  final Recurring recurring;
  final bool selected;
  final bool selectionMode;
  final String frequencyLabel;
  final String nextLabel;
  final String pausedLabel;
  final String finishedLabel;
  final String reactivateLabel;
  // Opens the editor so the user can extend the end date (see
  // RecurringRepository.update), which reactivates a finished template.
  final VoidCallback onReactivate;
  final VoidCallback onTap;
  final VoidCallback onLongPress;
  final ValueChanged<bool> onToggleActive;
  final VoidCallback onCheckbox;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final textTheme = Theme.of(context).textTheme;
    final finished = RecurringRepository.isFinished(recurring);
    final subtitle = finished
        ? finishedLabel
        : recurring.active
            ? '$frequencyLabel · $nextLabel ${formatMediumDate(recurring.nextDate)}'
            : pausedLabel;
    final dimmed = recurring.active ? null : colors.textMuted;
    final radius = BorderRadius.circular(AppDimens.radiusCard);
    return Material(
      color: selected ? colors.mutedFill(0.7) : Colors.transparent,
      borderRadius: radius,
      child: InkWell(
        onTap: onTap,
        onLongPress: onLongPress,
        borderRadius: radius,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.sm, vertical: AppSpacing.smMd),
          child: Row(
            children: [
              if (selectionMode) ...[
                Checkbox(value: selected, onChanged: (_) => onCheckbox()),
                const SizedBox(width: AppSpacing.xs),
              ],
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            recurring.description ?? '—',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: textTheme.labelLarge!.copyWith(color: dimmed),
                          ),
                        ),
                        const SizedBox(width: AppSpacing.md),
                        _Amount(recurring.amount, recurring.currency, recurring.type, color: dimmed),
                      ],
                    ),
                    Text(subtitle, style: textTheme.bodySmall),
                  ],
                ),
              ),
              if (!selectionMode && finished)
                TextButton(onPressed: onReactivate, child: Text(reactivateLabel))
              else if (!selectionMode) ...[
                const SizedBox(width: AppSpacing.smMd),
                AppSwitch(
                  value: recurring.active,
                  onChanged: onToggleActive,
                  semanticLabel: recurring.description ?? '',
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
