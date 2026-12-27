import 'dart:ui' show lerpDouble;

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../../core/format/date.dart';
import '../../../core/i18n/translations.dart';
import '../../../core/theme/app_theme.dart';
import '../../../domain/repositories/analytics/analytics_history.dart';
import '../../../domain/repositories/wish_repository.dart';
import '../../widgets/amount_text.dart';
import '../../widgets/charts/analytics_widgets.dart';
import '../../widgets/charts/month_bars.dart';
import '../../widgets/scaled_from_top_left.dart';
import '../../widgets/section_surface.dart';
import '../../widgets/wish_preview.dart';

AppColors skyOf(BuildContext context) =>
    Theme.of(context).brightness == Brightness.dark ? AppColors.onSkyDark : AppColors.onSkyLight;

/// The end of the sky header of a month: what was spent, how it compares with
/// the month before, and the six months around it. Folds to the figure alone as
/// the list scrolls.
class SpendingHeader extends StatelessWidget {
  const SpendingHeader({
    super.key,
    this.history,
    this.wishes = WishPreview.none,
    required this.currency,
    required this.translations,
    required this.growth,
    required this.onMonth,
  });

  /// Null while it loads: the ground stays, without figures.
  final SpendingHistory? history;

  /// Previewed in this month: what it would come to, in gold.
  final WishPreview wishes;
  final String currency;
  final Translations? translations;
  final Animation<double> growth;
  final ValueChanged<DateTime> onMonth;

  static double _scaleOf(BuildContext context) => MediaQuery.textScalerOf(context).scale(100) / 100;

  /// Height of the open header, for the refresh indicator to start under it.
  static double heightOf(BuildContext context, {bool withWishes = false}) =>
      _heightFor(_scaleOf(context), withWishes: withWishes);

  static double _heightFor(double scale, {required bool withWishes}) =>
      4 +
      scale * (_figureSize * 1.2 + (_isLarge(scale) ? 63 : 42)) +
      (withWishes ? WishPreviewLine.heightFor(scale) : 0) +
      16 +
      MonthBars.heightFor(scale) +
      16;

  /// A large text takes two lines for the comparison instead of shrinking.
  static bool _isLarge(double scale) => scale > 1.3;

  static const _figureSize = 40.0;
  static const _foldedSize = 26.0;

  @override
  Widget build(BuildContext context) {
    final scale = _scaleOf(context);
    final height = _heightFor(scale, withWishes: !wishes.isEmpty);
    return SliverPersistentHeader(
      pinned: true,
      delegate: _HeaderDelegate(
        this,
        colors: skyOf(context),
        minExtent: 4 + scale * _foldedSize * 1.2 + 14,
        maxExtent: _hasMonths ? height : height - MonthBars.heightFor(scale) - AppSpacing.md,
      ),
    );
  }

  /// Whether any of the six months has something to show.
  bool get _hasMonths {
    final history = this.history;
    return history == null || !wishes.isEmpty || history.months.any((m) => history.spentIn(m) != 0);
  }

  String get _comparison {
    final t = translations;
    final history = this.history!;
    final previous = history.previous;
    if (t == null || previous == null) return '';
    final change = history.spentIn(history.month) - previous;
    final key = '${change == 0 ? 'vs_same' : change > 0 ? 'vs_more' : 'vs_less'}${history.inProgress ? '_so_far' : ''}';
    return t
        .t('analytics.$key')
        .replaceAll('{{amount}}', formatAmount(change.abs(), currency))
        .replaceAll(
          '{{month}}',
          cachedDateFormat(DateFormat.STANDALONE_MONTH).format(DateTime(history.month.year, history.month.month - 1)),
        );
  }
}

class _HeaderDelegate extends SliverPersistentHeaderDelegate {
  _HeaderDelegate(this.header, {required this.colors, required this.minExtent, required this.maxExtent});

  final SpendingHeader header;
  final AppColors colors;
  @override
  final double minExtent;
  @override
  final double maxExtent;

  // Built once per data change: scrolling only scales, moves and fades them.
  ThemeData? _builtFor;
  late ThemeData _theme;
  Widget _amount = const SizedBox.shrink();
  Widget _details = const SizedBox.shrink();

  void _ensureChildren(BuildContext context) {
    final theme = Theme.of(context);
    if (identical(theme, _builtFor)) return;
    _builtFor = theme;
    _theme = AppTheme.onHero(theme, colors);
    final history = header.history;
    if (history == null) return;
    final text = _theme.textTheme;
    final wishes = header.wishes;
    final gold = theme.brightness == Brightness.dark ? AppWishColors.onSkyDark : AppWishColors.onSkyLight;
    _amount = FittedBox(
      fit: BoxFit.scaleDown,
      alignment: Alignment.topLeft,
      child: AmountText(
        amountCents: history.spentIn(history.month),
        currency: header.currency,
        quietDecimals: false,
        style: appDisplay(colors, fontSize: SpendingHeader._figureSize).copyWith(height: 1.2),
      ),
    );
    Widget line(String value, TextStyle style) => FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Text(value, maxLines: 1, style: style.copyWith(height: 1.5)),
        );
    _details = RepaintBoundary(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          line(header.translations?.t('analytics.spent_label') ?? 'Spent', text.bodySmall!),
          if (!wishes.isEmpty)
            WishPreviewLine(
              amountCents: history.spentIn(history.month) + wishes.total,
              count: wishes.count,
              currency: header.currency,
              translations: header.translations,
              color: gold.text,
            ),
          if (SpendingHeader._isLarge(SpendingHeader._scaleOf(context)))
            Text(
              header._comparison,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: text.labelLarge!.copyWith(fontSize: 14, height: 1.5),
            )
          else
            line(header._comparison, text.labelLarge!.copyWith(fontSize: 14)),
          if (header._hasMonths) ...[
            const SizedBox(height: AppSpacing.md),
            MonthBars(
              totals: [for (final m in history.months) (m, history.spentIn(m))],
              selected: history.month,
              currency: header.currency,
              color: colors.accent,
              restColor: colors.textDisabled,
              onTap: header.onMonth,
              growth: header.growth,
              preview: wishes.isEmpty ? null : (history.month, wishes.total, gold.fill),
            ),
          ],
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context, double shrinkOffset, bool overlapsContent) {
    _ensureChildren(context);
    final t = (shrinkOffset / (maxExtent - minExtent)).clamp(0.0, 1.0);
    return RepaintBoundary(
      child: SectionSurface(
        color: colors.bg,
        bottomRadius: AppDimens.radiusHero,
        child: Theme(
          data: _theme,
          child: SizedBox.expand(
            child: ClipRRect(
              borderRadius: const BorderRadius.vertical(bottom: Radius.circular(AppDimens.radiusHero)),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(AppSpacing.lg, AppSpacing.xs, AppSpacing.lg, 0),
                child: OverflowBox(
                  alignment: Alignment.topLeft,
                  maxHeight: double.infinity,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      ScaledFromTopLeft(
                        scale: lerpDouble(1, SpendingHeader._foldedSize / SpendingHeader._figureSize, t)!,
                        child: _amount,
                      ),
                      IgnorePointer(
                        ignoring: t > 0.5,
                        child: Opacity(opacity: 1 - const Interval(0, 0.6).transform(t), child: _details),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  bool shouldRebuild(_HeaderDelegate old) =>
      old.header.history != header.history ||
      old.header.wishes.total != header.wishes.total ||
      old.header.wishes.count != header.wishes.count ||
      old.header.currency != header.currency ||
      old.header.translations != header.translations ||
      old.colors != colors ||
      old.maxExtent != maxExtent;
}

/// Only the rounded end of the sky header, for a section without a month.
class SkyEdge extends StatelessWidget {
  const SkyEdge({super.key});

  @override
  Widget build(BuildContext context) => PinnedHeaderSliver(
        child: SectionSurface(
          color: skyOf(context).bg,
          bottomRadius: AppDimens.radiusHero,
          child: const SizedBox(width: double.infinity, height: AppSpacing.md),
        ),
      );
}
