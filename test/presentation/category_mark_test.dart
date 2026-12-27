import 'package:despeses/core/providers/app_providers.dart';
import 'package:despeses/core/theme/app_theme.dart';
import 'package:despeses/data/database.dart';
import 'package:despeses/domain/repositories/category_repository.dart';
import 'package:despeses/domain/repositories/profile_repository.dart';
import 'package:despeses/main.dart';
import 'package:despeses/presentation/widgets/category_mark.dart';
import 'package:despeses/presentation/widgets/day_grouped_list.dart';
import 'package:despeses/presentation/widgets/entity_form_sheet.dart';
import 'package:despeses/presentation/widgets/expense_row.dart';
import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

double _contrast(Color a, Color b) {
  final (x, y) = (a.computeLuminance() + 0.05, b.computeLuminance() + 0.05);
  return x > y ? x / y : y / x;
}

void main() {
  test('every icon round-trips through the value stored for it', () {
    for (final MapEntry(key: name, value: icon) in categoryIcons.entries) {
      expect(categoryIconValue(name).length, lessThanOrEqualTo(50));
      expect(categoryIconOf(categoryIconValue(name)), icon);
    }
    expect(categoryIconOf('🍕'), isNull);
    expect(categoryIconOf('lucide:gone'), isNull);
    expect(categoryIconOf(null), isNull);
  });

  test('the mark reads over every color, in light and dark', () {
    for (final color in chartPalette) {
      for (final (colors, dark) in [(AppColors.light, false), (AppColors.dark, true)]) {
        final tint = categoryTint(color, surface: colors.surface, dark: dark);
        expect(_contrast(tint.fill, tint.ink), greaterThan(4.5), reason: '$color dark: $dark');
      }
    }
  });

  group('in the app', () {
    late AppDatabase db;
    late CategoryRepository categories;

    setUp(() {
      db = AppDatabase(NativeDatabase.memory());
      categories = CategoryRepository(db);
      // Load the translations anew: the ones cached by an earlier test never
      // resolve in this one.
      rootBundle.clear();
    });
    tearDown(() => db.close());

    Future<void> insert(String id, int amount, String type, DateTime date, {String? categoryId}) =>
        db.into(db.expenses).insert(ExpensesCompanion.insert(
              id: id,
              amount: amount,
              currency: 'EUR',
              type: type,
              date: date,
              description: Value(id),
              categoryId: Value(categoryId),
            ));

    Future<void> pumpApp(WidgetTester tester) async {
      await tester.pumpWidget(ProviderScope(
        overrides: [databaseProvider.overrideWithValue(db)],
        child: const DespesesApp(),
      ));
      for (var i = 0; i < 10; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
    }

    Future<void> unmount(WidgetTester tester) async {
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 1));
    }

    Finder inHeader(String text) => find.descendant(of: find.byType(DayGroupHeader), matching: find.text(text));
    Finder inRow(Finder finder) => find.descendant(of: find.byType(ExpenseRow), matching: finder);

    testWidgets('a day adds up what was spent: savings and income stay out', (tester) async {
      final now = DateTime.now();
      final today = DateTime(now.year, now.month, now.day);
      await insert('bread', 1000, 'expense', today);
      await insert('returned', 300, 'refund', today);
      await insert('piggy', 5000, 'ahorro', today);
      await insert('salary', 90000, 'income', today);
      await pumpApp(tester);

      expect(inHeader('€7.00'), findsOneWidget);
      expect(inRow(find.text('€10.00')), findsOneWidget);
      expect(inRow(find.text('+€3.00')), findsOneWidget);
      await unmount(tester);
    });

    testWidgets('rows show the icon, or the initial; the setting hides both', (tester) async {
      final today = DateTime.now();
      final withIcon = await categories.create(
          name: 'Snacks', type: 'expense', color: '#277DA1', icon: categoryIconValue('coffee'));
      final plain = await categories.create(name: 'Zebra', type: 'expense');
      await insert('one', 100, 'expense', today, categoryId: withIcon);
      await insert('two', 200, 'expense', today, categoryId: plain);
      await pumpApp(tester);

      expect(inRow(find.byIcon(LucideIcons.coffee300)), findsOneWidget);
      expect(inRow(find.text('Z')), findsOneWidget);

      await ProfileRepository(db).setCategoryIconsEnabled(false);
      await tester.pump(const Duration(milliseconds: 100));
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.byType(ExpenseRow), findsNWidgets(2));
      expect(inRow(find.byType(CategoryMark)), findsNothing);
      await unmount(tester);
    });

    test('colors: own, else the ancestor\'s, else a random one that stays', () async {
      final parent = await categories.create(name: 'P', type: 'expense', color: '#277DA1');
      final child = await categories.create(name: 'C', type: 'expense', parentId: parent);
      final plain = await categories.create(name: 'N', type: 'expense');
      final marks = categoryMarksOf(await db.select(db.categories).get());
      expect(marks[child]!.color, const Color(0xFF277DA1));
      expect(marks[plain]!.color, randomCategoryColor(plain));
      expect(chartPalette, contains(marks[plain]!.color));
    });
  });
}
