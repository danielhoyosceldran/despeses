import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/i18n/translations.dart';
import '../../core/theme/app_theme.dart';
import 'bottom_action_panel.dart';
import 'swipe_down_to_close.dart';
import 'unsaved_changes_guard.dart';

/// Frame of the full-screen entry forms: the bar that closes them, the
/// scrolling fields, what is still missing, "Save" always in the same place,
/// and the panel where the pickers open.
class EntryScaffold extends StatefulWidget {
  const EntryScaffold({
    super.key,
    required this.overlayMode,
    required this.onRequestClose,
    required this.translations,
    required this.onSave,
    required this.children,
    this.title,
    this.actions,
    this.problem,
    this.onNext,
    this.panel,
    this.tallPanel = false,
    this.activeRow,
  });

  /// Hosted as a drag-up sheet instead of a route (see [UnsavedChangesGuard]).
  final bool overlayMode;
  final Future<void> Function() onRequestClose;
  final Translations? translations;

  /// Null only while saving: with fields missing it is still pressed, to be
  /// told which.
  final VoidCallback? onSave;
  final List<Widget> children;
  final String? title;
  final List<Widget>? actions;

  /// Why the last attempt to save didn't go through.
  final String? problem;

  /// Shows "Next" beside "Save". Secondary: "Save" stays the main action.
  final VoidCallback? onNext;

  /// The open picker; null when closed.
  final Widget? panel;

  /// For calendars.
  final bool tallPanel;

  /// Row the panel belongs to, kept in view above it.
  final GlobalKey? activeRow;

  /// "Missing: Amount, Name", or null when [fields] is empty.
  static String? missing(Translations? translations, List<String> fields) => fields.isEmpty
      ? null
      : (translations?.t('expenses.missing_fields') ?? 'Missing: {{fields}}')
          .replaceAll('{{fields}}', fields.join(', '));

  @override
  State<EntryScaffold> createState() => _EntryScaffoldState();
}

class _EntryScaffoldState extends State<EntryScaffold> {
  @override
  void didUpdateWidget(EntryScaffold old) {
    super.didUpdateWidget(old);
    // Already open from the previous step, the panel won't report opening.
    if (widget.activeRow != null && widget.activeRow != old.activeRow) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _revealActiveRow());
    }
  }

  void _revealActiveRow() {
    if (!mounted) return;
    final row = widget.activeRow?.currentContext;
    if (row == null) return;
    for (final policy in const [
      ScrollPositionAlignmentPolicy.keepVisibleAtEnd,
      ScrollPositionAlignmentPolicy.keepVisibleAtStart,
    ]) {
      Scrollable.ensureVisible(row,
          duration: AppDimens.animFast, curve: AppDimens.animCurve, alignmentPolicy: policy);
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final textTheme = Theme.of(context).textTheme;
    final t = widget.translations;
    final title = widget.title;
    final problem = widget.problem;
    final open = widget.panel != null;
    return UnsavedChangesGuard(
      overlayMode: widget.overlayMode,
      onRequestClose: widget.onRequestClose,
      child: Scaffold(
        appBar: AppBar(
          leading: IconButton(icon: const Icon(LucideIcons.chevronDown300), onPressed: widget.onRequestClose),
          title: title == null ? null : Text(title),
          actions: widget.actions,
        ),
        body: Column(
          children: [
            Expanded(
              child: SwipeDownToClose(
                onClose: widget.onRequestClose,
                child: ListView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: const EdgeInsets.fromLTRB(AppSpacing.md, AppSpacing.sm, AppSpacing.md, AppSpacing.md),
                  children: widget.children,
                ),
              ),
            ),
            if (problem != null)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md, vertical: AppSpacing.sm),
                child: Semantics(
                  liveRegion: true,
                  child: Text(
                    problem,
                    textAlign: TextAlign.center,
                    style: textTheme.bodySmall!.copyWith(color: context.semanticColors.expense),
                  ),
                ),
              ),
            Padding(
              padding: const EdgeInsets.fromLTRB(AppSpacing.md, AppSpacing.sm, AppSpacing.md, AppSpacing.md),
              child: Row(
                children: [
                  Expanded(
                    child: FilledButton(onPressed: widget.onSave, child: Text(t?.t('common.save') ?? 'Save')),
                  ),
                  AnimatedSize(
                    duration: AppDimens.animFast,
                    curve: AppDimens.animCurve,
                    alignment: Alignment.centerLeft,
                    child: widget.onNext == null
                        ? const SizedBox(height: AppDimens.buttonHeight)
                        : Padding(
                            padding: const EdgeInsets.only(left: AppSpacing.sm),
                            child: OutlinedButton(
                              style: OutlinedButton.styleFrom(
                                foregroundColor: colors.text,
                                minimumSize: const Size(AppSpacing.xxl * 2, AppDimens.buttonHeight),
                                side: BorderSide(color: colors.border),
                                shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(AppDimens.radiusButton)),
                                textStyle: textTheme.titleMedium,
                              ),
                              onPressed: widget.onNext,
                              child: Text(t?.t('common.next') ?? 'Next'),
                            ),
                          ),
                  ),
                ],
              ),
            ),
            BottomActionPanel(
              isOpen: open,
              // Not `padding`: that one changes while the keyboard moves.
              maxHeight: (widget.tallPanel ? 380 : 340) + MediaQuery.viewPaddingOf(context).bottom,
              // Its last step is laid out in this same frame.
              onOpened: () => WidgetsBinding.instance.addPostFrameCallback((_) => _revealActiveRow()),
              child: widget.panel,
            ),
            // The open panel covers the system bar's inset by itself.
            AnimatedContainer(
              duration: AppDimens.animNormal,
              curve: AppDimens.animCurve,
              height: open ? 0 : MediaQuery.paddingOf(context).bottom,
            ),
          ],
        ),
      ),
    );
  }
}
