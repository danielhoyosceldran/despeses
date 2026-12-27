import 'package:drift/drift.dart' hide isNull, isNotNull, Column;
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
import 'package:despeses/main.dart';
import 'package:despeses/presentation/screens/settings/categories_screen.dart';
import 'package:despeses/presentation/screens/settings/events_screen.dart';
import 'package:despeses/presentation/widgets/hub_tile.dart';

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
    tester.view.physicalSize = const Size(400, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(ProviderScope(
      overrides: [databaseProvider.overrideWithValue(db)],
      child: const DespesesApp(),
    ));
    appRouter.go(path);
    await settle(tester);
  }

  Future<void> systemBack(WidgetTester tester) async {
    await tester.binding.handlePopRoute();
    await settle(tester);
  }

  Future<void> unmount(WidgetTester tester) async {
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 5));
    appRouter.go('/dashboard');
  }

  testWidgets('Manage is a grid whose boxes open their screen', (tester) async {
    await pumpApp(tester, '/settings');
    final recurring = tester.getRect(find.widgetWithText(HubTile, 'Recurrentes'));
    final categories = tester.getRect(find.widgetWithText(HubTile, 'Categorías'));
    final tags = tester.getRect(find.widgetWithText(HubTile, 'Etiquetas'));
    expect(find.byType(HubTile), findsNWidgets(7));
    expect(categories.top, tags.top);
    expect(categories.size, tags.size);
    expect(categories.right, lessThan(tags.left));
    expect(recurring.left, categories.left);
    expect(recurring.right, tags.right);

    await tester.tap(find.text('Categorías'));
    await settle(tester);
    expect(find.byType(CategoriesScreen), findsOneWidget);
    await unmount(tester);
  });

  testWidgets('the Manage grid fits large text and a landscape phone', (tester) async {
    await pumpApp(tester, '/settings');
    Rect tile(String title) => tester.getRect(find.widgetWithText(HubTile, title, skipOffstage: false));

    tester.view.physicalSize = const Size(800, 400);
    await settle(tester);
    expect(tile('Grupos de etiquetas').top, tile('Categorías').top);

    tester.view.physicalSize = const Size(360, 780);
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await settle(tester);
    expect(tile('Etiquetas').top, greaterThan(tile('Categorías').bottom));
    await unmount(tester);
  });

  testWidgets('a long one-word name is not cut in half in its box', (tester) async {
    await db.update(db.profile).write(const ProfileCompanion(language: Value('ca')));
    tester.platformDispatcher.textScaleFactorTestValue = 1.3;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await pumpApp(tester, '/settings');
    tester.view.physicalSize = const Size(360, 780);
    await settle(tester);
    final name = find.text('Esdeveniments');
    final box = tester.getRect(find.widgetWithText(HubTile, 'Esdeveniments'));
    expect(tester.widget<Text>(name).maxLines, 1);
    expect(tester.getRect(name).right, lessThanOrEqualTo(box.right - 16 + 0.01));
    await unmount(tester);
  });

  testWidgets('system back clears the selection, then goes up, then leaves', (tester) async {
    await db.delete(db.categories).go();
    final repo = CategoryRepository(db);
    final home = await repo.create(name: 'Casa');
    await repo.create(name: 'Luz', parentId: home);
    await pumpApp(tester, '/settings/categories');

    await tester.tap(find.text('Casa'));
    await settle(tester);
    expect(find.text('Luz'), findsOneWidget);
    await tester.longPress(find.text('Luz'));
    await settle(tester);
    expect(find.text('1 seleccionado'), findsOneWidget);

    await systemBack(tester);
    expect(find.text('1 seleccionado'), findsNothing);
    expect(find.text('Luz'), findsOneWidget);

    await systemBack(tester);
    expect(find.text('Luz'), findsNothing);
    expect(find.text('Categorías'), findsOneWidget);

    await systemBack(tester);
    expect(find.byType(CategoriesScreen), findsNothing);
    await unmount(tester);
  });

  testWidgets('the open category is renamed from its own screen', (tester) async {
    await db.delete(db.categories).go();
    await CategoryRepository(db).create(name: 'Casa');
    await pumpApp(tester, '/settings/categories');
    await tester.tap(find.text('Casa'));
    await settle(tester);
    await tester.tap(find.byTooltip('Editar categoría'));
    await settle(tester);

    // It can't be left without a name.
    final name = find.descendant(of: find.byType(BottomSheet), matching: find.byType(TextField)).first;
    await tester.enterText(name, ' ');
    await tester.pump();
    expect(tester.widget<FilledButton>(find.widgetWithText(FilledButton, 'Guardar')).onPressed, isNull);

    await tester.enterText(name, 'Hogar');
    await tester.pump();
    await tester.tap(find.text('Guardar'));
    await settle(tester);
    expect(find.text('Hogar'), findsOneWidget);
    expect(find.text('Casa'), findsNothing);
    await unmount(tester);
  });

  testWidgets('a tap edits an event, whose dates can be cleared, and deleting asks in Spanish', (tester) async {
    await EventRepository(db).create(name: 'Viaje', startsAt: DateTime(2026, 3, 1), endsAt: DateTime(2026, 3, 9));
    await pumpApp(tester, '/settings/events');
    expect(find.text('1/3/2026 – 9/3/2026'), findsOneWidget);

    await tester.tap(find.text('Viaje'));
    await settle(tester);
    expect(find.text('Editar evento'), findsOneWidget);
    await tester.tap(find.descendant(of: find.byType(BottomSheet), matching: find.byIcon(LucideIcons.x300)).last);
    await tester.pump();
    await tester.tap(find.text('Guardar'));
    await settle(tester);
    expect((await db.select(db.events).getSingle()).endsAt, isNull);

    await tester.longPress(find.text('Viaje'));
    await settle(tester);
    await tester.tap(find.byTooltip('Eliminar seleccionados'));
    await settle(tester);
    expect(find.textContaining('¿Eliminar "Viaje"?'), findsOneWidget);
    await tester.tap(find.text('Cancelar'));
    await settle(tester);
    expect(find.byType(EventsScreen), findsOneWidget);
    expect(await db.select(db.events).get(), hasLength(1));
    await tester.tap(find.byTooltip('Eliminar seleccionados'));
    await settle(tester);
    await tester.tap(find.text('Eliminar'));
    await settle(tester);
    expect(await db.select(db.events).get(), isEmpty);
    await unmount(tester);
  });
}
