import 'package:drift/native.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:despeses/core/providers/app_providers.dart';
import 'package:despeses/core/router.dart';
import 'package:despeses/data/database.dart';
import 'package:despeses/domain/backup/auto_backup_service.dart';
import 'package:despeses/main.dart';
import 'package:despeses/presentation/widgets/app_switch.dart';

class _FakeAutoBackup implements AutoBackupService {
  final notifier = ValueNotifier<AutoBackupSettings?>(null);
  int runs = 0;

  @override
  ValueListenable<AutoBackupSettings?> get settings => notifier;

  @override
  bool get isSupported => true;

  @override
  Future<AutoBackupSettings> load() async => notifier.value ??= const AutoBackupSettings();

  @override
  Future<void> setEnabled(bool enabled) async => notifier.value = AutoBackupSettings(
        enabled: enabled,
        folder: 'uri',
        folderName: 'Despeses',
        lastFailed: true,
      );

  @override
  Future<void> chooseFolder() async {}

  @override
  Future<bool> runIfDue() async {
    runs++;
    if (runs <= 2) return false;
    notifier.value = notifier.value!.copyWith(lastFailed: false, lastBackupAt: DateTime(2026, 12, 24, 9, 30));
    return true;
  }

  @override
  void dispose() {}
}

void main() {
  testWidgets('failure toast once per session, then enable and retry from the card', (tester) async {
    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    final service = _FakeAutoBackup();

    Future<void> settle() async {
      for (var i = 0; i < 10; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
    }

    await tester.pumpWidget(ProviderScope(
      overrides: [
        databaseProvider.overrideWithValue(db),
        autoBackupServiceProvider.overrideWithValue(service),
      ],
      child: const DespesesApp(),
    ));
    await settle();
    expect(service.runs, 0, reason: 'the copy must not compete with the first screen');
    await tester.pump(const Duration(seconds: 5));
    await settle();
    expect(service.runs, 1);
    expect(find.textContaining('automatic backup failed'), findsOneWidget);
    await tester.pump(const Duration(seconds: 10));
    await settle();

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await settle();
    expect(service.runs, 2);
    expect(find.textContaining('automatic backup failed'), findsNothing);

    appRouter.push('/account/backup');
    await settle();
    expect(find.text('Automatic backups'), findsOneWidget);
    expect(find.text('Folder'), findsNothing);

    await tester.tap(find.byType(AppSwitch));
    await settle();
    expect(find.text('Despeses'), findsOneWidget);
    expect(find.text('None yet'), findsOneWidget);

    await tester.tap(find.text('The last attempt failed'));
    await settle();
    expect(find.text('The last attempt failed'), findsNothing);
    expect(find.textContaining('Dec 24, 2026'), findsOneWidget);
    expect(tester.takeException(), isNull);

    await tester.pumpWidget(const SizedBox());
    await settle();
  });
}
