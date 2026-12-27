import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/i18n/display_name.dart';
import '../../../core/providers/app_providers.dart';
import '../../../core/theme/app_theme.dart';
import '../../../data/database.dart';
import '../../../domain/repositories/errors.dart';
import '../../widgets/app_toast.dart';
import '../../widgets/app_top_bar.dart';
import '../../widgets/catalog_scaffold.dart';
import '../../widgets/category_mark.dart';
import '../../widgets/entity_form_sheet.dart';
import '../../widgets/entity_list_tile.dart';
import '../../widgets/type_tabs.dart';

/// Drill-down category manager (max 3 levels, plan §3.7): the open category in
/// the top bar, over the reorderable list of its children.
class CategoriesScreen extends ConsumerStatefulWidget {
  const CategoriesScreen({super.key});

  @override
  ConsumerState<CategoriesScreen> createState() => _CategoriesScreenState();
}

class _CategoriesScreenState extends ConsumerState<CategoriesScreen> with CatalogSelection {
  /// The open category and its ancestors, from the root.
  List<Category> _path = [];
  List<Category> _children = [];
  bool _loading = true;

  /// Which transaction-type category forest is being managed. Only switchable
  /// at the root level.
  String _type = 'expense';

  @override
  void initState() {
    super.initState();
    _load();
  }

  /// Icons are only offered while transactions show them.
  bool get _iconsEnabled => ref.read(profileStreamProvider).valueOrNull?.categoryIconsEnabled ?? true;

  /// The color a child of [path]'s last category takes without its own.
  Color? _inheritedColor(List<Category> path) =>
      path.reversed.map((c) => hexToColor(c.color)).nonNulls.firstOrNull;

  String? get _currentParentId => _path.isEmpty ? null : _path.last.id;

  /// Reads the children of [path]'s last category, then shows both together.
  Future<void> _open(List<Category> path, {String? type}) async {
    final parentId = path.isEmpty ? null : path.last.id;
    final children = await ref.read(categoryRepositoryProvider).listChildren(parentId, type: type ?? _type);
    if (!mounted) return;
    setState(() {
      _path = path;
      _type = type ?? _type;
      _children = children;
      _loading = false;
    });
  }

  Future<void> _load() => _open(_path);

  Future<void> _create() async {
    final translations = await ref.read(translationsProvider.future);
    if (!mounted) return;
    final result = await showEntityFormSheet(
      context,
      title: translations.t(_path.isEmpty ? 'categories.new' : 'categories.add_sub'),
      translations: translations,
      asCategory: true,
      withIcon: _iconsEnabled,
      fallbackColor: _path.isEmpty ? null : _inheritedColor(_path),
    );
    if (result == null) return;
    final repo = ref.read(categoryRepositoryProvider);
    final parentId = _currentParentId;
    final othersName = translations.t('categories.others');
    var moved = 0;
    try {
      if (parentId == null) {
        await repo.create(name: result.name, type: _type, color: result.color, icon: result.icon);
      } else {
        // Keeps the leaf-only rule: anything filed under the parent moves to
        // an "Others" child (see CategoryRepository.createSubcategory).
        final created = await repo.createSubcategory(
          name: result.name,
          parentId: parentId,
          othersName: othersName,
          color: result.color,
          icon: result.icon,
        );
        moved = created.movedCount;
      }
    } on DuplicateNameException catch (e) {
      if (mounted) showDuplicateNameToast(context, translations, e.name);
      return;
    }
    if (moved > 0 && mounted) {
      showAppToast(
        context,
        translations
            .t('categories.moved_to_others')
            .replaceAll('{{count}}', '$moved')
            .replaceAll('{{name}}', othersName),
      );
    }
    _load();
  }

  Future<void> _edit(Category category) async {
    final translations = await ref.read(translationsProvider.future);
    if (!mounted) return;
    final currentName = displayNameFor(translations, name: category.name, isDefault: category.isDefault);
    final result = await showEntityFormSheet(
      context,
      title: translations.t('categories.edit'),
      translations: translations,
      initialName: currentName,
      initialColor: category.color,
      initialIcon: category.icon,
      asCategory: true,
      withIcon: _iconsEnabled,
      fallbackColor: _inheritedColor([for (final c in _path) if (c.id != category.id) c]) ?? randomCategoryColor(category.id),
    );
    if (result == null) return;
    final repo = ref.read(categoryRepositoryProvider);
    try {
      if (result.name != currentName) await repo.rename(category.id, result.name);
    } on DuplicateNameException catch (e) {
      if (mounted) showDuplicateNameToast(context, translations, e.name);
      return;
    }
    await repo.updateAppearance(category.id, color: result.color, icon: result.icon);
    // The open category can be edited too: show its new name.
    final updated = await repo.byId(category.id);
    _open([for (final c in _path) c.id == category.id ? updated ?? c : c]);
  }

  Future<bool> _confirmDeleteSelected(List<Category> categories) async {
    final repo = ref.read(categoryRepositoryProvider);
    var budgetCount = 0;
    for (final category in categories) {
      budgetCount += await repo.budgetCount(category.id);
    }
    final translations = await ref.read(translationsProvider.future);
    if (!mounted) return false;
    return confirmCatalogDelete(
      context,
      translations,
      section: 'categories',
      names: [for (final category in categories) displayNameFor(translations, name: category.name, isDefault: category.isDefault)],
      budgetCount: budgetCount,
    );
  }

  Future<void> _delete(Category category) async {
    final index = _children.indexOf(category);
    setState(() => _children.remove(category));
    try {
      await ref.read(categoryRepositoryProvider).delete(category.id);
    } catch (_) {
      if (index >= 0) setState(() => _children.insert(index, category));
      if (mounted) {
        final translations = ref.read(translationsProvider).asData?.value;
        showAppToast(
          context,
          (translations?.t('common.error_delete_named') ?? 'Could not delete "{{name}}"')
              .replaceAll('{{name}}', category.name),
          variant: ToastVariant.error,
        );
      }
    }
  }

  /// Wired to `onReorderItem`, which already adjusts [newIndex] for the removed
  /// item — so no `if (newIndex > oldIndex) newIndex -= 1` correction here.
  Future<void> _reorder(int oldIndex, int newIndex) async {
    final reordered = List<Category>.from(_children);
    final item = reordered.removeAt(oldIndex);
    reordered.insert(newIndex, item);
    setState(() => _children = reordered);
    await ref
        .read(categoryRepositoryProvider)
        .reorder(_currentParentId, reordered.map((c) => c.id).toList());
  }

  Future<void> _deleteSelected() async {
    final toDelete = _children.where((c) => selected.contains(c.id)).toList();
    if (!await _confirmDeleteSelected(toDelete)) return;
    for (final category in toDelete) {
      await _delete(category);
    }
    if (mounted) clearSelection();
  }

  @override
  Widget build(BuildContext context) {
    final translations = ref.watch(translationsProvider).asData?.value;
    String tr(String key) => translations?.t(key) ?? key;
    String name(Category c) =>
        translations == null ? c.name : displayNameFor(translations, name: c.name, isDefault: c.isDefault);
    final atRoot = _path.isEmpty;

    return CatalogScaffold(
      title: atRoot ? tr('settings_nav.categories') : name(_path.last),
      onUp: atRoot ? null : () => _open(_path.sublist(0, _path.length - 1)),
      actions: [
        if (!atRoot)
          TopBarCircleButton(
            icon: LucideIcons.pencil300,
            semanticLabel: tr('categories.edit'),
            onTap: () => _edit(_path.last),
          ),
      ],
      selectionCount: selected.length,
      onClearSelection: clearSelection,
      onDeleteSelection: _deleteSelected,
      header: atRoot
          ? Padding(
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
              // Switching type would leave the selection behind.
              child: IgnorePointer(
                ignoring: selecting,
                child: TypeTabs(
                  selected: _type,
                  onSelected: (type) => _open(const [], type: type),
                  translations: translations,
                ),
              ),
            )
          : _path.length > 1
              ? Padding(
                  padding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg),
                  child: Text(_path.map(name).join(' › '), style: Theme.of(context).textTheme.bodySmall),
                )
              : null,
      loading: _loading,
      emptyText: _children.isEmpty ? tr(atRoot ? 'categories.empty' : 'categories.empty_sub') : null,
      onAdd: _path.length >= 3 ? null : _create,
      addLabel: tr(atRoot ? 'categories.new' : 'categories.add_sub'),
      child: ReorderableListView.builder(
        padding: catalogListPadding,
        buildDefaultDragHandles: false,
        proxyDecorator: catalogDragDecorator,
        itemCount: _children.length,
        onReorderItem: _reorder,
        itemBuilder: (context, index) {
          final category = _children[index];
          return EntityListTile(
            key: ValueKey(category.id),
            title: name(category),
            mark: CategoryMark(
              title: name(category),
              icon: category.icon,
              color: hexToColor(category.color) ?? _inheritedColor(_path) ?? randomCategoryColor(category.id),
            ),
            opens: true,
            onTap: () => _open([..._path, category]),
            onEdit: () => _edit(category),
            editLabel: tr('categories.edit'),
            onToggleSelected: () => toggleSelected(category.id),
            selectionMode: selecting,
            selected: selected.contains(category.id),
            reorderIndex: index,
          );
        },
      ),
    );
  }
}
