import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import 'package:despeses/core/providers/app_providers.dart';
import 'package:despeses/data/database.dart';
import 'package:despeses/domain/repositories/category_repository.dart';
import 'package:despeses/domain/repositories/event_project_repository.dart';
import 'package:despeses/main.dart';
import 'package:despeses/presentation/screens/expense_entry/expense_entry_screen.dart';
import 'package:despeses/presentation/screens/expenses_screen.dart';
import 'package:despeses/presentation/widgets/amount_input_field.dart';
import 'package:despeses/presentation/widgets/expense_row.dart';
import 'package:despeses/presentation/widgets/tag_picker_sheet.dart';

/// Adding a transaction end to end, opened from the Dashboard's add button.
void main() {
  late AppDatabase db;

  setUp(() async {
    // Asset futures cached by a previous test never complete in this one.
    rootBundle.clear();
    db = AppDatabase(NativeDatabase.memory());
    // One leaf category per type, so picking it takes a single tap.
    await db.delete(db.categories).go();
    final categories = CategoryRepository(db);
    await categories.create(name: 'Groceries', type: 'expense');
    await categories.create(name: 'Salary', type: 'income');
    await EventRepository(db).create(name: 'Road trip');
  });

  tearDown(() async => db.close());

  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 12; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  final screen = find.byType(ExpenseEntryScreen);
  Finder inScreen(String text) => find.descendant(of: screen, matching: find.text(text));
  final amountField = find.descendant(of: find.byType(AmountInputField), matching: find.byType(TextField));

  Future<void> openEntry(WidgetTester tester) async {
    tester.view.physicalSize = const Size(400, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(ProviderScope(
      overrides: [databaseProvider.overrideWithValue(db)],
      child: const DespesesApp(),
    ));
    await settle(tester);
    await tester.tap(find.byIcon(LucideIcons.plus300).first);
    await settle(tester);
    expect(screen, findsOneWidget);
  }

  Future<void> tapText(WidgetTester tester, String text) async {
    await tester.tap(inScreen(text).last);
    await settle(tester);
  }

  /// Amount → description through the keyboard's action key.
  Future<void> typeAmountAndDescription(WidgetTester tester) async {
    await tester.enterText(amountField, '12.5');
    await tester.testTextInput.receiveAction(TextInputAction.next);
    await settle(tester);
    tester.testTextInput.enterText('Weekly shop');
    await tester.testTextInput.receiveAction(TextInputAction.next);
    await settle(tester);
  }

  Future<void> close(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 5));
  }

  testWidgets('the steps lead from the amount to the tags and save', (tester) async {
    await openEntry(tester);
    await typeAmountAndDescription(tester);
    await tapText(tester, 'Groceries');
    await tapText(tester, 'Cash');
    expect(find.byType(TagPickerContent), findsOneWidget, reason: 'tags follow the payment method');
    await tapText(tester, 'Alone');
    await tapText(tester, 'Save');

    expect(screen, findsNothing);
    expect(find.text('Saved: €12.50 · Groceries'), findsOneWidget);
    final saved = await db.select(db.expenses).getSingle();
    expect(saved.amount, 1250);
    expect(saved.description, 'Weekly shop');
    expect(await db.select(db.expenseTags).get(), hasLength(1));
    expect(tester.takeException(), isNull);
    await close(tester);
  });

  testWidgets('finishing an optional field does not jump back to the amount', (tester) async {
    await openEntry(tester);
    bool amountFocused() => tester.widget<TextField>(amountField).focusNode!.hasFocus;
    expect(amountFocused(), isTrue);

    await tapText(tester, 'Event, project and notes');
    await tapText(tester, 'Event');
    await tapText(tester, 'Road trip');
    expect(inScreen('Road trip'), findsWidgets);
    expect(amountFocused(), isFalse);

    await tapText(tester, 'Tags');
    await tapText(tester, 'Alone');
    expect(inScreen('Alone'), findsWidgets, reason: 'the row names the picked tags');
    expect(amountFocused(), isFalse);
    await close(tester);
  });

  testWidgets('"Next" leads through the optional fields, picking or not', (tester) async {
    await ProjectRepository(db).create(name: 'New kitchen');
    await openEntry(tester);
    await typeAmountAndDescription(tester);
    await tapText(tester, 'Groceries');
    await tapText(tester, 'Cash');
    expect(inScreen('Done'), findsNothing);
    await tapText(tester, 'Next');
    expect(find.byType(TagPickerContent), findsNothing);
    await tapText(tester, 'Road trip');
    expect(inScreen('New kitchen'), findsOneWidget, reason: 'the project follows a picked event');
    await tapText(tester, 'Next');
    expect(inScreen('New kitchen'), findsNothing, reason: 'a project can be passed over');
    expect(inScreen('Next'), findsNothing);
    final notes = find.descendant(of: screen, matching: find.widgetWithText(TextField, 'Notes'));
    expect(tester.widget<TextField>(notes).focusNode!.hasFocus, isTrue);
    await close(tester);
  });

  testWidgets('"Next" skips the fields with nothing to pick', (tester) async {
    await db.delete(db.events).go();
    await openEntry(tester);
    await tapText(tester, 'Tags');
    await tapText(tester, 'Next');
    final notes = find.descendant(of: screen, matching: find.widgetWithText(TextField, 'Notes'));
    expect(tester.widget<TextField>(notes).focusNode!.hasFocus, isTrue);
    await close(tester);
  });

  testWidgets('saving with required fields empty names them and opens the first', (tester) async {
    await openEntry(tester);
    await typeAmountAndDescription(tester);
    // Income has its own categories; coming back restores the expense one.
    await tapText(tester, 'Groceries');
    await tapText(tester, 'Income');
    expect(inScreen('Groceries'), findsNothing);
    await tapText(tester, 'Save');
    expect(inScreen('Missing: Category, Payment method'), findsOneWidget);
    expect(inScreen('Salary'), findsOneWidget, reason: 'the category picker opens');
    expect(await db.select(db.expenses).get(), isEmpty);

    await tapText(tester, 'Expense');
    expect(inScreen('Salary'), findsNothing, reason: 'the open picker follows the type');
    expect(inScreen('Groceries'), findsWidgets);
    expect(inScreen('Missing: Payment method'), findsOneWidget);
    await close(tester);
  });

  testWidgets('a picked event can be removed', (tester) async {
    await openEntry(tester);
    await tapText(tester, 'Event, project and notes');
    await tapText(tester, 'Event');
    expect(inScreen('None'), findsNothing);
    await tapText(tester, 'Road trip');
    await tapText(tester, 'Road trip');
    await tapText(tester, 'None');
    expect(inScreen('Road trip'), findsNothing);
    expect(inScreen('Event'), findsOneWidget);
    await close(tester);
  });

  testWidgets('an empty picker says where to create its items', (tester) async {
    await openEntry(tester);
    await tapText(tester, 'Event, project and notes');
    await tapText(tester, 'Project');
    expect(inScreen('Nothing here yet. Create it in Manage › Projects.'), findsOneWidget);
    await close(tester);
  });

  testWidgets('without a description the category is the title, and it can be searched', (tester) async {
    await openEntry(tester);
    await tester.enterText(amountField, '8');
    await tester.testTextInput.receiveAction(TextInputAction.next);
    await settle(tester);
    await tester.testTextInput.receiveAction(TextInputAction.next);
    await settle(tester);
    await tapText(tester, 'Groceries');
    await tapText(tester, 'Cash');
    await tapText(tester, 'Save');
    expect(screen, findsNothing);
    expect((await db.select(db.expenses).getSingle()).description, isNull);

    final row = find.byType(ExpenseRow);
    expect(find.descendant(of: row, matching: find.text('Groceries')), findsOneWidget);
    expect(find.descendant(of: row, matching: find.text('GROCERIES')), findsNothing);

    await tester.tap(find.text('Transactions').first);
    await settle(tester);
    final search = find.descendant(of: find.byType(ExpensesScreen), matching: find.byType(TextField));
    await tester.enterText(search, 'grocer');
    await settle(tester);
    expect(find.descendant(of: find.byType(ExpensesScreen), matching: row), findsOneWidget);
    await tester.enterText(search, 'salary');
    await settle(tester);
    expect(find.descendant(of: find.byType(ExpensesScreen), matching: row), findsNothing);
    await close(tester);
  });
}
