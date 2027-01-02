import 'package:despeses/core/providers/app_providers.dart';
import 'package:despeses/core/router.dart';
import 'package:despeses/data/database.dart';
import 'package:despeses/main.dart';
import 'package:despeses/presentation/screens/expense_entry/expense_entry_screen.dart';
import 'package:despeses/presentation/screens/investments/investment_detail_screen.dart';
import 'package:despeses/presentation/screens/investments/investment_entry_screen.dart';
import 'package:despeses/presentation/screens/investments/investment_note_screen.dart';
import 'package:despeses/presentation/screens/investments/investment_rate_screen.dart';
import 'package:despeses/presentation/screens/investments/investments_screen.dart';
import 'package:despeses/presentation/widgets/app_switch.dart';
import 'package:despeses/presentation/widgets/field_row.dart';
import 'package:drift/drift.dart' hide isNull, isNotNull, Column;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late AppDatabase db;

  setUp(() async {
    // Asset futures cached by a previous test never complete in this one.
    rootBundle.clear();
    appRouter.go('/dashboard');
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

  Future<void> open(WidgetTester tester, {bool investments = true}) async {
    tester.view.physicalSize = const Size(400, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(ProviderScope(
      overrides: [databaseProvider.overrideWithValue(db)],
      child: const DespesesApp(),
    ));
    await settle(tester);
    if (!investments) return;
    await tester.tap(find.byTooltip('Investments').hitTestable());
    await settle(tester);
  }

  Future<void> close(WidgetTester tester) async {
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 31));
  }

  Future<void> tap(WidgetTester tester, Finder finder) async {
    await tester.tap(finder.hitTestable().last);
    await settle(tester);
  }

  Finder inside(Type screen, Finder what) => find.descendant(of: find.byType(screen), matching: what);

  DateTime daysAgo(int days) {
    final now = DateTime.now();
    return DateTime(now.year, now.month, now.day - days);
  }

  Future<void> fund({bool auto = false}) async {
    await db.into(db.investments).insert(
        InvestmentsCompanion.insert(id: 'f', name: 'Fund', currency: 'EUR', autoInterest: Value(auto)));
    await db.into(db.investmentEntries).insert(InvestmentEntriesCompanion.insert(
        id: 'c', investmentId: 'f', kind: 'contribution', date: daysAgo(10), amount: 1000000));
  }

  Future<void> rate({bool enabled = true}) => db.into(db.investmentRates).insert(InvestmentRatesCompanion.insert(
      id: 'r', investmentId: 'f', startsOn: daysAgo(10), rateBps: 365, calculation: 'daily', payment: 'daily',
      compound: const Value(false), enabled: Value(enabled)));

  testWidgets('from nothing to an investment with its value noted down', (tester) async {
    await open(tester);
    expect(inside(InvestmentsScreen, find.text('No investments yet.')), findsOneWidget);

    await tap(tester, inside(InvestmentsScreen, find.text('Add')));
    await tap(tester, inside(InvestmentEntryScreen, find.text('Save')));
    expect(find.text('Missing: Name'), findsOneWidget);
    final fields = inside(InvestmentEntryScreen, find.byType(TextField));
    await tester.enterText(fields.first, '1000');
    await tester.enterText(fields.last, 'Fund');
    await tap(tester, inside(InvestmentEntryScreen, find.text('Save')));

    await tap(tester, inside(InvestmentsScreen, find.text('Fund')));
    await tap(tester, inside(InvestmentDetailScreen, find.text('Add')));
    await tap(tester, inside(InvestmentNoteScreen, find.text('Value')));
    await tester.enterText(inside(InvestmentNoteScreen, find.byType(TextField)), '1100');
    await tap(tester, inside(InvestmentNoteScreen, find.text('Save')));

    expect(inside(InvestmentDetailScreen, find.text('+€100.00 (10.00 %)')), findsOneWidget);
    await close(tester);
  });

  testWidgets('the first rate turns the calculation on, and its switch stops counting it', (tester) async {
    await fund();
    await open(tester);
    await tap(tester, inside(InvestmentsScreen, find.text('Fund')));

    await tap(tester, inside(InvestmentDetailScreen, find.byType(AppSwitch)));
    await tester.enterText(inside(InvestmentRateScreen, find.byType(TextField)), '3.65');
    await tap(tester, inside(InvestmentRateScreen, find.widgetWithText(FieldRow, 'Paid')));
    // The last one, below the fold of the panel.
    await tester.drag(inside(InvestmentRateScreen, find.text('Every month').last), const Offset(0, -300));
    await settle(tester);
    await tap(tester, inside(InvestmentRateScreen, find.text('At the end')));
    await tap(tester, inside(InvestmentRateScreen, find.text('Save')));
    expect(find.text('Missing: Ends'), findsOneWidget);
    await tap(tester, inside(InvestmentRateScreen, find.widgetWithText(FieldRow, 'Paid')));
    await tap(tester, inside(InvestmentRateScreen, find.text('Every day').last));
    await tap(tester, inside(InvestmentRateScreen, find.text('Save')));
    expect(find.text('3.65 % · Compound'), findsOneWidget);
    expect((await db.select(db.investments).getSingle()).autoInterest, isTrue);

    // As if it had started with the investment.
    await db.update(db.investmentRates).write(InvestmentRatesCompanion(startsOn: Value(daysAgo(10)), compound: const Value(false)));
    await settle(tester);
    expect(inside(InvestmentDetailScreen, find.text('+€10.00 (0.10 %)')), findsOneWidget);

    await tap(tester, inside(InvestmentDetailScreen, find.byType(AppSwitch)));
    expect(inside(InvestmentDetailScreen, find.text('€0.00 (0.00 %)')), findsOneWidget);
    await close(tester);
  });

  testWidgets('a saving can go to an investment, where it counts as put in', (tester) async {
    await fund();
    final category = (await db.select(db.categories).get()).firstWhere((c) => c.type == 'ahorro').id;
    await db.into(db.expenses).insert(ExpensesCompanion.insert(
        id: 's', amount: 5000, currency: 'EUR', type: 'ahorro', date: daysAgo(0), description: const Value('Monthly'),
        categoryId: Value(category), paymentMethodId: Value((await db.select(db.paymentMethods).get()).first.id)));
    await open(tester, investments: false);
    await tap(tester, find.text('Monthly'));
    await tap(tester, inside(ExpenseEntryScreen, find.widgetWithText(FieldRow, 'Destination')));
    await tap(tester, inside(ExpenseEntryScreen, find.text('Fund')));
    await tap(tester, inside(ExpenseEntryScreen, find.text('Save')));
    expect((await db.select(db.expenses).getSingle()).investmentId, 'f');

    await tester.pump(const Duration(seconds: 5));
    await tap(tester, find.byTooltip('Investments'));
    await tap(tester, inside(InvestmentsScreen, find.text('Fund')));
    expect(inside(InvestmentDetailScreen, find.text('Monthly')), findsOneWidget);
    expect(inside(InvestmentDetailScreen, find.text('€10,050.00')), findsWidgets);
    await close(tester);
  });

  testWidgets('a plain expense has no destination', (tester) async {
    await fund();
    await db.into(db.expenses).insert(ExpensesCompanion.insert(
        id: 'e', amount: 5000, currency: 'EUR', type: 'expense', date: daysAgo(0), description: const Value('Lunch')));
    await open(tester, investments: false);
    await tap(tester, find.text('Lunch'));
    expect(inside(ExpenseEntryScreen, find.text('Destination')), findsNothing);
    await close(tester);
  });

  testWidgets('deleting an investment goes back to the list', (tester) async {
    await fund(auto: true);
    await rate();
    await open(tester);
    await tap(tester, inside(InvestmentsScreen, find.text('Fund')));
    await tap(tester, find.byTooltip('Edit Fund'));
    await tap(tester, inside(InvestmentEntryScreen, find.byTooltip('Delete')));
    await tap(tester, find.widgetWithText(TextButton, 'Delete'));
    expect(find.byType(InvestmentDetailScreen), findsNothing);
    expect(find.text('No investments yet.'), findsOneWidget);
    await close(tester);
  });
}
