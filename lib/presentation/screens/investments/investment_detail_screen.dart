import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/format/date.dart';
import '../../../core/format/money.dart';
import '../../../core/i18n/transaction_title.dart';
import '../../../core/i18n/translations.dart';
import '../../../core/navigation/bottom_up_route.dart';
import '../../../core/providers/app_providers.dart';
import '../../../core/theme/app_theme.dart';
import '../../../data/database.dart';
import '../../../domain/investments/interest.dart';
import '../../../domain/repositories/investment_repository.dart';
import '../../widgets/app_switch.dart';
import '../../widgets/app_top_bar.dart';
import '../../widgets/charts/spend_timeline.dart';
import '../../widgets/drag_up_fab.dart';
import '../../widgets/error_retry.dart';
import '../../widgets/field_row.dart';
import '../analytics/analytics_detail.dart' show DetailSectionHeader, DetailSummary;
import '../expense_entry/expense_entry_screen.dart';
import 'investment_entry_screen.dart';
import 'investment_form.dart';
import 'investment_format.dart';
import 'investment_note_screen.dart';
import 'investment_rate_screen.dart';

/// Green for a gain, ink for a loss (red is for warnings), muted for neither.
Color gainColor(BuildContext context, int gain) => gain > 0
    ? context.semanticColors.income
    : gain < 0
        ? context.appColors.text
        : context.appColors.textMuted;

/// One investment: its value over time, the interest rates that estimate it,
/// and everything noted down about it.
class InvestmentDetailScreen extends ConsumerWidget {
  const InvestmentDetailScreen({super.key, required this.id});

  final String id;

  static void push(BuildContext context, String id) =>
      Navigator.of(context).push(CupertinoPageRoute(builder: (_) => InvestmentDetailScreen(id: id)));

  static Future<Object?> _open(BuildContext context, Widget form) =>
      Navigator.of(context, rootNavigator: true).push<Object?>(bottomUpRoute(form));

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = ref.watch(translationsProvider).asData?.value;
    String tr(String key) => t?.t(key) ?? key;
    final async = ref.watch(investmentsProvider);
    final detail = async.valueOrNull?.where((d) => d.investment.id == id).firstOrNull;
    final investment = detail?.investment;

    return Scaffold(
      floatingActionButton: investment == null
          ? null
          : DragUpFab(
              label: tr('common.add'),
              pageBuilder: (_, close) => InvestmentNoteScreen(investment: investment, onClose: close),
              child: const Icon(LucideIcons.plus300),
            ),
      body: Column(
        children: [
          AppTopBar(
            title: investment?.name ?? '',
            onBack: () => Navigator.of(context).maybePop(),
            actions: [
              if (investment != null)
                TopBarCircleButton(
                  icon: LucideIcons.pencil300,
                  semanticLabel: tr('a11y.edit_named').replaceAll('{{name}}', investment.name),
                  onTap: () async {
                    final result = await _open(context, InvestmentEntryScreen(investment: investment));
                    if (result == deletedResult && context.mounted) Navigator.of(context).pop();
                  },
                ),
            ],
            showSettings: false,
          ),
          Expanded(
            child: async.hasError
                ? ErrorRetry(
                    onRetry: () => ref.invalidate(investmentsProvider),
                    message: tr('common.error_load'),
                    retryLabel: tr('common.retry'),
                  )
                : detail == null
                    // Loading, or just deleted.
                    ? const SizedBox.shrink()
                    : _content(context, ref, t, tr, detail),
          ),
        ],
      ),
    );
  }

  Widget _content(
      BuildContext context, WidgetRef ref, Translations? t, String Function(String) tr, InvestmentDetail detail) {
    final currency = detail.investment.currency;
    final status = detail.statusOn(DateTime.now());
    FieldRow figure(String key, String value) =>
        FieldRow(label: tr('investments.$key'), value: value, inset: AppSpacing.sm, onTap: null);
    return ListView(
      padding: const EdgeInsets.fromLTRB(AppSpacing.md, 0, AppSpacing.md, AppSpacing.fabClearance),
      children: [
        DetailSummary(
          label: valueSource(t, status, formatMediumDate),
          totalCents: status.value,
          currency: currency,
        ),
        if (status.history.length > 1)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.sm, vertical: AppSpacing.sm),
            child: SpendTimeline(points: status.history, currency: currency),
          ),
        FieldRows([
          figure('contributed', formatMoney(status.contributed, currency)),
          figure('gain', formatGain(status, currency)),
          if (status.interest > 0) figure('interest', formatMoney(status.interest, currency)),
          if (status.pending > 0) figure('pending', formatMoney(status.pending, currency)),
        ]),
        ..._interest(context, ref, tr, detail),
        ..._notes(context, ref, t, tr, detail),
      ],
    );
  }

  List<Widget> _interest(BuildContext context, WidgetRef ref, String Function(String) tr, InvestmentDetail detail) {
    final investment = detail.investment;
    final on = investment.autoInterest;
    final repo = ref.read(investmentRepositoryProvider);
    void openRate([InvestmentRate? rate]) =>
        _open(context, InvestmentRateScreen(investment: investment, rate: rate));
    return [
      Row(
        children: [
          Expanded(child: DetailSectionHeader(tr('investments.auto'))),
          Padding(
            padding: const EdgeInsets.only(top: AppSpacing.md, right: AppSpacing.xs),
            child: AppSwitch(
              value: on,
              semanticLabel: tr('investments.auto'),
              // Without a rate there is nothing to calculate: saving the first
              // one turns it on.
              onChanged: (value) =>
                  value && detail.rates.isEmpty ? openRate() : repo.setAutoInterest(investment.id, value),
            ),
          ),
        ],
      ),
      if (detail.rates.isEmpty)
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.sm),
          child: Text(tr('investments.auto_hint'), style: Theme.of(context).textTheme.bodySmall),
        ),
      for (final rate in detail.rates)
        _RateRow(
          key: ValueKey(rate.id),
          rate: rate,
          inForce: on && rate.enabled,
          tr: tr,
          onTap: () => openRate(rate),
          onEnabled: !on
              ? null
              : (enabled) async {
                  try {
                    await repo.setRateEnabled(rate, enabled);
                  } on RateOverlapException catch (e) {
                    if (context.mounted) showRateOverlap(context, tr, e);
                  }
                },
        ),
      if (detail.rates.isNotEmpty)
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
            onPressed: openRate,
            icon: const Icon(LucideIcons.plus300, size: 20),
            label: Text(tr('investments.add_rate')),
          ),
        ),
    ];
  }

  List<Widget> _notes(
      BuildContext context, WidgetRef ref, Translations? t, String Function(String) tr, InvestmentDetail detail) {
    final labels = ref.watch(categoryLabelsProvider);
    final investment = detail.investment;
    final notes = [
      for (final e in detail.entries)
        (
          date: e.date,
          createdAt: e.createdAt,
          title: tr('investments.${e.kind}'),
          source: null as String?,
          cents: e.amount,
          adds: e.kind == 'contribution',
          form: InvestmentNoteScreen(investment: investment, entry: e) as Widget,
        ),
      for (final s in detail.savings)
        (
          date: s.date,
          createdAt: s.createdAt,
          title: transactionTitle(s, labels, t),
          source: tr('expenses.type_ahorro'),
          cents: s.amount,
          adds: true,
          form: ExpenseEntryScreen(expenseId: s.id),
        ),
    ]..sort((a, b) {
        final byDay = civilDay(b.date).compareTo(civilDay(a.date));
        return byDay != 0 ? byDay : b.createdAt.compareTo(a.createdAt);
      });
    final textTheme = Theme.of(context).textTheme;
    return [
      DetailSectionHeader(tr('investments.notes'), trailing: notes.isEmpty ? null : '${notes.length}'),
      if (notes.isEmpty)
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.sm),
          child: Text(tr('investments.notes_empty'), style: textTheme.bodySmall),
        ),
      for (final note in notes)
        InkWell(
          onTap: () => _open(context, note.form),
          borderRadius: BorderRadius.circular(AppDimens.radiusCard),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.sm, vertical: AppSpacing.smMd),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(note.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: textTheme.labelLarge),
                      Text(
                        [
                          formatMediumDate(note.date),
                          ?note.source,
                          if (civilDay(note.date).isAfter(civilDay(DateTime.now()))) tr('expenses.scheduled'),
                        ].join(' · '),
                        style: textTheme.bodySmall,
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: AppSpacing.md),
                Text(
                  note.adds ? formatSigned(note.cents, investment.currency) : formatMoney(note.cents, investment.currency),
                  style: textTheme.labelLarge!.copyWith(fontFeatures: const [FontFeature.tabularFigures()]),
                ),
              ],
            ),
          ),
        ),
    ];
  }
}

/// An interest rate: how much and which kind, its days, how often it is worked
/// out and paid, and the switch that turns it off.
class _RateRow extends StatelessWidget {
  const _RateRow({
    super.key,
    required this.rate,
    required this.inForce,
    required this.tr,
    required this.onTap,
    required this.onEnabled,
  });

  final InvestmentRate rate;

  /// Muted when it counts for nothing.
  final bool inForce;
  final String Function(String) tr;
  final VoidCallback onTap;
  final ValueChanged<bool>? onEnabled;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final title = '${formatPercent(rate.rateBps)} · ${tr(rate.compound ? 'investments.compound' : 'investments.simple')}';
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(AppDimens.radiusCard),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(AppSpacing.sm, AppSpacing.smMd, AppSpacing.xs, AppSpacing.smMd),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: textTheme.labelLarge!.copyWith(color: inForce ? null : context.appColors.textMuted),
                  ),
                  Text(rateDates(tr, rate), style: textTheme.bodySmall),
                  Text(
                    tr('investments.rate_periods')
                        .replaceAll('{{calculation}}', tr('investments.period_${rate.calculation}').toLowerCase())
                        .replaceAll('{{payment}}', tr('investments.period_${rate.payment}').toLowerCase()),
                    style: textTheme.bodySmall,
                  ),
                ],
              ),
            ),
            const SizedBox(width: AppSpacing.smMd),
            AppSwitch(value: rate.enabled, semanticLabel: title, onChanged: onEnabled),
          ],
        ),
      ),
    );
  }
}
