import 'dart:developer' as developer;
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:share_plus/share_plus.dart';

import '../../../core/format/date.dart';
import '../../../core/i18n/translations.dart';
import '../../../core/providers/app_providers.dart';
import '../../../core/theme/app_theme.dart';
import '../../../domain/backup/auto_backup_service.dart';
import '../../../domain/backup/backup_service.dart';
import '../../../main.dart';
import '../../widgets/app_switch.dart';
import '../../widgets/app_toast.dart';
import '../../widgets/app_top_bar.dart';
import '../../widgets/confirm_dialog.dart';
import '../../widgets/hairline_list_tile.dart';

/// Outcome of a restore, successful or not, set by
/// [_BackupScreenState._restore] right before the provider tree is rebuilt
/// (R18); the first screen back up (dashboard) shows it once and clears it, since the [BackupScreen] instance that triggered the
/// restore is gone by the time the rebuild finishes.
class RestoreNotice {
  RestoreNotice._();
  static String? pendingMessage;
  static ToastVariant pendingVariant = ToastVariant.success;
}

/// Backup/restore (plan §5.4, v1 scope): copy the local `.sqlite` file and
/// share it, or overwrite the live database from a previously shared file.
/// Restoring always overwrites — there is no merge.
class BackupScreen extends ConsumerStatefulWidget {
  const BackupScreen({super.key});

  @override
  ConsumerState<BackupScreen> createState() => _BackupScreenState();
}

class _BackupScreenState extends ConsumerState<BackupScreen> {
  bool _busy = false;

  /// Whether what keeps the screen busy is the copy to share.
  bool _exporting = false;

  /// Safety copy of the data from before the last restore, if any; enables
  /// the "Undo restore" row.
  File? _undoFile;

  @override
  void initState() {
    super.initState();
    _loadUndoFile();
    _loadAutoBackup();
  }

  Future<void> _loadAutoBackup() async {
    try {
      await ref.read(autoBackupServiceProvider).load();
    } catch (e, st) {
      developer.log('auto backup settings failed', name: 'BackupScreen', error: e, stackTrace: st);
    }
  }

  /// Runs an automatic-backup action with the screen busy. A copy that fails
  /// shows up in the card itself; only unexpected errors get a toast.
  Future<void> _autoBackup(Future<void> Function(AutoBackupService service) action) async {
    setState(() => _busy = true);
    try {
      await action(ref.read(autoBackupServiceProvider));
    } catch (e, st) {
      developer.log('auto backup action failed', name: 'BackupScreen', error: e, stackTrace: st);
      if (mounted) {
        final t = ref.read(translationsProvider).asData?.value;
        showAppToast(
          context,
          t?.t('backup.auto_folder_error') ?? 'That folder cannot be used. Choose another one.',
          variant: ToastVariant.error,
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _loadUndoFile() async {
    final file = await ref.read(backupServiceProvider).latestPreRestoreBackup();
    if (mounted) setState(() => _undoFile = file);
  }

  Future<void> _export() async {
    final translations = ref.read(translationsProvider).asData?.value;
    setState(() => _busy = _exporting = true);
    try {
      final db = ref.read(databaseProvider);
      final backup = await ref.read(backupServiceProvider).createBackup(
            // Flush the WAL into the main file so the single-file backup is
            // complete; without this the last transactions could be missing.
            checkpoint: () => db.customStatement('PRAGMA wal_checkpoint(TRUNCATE)'),
          );
      if (!mounted) return;
      await Share.shareXFiles([XFile(backup.path)]);
    } catch (e, st) {
      developer.log('backup export failed', name: 'BackupScreen', error: e, stackTrace: st);
      if (mounted) {
        showAppToast(
          context,
          translations?.t('backup.export_failed') ?? 'Backup failed. Please try again.',
          variant: ToastVariant.error,
        );
      }
    } finally {
      if (mounted) setState(() => _busy = _exporting = false);
    }
  }

  Future<void> _import() async {
    final translations = ref.read(translationsProvider).asData?.value;
    // Any file type: a .sqlite received via WhatsApp/Drive often has no
    // usable MIME type or a renamed extension, so filtering by extension can
    // leave it greyed out on Android. The content is validated below instead.
    final result = await FilePicker.pickFiles(type: FileType.any);
    final path = result?.files.single.path;
    if (path == null) return;

    // Reject a wrong/corrupt/incompatible file up front, before asking to
    // confirm or tearing anything down (restoreBackup re-checks it anyway).
    try {
      ref.read(backupServiceProvider).validateBackup(File(path));
    } on InvalidBackupException catch (e, st) {
      developer.log('invalid backup picked', name: 'BackupScreen', error: e, stackTrace: st);
      if (mounted) showAppToast(context, _restoreErrorMessage(e, translations), variant: ToastVariant.error);
      return;
    }

    if (!mounted) return;
    final confirmed = await showConfirmDialog(
      context,
      title: translations?.t('backup.restore_title') ?? 'Restore backup',
      message: translations?.t('backup.restore_confirm_message') ??
          'This overwrites all current data with the selected backup. Your current data is saved first so you can undo it. Continue?',
      confirmLabel: translations?.t('backup.restore') ?? 'Restore',
      cancelLabel: translations?.t('common.cancel') ?? 'Cancel',
      destructive: true,
    );
    if (!confirmed || !mounted) return;

    await _restore(File(path), translations, translations?.t('backup.restored') ?? 'Backup restored.');
  }

  /// Overwrites the live database with [file] and restarts the app on it.
  Future<void> _restore(File file, Translations? translations, String successMessage) async {
    setState(() => _busy = true);
    final backupService = ref.read(backupServiceProvider);
    final db = ref.read(databaseProvider);
    // This screen is gone once the restart begins, so the outcome (also a
    // failure) is left in RestoreNotice instead of shown from here.
    try {
      // Tear down the whole provider tree (no live watchers left to throw)
      // before touching the file, then rebuild it fresh — see AppRestartScope
      // in main.dart (R18).
      await AppRestartScope.restart(context, () async {
        await db.close();
        await backupService.restoreBackup(file);
      });
      RestoreNotice.pendingVariant = ToastVariant.success;
      RestoreNotice.pendingMessage = successMessage;
    } catch (e, st) {
      developer.log('restore failed', name: 'BackupScreen', error: e, stackTrace: st);
      RestoreNotice.pendingVariant = ToastVariant.error;
      RestoreNotice.pendingMessage = _restoreErrorMessage(e, translations);
    }
  }

  /// User-facing message for a failed restore; the detail goes to the log.
  String _restoreErrorMessage(Object error, Translations? t) {
    if (error is InvalidBackupException) {
      return switch (error.reason) {
        InvalidBackupReason.notABackup => t?.t('backup.invalid_file') ?? 'The file is not a valid backup of this app.',
        InvalidBackupReason.tooNew =>
          t?.t('backup.too_new') ?? 'The backup is from a newer version of the app. Update the app to restore it.',
        InvalidBackupReason.tooOld =>
          t?.t('backup.too_old') ?? 'The backup is from an old version of the app that can no longer be restored.',
        InvalidBackupReason.extraColumns => (t?.t('backup.extra_columns') ??
                'The backup has columns this version of the app does not know, so it was not restored: {{columns}}.')
            .replaceAll('{{columns}}', error.detail ?? ''),
        InvalidBackupReason.missingColumns => (t?.t('backup.missing_columns') ??
                'The backup is missing columns that cannot be added automatically, so it was not restored: {{columns}}.')
            .replaceAll('{{columns}}', error.detail ?? ''),
      };
    }
    return t?.t('backup.restore_failed') ?? 'Restore failed.';
  }

  /// Restores the data saved right before the last restore.
  Future<void> _undoRestore(File snapshot) async {
    final translations = ref.read(translationsProvider).asData?.value;
    final confirmed = await showConfirmDialog(
      context,
      title: translations?.t('backup.undo_title') ?? 'Undo restore',
      message: translations?.t('backup.undo_confirm_message') ??
          'This replaces your current data with the data you had before the last restore. Continue?',
      confirmLabel: translations?.t('backup.restore') ?? 'Restore',
      cancelLabel: translations?.t('common.cancel') ?? 'Cancel',
      destructive: true,
    );
    if (!confirmed || !mounted) return;

    await _restore(snapshot, translations, translations?.t('backup.undone') ?? 'Restore undone.');
  }

  String _takenAtLabel(File backup) {
    final at = BackupService.takenAt(backup);
    return at == null ? '' : formatDateTime(at);
  }

  /// The automatic copies: the switch, and while they are on, where they go
  /// and how the last one went.
  List<Widget> _autoBackupRows(AutoBackupSettings settings, String Function(String) tr) {
    final last = settings.lastBackupAt;
    final over = context.semanticColors.over;
    return [
      HairlineListTile(
        icon: LucideIcons.calendarClock300,
        title: tr('backup.auto_title'),
        subtitle: tr('backup.auto_subtitle'),
        trailing: AppSwitch(
          value: settings.enabled,
          semanticLabel: tr('backup.auto_title'),
          onChanged: _busy ? null : (on) => _autoBackup((s) => s.setEnabled(on)),
        ),
        showDivider: false,
      ),
      if (settings.enabled) ...[
        if (settings.lastFailed)
          HairlineListTile(
            icon: LucideIcons.triangleAlert300,
            iconColor: over,
            title: tr('backup.auto_failed'),
            subtitle: tr('backup.auto_retry'),
            trailing: Icon(LucideIcons.refreshCw300, size: 18, color: context.appColors.textMuted),
            onTap: _busy ? null : () => _autoBackup((s) => s.runIfDue()),
            showDivider: false,
          ),
        HairlineListTile(
          icon: LucideIcons.folder300,
          title: tr('backup.auto_folder'),
          subtitle: settings.folderName,
          onTap: _busy ? null : () => _autoBackup((s) => s.chooseFolder()),
          showDivider: false,
        ),
        HairlineListTile(
          icon: LucideIcons.checkCircle2300,
          title: tr('backup.auto_last'),
          subtitle: last == null ? tr('backup.auto_none') : formatDateTime(last),
          trailing: const SizedBox.shrink(),
          showDivider: false,
        ),
      ],
    ];
  }

  @override
  Widget build(BuildContext context) {
    final t = ref.watch(translationsProvider).asData?.value;
    String tr(String key) => t?.t(key) ?? key;
    final autoBackup = ref.watch(autoBackupServiceProvider);
    return Scaffold(
      body: Column(
        children: [
          AppTopBar(
            title: tr('settings_nav.backup'),
            onBack: () => Navigator.of(context).maybePop(),
            showSettings: false,
          ),
          Expanded(
            child: AbsorbPointer(
              absorbing: _busy,
              child: ListView(
                padding: const EdgeInsets.fromLTRB(AppSpacing.sm, AppSpacing.sm, AppSpacing.sm, AppSpacing.xxl),
                children: [
                  HairlineListTile(
                    icon: LucideIcons.upload300,
                    title: tr('backup.export_title'),
                    subtitle: tr('backup.export_subtitle'),
                    trailing: _exporting
                        ? const SizedBox.square(dimension: 20, child: CircularProgressIndicator(strokeWidth: 2))
                        : null,
                    onTap: _busy ? null : _export,
                    showDivider: false,
                  ),
                  HairlineListTile(
                    icon: LucideIcons.download300,
                    title: tr('backup.restore_title'),
                    subtitle: tr('backup.restore_subtitle'),
                    onTap: _busy ? null : _import,
                    showDivider: false,
                  ),
                  if (_undoFile != null)
                    HairlineListTile(
                      icon: LucideIcons.undo2300,
                      title: tr('backup.undo_title'),
                      subtitle: tr('backup.undo_subtitle').replaceAll('{{date}}', _takenAtLabel(_undoFile!)),
                      onTap: _busy ? null : () => _undoRestore(_undoFile!),
                      showDivider: false,
                    ),
                  if (autoBackup.isSupported)
                    ValueListenableBuilder(
                      valueListenable: autoBackup.settings,
                      builder: (context, settings, _) => settings == null
                          ? const SizedBox.shrink()
                          : Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                Divider(
                                  height: AppSpacing.xl,
                                  indent: AppSpacing.md,
                                  endIndent: AppSpacing.md,
                                  color: context.appColors.divider,
                                ),
                                ..._autoBackupRows(settings, tr),
                                Padding(
                                  padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md, vertical: AppSpacing.sm),
                                  child: Text(tr('backup.auto_hint'), style: Theme.of(context).textTheme.bodySmall),
                                ),
                              ],
                            ),
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
