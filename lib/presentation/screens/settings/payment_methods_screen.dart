import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/i18n/display_name.dart';
import '../../../core/providers/app_providers.dart';
import '../../../data/database.dart';
import '../../../domain/repositories/errors.dart';
import '../../widgets/app_toast.dart';
import '../../widgets/catalog_scaffold.dart';
import '../../widgets/entity_form_sheet.dart';
import '../../widgets/entity_list_tile.dart';

class PaymentMethodsScreen extends ConsumerStatefulWidget {
  const PaymentMethodsScreen({super.key});

  @override
  ConsumerState<PaymentMethodsScreen> createState() => _PaymentMethodsScreenState();
}

class _PaymentMethodsScreenState extends ConsumerState<PaymentMethodsScreen> with CatalogSelection {
  List<PaymentMethod> _methods = [];
  String? _favoriteId;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final methods = await ref.read(paymentMethodRepositoryProvider).listAll();
    final profile = await ref.read(profileRepositoryProvider).get();
    if (!mounted) return;
    setState(() {
      _methods = methods;
      _favoriteId = profile.favoritePaymentMethodId;
      _loading = false;
    });
  }

  Future<void> _create() async {
    final translations = await ref.read(translationsProvider.future);
    if (!mounted) return;
    final result = await showEntityFormSheet(
      context,
      title: translations.t('payment_methods.new'),
      translations: translations,
      withColor: false,
      initialFavorite: false,
    );
    if (result == null) return;
    final String id;
    try {
      id = await ref.read(paymentMethodRepositoryProvider).create(name: result.name, icon: result.icon);
    } on DuplicateNameException catch (e) {
      if (mounted) showDuplicateNameToast(context, translations, e.name);
      return;
    }
    if (result.favorite == true) await ref.read(profileRepositoryProvider).setFavoritePaymentMethod(id);
    _load();
  }

  Future<void> _edit(PaymentMethod method, String currentName) async {
    final translations = await ref.read(translationsProvider.future);
    if (!mounted) return;
    final result = await showEntityFormSheet(
      context,
      title: translations.t('payment_methods.edit'),
      translations: translations,
      initialName: currentName,
      initialIcon: method.icon,
      withColor: false,
      initialFavorite: method.id == _favoriteId,
    );
    if (result == null) return;
    final repo = ref.read(paymentMethodRepositoryProvider);
    try {
      if (result.name != currentName) await repo.rename(method.id, result.name);
    } on DuplicateNameException catch (e) {
      if (mounted) showDuplicateNameToast(context, translations, e.name);
      return;
    }
    await repo.updateIcon(method.id, result.icon);
    final wasFavorite = method.id == _favoriteId;
    if (result.favorite != wasFavorite) {
      await ref.read(profileRepositoryProvider).setFavoritePaymentMethod(result.favorite == true ? method.id : null);
    }
    _load();
  }

  Future<void> _delete(PaymentMethod method) async {
    final index = _methods.indexOf(method);
    setState(() => _methods.remove(method));
    try {
      await ref.read(paymentMethodRepositoryProvider).delete(method.id);
      // The database clears the favorite along with its method.
      if (method.id == _favoriteId) setState(() => _favoriteId = null);
    } catch (_) {
      if (index >= 0) setState(() => _methods.insert(index, method));
      if (mounted) {
        final translations = ref.read(translationsProvider).asData?.value;
        showAppToast(
          context,
          (translations?.t('common.error_delete_named') ?? 'Could not delete "{{name}}"')
              .replaceAll('{{name}}', method.name),
          variant: ToastVariant.error,
        );
      }
    }
  }

  /// Wired to `onReorderItem`, which already adjusts [newIndex] for the removed
  /// item — so no `if (newIndex > oldIndex) newIndex -= 1` correction here.
  Future<void> _reorder(int oldIndex, int newIndex) async {
    final reordered = List<PaymentMethod>.from(_methods);
    final item = reordered.removeAt(oldIndex);
    reordered.insert(newIndex, item);
    setState(() => _methods = reordered);
    await ref.read(paymentMethodRepositoryProvider).reorder(reordered.map((m) => m.id).toList());
  }

  Future<void> _deleteSelected() async {
    final toDelete = _methods.where((m) => selected.contains(m.id)).toList();
    final translations = ref.read(translationsProvider).asData?.value;
    // A new transaction requires a payment method, so at least one must stay.
    if (toDelete.length >= _methods.length) {
      showAppToast(
        context,
        translations?.t('payment_methods.cannot_delete_last') ?? 'There must be at least one payment method.',
        variant: ToastVariant.warning,
      );
      return;
    }
    if (translations == null) return;
    final confirmed = await confirmCatalogDelete(
      context,
      translations,
      section: 'payment_methods',
      names: [for (final m in toDelete) displayNameFor(translations, name: m.name, isDefault: m.isDefault)],
    );
    if (!confirmed) return;
    for (final method in toDelete) {
      await _delete(method);
    }
    if (mounted) clearSelection();
  }

  @override
  Widget build(BuildContext context) {
    final translations = ref.watch(translationsProvider).asData?.value;
    String tr(String key) => translations?.t(key) ?? key;

    return CatalogScaffold(
      title: tr('settings_nav.payment_methods'),
      selectionCount: selected.length,
      onClearSelection: clearSelection,
      onDeleteSelection: _deleteSelected,
      loading: _loading,
      emptyText: _methods.isEmpty ? tr('payment_methods.empty') : null,
      onAdd: _create,
      addLabel: tr('payment_methods.new'),
      child: ReorderableListView.builder(
        padding: catalogListPadding,
        buildDefaultDragHandles: false,
        proxyDecorator: catalogDragDecorator,
        itemCount: _methods.length,
        onReorderItem: _reorder,
        itemBuilder: (context, index) {
          final method = _methods[index];
          final label = translations == null
              ? method.name
              : displayNameFor(translations, name: method.name, isDefault: method.isDefault);
          return EntityListTile(
            key: ValueKey(method.id),
            title: label,
            icon: method.icon,
            favoriteLabel: method.id == _favoriteId ? tr('payment_methods.favorite') : null,
            onTap: () => _edit(method, label),
            onToggleSelected: () => toggleSelected(method.id),
            selectionMode: selecting,
            selected: selected.contains(method.id),
            reorderIndex: index,
          );
        },
      ),
    );
  }
}
