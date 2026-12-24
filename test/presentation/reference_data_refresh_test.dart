import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import 'package:despeses/core/providers/app_providers.dart';
import 'package:despeses/core/router.dart';
import 'package:despeses/data/database.dart';
import 'package:despeses/domain/repositories/category_repository.dart';
import 'package:despeses/domain/repositories/event_project_repository.dart';
import 'package:despeses/domain/repositories/expense_repository.dart';
import 'package:despeses/main.dart';
import 'package:despeses/presentation/screens/analytics/analytics_sections.dart';
import 'package:despeses/presentation/widgets/expense_row.dart';

/// Changes made in Settings, seen by the screens that were already open.
void main() {
  late AppDatabase db;

  setUp(() {
    // Asset futures cached by a previous test never complete in this one.
    rootBundle.clear();
    db = AppDatabase(NativeDatabase.memory());
  });

  tearDown(() async => db.close());

  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 12; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  Future<void> open(WidgetTester tester, String path) async {
    appRouter.go(path);
    await settle(tester);
  }

  Future<void> pumpApp(WidgetTester tester, String path) async {
    tester.view.physicalSize = const Size(400, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(ProviderScope(
      overrides: [databaseProvider.overrideWithValue(db)],
      child: const DespesesApp(),
    ));
    await open(tester, path);
  }

  Future<void> save(WidgetTester tester, String name) async {
    await tester.enterText(find.descendant(of: find.byType(AlertDialog), matching: find.byType(TextField)).first, name);
    await tester.tap(find.text('Save'));
    await settle(tester);
  }

  Future<void> unmount(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 5));
    appRouter.go('/dashboard');
  }

  testWidgets('renaming a category in Settings renames it on the transactions list', (tester) async {
    await db.delete(db.categories).go();
    final id = await CategoryRepository(db).create(name: 'Groceries');
    await ExpenseRepository(db).create(
      amountCents: 100,
      currency: 'EUR',
      type: 'expense',
      date: DateTime.now(),
      categoryId: id,
    );
    await pumpApp(tester, '/expenses');
    Finder inRow(String text) => find.descendant(of: find.byType(ExpenseRow), matching: find.text(text));
    expect(inRow('Groceries'), findsOneWidget);

    await open(tester, '/settings/categories');
    await tester.longPress(find.text('Groceries').last);
    await settle(tester);
    await tester.tap(find.byIcon(LucideIcons.pencil300).first);
    await settle(tester);
    await save(tester, 'Market');

    await open(tester, '/expenses');
    expect(inRow('Market'), findsOneWidget);
    expect(inRow('Groceries'), findsNothing);
    await unmount(tester);
  });

  testWidgets('Analytics follows the events created and deleted in Settings', (tester) async {
    await EventRepository(db).create(name: 'Road trip');
    await pumpApp(tester, '/analytics');
    await tester.tap(find.byType(FloatingActionButton).last);
    await settle(tester);
    await tester.tap(find.text('Events').last);
    await settle(tester);
    Finder inSection(String text) => find.descendant(of: find.byType(EventsSection), matching: find.text(text));
    expect(inSection('Road trip'), findsOneWidget);

    await open(tester, '/settings/events');
    await tester.tap(find.byType(FloatingActionButton).last);
    await settle(tester);
    await save(tester, 'Beach');
    await tester.longPress(find.text('Road trip').last);
    await settle(tester);
    await tester.tap(find.byIcon(LucideIcons.trash2300).last);
    await settle(tester);
    await tester.tap(find.descendant(of: find.byType(AlertDialog), matching: find.byType(TextButton)).last);
    await settle(tester);

    await open(tester, '/analytics');
    expect(inSection('Beach'), findsOneWidget);
    expect(inSection('Road trip'), findsNothing);
    // TD-08: for one frame the dropdown still points at the deleted event.
    expect(tester.takeException(), isAssertionError);
    await unmount(tester);
  });
}
