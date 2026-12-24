import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:despeses/core/providers/app_providers.dart';
import 'package:despeses/core/router.dart';
import 'package:despeses/data/database.dart';
import 'package:despeses/domain/backup/backup_service.dart';
import 'package:despeses/main.dart';

class _FakeBackupService extends BackupService {
  Object? failure;
  int restores = 0;

  @override
  Future<File?> latestPreRestoreBackup() async => File('despeses_pre_restore_2026-10-02T13-37-58-123456.sqlite');

  @override
  Future<void> restoreBackup(File backupFile) async {
    restores++;
    if (failure case final f?) throw f;
  }
}

/// The restore flow through the real screens: the app must come back, and say
/// what happened, both when the restore fails and when it works.
void main() {
  testWidgets('the app comes back with a message after a failed and a successful restore', (tester) async {
    final service = _FakeBackupService()..failure = StateError('boom');
    var opened = 0;

    Future<void> settle() async {
      for (var i = 0; i < 10; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
    }

    Future<void> undoRestore() async {
      appRouter.go('/dashboard');
      await settle();
      appRouter.push('/account/backup');
      await settle();
      await tester.tap(find.text('Undo restore'));
      await settle();
      await tester.tap(find.widgetWithText(TextButton, 'Restore'));
      await settle();
    }

    await tester.pumpWidget(AppRestartScope(
      overrides: [
        backupServiceProvider.overrideWithValue(service),
        databaseProvider.overrideWith((ref) {
          opened++;
          final db = AppDatabase(NativeDatabase.memory());
          ref.onDispose(db.close);
          return db;
        }),
      ],
      child: const DespesesApp(),
    ));
    await settle();

    await undoRestore();
    expect(service.restores, 1);
    expect(opened, 2, reason: 'the app was rebuilt on a new connection');
    expect(find.text('Restore failed.'), findsOneWidget);

    await tester.pump(const Duration(seconds: 10)); // toast gone
    await settle();
    service.failure = null;
    await undoRestore();
    expect(service.restores, 2);
    expect(opened, 3);
    expect(find.text('Restore undone.'), findsOneWidget);

    await tester.pumpWidget(const SizedBox());
    await settle();
  });
}
