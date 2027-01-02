import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/format/date.dart';
import '../../../core/providers/app_providers.dart';
import '../../../core/theme/app_theme.dart';
import '../../../data/database.dart';
import '../../../domain/investments/interest.dart';
import '../../../domain/repositories/investment_repository.dart';
import '../../widgets/amount_input_field.dart';
import '../../widgets/app_toast.dart';
import '../../widgets/drag_up_fab.dart';
import '../../widgets/entry_scaffold.dart';
import '../../widgets/field_row.dart';
import 'investment_form.dart';

/// Creates or edits an interest rate of an investment: how much, between which
/// days, and how it is worked out and paid.
class InvestmentRateScreen extends ConsumerStatefulWidget {
  const InvestmentRateScreen({super.key, required this.investment, this.rate});

  final Investment investment;

  /// The one being edited.
  final InvestmentRate? rate;

  @override
  ConsumerState<InvestmentRateScreen> createState() => _InvestmentRateScreenState();
}

class _InvestmentRateScreenState extends ConsumerState<InvestmentRateScreen> with InvestmentForm {
  static const _maxBps = 10000;

  final _rateFocus = FocusNode();
  final _rows = {for (final id in const ['start', 'end', 'calculation', 'kind', 'payment']) id: GlobalKey()};
  late int _bps = widget.rate?.rateBps ?? 0;
  late DateTime _start = widget.rate?.startsOn ?? DateUtils.dateOnly(DateTime.now());
  late DateTime? _end = widget.rate?.endsOn;
  late bool _compound = widget.rate?.compound ?? true;
  late InterestPeriod _calculation =
      widget.rate == null ? InterestPeriod.daily : InterestPeriod.of(widget.rate!.calculation);
  late InterestPeriod _payment = widget.rate == null ? InterestPeriod.monthly : InterestPeriod.of(widget.rate!.payment);

  @override
  void Function(Object? result)? get onClose => null;

  @override
  void initState() {
    super.initState();
    rememberInitial();
    _rateFocus.addListener(() {
      if (_rateFocus.hasFocus) closePanel();
    });
    if (widget.rate == null) SheetOpening.whenOpened(context, _rateFocus.requestFocus);
  }

  @override
  void dispose() {
    _rateFocus.dispose();
    super.dispose();
  }

  @override
  List<Object?> snapshot() => [_bps, _start, _end, _compound, _calculation, _payment];

  bool get _rateWrong => _bps == 0 || _bps > _maxBps;

  @override
  String? problem() {
    final end = _end;
    if (_bps == 0) return EntryScaffold.missing(translations, [tr('investments.rate')]);
    if (_bps > _maxBps) return tr('investments.rate_too_high');
    if (end == null && _payment == InterestPeriod.atEnd) {
      return EntryScaffold.missing(translations, [tr('recurring.ends')]);
    }
    if (end != null && end.isBefore(_start)) return tr('recurring.ends_before_start');
    return null;
  }

  @override
  void goToProblem() => _rateWrong ? _rateFocus.requestFocus() : _pickEnd();

  void _pickEnd() => pickDate('end', _end ?? _start, (d) => _end = d);

  String _periodLabel(InterestPeriod p) => tr('investments.period_${p.id}');

  @override
  Future<bool> write() async {
    final repo = ref.read(investmentRepositoryProvider);
    final draft = RateDraft(
      rateBps: _bps,
      startsOn: _start,
      endsOn: _end,
      compound: _compound,
      calculation: _calculation,
      payment: _payment,
    );
    try {
      if (widget.rate case final rate?) {
        await repo.updateRate(rate, draft);
      } else {
        final closed = await repo.addRate(widget.investment.id, draft);
        if (closed != null && mounted) {
          showAppToast(
            context,
            tr('investments.previous_rate_ends').replaceAll('{{date}}', formatMediumDate(closed.endsOn!)),
          );
        }
      }
      return true;
    } on RateOverlapException catch (e) {
      if (mounted) showRateOverlap(context, tr, e);
      return false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = ref.watch(translationsProvider).asData?.value;
    final rate = widget.rate;
    FieldRow row(String id, String label, String? value, VoidCallback onTap, {VoidCallback? onClear}) => FieldRow(
          key: _rows[id],
          label: tr(label),
          value: value,
          placeholder: tr('recurring.no_end'),
          clearLabel: tr('common.delete'),
          onClear: onClear,
          inset: AppSpacing.sm,
          active: openPanelId == id,
          onTap: onTap,
        );
    return EntryScaffold(
      overlayMode: false,
      onRequestClose: requestClose,
      translations: t,
      title: tr('investments.rate'),
      actions: [
        if (rate != null)
          deleteAction(
            title: tr('investments.delete_rate_title'),
            message: tr('investments.delete_rate_message'),
            delete: () => ref.read(investmentRepositoryProvider).deleteRate(rate.id),
          ),
      ],
      problem: shownProblem,
      onSave: onSave,
      panel: panelContent,
      tallPanel: openPanelId == 'start' || openPanelId == 'end',
      activeRow: _rows[openPanelId],
      children: [
        LabelledAmount(
          label: tr('investments.rate_label'),
          child: AmountInputField(
            amountCents: _bps,
            focusNode: _rateFocus,
            unit: '%',
            fontSize: 48,
            onAmountChanged: (v) => setState(() => _bps = v),
            onSubmitted: FocusManager.instance.primaryFocus?.unfocus,
          ),
        ),
        const SizedBox(height: AppSpacing.lg),
        FieldRows([
          row('start', 'recurring.starts', formatMediumDate(_start), () => pickDate('start', _start, (d) => _start = d)),
          row('end', 'recurring.ends', _end == null ? null : formatMediumDate(_end!), _pickEnd,
              onClear: () => setState(() => _end = null)),
          row(
            'calculation',
            'investments.calculation',
            _periodLabel(_calculation),
            () => pickOption(
              'calculation',
              title: tr('investments.calculation'),
              options: InterestPeriod.calculations,
              selected: _calculation,
              labelOf: _periodLabel,
              onPicked: (p) => _calculation = p,
            ),
          ),
          row(
            'payment',
            'investments.payment',
            _periodLabel(_payment),
            () => pickOption(
              'payment',
              title: tr('investments.payment'),
              options: InterestPeriod.values,
              selected: _payment,
              labelOf: _periodLabel,
              onPicked: (p) => _payment = p,
            ),
          ),
          row(
            'kind',
            'investments.kind',
            tr(_compound ? 'investments.compound' : 'investments.simple'),
            () => pickOption(
              'kind',
              title: tr('investments.kind'),
              options: const [true, false],
              selected: _compound,
              labelOf: (c) => tr(c ? 'investments.compound' : 'investments.simple'),
              onPicked: (c) => _compound = c,
            ),
          ),
        ]),
        Padding(
          padding: const EdgeInsets.all(AppSpacing.sm),
          child: Text(
            '${tr(_compound ? 'investments.compound_hint' : 'investments.simple_hint')} ${tr('investments.periods_hint')}',
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ),
      ],
    );
  }
}

/// Says which enabled rate is already in force on those days.
void showRateOverlap(BuildContext context, String Function(String) tr, RateOverlapException e) => showAppToast(
      context,
      tr('investments.rate_overlap').replaceAll('{{dates}}', rateDates(tr, e.other)),
      variant: ToastVariant.warning,
    );

/// "1 Jan 2026 – 31 Mar 2026", or "From 1 Jan 2026".
String rateDates(String Function(String) tr, InvestmentRate rate) => rate.endsOn == null
    ? tr('investments.since').replaceAll('{{date}}', formatMediumDate(rate.startsOn))
    : '${formatMediumDate(rate.startsOn)} – ${formatMediumDate(rate.endsOn!)}';
