import 'package:drift/drift.dart' hide isNull, isNotNull, Column;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:despeses/core/providers/app_providers.dart';
import 'package:despeses/data/database.dart';
import 'package:despeses/domain/repositories/event_project_repository.dart';
import 'package:despeses/main.dart';
import 'package:despeses/presentation/screens/budget_entry/budget_entry_screen.dart';
import 'package:despeses/presentation/screens/goal_entry/goal_entry_screen.dart';
import 'package:despeses/presentation/widgets/field_row.dart';

/// Creating and editing budgets and goals.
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
    for (var i = 0; i < 14; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  Future<void> openTab(WidgetTester tester) async {
    tester.view.physicalSize = const Size(400, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(ProviderScope(
      overrides: [databaseProvider.overrideWithValue(db)],
      child: const DespesesApp(),
    ));
    await settle(tester);
    await tester.tap(find.text('Presupuestos').last);
    await settle(tester);
  }

  Future<void> tap(WidgetTester tester, Finder finder) async {
    await tester.tap(finder.hitTestable().last);
    await settle(tester);
  }

  Future<void> close(WidgetTester tester) async {
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 5));
  }

  Finder within(Type screen, Finder finder) => find.descendant(of: find.byType(screen), matching: finder);
  Finder row(String label) => find.widgetWithText(FieldRow, label);

  testWidgets('a range budget: each choice leads to the next, and "Save" says what is missing', (tester) async {
    await openTab(tester);
    await tap(tester, find.text('Añadir'));
    await tap(tester, find.text('Guardar'));
    expect(find.text('Falta: Límite, Nombre, Categoría'), findsOneWidget);

    final fields = within(BudgetEntryScreen, find.byType(TextField));
    await tester.enterText(fields.at(0), '300');
    await tester.enterText(fields.at(1), 'Ocio');
    await tap(tester, row('Seguimiento'));
    await tap(tester, find.widgetWithText(ListTile, 'Etiqueta'));
    // The tags are listed right away.
    await tap(tester, find.widgetWithText(ListTile, 'Solo'));
    expect(within(BudgetEntryScreen, find.text('Solo')), findsOneWidget);

    await tap(tester, row('Período'));
    await tap(tester, find.widgetWithText(ListTile, 'Rango'));
    await tap(tester, find.textContaining(RegExp('^ene', caseSensitive: false)));
    await tap(tester, find.textContaining(RegExp('^mar', caseSensitive: false)));
    await tap(tester, find.text('Guardar'));

    expect(find.byType(BudgetEntryScreen), findsNothing);
    final budget = await db.select(db.budgets).getSingle();
    final year = DateTime.now().year;
    expect((budget.amount, budget.name, budget.budgetType), (30000, 'Ocio', 'range'));
    expect(budget.tagId, isNotNull);
    expect((budget.startsMonth, budget.endsMonth), ('$year-01', '$year-03'));
    await close(tester);
  });

  testWidgets('a budget on an event without dates is not saved', (tester) async {
    await EventRepository(db).create(name: 'Boda');
    await openTab(tester);
    await tap(tester, find.text('Añadir'));
    final fields = within(BudgetEntryScreen, find.byType(TextField));
    await tester.enterText(fields.at(0), '300');
    await tester.enterText(fields.at(1), 'Boda');
    await tap(tester, row('Seguimiento'));
    await tap(tester, find.widgetWithText(ListTile, 'Evento'));
    await tap(tester, find.widgetWithText(ListTile, 'Boda'));
    await tap(tester, find.text('Guardar'));
    expect(find.byType(BudgetEntryScreen), findsOneWidget);
    expect(find.textContaining('no tiene fechas'), findsOneWidget);
    expect(await db.select(db.budgets).get(), isEmpty);
    await close(tester);
  });

  testWidgets('what an existing budget follows only reads', (tester) async {
    final food = (await db.select(db.categories).get()).firstWhere((c) => c.type == 'expense').id;
    await db.into(db.budgets).insert(BudgetsCompanion.insert(
        id: 'b', name: 'Comida', categoryId: Value(food), amount: 10000, currency: 'EUR', budgetType: 'monthly'));
    await openTab(tester);
    await tap(tester, find.byTooltip('Editar Comida'));
    for (final label in ['Seguimiento', 'Categoría', 'Período']) {
      expect(tester.widget<FieldRow>(row(label).first).onTap, isNull);
    }
    await tester.enterText(within(BudgetEntryScreen, find.byType(TextField)).at(0), '150');
    await tap(tester, find.text('Guardar'));
    expect((await db.select(db.budgets).getSingle()).amount, 15000);
    await close(tester);
  });

  testWidgets('a goal: "Save" says what is missing and saves once it is there', (tester) async {
    await openTab(tester);
    await tap(tester, find.text('Objetivos'));
    await tap(tester, find.text('Añadir'));
    await tap(tester, find.text('Guardar'));
    expect(find.text('Falta: Meta, Nombre, Categoría de ahorro'), findsOneWidget);
    final fields = within(GoalEntryScreen, find.byType(TextField));
    await tester.enterText(fields.at(0), '1000');
    await tester.enterText(fields.at(1), 'Japón');
    await tap(tester, find.text('Guardar'));
    // The category is what is left: its picker is open.
    await tap(tester, within(GoalEntryScreen, find.byType(ListView)).last.evaluate().isEmpty
        ? row('Categoría de ahorro')
        : find.descendant(of: within(GoalEntryScreen, find.byType(ListView)).last, matching: find.byType(InkWell)));
    await tap(tester, find.text('Guardar'));
    final goal = await db.select(db.savingsGoals).getSingle();
    expect((goal.name, goal.targetAmount), ('Japón', 100000));
    await close(tester);
  });
}
