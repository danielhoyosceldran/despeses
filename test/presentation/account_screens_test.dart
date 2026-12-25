import 'package:drift/drift.dart' hide isNull, isNotNull, Column;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:despeses/core/providers/app_providers.dart';
import 'package:despeses/core/router.dart';
import 'package:despeses/data/database.dart';
import 'package:despeses/domain/repositories/expense_repository.dart';
import 'package:despeses/main.dart';

void main() {
  late AppDatabase db;

  setUp(() async {
    // Asset futures cached by a previous test never complete in this one.
    rootBundle.clear();
    db = AppDatabase(NativeDatabase.memory());
    await db.select(db.profile).get();
    await db.update(db.profile).write(const ProfileCompanion(language: Value('es')));
  });

  tearDown(() async => db.close());

  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 12; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  Future<void> pumpApp(WidgetTester tester, String path) async {
    await tester.pumpWidget(ProviderScope(
      overrides: [databaseProvider.overrideWithValue(db)],
      child: const DespesesApp(),
    ));
    await settle(tester);
    appRouter.push(path);
    await settle(tester);
  }

  Future<void> unmount(WidgetTester tester) async {
    expect(tester.takeException(), isNull);
    appRouter.go('/dashboard');
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 5));
  }

  testWidgets('language and theme are picked from a sheet that marks the current one', (tester) async {
    await pumpApp(tester, '/account/profile');
    await tester.tap(find.text('Tema'));
    await settle(tester);
    await tester.tap(find.text('Oscuro'));
    await settle(tester);
    expect((await db.select(db.profile).getSingle()).theme, 'dark');
    expect(find.text('Oscuro'), findsOneWidget);

    await tester.tap(find.text('Idioma'));
    await settle(tester);
    await tester.tap(find.text('Français'));
    await settle(tester);
    expect(find.text('Langue'), findsOneWidget);
    await unmount(tester);
  });

  testWidgets('export says how many transactions it has, savings included, and is off without any', (tester) async {
    final repo = ExpenseRepository(db);
    for (final type in ['expense', 'expense', 'ahorro']) {
      await repo.create(amountCents: 100, currency: 'EUR', type: type, date: DateTime.now());
    }
    await pumpApp(tester, '/account/export');
    bool enabled() =>
        tester.widget<ButtonStyleButton>(find.ancestor(of: find.text('Exportar CSV'), matching: find.bySubtype<FilledButton>())).enabled;
    Future<void> pick(String type) async {
      await tester.tap(find.text('Tipo'));
      await settle(tester);
      await tester.tap(find.text(type).last);
      await settle(tester);
    }

    expect(find.text('3 movimientos'), findsOneWidget);
    await pick('Ahorro');
    expect(find.text('1 movimiento'), findsOneWidget);
    expect(enabled(), isTrue);
    await pick('Ingreso');
    expect(find.text('No hay movimientos en esas fechas.'), findsOneWidget);
    expect(enabled(), isFalse);
    await unmount(tester);
  });
}
