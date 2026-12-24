import 'dart:async';
import 'dart:convert';
import 'dart:developer' as developer;
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import 'backup_folder.dart';
import 'backup_service.dart';

@immutable
class AutoBackupSettings {
  const AutoBackupSettings({
    this.enabled = false,
    this.folder,
    this.folderName,
    this.lastBackupAt,
    this.lastFailed = false,
    this.unfinished,
  });

  factory AutoBackupSettings.fromJson(Map<String, dynamic> json) => AutoBackupSettings(
        enabled: json['enabled'] as bool? ?? false,
        folder: json['folder'] as String?,
        folderName: json['folderName'] as String?,
        lastBackupAt: DateTime.tryParse(json['lastBackupAt'] as String? ?? ''),
        lastFailed: json['lastFailed'] as bool? ?? false,
        unfinished: json['unfinished'] as String?,
      );

  final bool enabled;

  /// Handle of the chosen folder, only meaningful to [BackupFolder].
  final String? folder;
  final String? folderName;

  /// Last verified copy in [folder].
  final DateTime? lastBackupAt;

  /// Whether the most recent attempt failed.
  final bool lastFailed;

  /// Name of a copy that was started and not verified yet. Still set at the
  /// next run if the app was killed meanwhile, so the partial file is removed.
  final String? unfinished;

  AutoBackupSettings copyWith({
    bool? enabled,
    DateTime? lastBackupAt,
    bool? lastFailed,
    String? Function()? unfinished,
  }) =>
      AutoBackupSettings(
        enabled: enabled ?? this.enabled,
        folder: folder,
        folderName: folderName,
        lastBackupAt: lastBackupAt ?? this.lastBackupAt,
        lastFailed: lastFailed ?? this.lastFailed,
        unfinished: unfinished == null ? this.unfinished : unfinished(),
      );

  Map<String, dynamic> toJson() => {
        'enabled': enabled,
        'folder': folder,
        'folderName': folderName,
        'lastBackupAt': lastBackupAt?.toIso8601String(),
        'lastFailed': lastFailed,
        'unfinished': unfinished,
      };
}

/// One automatic copy per day into a folder the user picks, keeping the last
/// [keepDays] days that have a copy (not the last calendar days: after weeks
/// without opening the app the old copies must still be there).
///
/// It runs when the app is opened or resumed; there is no background job, as
/// the data can only change while the app is open.
///
/// The settings live in their own file rather than in the database, so that
/// restoring a backup doesn't bring back another install's folder.
class AutoBackupService {
  AutoBackupService({
    required this._folder,
    required this._backups,
    required this._snapshot,
    Future<Directory> Function()? documentsDirProvider,
    Future<Directory> Function()? tempDirProvider,
    DateTime Function()? now,
  })  : _documentsDir = documentsDirProvider ?? getApplicationDocumentsDirectory,
        _tempDir = tempDirProvider ?? getTemporaryDirectory,
        _now = now ?? DateTime.now;

  static const keepDays = 7;
  static const _settingsFileName = 'auto_backup.json';
  static final _ownFile = RegExp(r'^despeses_auto_(\d{4}-\d{2}-\d{2})T\d{2}-\d{2}-\d{2}\.sqlite$');

  final BackupFolder _folder;
  final BackupService _backups;

  /// Writes a consistent, standalone copy of the live database to a path.
  final Future<void> Function(String path) _snapshot;
  final Future<Directory> Function() _documentsDir;
  final Future<Directory> Function() _tempDir;
  final DateTime Function() _now;

  final _settings = ValueNotifier<AutoBackupSettings?>(null);

  /// Null until loaded.
  ValueListenable<AutoBackupSettings?> get settings => _settings;

  bool get isSupported => _folder.isSupported;

  Future<void> _queue = Future.value();

  /// Operations run one at a time: returning from the folder picker also
  /// resumes the app, which triggers [runIfDue].
  Future<T> _serialized<T>(Future<T> Function() action) {
    final result = _queue.then((_) => action());
    _queue = result.then((_) {}, onError: (_) {});
    return result;
  }

  Future<File> _settingsFile() async => File(p.join((await _documentsDir()).path, _settingsFileName));

  Future<AutoBackupSettings> _load() async {
    final current = _settings.value;
    if (current != null) return current;
    final file = await _settingsFile();
    var loaded = const AutoBackupSettings();
    if (await file.exists()) {
      try {
        loaded = AutoBackupSettings.fromJson(jsonDecode(await file.readAsString()) as Map<String, dynamic>);
      } catch (e, st) {
        developer.log('unreadable settings', name: 'AutoBackup', error: e, stackTrace: st);
      }
    }
    return _settings.value = loaded;
  }

  Future<void> _save(AutoBackupSettings settings) async {
    final file = await _settingsFile();
    // Written aside and renamed: a kill midway must not lose the settings.
    final partial = File('${file.path}.tmp');
    await partial.writeAsString(jsonEncode(settings.toJson()), flush: true);
    await partial.rename(file.path);
    _settings.value = settings;
  }

  Future<AutoBackupSettings> load() => _serialized(_load);

  /// Turns the copies on (asking for a folder if there is none yet) or off.
  /// Turning them off keeps the folder and the existing copies.
  Future<void> setEnabled(bool enabled) async {
    final current = await load();
    if (enabled && current.folder == null) return chooseFolder();
    await _serialized(() async => _save((await _load()).copyWith(enabled: enabled, lastFailed: false)));
    if (enabled) await runIfDue();
  }

  /// Lets the user pick the folder, turns the copies on and makes the first
  /// one. Does nothing if the picker is cancelled. Copies in the previous
  /// folder are left there.
  Future<void> chooseFolder() async {
    final picked = await _folder.pick();
    if (picked == null) return;
    await _serialized(() async {
      final previous = (await _load()).folder;
      if (previous == picked.uri) {
        await _save((await _load()).copyWith(enabled: true));
        return;
      }
      await _save(AutoBackupSettings(enabled: true, folder: picked.uri, folderName: picked.name));
      if (previous != null) {
        try {
          await _folder.release(previous);
        } catch (e, st) {
          developer.log('release failed', name: 'AutoBackup', error: e, stackTrace: st);
        }
      }
    });
    await runIfDue();
  }

  /// Makes today's copy if copies are on and there isn't one yet. Never
  /// throws; returns false if a copy was due and failed (it is retried the
  /// next time this is called).
  Future<bool> runIfDue() => _serialized(() async {
        if (!isSupported) return true;
        final AutoBackupSettings settings;
        try {
          settings = await _load();
        } catch (e, st) {
          developer.log('settings not available', name: 'AutoBackup', error: e, stackTrace: st);
          return true;
        }
        final folder = settings.folder;
        final last = settings.lastBackupAt;
        if (!settings.enabled || folder == null) return true;
        if (last != null && _day(last) == _day(_now())) return true;
        try {
          await _makeCopy(folder);
          return true;
        } catch (e, st) {
          developer.log('automatic backup failed', name: 'AutoBackup', error: e, stackTrace: st);
          try {
            await _save((await _load()).copyWith(lastFailed: true));
          } catch (_) {
            // Disk full, most likely; the failure is already being reported.
          }
          return false;
        }
      });

  static String _day(DateTime d) => d.toIso8601String().substring(0, 10);

  Future<void> _makeCopy(String folder) async {
    final leftover = (await _load()).unfinished;
    if (leftover != null) {
      for (final file in await _folder.list(folder)) {
        if (file.name == leftover) await _folder.delete(folder, file.id);
      }
    }

    final now = _now();
    final name = 'despeses_auto_${now.toIso8601String().substring(0, 19).replaceAll(':', '-')}.sqlite';
    final work = await (await _tempDir()).createTemp('auto_backup');
    try {
      final source = File(p.join(work.path, 'source.sqlite'));
      await _snapshot(source.path);
      _backups.validateBackup(source);

      await _save((await _load()).copyWith(unfinished: () => name));
      final id = await _folder.write(folder, source, name);
      try {
        final written = File(p.join(work.path, 'written.sqlite'));
        await _folder.read(folder, id, written);
        if (!listEquals(await source.readAsBytes(), await written.readAsBytes())) {
          throw StateError('The copy in the folder differs from the original.');
        }
      } catch (_) {
        await _folder.delete(folder, id);
        rethrow;
      }
      await _save((await _load()).copyWith(lastBackupAt: now, lastFailed: false, unfinished: () => null));
      await _prune(folder, justWritten: id);
    } finally {
      try {
        await work.delete(recursive: true);
      } catch (_) {
        // Temporary directory: the system clears it eventually.
      }
    }
  }

  /// Deletes this service's copies beyond the last [keepDays] days with one.
  /// Only files named exactly like its own are considered. A failure here is
  /// not a failed backup: the extra copies go at the next run.
  Future<void> _prune(String folder, {required String justWritten}) async {
    try {
      final own = [
        for (final file in await _folder.list(folder))
          if (_ownFile.firstMatch(file.name)?.group(1) case final day?) (file: file, day: day),
      ]..sort((a, b) => b.file.name.compareTo(a.file.name)); // newest first
      final days = <String>{};
      for (final (:file, :day) in own) {
        // The newest copy of each of the last days stays.
        final keep = days.length < keepDays && days.add(day);
        if (!keep && file.id != justWritten) await _folder.delete(folder, file.id);
      }
    } catch (e, st) {
      developer.log('prune failed', name: 'AutoBackup', error: e, stackTrace: st);
    }
  }

  void dispose() => _settings.dispose();
}
