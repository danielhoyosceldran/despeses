import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/i18n/display_name.dart';
import '../../../core/providers/app_providers.dart';
import '../../../data/database.dart';
import '../../../domain/repositories/errors.dart';
import '../../../domain/repositories/tag_repository.dart';
import '../../widgets/app_toast.dart';
import '../../widgets/catalog_scaffold.dart';
import '../../widgets/entity_form_sheet.dart';
import '../../widgets/entity_list_tile.dart';

class TagGroupsScreen extends ConsumerStatefulWidget {
  const TagGroupsScreen({super.key});

  @override
  ConsumerState<TagGroupsScreen> createState() => _TagGroupsScreenState();
}

class _TagGroupsScreenState extends ConsumerState<TagGroupsScreen> with CatalogSelection {
  List<TagGroup> _groups = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final groups = await ref.read(tagGroupRepositoryProvider).listAll();
    if (!mounted) return;
    setState(() {
      _groups = groups;
      _loading = false;
    });
  }

  Future<void> _create() async {
    final translations = await ref.read(translationsProvider.future);
    if (!mounted) return;
    final result = await showEntityFormSheet(
      context,
      title: translations.t('tag_groups.new'),
      translations: translations,
      withColor: false,
      withIcon: false,
    );
    if (result == null) return;
    try {
      await ref.read(tagGroupRepositoryProvider).create(result.name);
    } on DuplicateNameException catch (e) {
      if (mounted) showDuplicateNameToast(context, translations, e.name);
      return;
    }
    _load();
  }

  Future<void> _rename(TagGroup group, String currentName) async {
    final translations = await ref.read(translationsProvider.future);
    if (!mounted) return;
    final result = await showEntityFormSheet(
      context,
      title: translations.t('tag_groups.rename'),
      translations: translations,
      initialName: currentName,
      withColor: false,
      withIcon: false,
    );
    if (result == null) return;
    try {
      await ref.read(tagGroupRepositoryProvider).rename(group.id, result.name);
    } on DuplicateNameException catch (e) {
      if (mounted) showDuplicateNameToast(context, translations, e.name);
      return;
    }
    _load();
  }

  Future<void> _delete(TagGroup group) async {
    final index = _groups.indexOf(group);
    setState(() => _groups.remove(group));
    try {
      // Throws StateError for the reserved "ungrouped" group — treat like any
      // failure: restore the row and tell the user, don't swallow it (X2).
      await ref.read(tagGroupRepositoryProvider).delete(group.id);
    } catch (_) {
      if (index >= 0) setState(() => _groups.insert(index, group));
      if (mounted) {
        final translations = ref.read(translationsProvider).asData?.value;
        showAppToast(
          context,
          (translations?.t('common.error_delete_named') ?? 'Could not delete "{{name}}"')
              .replaceAll('{{name}}', group.name),
          variant: ToastVariant.error,
        );
      }
    }
  }

  /// Wired to `onReorderItem`, which already adjusts [newIndex] for the removed
  /// item — so no `if (newIndex > oldIndex) newIndex -= 1` correction here.
  Future<void> _reorder(int oldIndex, int newIndex) async {
    final reordered = List<TagGroup>.from(_groups);
    final item = reordered.removeAt(oldIndex);
    reordered.insert(newIndex, item);
    setState(() => _groups = reordered);
    await ref.read(tagGroupRepositoryProvider).reorder(reordered.map((g) => g.id).toList());
  }

  Future<void> _deleteSelected() async {
    final toDelete = _groups.where((g) => selected.contains(g.id)).toList();
    final translations = ref.read(translationsProvider).asData?.value;
    if (translations == null) return;
    final confirmed = await confirmCatalogDelete(
      context,
      translations,
      section: 'tag_groups',
      names: [for (final g in toDelete) tagGroupDisplayName(translations, g.name)],
    );
    if (!confirmed) return;
    for (final group in toDelete) {
      await _delete(group);
    }
    if (mounted) clearSelection();
  }

  @override
  Widget build(BuildContext context) {
    final translations = ref.watch(translationsProvider).asData?.value;
    String tr(String key) => translations?.t(key) ?? key;

    return CatalogScaffold(
      title: tr('settings_nav.tag_groups'),
      selectionCount: selected.length,
      onClearSelection: clearSelection,
      onDeleteSelection: _deleteSelected,
      loading: _loading,
      emptyText: _groups.isEmpty ? tr('tag_groups.empty') : null,
      onAdd: _create,
      addLabel: tr('tag_groups.new'),
      child: ReorderableListView.builder(
        padding: catalogListPadding,
        buildDefaultDragHandles: false,
        proxyDecorator: catalogDragDecorator,
        itemCount: _groups.length,
        onReorderItem: _reorder,
        itemBuilder: (context, index) {
          final group = _groups[index];
          final label = translations == null ? group.name : tagGroupDisplayName(translations, group.name);
          // Where the tags of a deleted group go: it can only be moved.
          final isUngrouped = group.name == ungroupedKey;
          return EntityListTile(
            key: ValueKey(group.id),
            title: label,
            onTap: isUngrouped ? null : () => _rename(group, label),
            onToggleSelected: isUngrouped ? null : () => toggleSelected(group.id),
            selectionMode: selecting,
            selected: selected.contains(group.id),
            reorderIndex: index,
          );
        },
      ),
    );
  }
}
