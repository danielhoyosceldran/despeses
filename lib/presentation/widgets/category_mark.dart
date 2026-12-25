import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/providers/app_providers.dart';
import '../../core/theme/app_theme.dart';
import '../../data/database.dart';
import 'canut_art.dart';
import 'entity_form_sheet.dart' show hexToColor;

/// How a category is told apart at a glance: its emoji, or a shape, over its
/// color. A subcategory without its own takes its top category's.
@immutable
class CategoryMarkData {
  const CategoryMarkData({required this.index, this.emoji, this.color});

  /// Place of its top category among those of its type: picks the shape, and
  /// the color when the user gave none.
  final int index;
  final String? emoji;
  final Color? color;

  Color colorIn(BuildContext context) =>
      color ?? context.dataColors.series[index % context.dataColors.series.length];

  @override
  bool operator ==(Object other) =>
      other is CategoryMarkData && other.index == index && other.emoji == emoji && other.color == color;

  @override
  int get hashCode => Object.hash(index, emoji, color);
}

/// Category id → its mark, rebuilt only when the categories change.
final categoryMarksProvider = Provider<Map<String, CategoryMarkData>>((ref) {
  final categories = ref.watch(categoriesListProvider).valueOrNull;
  return categories == null ? const {} : categoryMarksOf(categories);
});

Map<String, CategoryMarkData> categoryMarksOf(List<Category> categories) {
  final byId = {for (final c in categories) c.id: c};
  final roots = <String, int>{};
  final perType = <String, int>{};
  final ordered = categories.where((c) => c.parentId == null).toList()
    ..sort((a, b) => a.position != b.position ? a.position.compareTo(b.position) : a.id.compareTo(b.id));
  for (final c in ordered) {
    roots[c.id] = perType.update(c.type, (n) => n + 1, ifAbsent: () => 0);
  }

  CategoryMarkData markOf(Category category) {
    String? emoji;
    String? color;
    Category? at = category;
    var root = category;
    // Bounded, in case the tree ever held a loop.
    for (var depth = 0; at != null && depth < 32; depth++) {
      final icon = at.icon?.trim() ?? '';
      emoji ??= icon.isEmpty ? null : icon;
      color ??= at.color;
      root = at;
      at = byId[at.parentId];
    }
    return CategoryMarkData(index: roots[root.id] ?? 0, emoji: emoji, color: hexToColor(color));
  }

  return {for (final c in categories) c.id: markOf(c)};
}

/// The square mark that leads a row. Without [data] it is neutral and shows
/// [icon].
class CategoryMark extends StatelessWidget {
  const CategoryMark(this.data, {super.key, this.icon = LucideIcons.minus300});

  final CategoryMarkData? data;
  final IconData icon;

  static const double size = 40;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final data = this.data;
    final color = data?.colorIn(context);
    return ExcludeSemantics(
      child: Container(
        width: size,
        height: size,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: color == null ? colors.surfaceAlt : pillBackground(color),
          borderRadius: BorderRadius.circular(AppDimens.radiusMark),
        ),
        child: data == null
            ? Icon(icon, size: 18, color: colors.textMuted)
            : data.emoji != null
                ? Padding(
                    padding: const EdgeInsets.all(AppSpacing.sm),
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        data.emoji!,
                        maxLines: 1,
                        textScaler: TextScaler.noScaling,
                        style: const TextStyle(fontSize: 20),
                      ),
                    ),
                  )
                // Five shapes against seven colors: the pair only repeats after 35.
                : CanutShape(data.index, color: color!, size: 32),
      ),
    );
  }
}

/// Mark of what a budget watches: its category's, or an icon for a tag, an
/// event or a project.
class BudgetMark extends ConsumerWidget {
  const BudgetMark(this.budget, {super.key});

  final Budget budget;

  @override
  Widget build(BuildContext context, WidgetRef ref) => CategoryMark(
        ref.watch(categoryMarksProvider.select((marks) => marks[budget.categoryId])),
        icon: budget.tagId != null
            ? LucideIcons.tag300
            : budget.eventId != null
                ? LucideIcons.calendar300
                : LucideIcons.fileText300,
      );
}
