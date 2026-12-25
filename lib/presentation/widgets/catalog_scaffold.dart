import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/i18n/translations.dart';
import '../../core/providers/app_providers.dart';
import '../../core/theme/app_theme.dart';
import 'app_top_bar.dart';
import 'canut_art.dart';
import 'confirm_dialog.dart';
import 'empty_state.dart';

/// Multi-selection of a catalog list: a long press starts it, and it ends by
/// itself when nothing is left selected.
mixin CatalogSelection<T extends ConsumerStatefulWidget> on ConsumerState<T> {
  final Set<String> selected = {};

  bool get selecting => selected.isNotEmpty;

  void toggleSelected(String id) => setState(() {
        if (!selected.remove(id)) selected.add(id);
      });

  void clearSelection() => setState(selected.clear);
}

/// Shell of the Manage catalogs (categories, tags, payment methods, ...): top
/// bar with back button or selection actions, the list or its loading and
/// empty states, and the add button.
class CatalogScaffold extends StatelessWidget {
  const CatalogScaffold({
    super.key,
    required this.title,
    required this.selectionCount,
    required this.onClearSelection,
    required this.onDeleteSelection,
    required this.loading,
    required this.emptyText,
    required this.child,
    this.onUp,
    this.actions = const [],
    this.header,
    this.onAdd,
    this.addLabel,
  });

  final String title;
  final int selectionCount;
  final VoidCallback onClearSelection;
  final VoidCallback onDeleteSelection;
  final bool loading;

  /// Shown instead of [child]; null when there is something to list.
  final String? emptyText;
  final Widget child;

  /// Goes up one level inside the screen; null when back leaves it.
  final VoidCallback? onUp;
  final List<Widget> actions;

  /// Fixed above the list.
  final Widget? header;

  /// Null hides the add button.
  final VoidCallback? onAdd;
  final String? addLabel;

  @override
  Widget build(BuildContext context) {
    final selecting = selectionCount > 0;
    return PopScope(
      canPop: !selecting && onUp == null,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        selecting ? onClearSelection() : onUp?.call();
      },
      child: Scaffold(
        body: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            AppTopBar(
              title: title,
              onBack: () => Navigator.of(context).maybePop(),
              showSettings: false,
              actions: actions,
              selectionCount: selectionCount,
              onClearSelection: onClearSelection,
              onDeleteSelection: onDeleteSelection,
            ),
            ?header,
            Expanded(
              child: loading
                  ? const Center(child: CircularProgressIndicator())
                  : emptyText != null
                      ? EmptyState(emptyText!, scene: CanutScene.empty)
                      : child,
            ),
          ],
        ),
        // Out of the way of the drag handles while selecting.
        floatingActionButton: onAdd == null || selecting
            ? null
            : Consumer(
                builder: (context, ref, _) => FloatingActionButton.extended(
                  onPressed: onAdd,
                  tooltip: addLabel,
                  icon: const Icon(LucideIcons.plus300, size: 24),
                  label: Text(ref.watch(translationsProvider).asData?.value.t('common.add') ?? 'Add'),
                ),
              ),
      ),
    );
  }
}

/// Padding of a catalog's list: its rows add the rest of the screen margin.
const catalogListPadding = EdgeInsets.fromLTRB(AppSpacing.md, AppSpacing.xs, AppSpacing.md, AppSpacing.fabClearance);

/// The row being dragged: a flat fill, without the default shadow.
Widget catalogDragDecorator(Widget child, int index, Animation<double> animation) => Builder(
      builder: (context) => Material(
        color: context.appColors.surfaceAlt,
        borderRadius: BorderRadius.circular(AppDimens.radiusCard),
        child: child,
      ),
    );

/// Asks before deleting the items called [names] of the catalog whose copy
/// lives under [section], saying what goes with them: their [budgetCount]
/// budgets when there are any, or else what happens to their transactions.
Future<bool> confirmCatalogDelete(
  BuildContext context,
  Translations translations, {
  required String section,
  required List<String> names,
  int budgetCount = 0,
}) {
  final one = names.length == 1;
  final budgetSection = section == 'categories' ? section : 'common';
  final message = budgetCount > 0
      ? translations.t('$budgetSection.delete_with_budgets${one ? '' : '_multi'}').replaceAll('{{count}}', '$budgetCount')
      : '${translations.t(one ? 'common.delete_named' : 'common.delete_selected').replaceAll('{{count}}', '${names.length}')}'
          '\n\n${translations.t('$section.delete_warning')}';
  return showConfirmDialog(
    context,
    title: translations.t('$section.delete_title'),
    message: message.replaceAll('{{name}}', names.first),
    confirmLabel: translations.t('common.delete'),
    cancelLabel: translations.t('common.cancel'),
    destructive: true,
  );
}
