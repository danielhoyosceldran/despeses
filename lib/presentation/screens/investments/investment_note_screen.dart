import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/format/date.dart';
import '../../../core/haptics/haptics.dart';
import '../../../core/providers/app_providers.dart';
import '../../../core/theme/app_theme.dart';
import '../../../data/database.dart';
import '../../widgets/amount_input_field.dart';
import '../../widgets/drag_up_fab.dart';
import '../../widgets/entry_scaffold.dart';
import '../../widgets/field_row.dart';
import 'investment_form.dart';

/// Notes down money put into an investment, or what it was worth on a day.
class InvestmentNoteScreen extends ConsumerStatefulWidget {
  const InvestmentNoteScreen({super.key, required this.investment, this.entry, this.onClose});

  final Investment investment;

  /// The one being edited.
  final InvestmentEntry? entry;
  final void Function(Object? result)? onClose;

  @override
  ConsumerState<InvestmentNoteScreen> createState() => _InvestmentNoteScreenState();
}

class _InvestmentNoteScreenState extends ConsumerState<InvestmentNoteScreen> with InvestmentForm {
  final _amountFocus = FocusNode();
  final _dateRow = GlobalKey();
  late String _kind = widget.entry?.kind ?? 'contribution';
  late int _cents = widget.entry?.amount ?? 0;
  late DateTime _date = widget.entry?.date ?? DateTime.now();

  @override
  void Function(Object? result)? get onClose => widget.onClose;

  @override
  void initState() {
    super.initState();
    rememberInitial();
    _amountFocus.addListener(() {
      if (_amountFocus.hasFocus) closePanel();
    });
    if (widget.entry == null) SheetOpening.whenOpened(context, _amountFocus.requestFocus);
  }

  @override
  void dispose() {
    _amountFocus.dispose();
    super.dispose();
  }

  @override
  List<Object?> snapshot() => [_kind, _cents, _date];

  @override
  String? problem() => _cents == 0
      ? EntryScaffold.missing(translations, [tr('expenses.amount')])
      : _date.isAfter(DateTime.now())
          ? tr('investments.future_date')
          : null;

  @override
  void goToProblem() => _cents == 0 ? _amountFocus.requestFocus() : _pickDate();

  void _pickDate() => pickDate('date', _date, (d) => _date = d);

  @override
  Future<bool> write() async {
    final repo = ref.read(investmentRepositoryProvider);
    if (widget.entry case final entry?) {
      await repo.updateEntry(entry.id, kind: _kind, amountCents: _cents, date: _date);
    } else {
      await repo.addEntry(widget.investment.id, kind: _kind, amountCents: _cents, date: _date);
    }
    return true;
  }

  @override
  Widget build(BuildContext context) {
    final t = ref.watch(translationsProvider).asData?.value;
    final entry = widget.entry;
    return EntryScaffold(
      overlayMode: widget.onClose != null,
      onRequestClose: requestClose,
      translations: t,
      title: widget.investment.name,
      actions: [
        if (entry != null)
          deleteAction(
            title: tr('investments.delete_entry_title'),
            message: tr('investments.delete_entry_message'),
            delete: () => ref.read(investmentRepositoryProvider).deleteEntry(entry.id),
          ),
      ],
      problem: shownProblem,
      onSave: onSave,
      panel: panelContent,
      tallPanel: true,
      activeRow: openPanelId == null ? null : _dateRow,
      children: [
        SegmentedButton<String>(
          showSelectedIcon: false,
          segments: [
            for (final kind in const ['contribution', 'valuation'])
              ButtonSegment(value: kind, label: Text(tr('investments.$kind'))),
          ],
          selected: {_kind},
          onSelectionChanged: (kinds) {
            ref.read(hapticsProvider).selection();
            setState(() => _kind = kinds.single);
          },
        ),
        const SizedBox(height: AppSpacing.lg),
        LabelledAmount(
          label: tr('investments.${_kind}_label'),
          child: AmountInputField(
            amountCents: _cents,
            focusNode: _amountFocus,
            currency: widget.investment.currency,
            fontSize: 48,
            onAmountChanged: (v) => setState(() => _cents = v),
            onSubmitted: _pickDate,
          ),
        ),
        const SizedBox(height: AppSpacing.lg),
        FieldRow(
          key: _dateRow,
          label: tr('expenses.date'),
          value: formatMediumDate(_date),
          inset: AppSpacing.sm,
          active: openPanelId == 'date',
          onTap: _pickDate,
        ),
        Padding(
          padding: const EdgeInsets.all(AppSpacing.sm),
          child: Text(tr('investments.${_kind}_hint'), style: Theme.of(context).textTheme.bodySmall),
        ),
      ],
    );
  }
}
