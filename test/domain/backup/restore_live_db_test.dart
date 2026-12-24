import 'dart:async';
import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

import 'package:despeses/data/database.dart';
import 'package:despeses/domain/backup/backup_service.dart';
import 'package:despeses/domain/repositories/category_repository.dart';

/// Restoring over a database that was open a moment ago, through a background
/// isolate in WAL mode like the app's own connection.
void main() {
  late Directory dir;
  late String path;
  late BackupService service;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('despeses_restore_live');
    path = p.join(dir.path, 'despeses.sqlite');
    service = BackupService(documentsDirProvider: () async => dir);
  });

  tearDown(() => dir.delete(recursive: true));

  AppDatabase open() => AppDatabase(NativeDatabase.createInBackground(File(path)), service);

  Future<Set<String>> categoryNames() async {
    final db = open();
    final names = {for (final c in await CategoryRepository(db).listAll()) c.name};
    await db.close();
    return names;
  }

  Future<File> backupWith(AppDatabase db, String category) async {
    await CategoryRepository(db).create(name: category, type: 'expense');
    return service.createBackup(checkpoint: () => db.customStatement('PRAGMA wal_checkpoint(TRUNCATE)'));
  }

  test('repeated restores while the connection is still closing never fail nor mix data', () async {
    var db = open();
    final backup = await backupWith(db, 'in backup');
    for (var i = 0; i < 15; i++) {
      await CategoryRepository(db).create(name: 'later $i', type: 'expense');
      // Not awaited: the restore itself must wait for the file.
      unawaited(db.close());
      await service.restoreBackup(backup);

      final undo = await service.latestPreRestoreBackup();
      expect(File('${undo!.path}-wal').existsSync(), isFalse);
      db = open();
      final names = {for (final c in await CategoryRepository(db).listAll()) c.name};
      expect(names, contains('in backup'));
      expect(names, isNot(contains('later $i')));
    }
    await db.close();

    // The safety copy holds the last write, even if it was only in the WAL.
    await service.restoreBackup((await service.latestPreRestoreBackup())!);
    expect(await categoryNames(), containsAll(['in backup', 'later 14']));
  });

  test('a database that stays open aborts the restore without touching it', () async {
    final db = open();
    final backup = await backupWith(db, 'in backup');
    await CategoryRepository(db).create(name: 'current', type: 'expense');
    final impatient = BackupService(
      documentsDirProvider: () async => dir,
      releaseTimeout: const Duration(milliseconds: 200),
    );

    await expectLater(impatient.restoreBackup(backup), throwsStateError);

    await CategoryRepository(db).create(name: 'still works', type: 'expense');
    await db.close();
    expect(await categoryNames(), containsAll(['current', 'still works']));
  });

  test('an unreadable live database does not prevent restoring', () async {
    final db = open();
    final backup = await backupWith(db, 'in backup');
    await db.close();
    await File(path).writeAsString('garbage, not a database ' * 50);

    await service.restoreBackup(backup);

    expect(await categoryNames(), contains('in backup'));
  });

  test('close() is shared by every caller', () async {
    final db = open();
    await db.select(db.categories).get();
    expect(identical(db.close(), db.close()), isTrue);
    await db.close();
  });
}
