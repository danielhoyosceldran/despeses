import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

/// WAL/shared-memory sidecar files SQLite keeps next to the main `.sqlite`.
const databaseSidecarSuffixes = ['-wal', '-shm'];

/// Where the live database and its backups are on disk, and the safety copy
/// taken before the database is changed. Kept apart from `BackupService`,
/// which adds everything that needs the schema (validating, restoring), so
/// that `AppDatabase` can take that copy without depending on it.
class DatabaseFiles {
  DatabaseFiles({Future<Directory> Function()? documentsDirProvider})
      : _documentsDirProvider = documentsDirProvider ?? getApplicationDocumentsDirectory;

  final Future<Directory> Function() _documentsDirProvider;

  Future<String> databasePath() async {
    final dir = await _documentsDirProvider();
    return p.join(dir.path, 'despeses.sqlite');
  }

  /// The backups folder, created if missing.
  Future<Directory> backupsDirectory() async {
    final dir = await _documentsDirProvider();
    final backupsDir = Directory(p.join(dir.path, 'backups'));
    if (!await backupsDir.exists()) await backupsDir.create(recursive: true);
    return backupsDir;
  }

  /// The current time as it is written in backup file names.
  String timestamp() =>
      DateTime.now().toIso8601String().replaceAll(RegExp('[:.]'), '-');

  /// Best-effort safety copy taken automatically right before a schema
  /// migration mutates the database. It cannot checkpoint (the migration owns
  /// the open connection), so it copies the main file together with its
  /// `-wal`/`-shm` sidecars to preserve any not-yet-checkpointed transactions.
  /// Returns the main backup file, or null if there is no database yet or the
  /// copy failed — a failed safety copy must never block the app from opening.
  Future<File?> createAutoBackup({String label = 'pre_migration'}) async {
    try {
      final dbPath = await databasePath();
      final dbFile = File(dbPath);
      if (!await dbFile.exists()) return null;
      final backupsDir = await backupsDirectory();
      final base = 'despeses_${label}_${timestamp()}';
      final mainCopy = await dbFile.copy(p.join(backupsDir.path, '$base.sqlite'));
      for (final suffix in databaseSidecarSuffixes) {
        final sidecar = File('$dbPath$suffix');
        if (await sidecar.exists()) {
          await sidecar.copy(p.join(backupsDir.path, '$base.sqlite$suffix'));
        }
      }
      return mainCopy;
    } catch (_) {
      return null;
    }
  }
}
