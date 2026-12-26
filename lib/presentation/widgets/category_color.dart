import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/providers/app_providers.dart';
import '../../core/theme/app_theme.dart';
import '../../data/database.dart';
import 'entity_form_sheet.dart' show hexToColor;

/// The color that tells a category apart in charts. A subcategory without its
/// own takes its closest ancestor's.
@immutable
class CategoryColor {
  const CategoryColor({required this.index, this.color});

  /// Place of its top category among those of its type: picks the color when
  /// the user gave none.
  final int index;
  final Color? color;

  Color colorIn(BuildContext context) =>
      color ?? context.dataColors.series[index % context.dataColors.series.length];

  @override
  bool operator ==(Object other) => other is CategoryColor && other.index == index && other.color == color;

  @override
  int get hashCode => Object.hash(index, color);
}

/// Category id → its color, rebuilt only when the categories change.
final categoryColorsProvider = Provider<Map<String, CategoryColor>>((ref) {
  final categories = ref.watch(categoriesListProvider).valueOrNull;
  return categories == null ? const {} : categoryColorsOf(categories);
});

Map<String, CategoryColor> categoryColorsOf(List<Category> categories) {
  final byId = {for (final c in categories) c.id: c};
  final roots = <String, int>{};
  final perType = <String, int>{};
  final ordered = categories.where((c) => c.parentId == null).toList()
    ..sort((a, b) => a.position != b.position ? a.position.compareTo(b.position) : a.id.compareTo(b.id));
  for (final c in ordered) {
    roots[c.id] = perType.update(c.type, (n) => n + 1, ifAbsent: () => 0);
  }

  CategoryColor colorOf(Category category) {
    String? color;
    Category? at = category;
    var root = category;
    // Bounded, in case the tree ever held a loop.
    for (var depth = 0; at != null && depth < 32; depth++) {
      color ??= at.color;
      root = at;
      at = byId[at.parentId];
    }
    return CategoryColor(index: roots[root.id] ?? 0, color: hexToColor(color));
  }

  return {for (final c in categories) c.id: colorOf(c)};
}
