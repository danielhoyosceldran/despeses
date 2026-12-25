import 'package:drift/drift.dart' hide isNull, isNotNull, Column;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:despeses/core/providers/app_providers.dart';
import 'package:despeses/data/database.dart';
import 'package:despeses/main.dart';
import 'package:despeses/presentation/screens/analytics/analytics_detail.dart';
import 'package:despeses/presentation/screens/analytics_screen.dart';
import 'package:despeses/presentation/widgets/charts/donut_chart.dart';

void main() {
  late AppDatabase db;

  setUp(() async {
    db = AppDatabase(NativeDatabase.memory());
    await db.select(db.profile).get();
    await db.update(db.profile).write(const ProfileCompanion(language: Value('en')));
  });

  tearDown(() async => db.close());

  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 15; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  testWidgets('names each section, folds the donut tail and steps back from a detail', (tester) async {
    await db.into(db.categories).insert(CategoriesCompanion.insert(id: 'extra', name: 'Extra', type: const Value('expense')));
    final roots = (await db.select(db.categories).get())
        .where((c) => c.type == 'expense' && c.parentId == null)
        .take(9)
        .toList();
    expect(roots, hasLength(9));
    final now = DateTime.now();
    for (final (i, c) in roots.indexed) {
      await db.into(db.expenses).insert(ExpensesCompanion.insert(
          id: 'e$i',
          amount: 10000 - i * 1000,
          currency: 'EUR',
          type: 'expense',
          date: DateTime(now.year, now.month),
          categoryId: Value(c.id)));
    }
    await db.into(db.events).insert(EventsCompanion.insert(id: 'ev', name: 'Road trip'));

    await tester.pumpWidget(ProviderScope(
      overrides: [databaseProvider.overrideWithValue(db)],
      child: const DespesesApp(),
    ));
    await settle(tester);
    await tester.tap(find.text('Analytics').last);
    await settle(tester);
    final screen = find.byType(AnalyticsScreen);
    Finder inScreen(Finder finder) => find.descendant(of: screen, matching: finder);

    expect(inScreen(find.text('Categories')), findsOneWidget);
    expect(inScreen(find.byTooltip('Next month')), findsOneWidget);
    // Seven colours, then the two smallest categories share the neutral slice.
    final slices = tester.widget<DonutChart>(inScreen(find.byType(DonutChart))).slices;
    expect(slices, hasLength(8));
    expect(slices.last.value, 3000 + 2000);
    expect(slices.last.drillable, isFalse);
    expect({for (final s in slices) s.color}, hasLength(8));

    // Scrolling from the ring only scrolls; tapping it opens the category.
    final detail = find.byType(CategoryDetailScreen);
    final ring = tester.getRect(inScreen(find.byType(DonutChart)));
    final onRing = Offset(ring.center.dx + ring.height / 2 - 9, ring.center.dy - 20);
    await tester.dragFrom(onRing, const Offset(0, -60));
    await settle(tester);
    expect(detail, findsNothing);
    await tester.dragFrom(onRing, const Offset(0, 60));
    await settle(tester);
    await tester.tapAt(onRing);
    await settle(tester);
    expect(detail, findsOneWidget);
    expect(find.descendant(of: detail, matching: find.textContaining('1 transaction · avg')), findsOneWidget);
    await tester.tap(find.byTooltip('Back'));
    await settle(tester);
    expect(detail, findsNothing);

    // An event isn't tied to a month: its section has no month pager.
    await tester.tap(find.byType(FloatingActionButton).last);
    await settle(tester);
    await tester.tap(find.text('Events').last);
    await settle(tester);
    expect(inScreen(find.text('Events')), findsOneWidget);
    expect(inScreen(find.byTooltip('Next month')), findsNothing);
    expect(inScreen(find.text('Road trip')), findsOneWidget);
    expect(tester.takeException(), isNull);

    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(minutes: 11));
  });
}
