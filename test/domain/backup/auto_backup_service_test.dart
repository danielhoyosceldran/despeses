import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

import 'package:despeses/data/database.dart';
import 'package:despeses/domain/backup/auto_backup_service.dart';
import 'package:despeses/domain/backup/backup_folder.dart';
import 'package:despeses/domain/backup/backup_service.dart';
import 'package:despeses/domain/repositories/category_repository.dart';

/// [BackupFolder] over a plain directory; document ids are file paths.
class _DirFolder implements BackupFolder {
  _DirFolder(this.next);

  PickedFolder? next;
  bool failWrites = false;
  bool corruptWrites = false;
  bool failDeletes = false;
  final released = <String>[];

  @override
  bool get isSupported => true;

  @override
  Future<PickedFolder?> pick() async => next;

  @override
  Future<List<FolderFile>> list(String folder) async => [
        await for (final f in Directory(folder).list())
          if (f is File) (id: f.path, name: p.basename(f.path)),
      ];

  @override
  Future<String> write(String folder, File source, String name) async {
    if (failWrites) throw const FileSystemException('no space left');
    final target = File(p.join(folder, name));
    final bytes = await source.readAsBytes();
    await target.writeAsBytes(corruptWrites ? bytes.sublist(0, bytes.length ~/ 2) : bytes);
    return target.path;
  }

  @override
  Future<void> read(String folder, String id, File target) => File(id).copy(target.path);

  @override
  Future<void> delete(String folder, String id) async {
    if (failDeletes) throw const FileSystemException('cannot delete');
    await File(id).delete();
  }

  @override
  Future<void> release(String folder) async => released.add(folder);
}

void main() {
  late Directory root;
  late Directory target;
  late AppDatabase db;
  late _DirFolder folder;
  late DateTime now;

  setUp(() async {
    root = await Directory.systemTemp.createTemp('despeses_auto_backup');
    target = await Directory(p.join(root.path, 'target')).create();
    await Directory(p.join(root.path, 'tmp')).create();
    db = AppDatabase(NativeDatabase.createInBackground(File(p.join(root.path, 'despeses.sqlite'))));
    folder = _DirFolder((uri: target.path, name: 'Despeses'));
    now = DateTime(2026, 12, 24, 9, 30);
  });

  tearDown(() async {
    await db.close();
    await root.delete(recursive: true);
  });

  AutoBackupService newService({Future<void> Function(String)? snapshot}) => AutoBackupService(
        folder: folder,
        backups: BackupService(documentsDirProvider: () async => root),
        snapshot: snapshot ?? (path) => db.customStatement('VACUUM INTO ?', [path]),
        documentsDirProvider: () async => root,
        tempDirProvider: () async => Directory(p.join(root.path, 'tmp')),
        now: () => now,
      );

  List<String> copies() => [for (final f in target.listSync()) p.basename(f.path)]..sort();
  String copyOf(DateTime d) =>
      'despeses_auto_${d.toIso8601String().substring(0, 19).replaceAll(':', '-')}.sqlite';

  test('does nothing until it is enabled', () async {
    expect(await newService().runIfDue(), isTrue);
    expect(copies(), isEmpty);
  });

  test('cancelling the picker leaves the copies off', () async {
    folder.next = null;
    final service = newService();
    await service.setEnabled(true);
    expect((await service.load()).enabled, isFalse);
    expect(copies(), isEmpty);
  });

  test('enabling makes a copy at once, and it restores the data still in the WAL', () async {
    await CategoryRepository(db).create(name: 'Saved', type: 'expense');
    final service = newService();
    await service.setEnabled(true);
    expect(copies(), [copyOf(now)]);
    expect(service.settings.value!.lastBackupAt, now);
    expect(service.settings.value!.unfinished, isNull);
    expect(Directory(p.join(root.path, 'tmp')).listSync(), isEmpty);

    final copy = File(p.join(target.path, copies().single));
    await CategoryRepository(db).create(name: 'Later', type: 'expense');
    await db.close();
    await BackupService(documentsDirProvider: () async => root).restoreBackup(copy);
    db = AppDatabase(NativeDatabase(File(p.join(root.path, 'despeses.sqlite'))));
    final names = [for (final c in await CategoryRepository(db).listAll()) c.name];
    expect(names, contains('Saved'));
    expect(names, isNot(contains('Later')));
  });

  test('one copy per day, also across app restarts and simultaneous calls', () async {
    await newService().setEnabled(true);
    now = now.add(const Duration(hours: 10));
    final restarted = newService();
    await Future.wait([restarted.runIfDue(), restarted.runIfDue()]);
    expect(copies(), hasLength(1));

    now = DateTime(2026, 12, 25, 0, 5);
    await Future.wait([restarted.runIfDue(), restarted.runIfDue()]);
    expect(copies(), hasLength(2));
  });

  test('keeps the last 7 copies, however long the app was closed, and no other file is touched', () async {
    const foreign = ['photo.jpg', 'despeses_backup_2020-01-01T10-00-00-000000.sqlite', 'despeses_auto_notes.sqlite'];
    for (final name in foreign) {
      await File(p.join(target.path, name)).writeAsString('mine');
    }
    final service = newService();
    await service.setEnabled(true);
    final made = [now];
    for (var i = 0; i < 9; i++) {
      now = now.add(Duration(days: i == 5 ? 60 : 1));
      made.add(now);
      expect(await service.runIfDue(), isTrue);
    }
    expect(copies(), [...made.skip(3).map(copyOf), ...foreign]..sort());
  });

  test('a failed copy keeps the old ones, is reported and retried the same day', () async {
    final service = newService();
    await service.setEnabled(true);
    final first = now;
    now = now.add(const Duration(days: 1));

    folder.failWrites = true;
    expect(await service.runIfDue(), isFalse);
    expect(service.settings.value!.lastFailed, isTrue);
    expect(service.settings.value!.lastBackupAt, first);
    expect(copies(), [copyOf(first)]);

    folder.failWrites = false;
    expect(await service.runIfDue(), isTrue);
    expect(service.settings.value!.lastFailed, isFalse);
    expect(copies(), [copyOf(first), copyOf(now)]);
  });

  test('a copy that does not match the original is removed and nothing is pruned', () async {
    final service = newService();
    await service.setEnabled(true);
    final good = copies();
    now = now.add(const Duration(days: 1));
    folder.corruptWrites = true;
    expect(await service.runIfDue(), isFalse);
    expect(copies(), good);
  });

  test('an invalid snapshot never reaches the folder', () async {
    final service = newService(snapshot: (path) => File(path).writeAsString('garbage'));
    await service.setEnabled(true);
    expect(service.settings.value!.lastFailed, isTrue);
    expect(copies(), isEmpty);
  });

  test('a partial file left by a killed app is removed at the next run', () async {
    final service = newService();
    await service.setEnabled(true);
    final first = now;
    now = now.add(const Duration(days: 1));
    // The copy dies midway and cannot be cleaned up, as when the app is killed.
    folder
      ..corruptWrites = true
      ..failDeletes = true;
    expect(await service.runIfDue(), isFalse);
    expect(copies(), hasLength(2));

    folder
      ..corruptWrites = false
      ..failDeletes = false;
    now = now.add(const Duration(minutes: 1));
    expect(await newService().runIfDue(), isTrue);
    expect(copies(), [copyOf(first), copyOf(now)]);
  });

  test('a deleted folder is a failure, and choosing another one fixes it the same day', () async {
    final service = newService();
    await service.setEnabled(true);
    await target.delete(recursive: true);
    now = now.add(const Duration(days: 1));
    expect(await service.runIfDue(), isFalse);

    final old = target.path;
    target = await Directory(p.join(root.path, 'other')).create();
    folder.next = (uri: target.path, name: 'Other');
    await service.chooseFolder();
    expect(copies(), [copyOf(now)]);
    expect(service.settings.value!.folderName, 'Other');
    expect(service.settings.value!.lastFailed, isFalse);
    expect(folder.released, [old]);
  });

  test('turning it off keeps folder and copies', () async {
    final service = newService();
    await service.setEnabled(true);
    await service.setEnabled(false);
    now = now.add(const Duration(days: 1));
    await service.runIfDue();
    expect(copies(), hasLength(1));
    expect((await newService().load()).folderName, 'Despeses');
  });
}
