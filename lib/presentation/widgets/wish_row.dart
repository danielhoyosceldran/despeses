import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/format/money.dart';
import '../../core/providers/app_providers.dart';
import '../../core/theme/app_theme.dart';
import '../../domain/repositories/wish_repository.dart';
import 'app_switch.dart';

/// A wish: photo, title, how it is classified, price, and the gold switch that
/// previews it.
class WishRow extends ConsumerWidget {
  const WishRow({
    super.key,
    required this.entry,
    required this.detail,
    required this.noPrice,
    required this.previewLabel,
    required this.onPreview,
    required this.onTap,
    required this.onLongPress,
    this.selectionMode = false,
    this.selected = false,
  });

  final WishEntry entry;

  /// Category and tags; empty without any.
  final String detail;
  final String noPrice;
  final String previewLabel;

  /// Null for a bought wish: it has no switch.
  final ValueChanged<bool>? onPreview;
  final VoidCallback onTap;
  final VoidCallback onLongPress;
  final bool selectionMode;
  final bool selected;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final textTheme = Theme.of(context).textTheme;
    final radius = BorderRadius.circular(AppDimens.radiusCard);
    final wish = entry.wish;
    final price = wish.price;
    return Material(
      color: selected ? context.appColors.mutedFill(0.7) : Colors.transparent,
      borderRadius: radius,
      child: InkWell(
        onTap: onTap,
        onLongPress: onLongPress,
        borderRadius: radius,
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.sm),
          child: Row(
            children: [
              if (selectionMode) ...[
                Checkbox(value: selected, onChanged: (_) => onTap()),
                const SizedBox(width: AppSpacing.xs),
              ],
              WishPhotoBox(bytes: ref.watch(wishPhotoProvider(wish.id)).valueOrNull, size: 72),
              const SizedBox(width: AppSpacing.smMd),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(wish.title, maxLines: 2, overflow: TextOverflow.ellipsis, style: textTheme.labelLarge),
                    if (detail.isNotEmpty)
                      Text(detail, maxLines: 1, overflow: TextOverflow.ellipsis, style: textTheme.bodySmall),
                    if (price == null)
                      Text(noPrice, style: textTheme.bodySmall)
                    else
                      Text(
                        formatMoney(price, wish.currency),
                        style: textTheme.labelLarge!.copyWith(
                          color: entry.isPreviewed ? context.wishColors.text : null,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                  ],
                ),
              ),
              if (onPreview != null && !selectionMode) ...[
                const SizedBox(width: AppSpacing.sm),
                AppSwitch(
                  value: entry.isPreviewed,
                  onChanged: price == null ? null : onPreview,
                  onColor: context.wishColors.fill,
                  semanticLabel: previewLabel,
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// Square photo of a wish, or a gift in its place.
class WishPhotoBox extends StatelessWidget {
  const WishPhotoBox({super.key, required this.bytes, required this.size, this.icon = LucideIcons.gift300});

  final Uint8List? bytes;
  final double size;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final bytes = this.bytes;
    final placeholder = Icon(icon, size: size / 3, color: colors.textMuted);
    return ExcludeSemantics(
      child: Container(
        width: size,
        height: size,
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          color: colors.surfaceAlt,
          borderRadius: BorderRadius.circular(size > 100 ? AppDimens.radiusPanel : AppDimens.radiusCard),
        ),
        child: bytes == null
            ? placeholder
            : Image.memory(
                bytes,
                fit: BoxFit.cover,
                width: size,
                height: size,
                // Twice the box, as the photo may be far from square.
                cacheWidth: (size * 2 * MediaQuery.devicePixelRatioOf(context)).round().clamp(1, 800),
                gaplessPlayback: true,
                errorBuilder: (_, _, _) => placeholder,
              ),
      ),
    );
  }
}
