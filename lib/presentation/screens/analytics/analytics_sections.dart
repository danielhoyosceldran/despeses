import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/providers/app_providers.dart';
import '../../../core/theme/app_theme.dart';
import '../../../data/database.dart';
import '../../widgets/canut_art.dart';
import '../../widgets/empty_state.dart';
import '../../widgets/charts/analytics_widgets.dart';
import '../../widgets/charts/spend_timeline.dart';
import '../../widgets/error_retry.dart';
import '../../widgets/simple_picker_sheet.dart';
import '../../widgets/target_row.dart';
import 'analytics_data_providers.dart';
import 'analytics_detail.dart';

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

/// Page of a section that has nothing to show: its title, then why.
class AnalyticsEmpty extends StatelessWidget {
  const AnalyticsEmpty(this.text, {super.key, this.title});

  final String text;
  final String? title;

  @override
  Widget build(BuildContext context) => ListView(
        padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
        children: [
          if (title != null) DetailSectionHeader(title!),
          EmptyState(text, scene: CanutScene.empty),
        ],
      );
}

/// Budgets ------------------------------------------------------------------

class BudgetsSection extends ConsumerWidget {
  const BudgetsSection({super.key, required this.month, required this.currency});

  final DateTime month;
  final String currency;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final args = (month: month, currency: currency);
    final t = ref.watch(translationsProvider).asData?.value;
    return ref.watch(budgetSectionProvider(args)).when(
          loading: _loading,
          error: (_, _) => _sectionError(ref, () => ref.invalidate(budgetSectionProvider(args))),
          data: (rows) {
            final title = t?.t('analytics.section_budgets') ?? 'Budgets';
            if (rows.isEmpty) {
              return AnalyticsEmpty(t?.t('analytics.empty_budgets') ?? 'No active budgets.', title: title);
            }
            final over = context.semanticColors.over;
            return ListView(
              padding: const EdgeInsets.fromLTRB(AppSpacing.md, 0, AppSpacing.md, AppSpacing.fabClearance),
              children: [
                DetailSectionHeader(title, info: t?.t('analytics_info.budgets_progress')),
                for (final r in rows)
                  Padding(
                    padding: const EdgeInsets.only(bottom: AppSpacing.sm),
                    // The bar is what is spent; the figure, where it is heading.
                    child: TargetRow(
                      name: r.name,
                      detail: (t?.t('budgets.spent_of') ?? '{{amount}} of {{total}}')
                          .replaceAll('{{amount}}', formatAmount(r.spent, currency))
                          .replaceAll('{{total}}', formatAmount(r.limit, currency)),
                      figure: formatAmount(r.projected ?? r.spent, currency),
                      caption: r.projected == null
                          ? t?.t('analytics.spent_label') ?? 'Spent'
                          : t?.t('analytics.budget_projected') ?? 'projected',
                      figureColor: r.overPace || r.spent > r.limit ? over : null,
                      ratio: r.spentFraction,
                      barColor: r.spent > r.limit ? over : context.appColors.text,
                    ),
                  ),
              ],
            );
          },
        );
  }
}

/// Events -------------------------------------------------------------------

class EventsSection extends ConsumerStatefulWidget {
  const EventsSection({super.key, required this.currency});
  final String currency;

  @override
  ConsumerState<EventsSection> createState() => _EventsSectionState();
}

class _EventsSectionState extends ConsumerState<EventsSection> {
  String? _selectedEventId;

  @override
  Widget build(BuildContext context) {
    final t = ref.watch(translationsProvider).asData?.value;
    return ref.watch(eventListProvider).when(
          loading: _loading,
          error: (_, _) => _sectionError(ref, () => ref.invalidate(eventListProvider)),
          data: (events) {
            if (events.isEmpty) return AnalyticsEmpty(t?.t('analytics.empty_events') ?? 'No events yet.');
            final selected = events.firstWhere((e) => e.id == _selectedEventId, orElse: () => events.first);
            if (selected.id != _selectedEventId) {
              WidgetsBinding.instance.addPostFrameCallback((_) {
                if (mounted) setState(() => _selectedEventId = selected.id);
              });
            }
            return ListView(
              padding: const EdgeInsets.fromLTRB(AppSpacing.md, 0, AppSpacing.md, AppSpacing.fabClearance),
              children: [
                _EventPicker(
                  label: t?.t('analytics.event_label') ?? 'Event',
                  name: selected.name,
                  onTap: () async {
                    final picked = await showSimplePickerSheet<Event>(
                      context,
                      title: t?.t('analytics.event_label') ?? 'Event',
                      items: events,
                      labelOf: (e) => e.name,
                    );
                    if (picked != null && mounted) setState(() => _selectedEventId = picked.id);
                  },
                ),
                const SizedBox(height: AppSpacing.md),
                _EventBody(
                  key: ValueKey(_selectedEventId),
                  eventId: selected.id,
                  startsAt: selected.startsAt,
                  endsAt: selected.endsAt,
                  currency: widget.currency,
                ),
              ],
            );
          },
        );
  }
}

/// The event being looked at; tap to choose another.
class _EventPicker extends StatelessWidget {
  const _EventPicker({required this.label, required this.name, required this.onTap});

  final String label;
  final String name;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final radius = BorderRadius.circular(AppDimens.radiusCard);
    return Semantics(
      button: true,
      label: label,
      child: Material(
        color: colors.mutedFill(0.6),
        borderRadius: radius,
        child: InkWell(
          onTap: onTap,
          borderRadius: radius,
          child: Container(
            constraints: const BoxConstraints(minHeight: 56),
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
            child: Row(
              children: [
                Expanded(
                  child: Text(name, maxLines: 1, overflow: TextOverflow.ellipsis, style: Theme.of(context).textTheme.labelLarge),
                ),
                Icon(LucideIcons.chevronDown300, size: 20, color: colors.textMuted),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _EventBody extends ConsumerWidget {
  const _EventBody({
    super.key,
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
