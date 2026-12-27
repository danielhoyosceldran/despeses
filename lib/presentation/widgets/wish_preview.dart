import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/format/money.dart';
import '../../core/haptics/haptics.dart';
import '../../core/i18n/translations.dart';
import '../../core/providers/app_providers.dart';
import '../../core/theme/app_theme.dart';
import 'app_toast.dart';
import 'pressable_scale.dart';

/// "286,45 € con 2 deseos": what a figure would become with the previewed
/// wishes, in gold beside the real one.
class WishPreviewLine extends StatelessWidget {
  const WishPreviewLine({
    super.key,
    required this.amountCents,
    required this.count,
    required this.currency,
    required this.translations,
    required this.color,
    this.amountColor,
  });

  final int amountCents;
  final int count;
  final String currency;
  final Translations? translations;
  final Color color;

  /// Of the amount alone, when it is a warning.
  final Color? amountColor;

  static const _size = 17.0;
  static const _lineHeight = 1.5;

  static double heightFor(double textScale) => _size * _lineHeight * textScale;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final after = (translations?.t(count == 1 ? 'wishes.after_one' : 'wishes.after_other') ?? 'with {{count}} wishes')
        .replaceAll('{{count}}', '$count');
    return FittedBox(
      fit: BoxFit.scaleDown,
      alignment: Alignment.centerLeft,
      child: Text.rich(
        TextSpan(children: [
          TextSpan(
            text: formatMoney(amountCents, currency),
            style: TextStyle(fontWeight: FontWeight.w700, color: amountColor),
          ),
          TextSpan(text: ' $after', style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w500)),
        ]),
        maxLines: 1,
        style: text.labelLarge!.copyWith(
          fontSize: _size,
          height: _lineHeight,
          color: color,
          fontFeatures: const [FontFeature.tabularFigures()],
        ),
      ),
    );
  }
}

/// Puts over [child] the gold button that ends the preview, while there is one.
/// It sits across from the screen's own floating button.
class WithWishPreviewButton extends ConsumerWidget {
  const WithWishPreviewButton({super.key, required this.child, this.onLeft = true});

  final Widget child;
  final bool onLeft;

  Future<void> _clear(BuildContext context, WidgetRef ref) async {
    ref.read(hapticsProvider).light();
    final ids = ref.read(wishPreviewProvider).wishIds;
    if (ids.isEmpty) return;
    final repo = ref.read(wishRepositoryProvider);
    final t = ref.read(translationsProvider).valueOrNull;
    await repo.setPreviewed(ids, false);
    if (!context.mounted) return;
    showAppToast(
      context,
      (t?.t(ids.length == 1 ? 'wishes.cleared_one' : 'wishes.cleared_other') ?? '{{count}} wishes turned off')
          .replaceAll('{{count}}', '${ids.length}'),
      action: SnackBarAction(
        label: t?.t('wishes.undo') ?? 'Undo',
        textColor: context.wishColors.text,
        onPressed: () => repo.setPreviewed(ids, true),
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final active = ref.watch(wishPreviewProvider.select((p) => p.wishIds.isNotEmpty));
    final label = ref.watch(translationsProvider).valueOrNull?.t('wishes.clear') ?? 'Stop previewing wishes';
    final still = MediaQuery.disableAnimationsOf(context);
    return Stack(
      children: [
        child,
        Positioned.fill(
          child: Padding(
            padding: const EdgeInsets.all(kFloatingActionButtonMargin),
            child: AnimatedAlign(
              duration: still ? Duration.zero : AppDimens.animNormal,
              curve: AppDimens.animCurve,
              alignment: onLeft ? Alignment.bottomLeft : Alignment.bottomRight,
              child: AnimatedSwitcher(
                duration: still ? Duration.zero : AppDimens.animFast,
                transitionBuilder: (child, animation) => ScaleTransition(
                  scale: Tween(begin: 0.6, end: 1.0).animate(animation),
                  child: FadeTransition(opacity: animation, child: child),
                ),
                child: !active
                    ? const SizedBox.shrink()
                    : RepaintBoundary(
                        child: PressableScale(
                          child: FloatingActionButton(
                            onPressed: () => _clear(context, ref),
                            tooltip: label,
                            heroTag: null,
                            backgroundColor: context.wishColors.fill,
                            foregroundColor: AppWishColors.onFill,
                            child: const Icon(LucideIcons.x300, size: 24),
                          ),
                        ),
                      ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}
