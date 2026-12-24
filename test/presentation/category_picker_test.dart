import 'dart:convert';
import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import 'package:despeses/core/i18n/translations.dart';
import 'package:despeses/core/theme/app_theme.dart';
import 'package:despeses/data/database.dart';
import 'package:despeses/domain/repositories/category_repository.dart';
import 'package:despeses/presentation/widgets/category_picker_sheet.dart';

void main() {
  late AppDatabase db;
  late CategoryRepository categories;
  late String parentId;
  Category? selected;

  setUp(() async {
    db = AppDatabase(NativeDatabase.memory());
    categories = CategoryRepository(db);
    selected = null;
    // Start from an empty tree so the rows under test are always on screen.
    await db.delete(db.categories).go();
    parentId = await categories.create(name: 'Commute', type: 'expense');
    await categories.create(name: 'Car', parentId: parentId);
    await categories.create(name: 'Public', parentId: parentId);
  });

  tearDown(() async => db.close());

  Future<void> pumpPicker(WidgetTester tester, {required bool allowBranches, String? selectedId}) async {
    final json = jsonDecode(File('assets/locales/en.json').readAsStringSync()) as Map<String, dynamic>;
    await tester.pumpWidget(MaterialApp(
      theme: ThemeData(extensions: const [AppColors.light]),
      home: Scaffold(
        body: CategoryPickerContent(
          repository: categories,
          translations: Translations(json),
          type: 'expense',
          allowBranches: allowBranches,
          selectedId: selectedId,
          onSelected: (c) => selected = c,
        ),
      ),
    ));
    await tester.pumpAndSettle();
  }

  testWidgets('allowBranches lets a parent category be selected as a whole', (tester) async {
    await pumpPicker(tester, allowBranches: true);
    expect(find.textContaining('All of'), findsNothing);

    await tester.tap(find.text('Commute'));
    await tester.pumpAndSettle();
    expect(selected, isNull);
    expect(find.text('Car'), findsOneWidget);

    await tester.tap(find.text('All of Commute'));
    await tester.pumpAndSettle();
    expect(selected?.id, parentId);
  });

  testWidgets('a subcategory is still selectable with allowBranches', (tester) async {
    await pumpPicker(tester, allowBranches: true);
    await tester.tap(find.text('Commute'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Car'));
    await tester.pumpAndSettle();
    expect(selected?.name, 'Car');
  });

  testWidgets('by default only leaves are selectable', (tester) async {
    await pumpPicker(tester, allowBranches: false);
    await tester.tap(find.text('Commute'));
    await tester.pumpAndSettle();
    expect(find.text('Car'), findsOneWidget);
    expect(find.textContaining('All of'), findsNothing);
  });

  testWidgets('a branch is named once, and its header goes back', (tester) async {
    await pumpPicker(tester, allowBranches: false);
    expect(find.byIcon(LucideIcons.chevronRight300), findsOneWidget);
    await tester.tap(find.text('Commute'));
    await tester.pumpAndSettle();
    expect(find.text('Commute'), findsOneWidget);
    expect(find.byIcon(LucideIcons.chevronRight300), findsNothing);

    await tester.tap(find.text('Commute'));
    await tester.pumpAndSettle();
    expect(find.text('Car'), findsNothing);
    expect(find.text('Category'), findsOneWidget);
    expect(selected, isNull);
  });

  testWidgets('the current selection is checked at every level', (tester) async {
    final all = await categories.listAll();
    await pumpPicker(tester, allowBranches: false, selectedId: all.firstWhere((c) => c.name == 'Car').id);
    expect(find.byIcon(LucideIcons.check300), findsOneWidget);
    await tester.tap(find.text('Commute'));
    await tester.pumpAndSettle();
    expect(find.byIcon(LucideIcons.check300), findsOneWidget);
  });
}
