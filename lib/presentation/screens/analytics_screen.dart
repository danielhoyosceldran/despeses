import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/haptics/haptics.dart';
import '../../core/i18n/translations.dart';
import '../../core/providers/app_providers.dart';
import '../../core/theme/app_theme.dart';
import '../widgets/amount_text.dart';
import '../widgets/app_card.dart';
import '../widgets/app_top_bar.dart';
import '../widgets/charts/analytics_widgets.dart';
import '../widgets/charts/donut_chart.dart';
import '../widgets/empty_state.dart';
import '../widgets/error_retry.dart';
import 'analytics/analytics_data_providers.dart';
import 'analytics/analytics_detail.dart';
import 'analytics/analytics_sections.dart';

/// The Analytics sections, in tab-strip order. Category and Tags are the
/// preferred (default) views and come first.
enum AnalyticsSection {
  category,
  tags,
  budgets,
  events,
}

extension AnalyticsSectionMeta on AnalyticsSection {
  bool get preferred => this == AnalyticsSection.category || this == AnalyticsSection.tags;

  /// Whether this section is scoped to a single month (drives the header month
  /// pager). Time-series sections (window selector) and Events (event selector)
  /// are not, so they hide the month pager and show a plain title instead.
  bool get monthScoped => switch (this) {
        _ => true,
      };

  String labelKey() => switch (this) {
        AnalyticsSection.category => 'analytics.section_category',
        AnalyticsSection.tags => 'analytics.section_tags',
        AnalyticsSection.budgets => 'analytics.section_budgets',
        AnalyticsSection.events => 'analytics.section_events',
      };

  IconData get icon => switch (this) {
        AnalyticsSection.category => LucideIcons.chartPie300,
        AnalyticsSection.tags => LucideIcons.tag300,
        AnalyticsSection.budgets => LucideIcons.target300,
        AnalyticsSection.events => LucideIcons.calendar300,
      };

  String fallbackLabel() => switch (this) {
        AnalyticsSection.category => 'Categories',
        AnalyticsSection.tags => 'Tags',
        AnalyticsSection.budgets => 'Budgets',
        AnalyticsSection.events => 'Events',
      };
}

/// Analytics v2: a sectioned screen navigated by a horizontal tab strip.
/// Month-scoped sections use the [AppTopBar] month pager; Events uses its own
/// event selector rendered inside the section.
class AnalyticsScreen extends ConsumerStatefulWidget {
  const AnalyticsScreen({super.key});

  @override
  ConsumerState<AnalyticsScreen> createState() => _AnalyticsScreenState();
}

class _AnalyticsScreenState extends ConsumerState<AnalyticsScreen> {
  /// Large enough that the user can't reach either edge in a session; each page
  /// index maps to a calendar-month offset from [_baseMonth].
  static const int _kInitialPage = 6000;

  AnalyticsSection _section = AnalyticsSection.category;
  DateTime _month = DateTime(DateTime.now().year, DateTime.now().month);
  late final DateTime _baseMonth;
  late final PageController _pageController;

  /// Section the in-progress FAB drag would switch to (drives the centred
  /// preview overlay); null when not dragging / below the arm threshold. A
  /// [ValueNotifier] (not setState) so the ~60fps drag updates rebuild only the
  /// small overlay, not the whole screen + PageView (R1).
  final ValueNotifier<AnalyticsSection?> _preview = ValueNotifier(null);

  @override
  void initState() {
    super.initState();
    _baseMonth = DateTime(_month.year, _month.month);
    _pageController = PageController(initialPage: _kInitialPage);
  }

  @override
  void dispose() {
    _pageController.dispose();
    _preview.dispose();
    super.dispose();
  }

  DateTime _monthForPage(int page) => DateTime(_baseMonth.year, _baseMonth.month + (page - _kInitialPage));

  void _changeMonth(int delta) {
    final target = (_pageController.page ?? _kInitialPage.toDouble()).round() + delta;
    _pageController.animateToPage(target, duration: const Duration(milliseconds: 280), curve: Curves.easeOut);
  }

  void _onPageChanged(int page) {
    setState(() => _month = _monthForPage(page));
  }

  void _selectSection(AnalyticsSection s) {
    if (s == _section) return;
    setState(() => _section = s);
  }

  void _onPreview(AnalyticsSection? s) => _preview.value = s;

  void _openSectionMenu(Translations? translations) {
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => _SectionMenu(
        current: _section,
        translations: translations,
        onSelect: (s) {
          Navigator.pop(ctx);
          _selectSection(s);
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    // Reload section data when returning to the Analytics tab, but only if
    // something was written meanwhile (BL-061): the screen stays mounted
    // across tabs, so invalidating the cached section providers is what forces
    // the refetch, and doing it unconditionally recomputed everything on every
    // visit. Watching the staleness tracker here also creates it on first
    // build, so it records writes from then on.
    final staleness = ref.watch(analyticsStalenessProvider);
    ref.listen(currentTabIndexProvider, (_, next) {
      if (next == 3 && staleness.consume()) invalidateAnalyticsSections(ref);
    });
    final translations = ref.watch(translationsProvider).asData?.value;
    final currency = ref.watch(profileStreamProvider).asData?.value.currency ?? 'EUR';

    return Scaffold(
      floatingActionButton: _SectionFab(
        section: _section,
        onTap: () => _openSectionMenu(translations),
        onSelect: _selectSection,
        onPreview: _onPreview,
      ),
      body: Stack(
        children: [
          Column(
            children: [
              if (_section.monthScoped)
                AppTopBar(
                  month: _month,
                  onChangeMonth: _changeMonth,
                  pageController: _pageController,
                  monthForPage: _monthForPage,
                  fallbackPage: _kInitialPage,
                  actions: [TopBarCircleButton(icon: LucideIcons.refreshCw300, onTap: _onRefresh, semanticLabel: translations?.t('a11y.refresh') ?? 'Refresh')],
                )
              else
                AppTopBar(
                  title: translations?.t(_section.labelKey()) ?? _section.fallbackLabel(),
                  actions: [TopBarCircleButton(icon: LucideIcons.refreshCw300, onTap: _onRefresh, semanticLabel: translations?.t('a11y.refresh') ?? 'Refresh')],
                ),
              Expanded(
                // Month-scoped sections live in a swipeable [PageView] (swipe
                // left/right = prev/next month, tracked by the header label).
                // Non-month sections (event selector) disable the swipe
                // and ignore the page index.
                child: PageView.builder(
                  controller: _pageController,
                  physics: _section.monthScoped ? null : const NeverScrollableScrollPhysics(),
                  onPageChanged: _onPageChanged,
                  itemBuilder: (context, index) {
                    final month = _section.monthScoped ? _monthForPage(index) : _month;
                    return _buildSection(month, currency, translations);
                  },
                ),
              ),
            ],
          ),
          // Centred preview of the section a FAB drag would switch to. Only
          // this overlay rebuilds as the drag updates _preview (R1).
          Positioned.fill(
            child: IgnorePointer(
              child: Center(
                child: ValueListenableBuilder<AnalyticsSection?>(
                  valueListenable: _preview,
                  builder: (context, preview, _) => AnimatedSwitcher(
                    duration: const Duration(milliseconds: 140),
                    transitionBuilder: (child, anim) =>
                        ScaleTransition(scale: Tween(begin: 0.9, end: 1.0).animate(anim), child: FadeTransition(opacity: anim, child: child)),
                    child: preview == null
                        ? const SizedBox.shrink(key: ValueKey('none'))
                        : _SectionPreviewCard(
                            key: ValueKey(preview),
                            section: preview,
                            label: translations?.t(preview.labelKey()) ?? preview.fallbackLabel(),
                          ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSection(DateTime month, String currency, Translations? translations) {
    switch (_section) {
      case AnalyticsSection.category:
        return _CategorySection(month: month, currency: currency);
      case AnalyticsSection.tags:
        return _TagsSection(month: month, currency: currency);
      case AnalyticsSection.budgets:
        return BudgetsSection(month: month, currency: currency);
      case AnalyticsSection.events:
        return EventsSection(currency: currency);
    }
  }

  Future<void> _onRefresh() async {
    ref.read(hapticsProvider).light();
    ref.read(analyticsStalenessProvider).consume();
    invalidateAnalyticsSections(ref);
  }
}

/// Section-navigation FAB with two drag gestures:
/// - **vertical** steps through every section one at a time (up = next, down =
///   previous), and
/// - **horizontal left** toggles between the two **preferred** sections
///   (Categories ↔ Tags).
///
/// Tap opens the [_SectionMenu]. The vertical/horizontal recognizers are
/// distinct so a drag commits to one axis; neither collides with the body's own
/// horizontal month swipe (that lives in the [PageView], not on the FAB).
class _SectionFab extends ConsumerStatefulWidget {
  const _SectionFab({
    required this.section,
    required this.onTap,
    required this.onSelect,
    required this.onPreview,
  });

  final AnalyticsSection section;
  final VoidCallback onTap;
  final ValueChanged<AnalyticsSection> onSelect;

  /// Reports the section a live drag would switch to (null when the drag is
  /// below the arm threshold or has ended) so the parent can show a preview.
  final ValueChanged<AnalyticsSection?> onPreview;

  @override
  ConsumerState<_SectionFab> createState() => _SectionFabState();
}

enum _DragAxis { none, vertical, horizontal }

class _SectionFabState extends ConsumerState<_SectionFab> with SingleTickerProviderStateMixin {
  /// Signed drag distance past this (in either sense) arms a switch.
  static const double _kDragStep = 24;

  /// The FAB follows the finger ever more slowly, never past this.
  static const double _kMaxFollow = 28;

  /// Slightly underdamped: a small settle when the FAB goes home.
  static final _spring = SpringDescription.withDampingRatio(mass: 1, stiffness: 420, ratio: 0.8);

  /// Offset of the FAB along [_followAxis], in px. Moves on its own, without
  /// rebuilding the button.
  late final _follow = AnimationController.unbounded(vsync: this);

  /// Axis of the last drag, kept while the FAB springs home.
  _DragAxis _followAxis = _DragAxis.vertical;

  /// The two preferred sections, in order — the horizontal-drag toggle pair.
  static final List<AnalyticsSection> _preferred =
      AnalyticsSection.values.where((s) => s.preferred).toList();

  _DragAxis _axis = _DragAxis.none;

  /// Signed distance along the active axis (dy for vertical, dx for horizontal).
  double _drag = 0;

  bool get _dragging => _axis != _DragAxis.none;

  @override
  void dispose() {
    _follow.dispose();
    super.dispose();
  }

  AnalyticsSection _sectionAt(int offset) {
    const values = AnalyticsSection.values;
    final i = (widget.section.index + offset) % values.length;
    return values[i < 0 ? i + values.length : i];
  }

  /// The other preferred section (defaults to the first preferred when the
  /// current section isn't one of the pair).
  AnalyticsSection get _otherPreferred =>
      widget.section == _preferred.first ? _preferred.last : _preferred.first;

  /// The section the current drag would land on; equals the current section
  /// while below the arm threshold (so the FAB shows its own icon).
  AnalyticsSection get _target {
    if (_axis == _DragAxis.vertical) {
      if (_drag <= -_kDragStep) return _sectionAt(1); // up → next
      if (_drag >= _kDragStep) return _sectionAt(-1); // down → previous
    } else if (_axis == _DragAxis.horizontal) {
      if (_drag <= -_kDragStep) return _otherPreferred; // left → toggle preferred
    }
    return widget.section;
  }

  void _start(_DragAxis axis) {
    ref.read(hapticsProvider).light();
    _follow.value = 0;
    setState(() {
      _axis = _followAxis = axis;
      _drag = 0;
    });
    _emitPreview();
  }

  void _update(double delta) {
    final before = _target;
    _drag += delta;
    _follow.value = _kMaxFollow * _drag / (_drag.abs() + _kMaxFollow);
    // The button only looks different when the target changes.
    if (_target == before) return;
    ref.read(hapticsProvider).selection();
    setState(() {});
    _emitPreview();
  }

  void _end({bool cancelled = false}) {
    if (!_dragging) return;
    final target = cancelled ? widget.section : _target;
    setState(() {
      _axis = _DragAxis.none;
      _drag = 0;
    });
    _emitPreview();
    if (MediaQuery.disableAnimationsOf(context)) {
      _follow.value = 0;
    } else {
      _follow.animateWith(SpringSimulation(_spring, _follow.value, 0, 0));
    }
    if (target != widget.section) widget.onSelect(target);
  }

  /// Push the current preview target up to the parent (null when not armed).
  void _emitPreview() {
    final t = _target;
    widget.onPreview(_dragging && t != widget.section ? t : null);
  }

  @override
  Widget build(BuildContext context) {
    final armed = _target != widget.section;
    // Repaint boundaries (BL-070): the outer one stops the per-frame drag
    // translation from repainting the screen behind (charts included); the
    // inner one lets the translated FAB reuse its recorded layer.
    return RepaintBoundary(
      child: GestureDetector(
      onVerticalDragStart: (_) => _start(_DragAxis.vertical),
      onVerticalDragUpdate: (d) => _update(d.delta.dy),
      onVerticalDragEnd: (_) => _end(),
      onVerticalDragCancel: () => _end(cancelled: true),
      onHorizontalDragStart: (_) => _start(_DragAxis.horizontal),
      onHorizontalDragUpdate: (d) => _update(d.delta.dx),
      onHorizontalDragEnd: (_) => _end(),
      onHorizontalDragCancel: () => _end(cancelled: true),
      child: AnimatedScale(
        scale: armed ? 1.12 : 1,
        duration: const Duration(milliseconds: 120),
        curve: Curves.easeOut,
        child: AnimatedBuilder(
          animation: _follow,
          builder: (context, child) => Transform.translate(
            offset: _followAxis == _DragAxis.horizontal ? Offset(_follow.value, 0) : Offset(0, _follow.value),
            child: child,
          ),
          child: RepaintBoundary(
            child: FloatingActionButton(
            onPressed: widget.onTap,
            // No hero: sibling tab FABs stay mounted at once (StatefulShell), so
            // a shared default hero tag collides on route transitions.
            heroTag: null,
            child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 120),
              transitionBuilder: (child, anim) => ScaleTransition(scale: anim, child: FadeTransition(opacity: anim, child: child)),
              child: Icon(
                (_dragging ? _target : widget.section).icon,
                key: ValueKey(_dragging ? _target : widget.section),
              ),
            ),
          ),
          ),
        ),
      ),
      ),
    );
  }
}

/// Centred floating card shown while a FAB drag is armed, previewing the
/// section it will switch to (icon + name). Uses the app's `surface` (auto
/// light/dark) with the hairline `borderSoft`.
class _SectionPreviewCard extends StatelessWidget {
  const _SectionPreviewCard({super.key, required this.section, required this.label});

  final AnalyticsSection section;
  final String label;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xl, vertical: AppSpacing.lg),
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: BorderRadius.circular(AppDimens.radiusPanel),
        border: Border.all(color: colors.borderSoft),
        boxShadow: AppShadows.card(colors),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(section.icon, size: 40, color: colors.text),
          const SizedBox(height: AppSpacing.smMd),
          Text(
            label,
            style: Theme.of(context).textTheme.titleMedium!.copyWith(
                  color: colors.text,
                  fontWeight: FontWeight.w700,
                ),
          ),
        ],
      ),
    );
  }
}

/// Bottom-sheet list of every section, opened by tapping the [_SectionFab].
/// Preferred sections carry a star; the current one is highlighted.
class _SectionMenu extends StatelessWidget {
  const _SectionMenu({required this.current, required this.translations, required this.onSelect});

  final AnalyticsSection current;
  final Translations? translations;
  final ValueChanged<AnalyticsSection> onSelect;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    return SafeArea(
      top: false,
      child: ListView(
        shrinkWrap: true,
        padding: const EdgeInsets.only(bottom: AppSpacing.md),
        children: [
          for (final s in AnalyticsSection.values)
            _SectionMenuRow(
              label: translations?.t(s.labelKey()) ?? s.fallbackLabel(),
              icon: s.icon,
              selected: s == current,
              preferred: s.preferred,
              colors: colors,
              onTap: () => onSelect(s),
            ),
        ],
      ),
    );
  }
}

class _SectionMenuRow extends StatelessWidget {
  const _SectionMenuRow({
    required this.label,
    required this.icon,
    required this.selected,
    required this.preferred,
    required this.colors,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final bool selected;
  final bool preferred;
  final AppColors colors;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return ListTile(
      selected: selected,
      selectedTileColor: colors.surfaceAlt,
      leading: Icon(
        icon,
        size: 18,
        color: preferred ? context.semanticColors.savings : colors.textMuted,
      ),
      title: Text(
        label,
        style: Theme.of(context).textTheme.bodyLarge!.copyWith(
              color: selected ? colors.text : colors.textMuted,
              fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
            ),
      ),
      trailing: selected ? Icon(LucideIcons.check300, size: 18, color: colors.accent) : null,
      onTap: onTap,
    );
  }
}

// ---------------------------------------------------------------------------
// Preferred views: Category + Tags (ported from Analytics v1 onto the v2 engine)
// ---------------------------------------------------------------------------

/// Root category level: donut of the root categories with the month total in
/// the hole, then a breakdown card. Any slice or row opens its detail
/// ([CategoryDetailScreen]: subcategories + transactions).
class _CategorySection extends ConsumerWidget {
  const _CategorySection({required this.month, required this.currency});

  final DateTime month;
  final String currency;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final args = (month: month, currency: currency, parentId: null);
    return ref.watch(categorySectionProvider(args)).when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (_, _) => ErrorRetry(
        onRetry: () => ref.invalidate(categorySectionProvider(args)),
        message: ref.read(translationsProvider).asData?.value.t('analytics.error_section') ?? 'Could not load this section.',
      ),
      data: (data) {
        final colors = context.appColors;
        final t = data.translations;
        final total = data.slices.fold<int>(0, (s, e) => s + e.amountCents);
        final count = data.slices.fold<int>(0, (s, e) => s + e.count);

        if (data.slices.isEmpty) {
          return EmptyState(t.t('analytics.empty_category'));
        }

        void open(int i) {
          final c = data.categoryById[data.slices[i].categoryId];
          if (c != null) CategoryDetailScreen.push(context, month: month, currency: currency, breadcrumb: [c]);
        }

        return ListView(
          padding: const EdgeInsets.fromLTRB(AppSpacing.md, 0, AppSpacing.md, AppSpacing.fabClearance),
          children: [
            AppCard.large(
              padding: const EdgeInsets.all(AppSpacing.lg),
              child: Stack(
                children: [
                  DonutChart(
                    slices: [
                      for (var i = 0; i < data.slices.length; i++)
                        DonutSlice(
                          color: AppDataColors.cycle[i % AppDataColors.cycle.length],
                          value: data.slices[i].amountCents.toDouble(),
                          drillable: true,
                        ),
                    ],
                    center: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(t.t('analytics.total_label'), style: appHeaderStyle(colors)),
                        const SizedBox(height: 2),
                        AmountText(amountCents: total, currency: currency, style: appDisplay(colors, fontSize: 24)),
                        const SizedBox(height: 2),
                        Text(
                          transactionCountLabel(t, count),
                          style: Theme.of(context).textTheme.bodySmall!.copyWith(color: colors.textMuted),
                        ),
                      ],
                    ),
                    onTap: open,
                  ),
                  Positioned(
                    top: 0,
                    right: 0,
                    child: StatInfoButton(
                      title: t.t(AnalyticsSection.category.labelKey()),
                      body: t.t('analytics_info.category_donut'),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: AppSpacing.smMd),
            BreakdownCard(rows: [
              for (var i = 0; i < data.slices.length; i++)
                BreakdownRow(
                  color: AppDataColors.cycle[i % AppDataColors.cycle.length],
                  label: data.labels[data.slices[i].categoryId] ?? '',
                  amount: formatAmount(data.slices[i].amountCents, currency),
                  share: total == 0 ? 0 : data.slices[i].amountCents / total,
                  meta: transactionCountLabel(t, data.slices[i].count),
                  onTap: () => open(i),
                ),
            ]),
          ],
        );
      },
    );
  }
}

/// Tag donut + breakdown card; any slice or row opens its [TagDetailScreen].
class _TagsSection extends ConsumerWidget {
  const _TagsSection({required this.month, required this.currency});

  final DateTime month;
  final String currency;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final args = (month: month, currency: currency);
    return ref.watch(tagSectionProvider(args)).when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (_, _) => ErrorRetry(
        onRetry: () => ref.invalidate(tagSectionProvider(args)),
        message: ref.read(translationsProvider).asData?.value.t('analytics.error_section') ?? 'Could not load this section.',
      ),
      data: (data) {
        final colors = context.appColors;
        final t = data.translations;
        if (data.slices.isEmpty) {
          return EmptyState(t.t('analytics.empty_tag'));
        }
        final total = data.slices.fold<int>(0, (s, e) => s + e.amountCents.abs());

        void open(int i) {
          final slice = data.slices[i];
          TagDetailScreen.push(context, month: month, currency: currency, tagId: slice.tagId, label: data.labels[slice.tagId] ?? '');
        }

        return ListView(
          padding: const EdgeInsets.fromLTRB(AppSpacing.md, 0, AppSpacing.md, AppSpacing.fabClearance),
          children: [
            AppCard.large(
              padding: const EdgeInsets.all(AppSpacing.lg),
              child: Stack(
                children: [
                  DonutChart(
                    slices: [
                      for (var i = 0; i < data.slices.length; i++)
                        DonutSlice(
                          color: AppDataColors.cycle[i % AppDataColors.cycle.length],
                          value: data.slices[i].amountCents.toDouble(),
                          drillable: true,
                        ),
                    ],
                    center: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(t.t('analytics.tags_label'), style: appHeaderStyle(colors)),
                        const SizedBox(height: 2),
                        AmountText(amountCents: total, currency: currency, style: appDisplay(colors, fontSize: 22)),
                      ],
                    ),
                    onTap: open,
                  ),
                  Positioned(
                    top: 0,
                    right: 0,
                    child: StatInfoButton(
                      title: t.t(AnalyticsSection.tags.labelKey()),
                      body: t.t('analytics_info.tags_donut'),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: AppSpacing.smMd),
            BreakdownCard(rows: [
              for (var i = 0; i < data.slices.length; i++)
                BreakdownRow(
                  color: AppDataColors.cycle[i % AppDataColors.cycle.length],
                  label: data.labels[data.slices[i].tagId] ?? '',
                  amount: formatAmount(data.slices[i].amountCents, currency),
                  share: total == 0 ? 0 : data.slices[i].amountCents.abs() / total,
                  // Savings aren't spending: shown apart, outside the donut.
                  meta: [
                    transactionCountLabel(t, data.slices[i].count),
                    if (data.slices[i].savingsCents != 0)
                      '${t.t('expenses.type_ahorro')}: ${formatAmount(data.slices[i].savingsCents, currency)}',
                  ].join('  ·  '),
                  onTap: () => open(i),
                ),
            ]),
            Padding(
              padding: const EdgeInsets.fromLTRB(AppSpacing.xs, AppSpacing.smMd, AppSpacing.xs, 0),
              child: Text(
                t.t('analytics.tag_disclaimer'),
                style: Theme.of(context).textTheme.bodySmall!.copyWith(fontStyle: FontStyle.italic, color: colors.textMuted),
              ),
            ),
          ],
        );
      },
    );
  }
}
