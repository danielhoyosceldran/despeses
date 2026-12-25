import 'package:flutter/cupertino.dart' show CupertinoPageRoute;
import 'package:drift/drift.dart' hide isNull, isNotNull, Column;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:despeses/core/providers/app_providers.dart';
import 'package:despeses/data/database.dart';
import 'package:despeses/main.dart';
import 'package:despeses/presentation/screens/analytics/analytics_detail.dart';
import 'package:despeses/presentation/screens/analytics/analytics_sections.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:intl/intl.dart';
import 'package:despeses/presentation/widgets/app_top_bar.dart';
import 'package:despeses/presentation/screens/dashboard_screen.dart';
import 'package:despeses/presentation/screens/analytics_screen.dart';
import 'package:despeses/presentation/widgets/charts/split_bar.dart';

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

  testWidgets('shows the month, its categories and events, and steps back from a detail', (tester) async {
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
    expect(inScreen(find.text('€540.00')), findsOneWidget);
    // Every category has its part of the bar, largest first.
    final parts = tester.widget<SplitBar>(inScreen(find.byType(SplitBar))).parts;
    expect([for (final (cents, _) in parts) cents], [for (var i = 0; i < 9; i++) 10000 - i * 1000]);

    final detail = find.byType(CategoryDetailScreen);
    await tester.tap(inScreen(find.text('€100.00')));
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
    await tester.tap(inScreen(find.text('Road trip')));
    await settle(tester);
    expect(find.byType(EventDetailScreen), findsOneWidget);
    await tester.tap(find.byTooltip('Back'));
    await settle(tester);
    expect(tester.takeException(), isNull);

    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(minutes: 11));
  });

  testWidgets('the section button toggles on a short drag and changes side past the middle', (tester) async {
    await tester.pumpWidget(ProviderScope(
      overrides: [databaseProvider.overrideWithValue(db)],
      child: const DespesesApp(),
    ));
    await settle(tester);
    await tester.tap(find.text('Analytics').last);
    await settle(tester);
    final button = find.descendant(of: find.byType(AnalyticsScreen), matching: find.byType(FloatingActionButton));
    final width = tester.getSize(find.byType(AnalyticsScreen)).width;
    IconData? icon() => tester.widget<Icon>(find.descendant(of: button, matching: find.byType(Icon)).last).icon;
    final right = tester.getCenter(button).dx;
    final left = width - right;

    expect(icon(), AnalyticsSection.category.icon);
    await tester.drag(button, const Offset(-80, 0));
    await settle(tester);
    expect(tester.getCenter(button).dx, moreOrLessEquals(right, epsilon: 0.5));
    expect(icon(), AnalyticsSection.tags.icon);

    await tester.drag(button, Offset(-width * 0.6, 0));
    await tester.pump();
    expect(tester.getCenter(button).dx, inExclusiveRange(left, width / 2), reason: 'goes on from under the finger');
    await settle(tester);
    expect(tester.getCenter(button).dx, moreOrLessEquals(left, epsilon: 0.5));
    expect(icon(), AnalyticsSection.tags.icon, reason: 'moving it does not change the section');

    // Mirrored on this side, and back again.
    await tester.drag(button, const Offset(80, 0));
    await settle(tester);
    expect(icon(), AnalyticsSection.category.icon);
    await tester.drag(button, Offset(width * 0.6, 0));
    await settle(tester);
    expect(tester.getCenter(button).dx, moreOrLessEquals(right, epsilon: 0.5));
    expect(tester.takeException(), isNull);

    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(minutes: 11));
  });

  testWidgets('the header keeps naming the shown month after coming back from another screen', (tester) async {
    await tester.pumpWidget(ProviderScope(
      overrides: [databaseProvider.overrideWithValue(db)],
      child: const DespesesApp(),
    ));
    await settle(tester);
    final now = DateTime.now();
    final previous = DateFormat.MMMM('en').format(DateTime(now.year, now.month - 1));

    for (final (tab, screen) in [('Analytics', AnalyticsScreen), ('Month', DashboardScreen)]) {
      await tester.tap(find.text(tab).last);
      await settle(tester);
      final bar = find.descendant(of: find.byType(screen), matching: find.byType(AppTopBar));
      await tester.tap(find.descendant(of: bar, matching: find.byIcon(LucideIcons.chevronLeft300)));
      await settle(tester);
      Navigator.of(tester.element(bar)).push(CupertinoPageRoute<void>(builder: (_) => const Scaffold(body: Text('Over it'))));
      await settle(tester);
      expect(find.text('Over it'), findsOneWidget);
      await tester.binding.handlePopRoute();
      await settle(tester);
      expect(find.text('Over it'), findsNothing);
      final label = tester
          .widgetList<Text>(find.descendant(of: bar, matching: find.byType(Text)))
          .firstWhere((text) => (text.style?.color?.a ?? 0) == 1);
      expect(label.data, startsWith(previous), reason: tab);
    }

    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(minutes: 11));
  });
}
