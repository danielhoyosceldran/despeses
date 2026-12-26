import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import 'package:despeses/core/providers/app_providers.dart';
import 'package:despeses/core/router.dart';
import 'package:despeses/data/database.dart';
import 'package:despeses/domain/repositories/event_project_repository.dart';
import 'package:despeses/main.dart';
import 'package:despeses/presentation/screens/recurring/recurring_entry_screen.dart';
import 'package:despeses/presentation/widgets/tag_picker_sheet.dart';

/// The optional fields of a new recurring template, chained by "Next".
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

  final screen = find.byType(RecurringEntryScreen);
  Finder inScreen(String text) => find.descendant(of: screen, matching: find.text(text));

  Future<void> tapText(WidgetTester tester, String text) async {
    await tester.tap(inScreen(text).last);
    await settle(tester);
  }

  Future<void> openEntry(WidgetTester tester) async {
    tester.view.physicalSize = const Size(400, 1200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(ProviderScope(
      overrides: [databaseProvider.overrideWithValue(db)],
      child: const DespesesApp(),
    ));
    await settle(tester);
    appRouter.go('/settings/recurring');
    await settle(tester);
    await tester.tap(find.byIcon(LucideIcons.plus300).last);
    await settle(tester);
    expect(screen, findsOneWidget);
  }

  void expectNotesFocused(WidgetTester tester) {
    final notes = find.descendant(of: screen, matching: find.widgetWithText(TextField, 'Notes'));
    expect(tester.widget<TextField>(notes).focusNode!.hasFocus, isTrue);
    expect(inScreen('Next'), findsNothing, reason: 'the panel is closed');
  }

  Future<void> close(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 5));
  }

  testWidgets('"Next" leads from the tags to the event, project and notes', (tester) async {
    await EventRepository(db).create(name: 'Road trip');
    await ProjectRepository(db).create(name: 'New kitchen');
    await openEntry(tester);
    await tapText(tester, 'Tags');
    await tapText(tester, 'Alone');
    await tapText(tester, 'Next');
    expect(find.byType(TagPickerContent), findsNothing);
    expect(inScreen('Alone'), findsOneWidget, reason: 'the row names the picked tags');
    await tapText(tester, 'Road trip');
    expect(inScreen('New kitchen'), findsOneWidget, reason: 'the project follows a picked event');
    await tapText(tester, 'Next');
    expect(inScreen('New kitchen'), findsNothing, reason: 'a project can be passed over');
    expectNotesFocused(tester);
    await close(tester);
  });

  testWidgets('"Next" skips the fields with nothing to pick', (tester) async {
    await openEntry(tester);
    await tapText(tester, 'Tags');
    await tapText(tester, 'Next');
    expectNotesFocused(tester);
    await close(tester);
  });

  testWidgets('"Save" says what is missing and saves once it is there', (tester) async {
    await openEntry(tester);
    await tapText(tester, 'Save');
    expect(inScreen('Missing: Amount, Description'), findsOneWidget);
    final fields = find.descendant(of: screen, matching: find.byType(TextField));
    await tester.enterText(fields.at(0), '20');
    await tester.enterText(fields.at(1), 'Gym');
    await settle(tester);
    expect(find.textContaining('Missing'), findsNothing);
    await tapText(tester, 'Monthly');
    await tapText(tester, 'Weekly');
    await tapText(tester, 'Save');
    expect(screen, findsNothing);
    final saved = await db.select(db.recurrings).getSingle();
    expect((saved.amount, saved.description, saved.frequency), (2000, 'Gym', 'weekly'));
    await close(tester);
  });
}
