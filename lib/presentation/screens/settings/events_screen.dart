import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/providers/app_providers.dart';
import '../../../data/database.dart';
import '../../../domain/repositories/errors.dart';
import '../../widgets/app_toast.dart';
import '../../widgets/catalog_scaffold.dart';
import '../../widgets/entity_list_tile.dart';
import '../../widgets/event_project_form_sheet.dart';

class EventsScreen extends ConsumerStatefulWidget {
  const EventsScreen({super.key});

  @override
  ConsumerState<EventsScreen> createState() => _EventsScreenState();
}

class _EventsScreenState extends ConsumerState<EventsScreen> with CatalogSelection {
  List<Event> _events = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final events = await ref.read(eventRepositoryProvider).listAll();
    if (!mounted) return;
    setState(() {
      _events = events;
      _loading = false;
    });
  }

  Future<void> _create() async {
    final translations = await ref.read(translationsProvider.future);
    if (!mounted) return;
    final result = await showEventProjectFormSheet(
      context,
      title: translations.t('events.new'),
      translations: translations,
    );
    if (result == null) return;
    try {
      await ref.read(eventRepositoryProvider).create(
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

  Future<void> _edit(Event event) async {
    final translations = await ref.read(translationsProvider.future);
    if (!mounted) return;
    final result = await showEventProjectFormSheet(
      context,
      title: translations.t('events.edit'),
      translations: translations,
      initialName: event.name,
      initialDescription: event.description,
      initialStartsAt: event.startsAt,
      initialEndsAt: event.endsAt,
    );
    if (result == null) return;
    try {
      await ref.read(eventRepositoryProvider).update(
            event.id,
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

  Future<bool> _confirmDeleteSelected(List<Event> events) async {
    final repo = ref.read(eventRepositoryProvider);
    var budgetCount = 0;
    for (final event in events) {
      budgetCount += await repo.budgetCount(event.id);
    }
    final translations = await ref.read(translationsProvider.future);
    if (!mounted) return false;
    return confirmCatalogDelete(
      context,
      translations,
      section: 'events',
      names: [for (final event in events) event.name],
      budgetCount: budgetCount,
    );
  }

  Future<void> _deleteSelected() async {
    final toDelete = _events.where((e) => selected.contains(e.id)).toList();
    if (!await _confirmDeleteSelected(toDelete)) return;
    for (final event in toDelete) {
      await _delete(event);
    }
    if (mounted) clearSelection();
  }

  Future<void> _delete(Event event) async {
    final index = _events.indexOf(event);
    setState(() => _events.remove(event));
    try {
      await ref.read(eventRepositoryProvider).delete(event.id);
    } catch (_) {
      // Delete failed — undo the optimistic removal so the row doesn't vanish
      // from the UI while still living in the DB (X2).
      if (index >= 0) setState(() => _events.insert(index, event));
      if (mounted) {
        final translations = ref.read(translationsProvider).asData?.value;
        showAppToast(
          context,
          (translations?.t('common.error_delete_named') ?? 'Could not delete "{{name}}"')
              .replaceAll('{{name}}', event.name),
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
      title: tr('settings_nav.events'),
      selectionCount: selected.length,
      onClearSelection: clearSelection,
      onDeleteSelection: _deleteSelected,
      loading: _loading,
      emptyText: _events.isEmpty ? tr('events.empty') : null,
      onAdd: _create,
      addLabel: tr('events.new'),
      child: ListView.builder(
        padding: catalogListPadding,
        itemCount: _events.length,
        itemBuilder: (context, index) {
          final event = _events[index];
          return EntityListTile(
            key: ValueKey(event.id),
            title: event.name,
            subtitle: eventProjectSubtitle(
              translations,
              startsAt: event.startsAt,
              endsAt: event.endsAt,
              description: event.description,
            ),
            onTap: () => _edit(event),
            onToggleSelected: () => toggleSelected(event.id),
            selectionMode: selecting,
            selected: selected.contains(event.id),
          );
        },
      ),
    );
  }
}
