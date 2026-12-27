import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/providers/app_providers.dart';
import '../../core/theme/app_theme.dart';
import '../../data/database.dart';
import 'entity_form_sheet.dart' show chartPalette, hexToColor;

/// Icons a category can take, by the name stored after [_iconPrefix]. Names
/// are saved in the database: never rename or remove one.
const categoryIcons = <String, IconData>{
  'shopping-cart': LucideIcons.shoppingCart300,
  'shopping-bag': LucideIcons.shoppingBag300,
  'shopping-basket': LucideIcons.shoppingBasket300,
  'store': LucideIcons.store300,
  'utensils': LucideIcons.utensils300,
  'coffee': LucideIcons.coffee300,
  'pizza': LucideIcons.pizza300,
  'croissant': LucideIcons.croissant300,
  'apple': LucideIcons.apple300,
  'beer': LucideIcons.beer300,
  'wine': LucideIcons.wine300,
  'cake-slice': LucideIcons.cakeSlice300,
  'house': LucideIcons.house300,
  'building-2': LucideIcons.building2300,
  'lightbulb': LucideIcons.lightbulb300,
  'droplets': LucideIcons.droplets300,
  'flame': LucideIcons.flame300,
  'wifi': LucideIcons.wifi300,
  'smartphone': LucideIcons.smartphone300,
  'laptop': LucideIcons.laptop300,
  'wrench': LucideIcons.wrench300,
  'sofa': LucideIcons.sofa300,
  'washing-machine': LucideIcons.washingMachine300,
  'leaf': LucideIcons.leaf300,
  'car': LucideIcons.car300,
  'fuel': LucideIcons.fuel300,
  'parking-meter': LucideIcons.parkingMeter300,
  'bus': LucideIcons.bus300,
  'train-front': LucideIcons.trainFront300,
  'bike': LucideIcons.bike300,
  'plane': LucideIcons.plane300,
  'umbrella': LucideIcons.umbrella300,
  'tent': LucideIcons.tent300,
  'ticket': LucideIcons.ticket300,
  'clapperboard': LucideIcons.clapperboard300,
  'music': LucideIcons.music300,
  'gamepad-2': LucideIcons.gamepad2300,
  'book-open': LucideIcons.bookOpen300,
  'camera': LucideIcons.camera300,
  'tv': LucideIcons.tv300,
  'palette': LucideIcons.palette300,
  'party-popper': LucideIcons.partyPopper300,
  'gift': LucideIcons.gift300,
  'heart-pulse': LucideIcons.heartPulse300,
  'pill': LucideIcons.pill300,
  'stethoscope': LucideIcons.stethoscope300,
  'dumbbell': LucideIcons.dumbbell300,
  'scissors': LucideIcons.scissors300,
  'sparkles': LucideIcons.sparkles300,
  'shirt': LucideIcons.shirt300,
  'gem': LucideIcons.gem300,
  'baby': LucideIcons.baby300,
  'paw-print': LucideIcons.pawPrint300,
  'heart': LucideIcons.heart300,
  'users': LucideIcons.users300,
  'graduation-cap': LucideIcons.graduationCap300,
  'briefcase': LucideIcons.briefcase300,
  'banknote': LucideIcons.banknote300,
  'piggy-bank': LucideIcons.piggyBank300,
  'wallet': LucideIcons.wallet300,
  'credit-card': LucideIcons.creditCard300,
  'landmark': LucideIcons.landmark300,
  'receipt': LucideIcons.receipt300,
  'shield-check': LucideIcons.shieldCheck300,
  'trending-up': LucideIcons.trendingUp300,
  'hand-coins': LucideIcons.handCoins300,
  'package': LucideIcons.package300,
  'star': LucideIcons.star300,
};

/// Tells a picked icon from the emoji older versions let the user type.
const _iconPrefix = 'lucide:';

/// Value of `categories.icon` for the icon called [name].
String categoryIconValue(String name) => '$_iconPrefix$name';

/// The icon [value] (`categories.icon`) stands for; null for an emoji or none.
IconData? categoryIconOf(String? value) =>
    value != null && value.startsWith(_iconPrefix) ? categoryIcons[value.substring(_iconPrefix.length)] : null;

/// What marks a category in a list.
typedef CategoryMarkData = ({String? icon, Color color});

/// Category id → its mark, rebuilt only when the categories change.
final categoryMarksProvider = Provider<Map<String, CategoryMarkData>>((ref) {
  final categories = ref.watch(categoriesListProvider).valueOrNull;
  return categories == null ? const {} : categoryMarksOf(categories);
});

/// A subcategory without a color takes its closest ancestor's; when none has
/// one, it gets a [randomCategoryColor].
Map<String, CategoryMarkData> categoryMarksOf(List<Category> categories) {
  final byId = {for (final c in categories) c.id: c};
  Color colorOf(Category category) {
    Category? at = category;
    // Bounded, in case the tree ever held a loop.
    for (var depth = 0; at != null && depth < 32; depth++) {
      if (hexToColor(at.color) case final color?) return color;
      at = byId[at.parentId];
    }
    return randomCategoryColor(category.id);
  }

  return {for (final c in categories) c.id: (icon: c.icon, color: colorOf(c))};
}

/// A color picked at random by [id], so that it never changes.
Color randomCategoryColor(String id) {
  var hash = 0;
  for (final unit in id.codeUnits) {
    hash = (hash * 31 + unit) & 0x3fffffff;
  }
  return chartPalette[hash % chartPalette.length];
}

/// A pale [fill] of [color] over [surface], and an [ink] of the same hue that
/// reads on it.
({Color fill, Color ink}) categoryTint(Color color, {required Color surface, required bool dark}) {
  final hsl = HSLColor.fromColor(color);
  final ink = dark ? hsl.withLightness(hsl.lightness.clamp(0.78, 1)) : hsl.withLightness(hsl.lightness.clamp(0, 0.22));
  return (
    fill: Color.alphaBlend(color.withValues(alpha: dark ? 0.24 : 0.2), surface),
    ink: ink.toColor(),
  );
}

/// Rounded square that marks a category: its [icon], or the initial of [title]
/// without one, over its [color].
class CategoryMark extends StatelessWidget {
  const CategoryMark({super.key, required this.title, this.icon, this.color});

  final String title;

  /// As stored in `categories.icon`.
  final String? icon;

  /// Null leaves it neutral.
  final Color? color;

  static const double size = 40;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final tint = color == null
        ? (fill: colors.surfaceAlt, ink: colors.text)
        : categoryTint(color!, surface: colors.surface, dark: Theme.of(context).brightness == Brightness.dark);
    final iconData = categoryIconOf(icon);
    final emoji = iconData == null && !(icon?.startsWith(_iconPrefix) ?? false) ? icon?.trim() ?? '' : '';
    final name = title.trim();
    return ExcludeSemantics(
      child: Container(
        width: size,
        height: size,
        padding: const EdgeInsets.all(AppSpacing.sm),
        alignment: Alignment.center,
        decoration: BoxDecoration(color: tint.fill, borderRadius: BorderRadius.circular(12)),
        child: iconData != null
            ? Icon(iconData, size: 22, color: tint.ink)
            : FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  emoji.isNotEmpty ? emoji : (name.isEmpty ? '?' : name.characters.first.toUpperCase()),
                  maxLines: 1,
                  textScaler: TextScaler.noScaling,
                  style: emoji.isNotEmpty
                      ? const TextStyle(fontSize: 20)
                      : Theme.of(context).textTheme.labelLarge!.copyWith(color: tint.ink),
                ),
              ),
      ),
    );
  }
}
