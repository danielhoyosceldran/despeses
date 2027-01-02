import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/format/date.dart';
import '../../../core/providers/app_providers.dart';
import '../../../core/theme/app_theme.dart';
import '../../../data/database.dart';
import '../../widgets/amount_input_field.dart';
import '../../widgets/drag_up_fab.dart';
import '../../widgets/entry_scaffold.dart';
import '../../widgets/field_row.dart';
import 'investment_form.dart';

/// Creates an investment, optionally with what is already in it, or renames
/// and deletes one.
class InvestmentEntryScreen extends ConsumerStatefulWidget {
  const InvestmentEntryScreen({super.key, this.investment, this.onClose});

  final Investment? investment;
  final void Function(Object? result)? onClose;

  @override
  ConsumerState<InvestmentEntryScreen> createState() => _InvestmentEntryScreenState();
}

class _InvestmentEntryScreenState extends ConsumerState<InvestmentEntryScreen> with InvestmentForm {
  late final _name = TextEditingController(text: widget.investment?.name);
  final _nameFocus = FocusNode();
  final _amountFocus = FocusNode();
  final _dateRow = GlobalKey();
  int _cents = 0;
  DateTime _date = DateTime.now();

  @override
  void Function(Object? result)? get onClose => widget.onClose;

  @override
  void initState() {
    super.initState();
    rememberInitial();
    _name.addListener(() => setState(() {}));
    for (final focus in [_nameFocus, _amountFocus]) {
      focus.addListener(() {
        if (focus.hasFocus) closePanel();
      });
    }
    if (widget.investment == null) SheetOpening.whenOpened(context, _nameFocus.requestFocus);
  }

  @override
  void dispose() {
    _name.dispose();
    _nameFocus.dispose();
    _amountFocus.dispose();
    super.dispose();
  }

  @override
  List<Object?> snapshot() => [_name.text.trim(), _cents, _date];

  @override
  String? problem() => _name.text.trim().isEmpty
      ? EntryScaffold.missing(translations, [tr('common.name')])
      : _date.isAfter(DateTime.now())
          ? tr('investments.future_date')
          : null;

  @override
  void goToProblem() => _name.text.trim().isEmpty ? _nameFocus.requestFocus() : _pickDate();

  void _pickDate() => pickDate('date', _date, (d) => _date = d);

  @override
  Future<bool> write() async {
    final repo = ref.read(investmentRepositoryProvider);
    final name = _name.text.trim();
    if (widget.investment case final investment?) {
      await repo.rename(investment.id, name);
    } else {
      final profile = await ref.read(profileRepositoryProvider).get();
      await repo.create(name: name, currency: profile.currency, contributionCents: _cents, date: _date);
    }
    return true;
  }

  @override
  Widget build(BuildContext context) {
    final t = ref.watch(translationsProvider).asData?.value;
    final currency = ref.watch(profileStreamProvider).asData?.value.currency ?? 'EUR';
    final investment = widget.investment;
    return EntryScaffold(
      overlayMode: widget.onClose != null,
      onRequestClose: requestClose,
      translations: t,
      title: tr(investment == null ? 'investments.new' : 'investments.edit'),
      actions: [
        if (investment != null)
          deleteAction(
            title: tr('investments.delete_title'),
            message: tr('investments.delete_message').replaceAll('{{name}}', investment.name),
            delete: () => ref.read(investmentRepositoryProvider).delete(investment.id),
          ),
      ],
      problem: shownProblem,
      onSave: onSave,
      panel: panelContent,
      tallPanel: true,
      activeRow: openPanelId == null ? null : _dateRow,
      children: [
        if (investment == null) ...[
          LabelledAmount(
            label: tr('investments.initial'),
            child: AmountInputField(
              amountCents: _cents,
              focusNode: _amountFocus,
              currency: currency,
              fontSize: 48,
              onAmountChanged: (v) => setState(() => _cents = v),
              onSubmitted: FocusManager.instance.primaryFocus?.unfocus,
            ),
          ),
          const SizedBox(height: AppSpacing.lg),
        ],
        FieldRows([
          TextFieldRow(
            label: tr('common.name'),
            controller: _name,
            focusNode: _nameFocus,
            placeholder: tr('investments.name_hint'),
            maxLength: 150,
          ),
          if (investment == null)
            FieldRow(
              key: _dateRow,
              label: tr('investments.initial_date'),
              value: formatMediumDate(_date),
              inset: AppSpacing.sm,
              active: openPanelId == 'date',
              onTap: _pickDate,
            ),
        ]),
      ],
    );
  }
}
