import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/haptics/haptics.dart';
import '../../core/i18n/translations.dart';
import '../../core/providers/app_providers.dart';
import '../../core/providers/fab_side.dart';
import '../../core/theme/app_theme.dart';
import '../../domain/repositories/analytics/analytics_history.dart';
import '../../domain/repositories/wish_repository.dart';
import '../widgets/app_top_bar.dart';
import '../widgets/canut_art.dart';
import '../widgets/category_color.dart';
import '../widgets/charts/analytics_widgets.dart';
import '../widgets/charts/breakdown_row.dart';
import '../widgets/charts/split_bar.dart';
import '../widgets/empty_state.dart';
import '../widgets/error_retry.dart';
import '../widgets/section_surface.dart';
import '../widgets/wish_preview.dart';
import 'analytics/analytics_data_providers.dart';
import 'analytics/analytics_detail.dart';
import 'analytics/analytics_sections.dart';
import 'analytics/spending_header.dart';

/// The Analytics sections, in tab-strip order. Category and Tags are the
/// preferred (default) views and come first.
enum AnalyticsSection {
  category,
  tags,
  events,
}

extension AnalyticsSectionMeta on AnalyticsSection {
  bool get preferred => this == AnalyticsSection.category || this == AnalyticsSection.tags;

  /// Whether this section is scoped to a single month: the header shows the
  /// month pager and the body swipes between months. Events aren't, so it
  /// shows its title.
  bool get monthScoped => this != AnalyticsSection.events;

  String labelKey() => switch (this) {
        AnalyticsSection.category => 'analytics.section_category',
        AnalyticsSection.tags => 'analytics.section_tags',
        AnalyticsSection.events => 'analytics.section_events',
      };

  IconData get icon => switch (this) {
        AnalyticsSection.category => LucideIcons.chartPie300,
        AnalyticsSection.tags => LucideIcons.tag300,
        AnalyticsSection.events => LucideIcons.calendar300,
      };

  String fallbackLabel() => switch (this) {
        AnalyticsSection.category => 'Categories',
        AnalyticsSection.tags => 'Tags',
        AnalyticsSection.events => 'Events',
      };
}

/// Analytics: a sectioned screen navigated by a floating button. Month-scoped
/// sections use the [AppTopBar] month pager; Events lists them all.
class AnalyticsScreen extends ConsumerStatefulWidget {
  const AnalyticsScreen({super.key});

  @override
  ConsumerState<AnalyticsScreen> createState() => _AnalyticsScreenState();
}

class _AnalyticsScreenState extends ConsumerState<AnalyticsScreen> with SingleTickerProviderStateMixin {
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

  /// Raises the coin stacks once, the first time there is something to show.
  late final AnimationController _growth =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 1000));

  late final _view = _MonthView(growth: _growth, onShown: _grow, onMonth: _goToMonth, onRefresh: _onRefresh);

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
    _growth.dispose();
    super.dispose();
  }

  DateTime _monthForPage(int page) => DateTime(_baseMonth.year, _baseMonth.month + (page - _kInitialPage));

  void _changeMonth(int delta) {
    final target = (_pageController.page ?? _kInitialPage.toDouble()).round() + delta;
    _pageController.animateToPage(target, duration: const Duration(milliseconds: 280), curve: Curves.easeOut);
  }

  void _goToMonth(DateTime month) =>
      _changeMonth((month.year - _month.year) * 12 + month.month - _month.month);

  void _grow() {
    if (!_growth.isDismissed) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_growth.isDismissed) return;
      MediaQuery.disableAnimationsOf(context) ? _growth.value = 1 : _growth.forward();
    });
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

    final onLeft = ref.watch(sectionFabOnLeftProvider);
    final sky = skyOf(context);

    return Scaffold(
      floatingActionButtonLocation:
          onLeft ? FloatingActionButtonLocation.startFloat : FloatingActionButtonLocation.endFloat,
      // The button travels across by itself, from where the finger leaves it.
      floatingActionButtonAnimator: FloatingActionButtonAnimator.noAnimation,
      floatingActionButton: _SectionFab(
        section: _section,
        onLeft: onLeft,
        onMove: (left) => ref.read(sectionFabOnLeftProvider.notifier).set(left),
        onTap: () => _openSectionMenu(translations),
        onSelect: _selectSection,
        onPreview: _onPreview,
      ),
      // Always across from the section button, wherever that one is.
      body: WithWishPreviewButton(
        onLeft: !onLeft,
        child: Stack(
        children: [
          Column(
            children: [
              SectionSurface(
                color: sky.bg,
                child: Theme(
                  data: AppTheme.onHero(Theme.of(context), sky),
                  child: _section.monthScoped
                      ? AppTopBar(
                          month: _month,
                          onChangeMonth: _changeMonth,
                          pageController: _pageController,
                          monthForPage: _monthForPage,
                        )
                      : AppTopBar(title: translations?.t(_section.labelKey()) ?? _section.fallbackLabel()),
                ),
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
                    if (_section.monthScoped) {
                      return _MonthSection(
                        key: ValueKey(month),
                        month: month,
                        currency: currency,
                        section: _section,
                        view: _view,
                      );
                    }
                    return RefreshIndicator(
                      onRefresh: _onRefresh,
                      edgeOffset: AppSpacing.md,
                      color: context.appColors.accent,
                      backgroundColor: context.appColors.surface,
                      child: EventsSection(currency: currency),
                    );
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
      ),
    );
  }

  Future<void> _onRefresh() async {
    ref.read(hapticsProvider).light();
    ref.read(analyticsStalenessProvider).consume();
    invalidateAnalyticsSections(ref);
  }
}

/// Section-navigation FAB. Tap opens the [_SectionMenu]; dragging it:
/// - **vertically** steps through every section one at a time (up = next, down =
///   previous);
/// - **a little towards the other side** toggles between the two **preferred**
///   sections (Categories ↔ Tags);
/// - **past the middle of the screen** moves the button to that side, where it
///   stays.
///
/// The vertical/horizontal recognizers are distinct so a drag commits to one
/// axis; neither collides with the body's own horizontal month swipe (that lives
/// in the [PageView], not on the FAB).
class _SectionFab extends ConsumerStatefulWidget {
  const _SectionFab({
    required this.section,
    required this.onLeft,
    required this.onMove,
    required this.onTap,
    required this.onSelect,
    required this.onPreview,
  });

  final AnalyticsSection section;
  final bool onLeft;

  /// Asks for the button to live on the left, or on the right.
  final ValueChanged<bool> onMove;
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

  /// Vertically, and beyond its side, the FAB follows the finger ever more
  /// slowly and never past this.
  static const double _kMaxFollow = 28;

  static const double _kSize = 56;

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

  /// Whether the finger is past the middle of the screen, on the other side.
  bool _crossed = false;

  bool get _dragging => _axis != _DragAxis.none;

  /// Sense of the other side.
  int get _across => widget.onLeft ? 1 : -1;

  /// Between the places it has on each side.
  double get _travel => MediaQuery.sizeOf(context).width - _kSize - 2 * kFloatingActionButtonMargin;

  @override
  void dispose() {
    _follow.dispose();
    super.dispose();
  }

  AnalyticsSection _sectionAt(int offset) {
    const values = AnalyticsSection.values;
    return values[(widget.section.index + offset) % values.length];
  }

  /// The other preferred section (defaults to the first preferred when the
  /// current section isn't one of the pair).
  AnalyticsSection get _otherPreferred =>
      widget.section == _preferred.first ? _preferred.last : _preferred.first;

  /// The section the current drag would land on; equals the current section
  /// while below the arm threshold, or past the middle (so the FAB shows its
  /// own icon).
  AnalyticsSection get _target {
    if (_axis == _DragAxis.vertical) {
      if (_drag <= -_kDragStep) return _sectionAt(1); // up → next
      if (_drag >= _kDragStep) return _sectionAt(-1); // down → previous
    } else if (_axis == _DragAxis.horizontal && !_crossed) {
      if (_drag * _across >= _kDragStep) return _otherPreferred;
    }
    return widget.section;
  }

  void _start(_DragAxis axis) {
    ref.read(hapticsProvider).light();
    _follow.value = 0;
    setState(() {
      _axis = _followAxis = axis;
      _drag = 0;
      _crossed = false;
    });
    _emitPreview();
  }

  static double _resisted(double drag) => _kMaxFollow * drag / (drag.abs() + _kMaxFollow);

  void _update(DragUpdateDetails details) {
    final before = (_target, _crossed);
    if (_axis == _DragAxis.vertical) {
      _drag += details.delta.dy;
      _follow.value = _resisted(_drag);
    } else {
      _drag += details.delta.dx;
      // With the finger from one side to the other, and hardly beyond.
      final along = _drag * _across;
      final reach = along.clamp(0.0, _travel);
      _follow.value = _across * (reach + _resisted(along - reach));
      final middle = MediaQuery.sizeOf(context).width / 2;
      _crossed = widget.onLeft ? details.globalPosition.dx > middle : details.globalPosition.dx < middle;
    }
    // The button only looks different when the target changes.
    if ((_target, _crossed) == before) return;
    ref.read(hapticsProvider).selection();
    setState(() {});
    _emitPreview();
  }

  void _end({double velocity = 0, bool cancelled = false}) {
    if (!_dragging) return;
    final target = cancelled ? widget.section : _target;
    final moves = _crossed && !cancelled;
    if (moves) {
      // Its new place is home from now on: same spot on screen, measured from
      // the other side.
      _follow.value -= _across * _travel;
      widget.onMove(!widget.onLeft);
    }
    setState(() {
      _axis = _DragAxis.none;
      _drag = 0;
      _crossed = false;
    });
    _emitPreview();
    if (MediaQuery.disableAnimationsOf(context)) {
      _follow.value = 0;
    } else {
      _follow.animateWith(SpringSimulation(_spring, _follow.value, 0, moves ? velocity : 0));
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
      onVerticalDragUpdate: _update,
      onVerticalDragEnd: (_) => _end(),
      onVerticalDragCancel: () => _end(cancelled: true),
      onHorizontalDragStart: (_) => _start(_DragAxis.horizontal),
      onHorizontalDragUpdate: _update,
      onHorizontalDragEnd: (d) => _end(velocity: d.primaryVelocity ?? 0),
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

/// Bottom-sheet list of every section, opened by tapping the [_SectionFab];
/// the current one is highlighted.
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
    required this.colors,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final bool selected;
  final AppColors colors;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return ListTile(
      minTileHeight: 56,
      contentPadding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg),
      selected: selected,
      leading: Icon(icon, size: 20, color: selected ? colors.text : colors.textMuted),
      title: Text(
        label,
        style: selected
            ? Theme.of(context).textTheme.labelLarge
            : Theme.of(context).textTheme.bodyLarge!.copyWith(color: colors.textMuted),
      ),
      trailing: selected ? Icon(LucideIcons.check300, size: 20, color: colors.accent) : null,
      onTap: onTap,
    );
  }
}

/// Page of a month: the sky header with its spending, then its [content].
class _MonthSection extends ConsumerWidget {
  const _MonthSection({super.key, required this.month, required this.currency, required this.view, required this.section});

  final DateTime month;
  final String currency;
  final _MonthView view;
  final AnalyticsSection section;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final args = (month: month, currency: currency);
    final categoryArgs = (month: month, currency: currency, parentId: null);
    final t = ref.watch(translationsProvider).asData?.value;
    final history = ref.watch(spendingHistoryProvider(args));
    final byCategory = section == AnalyticsSection.category;
    final data = byCategory ? ref.watch(categorySectionProvider(categoryArgs)) : ref.watch(tagSectionProvider(args));

    final wishes = ref.watch(wishPreviewProvider).inMonth(month);

    if (history.hasValue) view.onShown();

    final List<Widget> content;
    if (history.hasError || data.hasError) {
      content = [
        SliverFillRemaining(
          hasScrollBody: false,
          child: ErrorRetry(
            onRetry: () {
              ref.invalidate(spendingHistoryProvider(args));
              byCategory ? ref.invalidate(categorySectionProvider(categoryArgs)) : ref.invalidate(tagSectionProvider(args));
            },
            message: t?.t('analytics.error_section') ?? 'Could not load this section.',
          ),
        ),
      ];
    } else if (!history.hasValue || !data.hasValue) {
      content = const [
        SliverFillRemaining(hasScrollBody: false, child: Center(child: CircularProgressIndicator())),
      ];
    } else {
      final rows = switch (data.value) {
        final CategorySectionData d => _categoryRows(context, ref, d, history.value!, wishes),
        final TagSectionData d => _tagRows(context, d, wishes, ref.watch(tagLabelsProvider).valueOrNull ?? const {}),
        _ => const <Widget>[],
      };
      content = [
        if (rows.isEmpty)
          SliverPadding(
            padding: const EdgeInsets.only(bottom: AppSpacing.xxl),
            sliver: SliverFillRemaining(
              hasScrollBody: false,
              child: EmptyState(
                t?.t(byCategory ? 'analytics.empty_category' : 'analytics.empty_tag') ?? '',
                scene: CanutScene.empty,
              ),
            ),
          )
        else
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(AppSpacing.md, AppSpacing.sm, AppSpacing.md, AppSpacing.fabClearance),
            sliver: SliverList.list(children: rows),
          ),
      ];
    }

    return RefreshIndicator(
      onRefresh: view.onRefresh,
      edgeOffset: SpendingHeader.heightOf(context, withWishes: !wishes.isEmpty),
      color: context.appColors.accent,
      backgroundColor: context.appColors.surface,
      child: CustomScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        slivers: [
          SpendingHeader(
            history: history.valueOrNull,
            wishes: wishes,
            currency: currency,
            translations: t,
            growth: view.growth,
            onMonth: view.onMonth,
          ),
          ...content,
        ],
      ),
    );
  }

  /// What moved the most, then every category. What the categories leave out closes the list, so that it adds up
  /// to the header's figure. The [wishes] go beside it all, in gold.
  List<Widget> _categoryRows(
    BuildContext context,
    WidgetRef ref,
    CategorySectionData data,
    SpendingHistory history,
    WishPreview wishes,
  ) {
    final t = data.translations;
    final colors = ref.watch(categoryColorsProvider);
    final uncategorized = history.uncategorized;
    final changes = history.changes(data.subtrees);
    if (data.slices.isEmpty && uncategorized == 0 && changes.isEmpty && wishes.isEmpty) return const [];
    final total = data.slices.fold<int>(0, (s, e) => s + e.amountCents) + uncategorized;
    double shareOf(int cents) => total == 0 ? 0 : cents / total;
    Color colorOf(String id) => colors[id]?.colorIn(context) ?? context.dataColors.rest;
    final spentIn = {for (final slice in data.slices) slice.categoryId};

    return [
      if (changes.isNotEmpty) ...[
        Padding(
          padding: const EdgeInsets.fromLTRB(AppSpacing.sm, AppSpacing.md, AppSpacing.sm, AppSpacing.xs),
          child: Text(t.t('analytics.changes'), style: Theme.of(context).textTheme.bodySmall),
        ),
        for (final (id, change) in changes)
          _ChangeLine(
            name: data.labels[id] ?? '',
            text: t
                .t(change > 0 ? 'analytics.change_more' : 'analytics.change_less')
                .replaceAll('{{amount}}', formatAmount(change.abs(), currency)),
          ),
      ],
      if (data.slices.isNotEmpty || uncategorized != 0 || !wishes.isEmpty) ...[
        DetailSectionHeader(t.t('analytics.section_category'), info: t.t('analytics_info.category_split')),
        Padding(
          padding: const EdgeInsets.fromLTRB(AppSpacing.sm, AppSpacing.xs, AppSpacing.sm, AppSpacing.smMd),
          child: SplitBar([
            for (final slice in data.slices) (slice.amountCents, colorOf(slice.categoryId)),
            if (uncategorized > 0) (uncategorized, context.dataColors.rest),
            if (!wishes.isEmpty) (wishes.total, context.wishColors.fill),
          ]),
        ),
        for (final slice in data.slices)
          BreakdownRow(
            color: colorOf(slice.categoryId),
            label: data.labels[slice.categoryId] ?? '',
            amount: formatAmount(slice.amountCents, currency),
            share: shareOf(slice.amountCents),
            preview: _added(wishes.inCategory(slice.categoryId)),
            onTap: () {
              final category = data.categoryById[slice.categoryId];
              if (category == null) return;
              CategoryDetailScreen.push(context, month: month, currency: currency, breadcrumb: [category]);
            },
          ),
        // Without spending yet, but with a wish.
        for (final MapEntry(key: id, value: label) in data.labels.entries)
          if (!spentIn.contains(id) && wishes.inCategory(id) > 0)
            BreakdownRow(
              color: colorOf(id),
              label: label,
              amount: formatAmount(0, currency),
              preview: _added(wishes.inCategory(id)),
            ),
        if (uncategorized != 0 || wishes.uncategorized > 0)
          BreakdownRow(
            color: context.dataColors.rest,
            label: t.t('analytics.no_category'),
            amount: formatAmount(uncategorized, currency),
            share: shareOf(uncategorized),
            preview: _added(wishes.uncategorized),
          ),
      ],
      if (history.refunds != 0)
        BreakdownRow(
          // Not a part of the bar: only the dot's place, to line up the names.
          color: Colors.transparent,
          label: t.t('analytics.refunds'),
          amount: formatAmount(-history.refunds, currency),
        ),
    ];
  }

  /// "+249,00 €", or null without wishes.
  String? _added(int cents) => cents == 0 ? null : '+${formatAmount(cents, currency)}';

  List<Widget> _tagRows(
    BuildContext context,
    TagSectionData data,
    WishPreview wishes,
    Map<String, String> tagLabels,
  ) {
    if (data.slices.isEmpty && wishes.tagIds.isEmpty) return const [];
    final used = {for (final slice in data.slices) slice.tagId};
    final t = data.translations;
    final palette = context.dataColors;
    final own = palette.series.length;
    final total = data.slices.fold<int>(0, (s, e) => s + e.amountCents.abs());
    final rest = data.slices.skip(own).fold<int>(0, (s, e) => s + e.amountCents.abs());
    return [
      DetailSectionHeader(t.t('analytics.section_tags'), info: t.t('analytics_info.tags_split')),
      Padding(
        padding: const EdgeInsets.fromLTRB(AppSpacing.sm, AppSpacing.xs, AppSpacing.sm, AppSpacing.smMd),
        child: SplitBar([
          for (final (i, slice) in data.slices.take(own).indexed) (slice.amountCents.abs(), palette.series[i]),
          if (rest > 0) (rest, palette.rest),
          if (wishes.tagIds.isNotEmpty)
            (wishes.tagIds.fold(0, (sum, id) => sum + wishes.withTag(id)), context.wishColors.fill),
        ]),
      ),
      for (final (i, slice) in data.slices.indexed)
        BreakdownRow(
          color: palette.at(i),
          label: data.labels[slice.tagId] ?? '',
          amount: formatAmount(slice.amountCents, currency),
          share: total == 0 ? 0 : slice.amountCents.abs() / total,
          preview: _added(wishes.withTag(slice.tagId)),
          // Savings aren't spending: shown apart, outside the bar.
          meta: [
            transactionCountLabel(t, slice.count),
            if (slice.savingsCents != 0)
              '${t.t('expenses.type_ahorro')}: ${formatAmount(slice.savingsCents, currency)}',
          ].join(' · '),
          onTap: () => TagDetailScreen.push(
            context,
            month: month,
            currency: currency,
            tagId: slice.tagId,
            label: data.labels[slice.tagId] ?? '',
          ),
        ),
      for (final id in wishes.tagIds.difference(used))
        BreakdownRow(
          color: palette.rest,
          label: tagLabels[id] ?? '',
          amount: formatAmount(0, currency),
          preview: _added(wishes.withTag(id)),
        ),
      Padding(
        padding: const EdgeInsets.fromLTRB(AppSpacing.sm, AppSpacing.md, AppSpacing.sm, 0),
        child: Text(t.t('analytics.tag_disclaimer'), style: Theme.of(context).textTheme.bodySmall),
      ),
    ];
  }
}

/// What a month's page needs from the screen.
class _MonthView {
  const _MonthView({required this.growth, required this.onShown, required this.onMonth, required this.onRefresh});

  final Animation<double> growth;

  /// The figures are on screen: the bars may rise.
  final VoidCallback onShown;
  final ValueChanged<DateTime> onMonth;
  final Future<void> Function() onRefresh;
}

/// One category that is away from its average.
class _ChangeLine extends StatelessWidget {
  const _ChangeLine({required this.name, required this.text});

  final String name;
  final String text;

  @override
  Widget build(BuildContext context) {
    final style = Theme.of(context).textTheme.labelLarge!;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.sm, vertical: AppSpacing.xs),
      // The amount goes under a name it doesn't fit beside.
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        spacing: AppSpacing.md,
        children: [
          Text(name, maxLines: 1, overflow: TextOverflow.ellipsis, style: style),
          Text(text, style: style.copyWith(fontFeatures: const [FontFeature.tabularFigures()])),
        ],
      ),
    );
  }
}
