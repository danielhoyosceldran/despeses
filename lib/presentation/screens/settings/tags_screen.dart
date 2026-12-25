import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/i18n/display_name.dart';
import '../../../core/providers/app_providers.dart';
import '../../../core/theme/app_theme.dart';
import '../../../data/database.dart';
import '../../../domain/repositories/errors.dart';
import '../../widgets/app_toast.dart';
import '../../widgets/catalog_scaffold.dart';
import '../../widgets/entity_form_sheet.dart';
import '../../widgets/entity_list_tile.dart';

class TagsScreen extends ConsumerStatefulWidget {
  const TagsScreen({super.key});

  @override
  ConsumerState<TagsScreen> createState() => _TagsScreenState();
}

class _TagsScreenState extends ConsumerState<TagsScreen> with CatalogSelection {
  List<TagGroup> _groups = [];
  Map<String, List<Tag>> _tagsByGroup = {};
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final groupRepo = ref.read(tagGroupRepositoryProvider);
    final tagRepo = ref.read(tagRepositoryProvider);
    final groups = await groupRepo.listAll();
    final byGroup = <String, List<Tag>>{};
    for (final group in groups) {
      byGroup[group.id] = await tagRepo.listByGroup(group.id);
    }
    if (!mounted) return;
    setState(() {
      _groups = groups;
      _tagsByGroup = byGroup;
      _loading = false;
    });
  }

  Future<void> _create(String groupId) async {
    final translations = await ref.read(translationsProvider.future);
    if (!mounted) return;
    final result = await showEntityFormSheet(
      context,
      title: translations.t('tags.new'),
      translations: translations,
    );
    if (result == null) return;
    try {
      await ref.read(tagRepositoryProvider).create(
            name: result.name,
            tagGroupId: groupId,
            color: result.color,
            icon: result.icon,
          );
    } on DuplicateNameException catch (e) {
      if (mounted) showDuplicateNameToast(context, translations, e.name);
      return;
    }
    _load();
  }

  Future<void> _edit(Tag tag, String currentName) async {
    final translations = await ref.read(translationsProvider.future);
    if (!mounted) return;
    final result = await showEntityFormSheet(
      context,
      title: translations.t('tags.edit'),
      translations: translations,
      initialName: currentName,
      initialColor: tag.color,
      initialIcon: tag.icon,
    );
    if (result == null) return;
    final repo = ref.read(tagRepositoryProvider);
    try {
      if (result.name != currentName) await repo.rename(tag.id, result.name);
    } on DuplicateNameException catch (e) {
      if (mounted) showDuplicateNameToast(context, translations, e.name);
      return;
    }
    await repo.updateAppearance(tag.id, color: result.color, icon: result.icon);
    _load();
  }

  Future<bool> _confirmDeleteSelected(List<Tag> tags) async {
    final repo = ref.read(tagRepositoryProvider);
    var budgetCount = 0;
    for (final tag in tags) {
      budgetCount += await repo.budgetCount(tag.id);
    }
    final translations = await ref.read(translationsProvider.future);
    if (!mounted) return false;
    return confirmCatalogDelete(
      context,
      translations,
      section: 'tags',
      names: [for (final tag in tags) displayNameFor(translations, name: tag.name, isDefault: tag.isDefault)],
      budgetCount: budgetCount,
    );
  }

  Future<void> _delete(Tag tag) async {
    final list = _tagsByGroup[tag.tagGroupId];
    final index = list?.indexOf(tag) ?? -1;
    setState(() => list?.remove(tag));
    try {
      await ref.read(tagRepositoryProvider).delete(tag.id);
    } catch (_) {
      if (index >= 0) setState(() => list?.insert(index, tag));
      if (mounted) {
        final translations = ref.read(translationsProvider).asData?.value;
        showAppToast(
          context,
          (translations?.t('common.error_delete_named') ?? 'Could not delete "{{name}}"')
              .replaceAll('{{name}}', tag.name),
          variant: ToastVariant.error,
        );
      }
    }
  }

  /// Wired to `onReorderItem`, which already adjusts [newIndex] for the removed
  /// item — so no `if (newIndex > oldIndex) newIndex -= 1` correction here.
  Future<void> _reorder(String groupId, int oldIndex, int newIndex) async {
    final reordered = List<Tag>.from(_tagsByGroup[groupId]!);
    final item = reordered.removeAt(oldIndex);
    reordered.insert(newIndex, item);
    setState(() => _tagsByGroup[groupId] = reordered);
    await ref.read(tagRepositoryProvider).reorder(groupId, reordered.map((t) => t.id).toList());
  }

  Future<void> _deleteSelected() async {
    final toDelete = _tagsByGroup.values.expand((tags) => tags).where((t) => selected.contains(t.id)).toList();
    if (!await _confirmDeleteSelected(toDelete)) return;
    for (final tag in toDelete) {
      await _delete(tag);
    }
    if (mounted) clearSelection();
  }

  @override
  Widget build(BuildContext context) {
    final translations = ref.watch(translationsProvider).asData?.value;
    String tr(String key) => translations?.t(key) ?? key;

    return CatalogScaffold(
      title: tr('settings_nav.tags'),
      selectionCount: selected.length,
      onClearSelection: clearSelection,
      onDeleteSelection: _deleteSelected,
      loading: _loading,
      emptyText: _groups.isEmpty ? tr('tags.empty') : null,
      child: ListView(
        padding: catalogListPadding.copyWith(bottom: AppSpacing.xxl),
        children: [
          for (final group in _groups) ...[
            Padding(
              padding: const EdgeInsets.only(left: AppSpacing.sm),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      translations == null ? group.name : tagGroupDisplayName(translations, group.name),
                      style: appSectionStyle(context.appColors),
                    ),
                  ),
                  IconButton(
                    icon: Icon(LucideIcons.plus300, size: 20, color: context.appColors.accent),
                    tooltip: tr('tags.new'),
                    onPressed: () => _create(group.id),
                  ),
                ],
              ),
            ),
            if (_tagsByGroup[group.id]?.isEmpty ?? true)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: AppSpacing.sm, vertical: AppSpacing.xs),
                child: Text(tr('tags.empty_group'), style: Theme.of(context).textTheme.bodySmall),
              )
            else
              ReorderableListView.builder(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                buildDefaultDragHandles: false,
                proxyDecorator: catalogDragDecorator,
                itemCount: _tagsByGroup[group.id]!.length,
                onReorderItem: (oldIndex, newIndex) => _reorder(group.id, oldIndex, newIndex),
                itemBuilder: (context, index) {
                  final tag = _tagsByGroup[group.id]![index];
                  final label = translations == null
                      ? tag.name
                      : displayNameFor(translations, name: tag.name, isDefault: tag.isDefault);
                  return EntityListTile(
                    key: ValueKey(tag.id),
                    title: label,
                    color: hexToColor(tag.color),
                    icon: tag.icon,
                    onTap: () => _edit(tag, label),
                    onToggleSelected: () => toggleSelected(tag.id),
                    selectionMode: selecting,
                    selected: selected.contains(tag.id),
                    reorderIndex: index,
                  );
                },
              ),
            const SizedBox(height: AppSpacing.lg),
          ],
        ],
      ),
    );
  }
}
