import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../core/format/date.dart';
import '../../core/haptics/haptics.dart';
import '../../core/i18n/translations.dart';
import '../../core/providers/app_providers.dart';
import '../../core/theme/app_theme.dart';

/// Shared top header (mock: `px-6` row, `justify-between`). Left side is either
/// a month pager (month name + chevrons) or a display title; the right
/// side is the investments button and a settings gear. Extra [actions] sit
/// just before them. In selection mode it swaps to a count + clear/delete
/// row.
///
/// Style-only replacement for the old `MonthHeaderBar` — no Material `AppBar`
/// on the tab screens anymore; this lives inside the body.
class AppTopBar extends ConsumerWidget {
  const AppTopBar({
    super.key,
    this.month,
    this.onChangeMonth,
    this.pageController,
    this.monthForPage,
    this.title,
    this.onBack,
    this.actions = const [],
    this.selectionCount = 0,
    this.onClearSelection,
    this.onDeleteSelection,
    this.showSettings = true,
  });

  /// When set (with [onChangeMonth]), the left side shows the month pager.
  final DateTime? month;
  final void Function(int delta)? onChangeMonth;

  /// When [pageController] and [monthForPage] are both set, the month label
  /// tracks the swipe continuously (sliding + revealing the incoming month)
  /// instead of only flipping on page settle.
  final PageController? pageController;
  final DateTime Function(int page)? monthForPage;

  /// When set (and no [month]), the left side shows this display title.
  final String? title;

  /// When set, a back button leads the title (pushed detail screens).
  final VoidCallback? onBack;

  /// Extra trailing actions rendered before investments and the gear.
  final List<Widget> actions;

  /// > 0 puts the bar in multi-select mode (count + clear + delete).
  final int selectionCount;
  final VoidCallback? onClearSelection;
  final VoidCallback? onDeleteSelection;

  /// Whether it leads to the investments and the settings.
  final bool showSettings;

  /// Height of its row, and of its buttons.
  static const height = 48.0;

  bool get _selection => selectionCount > 0;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.appColors;
    final t = ref.watch(translationsProvider).asData?.value;
    return SafeArea(
      bottom: false,
      child: Padding(
        padding: EdgeInsets.fromLTRB(onBack == null ? AppSpacing.lg : AppSpacing.smMd, AppSpacing.sm, AppSpacing.smMd, AppSpacing.sm),
        child: SizedBox(
          height: height,
          child: _selection ? _buildSelection(context, colors, t) : _buildDefault(context, colors, t),
        ),
      ),
    );
  }

  Widget _buildDefault(BuildContext context, AppColors colors, Translations? t) {
    return Row(
      children: [
        if (onBack != null) ...[
          TopBarCircleButton(
            icon: LucideIcons.arrowLeft300,
            onTap: onBack!,
            semanticLabel: MaterialLocalizations.of(context).backButtonTooltip,
          ),
          const SizedBox(width: AppSpacing.xs),
        ],
        Expanded(child: _leftContent(context, colors, t)),
        for (final action in actions) ...[
          action,
          const SizedBox(width: AppSpacing.xs),
        ],
        if (showSettings) ...[
          TopBarCircleButton(
            icon: LucideIcons.trendingUp300,
            onTap: () => context.push('/investments'),
            semanticLabel: t?.t('investments.title') ?? 'Investments',
          ),
          const SizedBox(width: AppSpacing.xs),
          const _SettingsGearButton(),
        ],
      ],
    );
  }

  Widget _leftContent(BuildContext context, AppColors colors, Translations? t) {
    if (month != null && onChangeMonth != null) {
      final labelStyle = Theme.of(context).textTheme.headlineSmall!.copyWith(color: colors.text);
      final tracking = pageController != null && monthForPage != null;
      return Row(
        children: [
          Expanded(
            child: tracking
                ? _SlidingMonthLabel(
                    controller: pageController!,
                    monthForPage: monthForPage!,
                    month: month!,
                    style: labelStyle,
                  )
                : _MonthLabel(month!, style: labelStyle),
          ),
          TopBarCircleButton(
            icon: LucideIcons.chevronLeft300,
            onTap: () => onChangeMonth!(-1),
            semanticLabel: t?.t('dashboard.prev_month') ?? 'Previous month',
          ),
          TopBarCircleButton(
            icon: LucideIcons.chevronRight300,
            onTap: () => onChangeMonth!(1),
            semanticLabel: t?.t('dashboard.next_month') ?? 'Next month',
          ),
        ],
      );
    }
    if (title != null) {
      return Text(
        title!,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        // Room for descenders, which the ellipsis would clip.
        style: Theme.of(context).textTheme.headlineSmall!.copyWith(height: 1.25),
      );
    }
    return const SizedBox.shrink();
  }

  Widget _buildSelection(BuildContext context, AppColors colors, Translations? t) {
    return Row(
      children: [
        TopBarCircleButton(
          icon: LucideIcons.x300,
          onTap: onClearSelection ?? () {},
          semanticLabel: t?.t('a11y.clear_selection') ?? 'Clear selection',
        ),
        const SizedBox(width: AppSpacing.sm),
        Expanded(
          child: Text(
            selectionCount == 1
                ? t?.t('common.selected_one') ?? '1 selected'
                : (t?.t('common.selected_count') ?? '{{count}} selected').replaceAll('{{count}}', '$selectionCount'),
            style: Theme.of(context).textTheme.titleMedium,
          ),
        ),
        TopBarCircleButton(
          icon: LucideIcons.trash2300,
          onTap: onDeleteSelection ?? () {},
          semanticLabel: t?.t('a11y.delete_selection') ?? 'Delete selected',
        ),
      ],
    );
  }
}

/// A month's name, with the year only when it isn't the current one. Scales
/// down to fit instead of being cut.
class _MonthLabel extends StatelessWidget {
  const _MonthLabel(this.month, {required this.style});

  final DateTime month;
  final TextStyle style;

  @override
  Widget build(BuildContext context) {
    final pattern = month.year == DateTime.now().year ? DateFormat.STANDALONE_MONTH : DateFormat.YEAR_MONTH;
    return FittedBox(
      fit: BoxFit.scaleDown,
      alignment: Alignment.centerLeft,
      child: Text(
        toBeginningOfSentenceCase(cachedDateFormat(pattern).format(month)),
        maxLines: 1,
        softWrap: false,
        style: style,
      ),
    );
  }
}

/// Month label that tracks a [PageController] continuously: as the page swipes,
/// the current month slides out and the incoming month slides in and fades up,
/// 1:1 with the finger — a filmstrip driven by the fractional page value. Only
/// the label within one slot-width of centre is visible.
class _SlidingMonthLabel extends StatelessWidget {
  const _SlidingMonthLabel({
    required this.controller,
    required this.monthForPage,
    required this.month,
    required this.style,
  });

  final PageController controller;
  final DateTime Function(int page) monthForPage;

  /// Shown while the controller has no page: before its first layout, and in the
  /// frame where the page view gets a new position, as on coming back from
  /// another screen.
  final DateTime month;
  final TextStyle style;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final w = constraints.maxWidth;
        return AnimatedBuilder(
          animation: controller,
          builder: (context, _) {
            final page = controller.hasClients && controller.position.haveDimensions ? controller.page : null;
            if (page == null) {
              return Align(alignment: Alignment.centerLeft, child: _MonthLabel(month, style: style));
            }
            final current = page.round();
            return ClipRect(
              child: Stack(
                alignment: Alignment.centerLeft,
                children: [
                  for (var i = current - 1; i <= current + 1; i++)
                    Transform.translate(
                      offset: Offset((i - page) * w, 0),
                      // Fade through the text colour's alpha: unlike `Opacity`
                      // it needs no offscreen layer on every swipe frame.
                      child: _MonthLabel(
                        monthForPage(i),
                        style: style.copyWith(
                          color: (style.color ?? DefaultTextStyle.of(context).style.color ?? Colors.black)
                              .withValues(alpha: (1 - (i - page).abs()).clamp(0.0, 1.0)),
                        ),
                      ),
                    ),
                ],
              ),
            );
          },
        );
      },
    );
  }
}

/// Header settings gear: tap opens `/account` (top-down slide, see
/// `topDownPage`); a downward drag past the threshold (or a downward fling)
/// opens it too, mirroring the add-transaction/budget FABs' drag-open gesture.
class _SettingsGearButton extends ConsumerStatefulWidget {
  const _SettingsGearButton();

  @override
  ConsumerState<_SettingsGearButton> createState() => _SettingsGearButtonState();
}

class _SettingsGearButtonState extends ConsumerState<_SettingsGearButton> {
  static const double _kThresholdPx = 48;
  static const double _kFlingVelocity = 600;

  double _dragPx = 0;
  bool _armed = false;
  bool _opened = false;

  void _open() {
    if (_opened) return;
    _opened = true;
    context.push('/account');
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onVerticalDragStart: (_) {
        _opened = false;
        ref.read(hapticsProvider).medium();
      },
      onVerticalDragUpdate: (d) {
        setState(() {
          _dragPx = (_dragPx + d.delta.dy).clamp(0.0, 64.0);
          _armed = _dragPx >= _kThresholdPx;
        });
        if (_armed) _open();
      },
      onVerticalDragEnd: (d) {
        if (!_opened && (d.primaryVelocity ?? 0) >= _kFlingVelocity) _open();
        setState(() {
          _dragPx = 0;
          _armed = false;
        });
      },
      onVerticalDragCancel: () => setState(() {
        _dragPx = 0;
        _armed = false;
      }),
      child: Transform.translate(
        offset: Offset(0, _dragPx * 0.3),
        child: TopBarCircleButton(
          icon: LucideIcons.settings300,
          onTap: _open,
          semanticLabel: ref.watch(translationsProvider).asData?.value.t('a11y.settings') ?? 'Settings',
        ),
      ),
    );
  }
}

/// Circular icon button. Transparent: the persistent header action.
class TopBarCircleButton extends StatelessWidget {
  const TopBarCircleButton({
    super.key,
    required this.icon,
    required this.onTap,
    required this.semanticLabel,
    this.color,
  });

  final IconData icon;
  final VoidCallback onTap;

  /// Overrides the icon tint (e.g. accent when a filter is active).
  final Color? color;

  /// Localized accessible name — read by screen readers and shown as a tooltip.
  final String semanticLabel;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final iconColor = color ?? colors.text;
    return Semantics(
      button: true,
      label: semanticLabel,
      child: Tooltip(
        message: semanticLabel,
        child: Material(
          color: Colors.transparent,
          shape: const CircleBorder(),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            child: Padding(
              // 44 px across.
              padding: const EdgeInsets.all(AppSpacing.smMd),
              child: Icon(icon, size: 20, color: iconColor),
            ),
          ),
        ),
      ),
    );
  }
}
