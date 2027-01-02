import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/format/money.dart';
import '../../../core/providers/app_providers.dart';
import '../../../core/theme/app_theme.dart';
import '../../../domain/investments/interest.dart';
import '../../../domain/repositories/investment_repository.dart';
import '../../widgets/app_top_bar.dart';
import '../../widgets/canut_art.dart';
import '../../widgets/drag_up_fab.dart';
import '../../widgets/empty_state.dart';
import '../../widgets/error_retry.dart';
import '../analytics/analytics_detail.dart' show DetailSummary;
import 'investment_detail_screen.dart';
import 'investment_entry_screen.dart';
import 'investment_format.dart';

/// Every investment with what it is worth today. A ledger of its own: nothing
/// here changes the figures of the other screens.
class InvestmentsScreen extends ConsumerWidget {
  const InvestmentsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = ref.watch(translationsProvider).asData?.value;
    String tr(String key) => t?.t(key) ?? key;
    final async = ref.watch(investmentsProvider);
    final investments = async.valueOrNull;

    final Widget body;
    if (investments == null) {
      body = async.hasError
          ? ErrorRetry(
              onRetry: () => ref.invalidate(investmentsProvider),
              message: tr('common.error_load'),
              retryLabel: tr('common.retry'),
            )
          : const Center(child: CircularProgressIndicator());
    } else if (investments.isEmpty) {
      body = EmptyState(tr('investments.empty'), scene: CanutScene.empty, hint: tr('investments.empty_hint'));
    } else {
      body = _list(context, tr, investments);
    }

    return Scaffold(
      floatingActionButton: DragUpFab(
        label: tr('common.add'),
        pageBuilder: (_, close) => InvestmentEntryScreen(onClose: close),
        child: const Icon(LucideIcons.plus300),
      ),
      body: Column(
        children: [
          AppTopBar(
            title: tr('investments.title'),
            onBack: () => Navigator.of(context).maybePop(),
            showSettings: false,
          ),
          Expanded(child: body),
        ],
      ),
    );
  }

  Widget _list(BuildContext context, String Function(String) tr, List<InvestmentDetail> investments) {
    final today = DateTime.now();
    final currency = investments.first.investment.currency;
    final totals = investmentTotals(investments, today);
    final total = InvestmentStatus(value: totals.value, contributed: totals.contributed);
    return ListView(
      padding: const EdgeInsets.fromLTRB(AppSpacing.md, 0, AppSpacing.md, AppSpacing.fabClearance),
      children: [
        DetailSummary(
          label: tr('investments.total_value'),
          totalCents: total.value,
          currency: currency,
          lines: [
            '${tr('investments.contributed')}: ${formatMoney(total.contributed, currency)}',
            '${tr('investments.gain')}: ${formatGain(total, currency)}',
          ],
        ),
        const SizedBox(height: AppSpacing.sm),
        for (final detail in investments)
          _InvestmentRow(
            key: ValueKey(detail.investment.id),
            detail: detail,
            status: detail.statusOn(today),
            contributedLabel: tr('investments.contributed'),
            pendingLabel: tr('investments.pending'),
          ),
      ],
    );
  }
}

/// Name and value, over what was put in and what it has made, and the interest
/// still to be paid, which is in neither.
class _InvestmentRow extends StatelessWidget {
  const _InvestmentRow({super.key, required this.detail, required this.status, required this.contributedLabel, required this.pendingLabel});

  final InvestmentDetail detail;
  final InvestmentStatus status;
  final String contributedLabel;
  final String pendingLabel;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    const tabular = [FontFeature.tabularFigures()];
    final investment = detail.investment;
    return InkWell(
      onTap: () => InvestmentDetailScreen.push(context, investment.id),
      borderRadius: BorderRadius.circular(AppDimens.radiusCard),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: AppSpacing.sm, vertical: AppSpacing.smMd),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(investment.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: textTheme.labelLarge),
                ),
                const SizedBox(width: AppSpacing.md),
                Text(
                  formatMoney(status.value, investment.currency),
                  style: textTheme.labelLarge!.copyWith(fontFeatures: tabular),
                ),
              ],
            ),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Text(
                    '$contributedLabel: ${formatMoney(status.contributed, investment.currency)}',
                    style: textTheme.bodySmall!.copyWith(fontFeatures: tabular),
                  ),
                ),
                const SizedBox(width: AppSpacing.sm),
                Text(
                  formatGain(status, investment.currency),
                  style: textTheme.bodySmall!.copyWith(color: gainColor(context, status.gain), fontFeatures: tabular),
                ),
              ],
            ),
            if (status.pending > 0)
              Text(
                '$pendingLabel: ${formatMoney(status.pending, investment.currency)}',
                style: textTheme.bodySmall!.copyWith(fontFeatures: tabular),
              ),
          ],
        ),
      ),
    );
  }
}
