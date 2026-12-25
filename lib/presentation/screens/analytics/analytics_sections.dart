import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/format/date.dart';
import '../../../core/providers/app_providers.dart';
import '../../../core/theme/app_theme.dart';
import '../../../data/database.dart';
import '../../widgets/canut_art.dart';
import '../../widgets/category_mark.dart';
import '../../widgets/charts/analytics_widgets.dart';
import '../../widgets/charts/breakdown_row.dart';
import '../../widgets/charts/spend_timeline.dart';
import '../../widgets/empty_state.dart';
import '../../widgets/error_retry.dart';
import 'analytics_data_providers.dart';
import 'analytics_detail.dart';
import 'spending_header.dart';

/// Shared helpers -----------------------------------------------------------

Widget _loading() => const Center(child: CircularProgressIndicator());

ErrorRetry _sectionError(WidgetRef ref, VoidCallback onRetry) {
  final t = ref.read(translationsProvider).asData?.value;
  return ErrorRetry(
    onRetry: onRetry,
    message: t?.t('analytics.error_section') ?? 'Could not load this section.',
    retryLabel: t?.t('common.retry') ?? 'Retry',
  );
}

/// Events -------------------------------------------------------------------

/// Every event with what it cost, latest first; one opens its detail.
class EventsSection extends ConsumerWidget {
  const EventsSection({super.key, required this.currency});
  final String currency;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = ref.watch(translationsProvider).asData?.value;
    final eventsAsync = ref.watch(eventListProvider);
    final totalsAsync = ref.watch(eventTotalsProvider(currency));
    final Widget content;
    if (eventsAsync.hasError || totalsAsync.hasError) {
      content = SliverFillRemaining(
        hasScrollBody: false,
        child: _sectionError(ref, () {
          ref.invalidate(eventListProvider);
          ref.invalidate(eventTotalsProvider(currency));
        }),
      );
    } else if (!eventsAsync.hasValue || !totalsAsync.hasValue) {
      content = SliverFillRemaining(hasScrollBody: false, child: _loading());
    } else if (eventsAsync.value!.isEmpty) {
      content = SliverFillRemaining(
        hasScrollBody: false,
        child: EmptyState(t?.t('analytics.empty_events') ?? 'No events yet.', scene: CanutScene.empty),
      );
    } else {
      // Those without dates go last.
      final events = [...eventsAsync.value!]..sort((a, b) {
          final byDate = (b.startsAt ?? DateTime(0)).compareTo(a.startsAt ?? DateTime(0));
          return byDate != 0 ? byDate : a.name.compareTo(b.name);
        });
      final totals = totalsAsync.value!;
      content = SliverPadding(
        padding: const EdgeInsets.fromLTRB(AppSpacing.md, AppSpacing.md, AppSpacing.md, AppSpacing.fabClearance),
        sliver: SliverList.builder(
          itemCount: events.length,
          itemBuilder: (context, i) => BreakdownRow(
            leading: const CategoryMark(null, icon: LucideIcons.calendar300),
            label: events[i].name,
            amount: formatAmount(totals[events[i].id] ?? 0, currency),
            meta: _dates(events[i]),
            onTap: () => EventDetailScreen.push(context, event: events[i], currency: currency),
          ),
        ),
      );
    }
    return CustomScrollView(
      physics: const AlwaysScrollableScrollPhysics(),
      slivers: [const SkyEdge(), content],
    );
  }

  static String? _dates(Event event) {
    final dates = [
      if (event.startsAt case final from?) formatMediumDate(from),
      if (event.endsAt case final to? when to != event.startsAt) formatMediumDate(to),
    ];
    return dates.isEmpty ? null : dates.join(' – ');
  }
}

/// One event: what it cost, how it built up and its transactions.
class EventDetailScreen extends StatelessWidget {
  const EventDetailScreen({super.key, required this.event, required this.currency});

  final Event event;
  final String currency;

  static void push(BuildContext context, {required Event event, required String currency}) {
    Navigator.of(context).push(CupertinoPageRoute(builder: (_) => EventDetailScreen(event: event, currency: currency)));
  }

  @override
  Widget build(BuildContext context) => detailScaffold(
        title: event.name,
        body: ListView(
          padding: const EdgeInsets.fromLTRB(AppSpacing.md, 0, AppSpacing.md, AppSpacing.xxl),
          children: [
            _EventBody(eventId: event.id, startsAt: event.startsAt, endsAt: event.endsAt, currency: currency),
          ],
        ),
      );
}

class _EventBody extends ConsumerWidget {
  const _EventBody({
    required this.eventId,
    required this.startsAt,
    required this.endsAt,
    required this.currency,
  });

  final String eventId;
  final DateTime? startsAt;
  final DateTime? endsAt;
  final String currency;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final args = (eventId: eventId, startsAt: startsAt, endsAt: endsAt, currency: currency);
    final t = ref.watch(translationsProvider).asData?.value;
    return ref.watch(eventSectionProvider(args)).when(
          loading: () => const SizedBox(height: 120, child: Center(child: CircularProgressIndicator())),
          error: (_, _) => SizedBox(
              height: 120, child: _sectionError(ref, () => ref.invalidate(eventSectionProvider(args)))),
          data: (d) {
            final over = context.semanticColors.over;
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                DetailSummary(
                  label: t?.t('analytics.kpi_total_cost') ?? 'Total cost',
                  totalCents: d.total,
                  currency: currency,
                  lines: [
                    if (d.perDay != null)
                      '${t?.t('analytics.kpi_cost_per_day') ?? 'Cost / day'}: ${formatAmount(d.perDay!.round(), currency)}',
                  ],
                  // Savings aren't a cost: shown apart, only when present.
                  savingsCents: d.savings,
                  translations: t,
                  info: [
                    t?.t('analytics_info.total_cost') ?? '',
                    if (d.perDay != null)
                      '${t?.t('analytics.kpi_cost_per_day') ?? 'Cost / day'}: ${t?.t('analytics_info.cost_per_day') ?? ''}',
                  ].join('\n\n'),
                ),
                if (d.outOfRange > 0)
                  Padding(
                    padding: const EdgeInsets.all(AppSpacing.sm),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Icon(LucideIcons.circleAlert300, size: 20, color: over),
                        const SizedBox(width: AppSpacing.sm),
                        Expanded(
                          child: Text(
                            (d.outOfRange == 1
                                    ? t?.t('analytics.out_of_range_one') ?? '1 transaction dated outside the event period.'
                                    : t?.t('analytics.out_of_range_body') ??
                                        '{{count}} transactions dated outside the event period.')
                                .replaceAll('{{count}}', '${d.outOfRange}'),
                            style: Theme.of(context).textTheme.bodySmall!.copyWith(color: over),
                          ),
                        ),
                      ],
                    ),
                  ),
                if (d.timeline.isNotEmpty) ...[
                  DetailSectionHeader(
                    t?.t('analytics.stat_spend_timeline') ?? 'Spend timeline',
                    info: t?.t('analytics_info.spend_timeline'),
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: AppSpacing.sm),
                    child: SpendTimeline(points: d.timeline, currency: currency),
                  ),
                ],
                DetailSectionHeader(
                  t?.t('analytics.transactions') ?? 'Transactions',
                  trailing: '${d.expenses.length}',
                ),
                TransactionsByDay(expenses: d.expenses, currency: currency, translations: t),
              ],
            );
          },
        );
  }
}
