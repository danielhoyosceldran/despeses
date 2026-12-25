import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/providers/app_providers.dart';
import '../../../data/database.dart';
import '../../../domain/repositories/errors.dart';
import '../../widgets/app_toast.dart';
import '../../widgets/catalog_scaffold.dart';
import '../../widgets/entity_list_tile.dart';
import '../../widgets/event_project_form_sheet.dart';

class ProjectsScreen extends ConsumerStatefulWidget {
  const ProjectsScreen({super.key});

  @override
  ConsumerState<ProjectsScreen> createState() => _ProjectsScreenState();
}

class _ProjectsScreenState extends ConsumerState<ProjectsScreen> with CatalogSelection {
  List<Project> _projects = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final projects = await ref.read(projectRepositoryProvider).listAll();
    if (!mounted) return;
    setState(() {
      _projects = projects;
      _loading = false;
    });
  }

  Future<void> _create() async {
    final translations = await ref.read(translationsProvider.future);
    if (!mounted) return;
    final result = await showEventProjectFormSheet(
      context,
      title: translations.t('projects.new'),
      translations: translations,
    );
    if (result == null) return;
    try {
      await ref.read(projectRepositoryProvider).create(
            name: result.name,
            description: result.description,
            startsAt: result.startsAt,
            endsAt: result.endsAt,
          );
    } on DuplicateNameException catch (e) {
      if (mounted) showDuplicateNameToast(context, translations, e.name);
      return;
    }
    _load();
  }

  Future<void> _edit(Project project) async {
    final translations = await ref.read(translationsProvider.future);
    if (!mounted) return;
    final result = await showEventProjectFormSheet(
      context,
      title: translations.t('projects.edit'),
      translations: translations,
      initialName: project.name,
      initialDescription: project.description,
      initialStartsAt: project.startsAt,
      initialEndsAt: project.endsAt,
    );
    if (result == null) return;
    try {
      await ref.read(projectRepositoryProvider).update(
            project.id,
            name: result.name,
            description: result.description,
            startsAt: result.startsAt,
            endsAt: result.endsAt,
          );
    } on DuplicateNameException catch (e) {
      if (mounted) showDuplicateNameToast(context, translations, e.name);
      return;
    }
    _load();
  }

  Future<bool> _confirmDeleteSelected(List<Project> projects) async {
    final repo = ref.read(projectRepositoryProvider);
    var budgetCount = 0;
    for (final project in projects) {
      budgetCount += await repo.budgetCount(project.id);
    }
    final translations = await ref.read(translationsProvider.future);
    if (!mounted) return false;
    return confirmCatalogDelete(
      context,
      translations,
      section: 'projects',
      names: [for (final project in projects) project.name],
      budgetCount: budgetCount,
    );
  }

  Future<void> _deleteSelected() async {
    final toDelete = _projects.where((p) => selected.contains(p.id)).toList();
    if (!await _confirmDeleteSelected(toDelete)) return;
    for (final project in toDelete) {
      await _delete(project);
    }
    if (mounted) clearSelection();
  }

  Future<void> _delete(Project project) async {
    final index = _projects.indexOf(project);
    setState(() => _projects.remove(project));
    try {
      await ref.read(projectRepositoryProvider).delete(project.id);
    } catch (_) {
      if (index >= 0) setState(() => _projects.insert(index, project));
      if (mounted) {
        final translations = ref.read(translationsProvider).asData?.value;
        showAppToast(
          context,
          (translations?.t('common.error_delete_named') ?? 'Could not delete "{{name}}"')
              .replaceAll('{{name}}', project.name),
          variant: ToastVariant.error,
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final translations = ref.watch(translationsProvider).asData?.value;
    String tr(String key) => translations?.t(key) ?? key;

    return CatalogScaffold(
      title: tr('settings_nav.projects'),
      selectionCount: selected.length,
      onClearSelection: clearSelection,
      onDeleteSelection: _deleteSelected,
      loading: _loading,
      emptyText: _projects.isEmpty ? tr('projects.empty') : null,
      onAdd: _create,
      addLabel: tr('projects.new'),
      child: ListView.builder(
        padding: catalogListPadding,
        itemCount: _projects.length,
        itemBuilder: (context, index) {
          final project = _projects[index];
          return EntityListTile(
            key: ValueKey(project.id),
            title: project.name,
            subtitle: eventProjectSubtitle(
              translations,
              startsAt: project.startsAt,
              endsAt: project.endsAt,
              description: project.description,
            ),
            onTap: () => _edit(project),
            onToggleSelected: () => toggleSelected(project.id),
            selectionMode: selecting,
            selected: selected.contains(project.id),
          );
        },
      ),
    );
  }
}
