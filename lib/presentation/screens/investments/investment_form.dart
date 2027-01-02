import 'dart:developer' as developer;

import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/haptics/haptics.dart';
import '../../../core/i18n/translations.dart';
import '../../../core/providers/app_providers.dart';
import '../../widgets/app_toast.dart';
import '../../widgets/calendar_panel.dart';
import '../../widgets/confirm_dialog.dart';
import '../../widgets/simple_picker_sheet.dart';
import '../../widgets/unsaved_changes_guard.dart';

/// What the three investment forms share: their panel, closing with unsaved
/// changes, saving and deleting.
mixin InvestmentForm<T extends ConsumerStatefulWidget> on ConsumerState<T> {
  /// Overlay-mode close hook (see the other entry screens).
  void Function(Object? result)? get onClose;

  /// The field values; closing with others than the first ones asks first.
  List<Object?> snapshot();

  /// What keeps it from being saved, or null.
  String? problem();

  /// Opens the field [problem] is about.
  void goToProblem();

  /// Writes it. False keeps the form open: it already said why.
  Future<bool> write();

  late final List<Object?> _initial;
  bool _confirmingClose = false;
  bool _saving = false;
  bool _showProblem = false;

  String? openPanelId;
  Widget? panelContent;

  Translations? get translations => ref.read(translationsProvider).asData?.value;
  String tr(String key) => translations?.t(key) ?? key;

  /// Call once the fields hold their first values.
  void rememberInitial() => _initial = snapshot();

  /// Null until a save was attempted.
  String? get shownProblem => _showProblem ? problem() : null;

  VoidCallback? get onSave => _saving ? null : _save;

  void openPanel(String id, Widget content) {
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() {
      openPanelId = id;
      panelContent = content;
    });
  }

  void closePanel() {
    if (openPanelId == null) return;
    setState(() {
      openPanelId = null;
      panelContent = null;
    });
  }

  void pickDate(String id, DateTime? initial, ValueChanged<DateTime> onPicked) => openPanel(
        id,
        CalendarPanel(
          initial: initial ?? DateTime.now(),
          onSelected: (day) => _picked(() => onPicked(day)),
        ),
      );

  void pickOption<O>(
    String id, {
    required String title,
    required List<O> options,
    required O selected,
    required String Function(O) labelOf,
    required ValueChanged<O> onPicked,
  }) =>
      openPanel(
        id,
        SimplePickerContent<O>(
          title: title,
          items: options,
          labelOf: labelOf,
          isSelected: (o) => o == selected,
          onSelected: (o) => _picked(() => onPicked(o)),
        ),
      );

  void _picked(VoidCallback change) {
    ref.read(hapticsProvider).selection();
    setState(change);
    closePanel();
  }

  Future<void> requestClose() async {
    if (_confirmingClose) return;
    if (!listEquals(snapshot(), _initial)) {
      _confirmingClose = true;
      final discard = await confirmDiscardChanges(context, translations);
      _confirmingClose = false;
      if (!discard || !mounted) return;
    }
    close();
  }

  void close([Object? result]) {
    final onClose = this.onClose;
    if (onClose != null) {
      onClose(result);
    } else if (mounted) {
      Navigator.of(context).pop(result);
    }
  }

  Future<void> _save() async {
    if (_saving) return;
    if (problem() != null) {
      ref.read(hapticsProvider).medium();
      setState(() => _showProblem = true);
      goToProblem();
      return;
    }
    setState(() => _saving = true);
    try {
      if (await write() && mounted) {
        ref.read(hapticsProvider).light();
        close(true);
      }
    } catch (e, st) {
      developer.log('save failed', name: '$T', error: e, stackTrace: st);
      if (mounted) showAppToast(context, tr('common.error_save'), variant: ToastVariant.error);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  /// Trash button that asks [message] and then runs [delete], closing with
  /// [deletedResult].
  Widget deleteAction({
    required String title,
    required String message,
    required Future<void> Function() delete,
  }) =>
      IconButton(
        icon: const Icon(LucideIcons.trash2300, size: 20),
        tooltip: tr('common.delete'),
        onPressed: () async {
          final confirmed = await showConfirmDialog(
            context,
            title: title,
            message: message,
            confirmLabel: tr('common.delete'),
            cancelLabel: tr('common.cancel'),
            destructive: true,
          );
          if (!confirmed || !mounted) return;
          await delete();
          close(deletedResult);
        },
      );
}

/// What a form closes with once its item is deleted.
const deletedResult = 'deleted';
