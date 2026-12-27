import 'package:despeses/core/providers/app_providers.dart';
import 'package:despeses/core/providers/fab_side.dart';
import 'package:despeses/core/router.dart';
import 'package:despeses/data/database.dart';
import 'package:despeses/domain/links/link_metadata.dart';
import 'package:despeses/domain/links/link_reader.dart';
import 'package:despeses/domain/repositories/payment_method_repository.dart';
import 'package:despeses/main.dart';
import 'package:despeses/presentation/screens/analytics_screen.dart';
import 'package:despeses/presentation/screens/budgets_screen.dart';
import 'package:despeses/presentation/screens/dashboard_screen.dart';
import 'package:despeses/presentation/screens/wish_entry/wish_entry_screen.dart';
import 'package:despeses/presentation/widgets/app_switch.dart';
import 'package:despeses/presentation/widgets/thin_progress_bar.dart';
import 'package:drift/drift.dart' hide isNull, isNotNull, Column;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

/// Answers without going online.
class _FakeReader extends LinkReader {
  LinkMetadata? page;

  @override
  Future<LinkMetadata> read(Uri url) async => page ?? (throw StateError('offline'));

  @override
  Future<Uint8List> readImage(Uri url) async => throw StateError('offline');
}

class _FabSide extends SectionFabOnLeft {
  @override
  bool build() => false;

  @override
  Future<void> set(bool onLeft) async => state = onLeft;
}

void main() {
  late AppDatabase db;
  late _FakeReader reader;
  late String food;

  setUp(() async {
    // Asset futures cached by a previous test never complete in this one.
    rootBundle.clear();
    appRouter.go('/dashboard');
    db = AppDatabase(NativeDatabase.memory());
    reader = _FakeReader();
    await db.select(db.profile).get();
    await db.update(db.profile).write(const ProfileCompanion(language: Value('en')));
    food = (await db.select(db.categories).get()).firstWhere((c) => c.type == 'expense' && c.parentId == null).id;
    for (final (id, type, amount) in [('i', 'income', 100000), ('e', 'expense', 4000)]) {
      await db.into(db.expenses).insert(ExpensesCompanion.insert(
            id: id,
            amount: amount,
            currency: 'EUR',
            type: type,
            date: DateTime.now(),
            categoryId: Value(type == 'expense' ? food : null),
          ));
    }
    await db.into(db.budgets).insert(BudgetsCompanion.insert(
        id: 'b', name: 'Groceries', categoryId: Value(food), amount: 10000, currency: 'EUR', budgetType: 'monthly'));
  });

  tearDown(() async => db.close());

  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 15; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  Future<void> wish(String id, int? price, {bool previewed = true, String? category}) =>
      db.into(db.wishes).insert(WishesCompanion.insert(
            id: id,
            title: 'Wish $id',
            currency: 'EUR',
            price: Value(price),
            previewed: Value(previewed),
            categoryId: Value(category),
          ));

  Future<void> open(WidgetTester tester) async {
    tester.view.physicalSize = const Size(400, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(ProviderScope(
      overrides: [
        databaseProvider.overrideWithValue(db),
        linkReaderProvider.overrideWithValue(reader),
        sectionFabOnLeftProvider.overrideWith(_FabSide.new),
      ],
      child: const DespesesApp(),
    ));
    await settle(tester);
  }

  Future<void> close(WidgetTester tester) async {
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 31));
  }

  Future<void> goTo(WidgetTester tester, String tab) async {
    await tester.tap(find.text(tab).last);
    await settle(tester);
  }

  Finder inside(Type screen, Finder what) => find.descendant(of: find.byType(screen), matching: what);
  Finder rich(String text) => find.textContaining(text, findRichText: true);
  final clear = find.byTooltip('Stop previewing wishes');

  testWidgets('previewed wishes show in gold beside the real figures, until cleared', (tester) async {
    await wish('a', 5000, category: food);
    await wish('b', 3000);
    await wish('c', 9900, previewed: false);
    await open(tester);

    expect(inside(DashboardScreen, rich('€880.00 with 2 wishes')), findsOneWidget);
    expect(inside(DashboardScreen, rich('€960.00')), findsOneWidget, reason: 'the real figure stays');
    expect(
      tester.widget<ThinProgressBar>(inside(DashboardScreen, find.byType(ThinProgressBar))).preview,
      0.5,
    );

    await goTo(tester, 'Budgets');
    expect(inside(BudgetsScreen, find.text('€60.00')), findsOneWidget);
    expect(inside(BudgetsScreen, find.text('€10.00 would be left with the wish')), findsOneWidget);

    await goTo(tester, 'Analytics');
    expect(inside(AnalyticsScreen, rich('€120.00 with 2 wishes')), findsOneWidget);
    expect(inside(AnalyticsScreen, find.text('+€50.00')), findsOneWidget);
    expect(inside(AnalyticsScreen, find.text('+€30.00')), findsOneWidget, reason: 'without category');

    // Across from the section button, on whichever side that is.
    final button = inside(AnalyticsScreen, clear);
    final width = tester.getSize(find.byType(AnalyticsScreen)).width;
    expect(tester.getCenter(button).dx, lessThan(width / 2));
    final scope = ProviderScope.containerOf(tester.element(button));
    await scope.read(sectionFabOnLeftProvider.notifier).set(true);
    await settle(tester);
    expect(tester.getCenter(button).dx, greaterThan(width / 2));

    await tester.tap(button);
    await settle(tester);
    expect(clear, findsNothing);
    expect(inside(AnalyticsScreen, rich('with 2 wishes')), findsNothing);
    expect(find.text('2 wishes turned off'), findsOneWidget);

    await tester.tap(find.text('Undo'));
    await settle(tester);
    expect(button, findsOneWidget);
    expect((await db.select(db.wishes).get()).where((w) => w.previewed).map((w) => w.id), unorderedEquals(['a', 'b']));
    await close(tester);
  });

  testWidgets('a wish over the limit warns, and one without price has no preview', (tester) async {
    await wish('a', 9000, previewed: false, category: food);
    await wish('b', null, previewed: false);
    await open(tester);
    expect(clear, findsNothing);
    await goTo(tester, 'Budgets');
    await tester.tap(inside(BudgetsScreen, find.text('Wishes')));
    await settle(tester);
    expect(find.text('2 wishes'), findsOneWidget);
    expect(find.text('No price'), findsOneWidget);
    Finder switchOf(String title) => find.byWidgetPredicate((w) => w is AppSwitch && w.semanticLabel == title);
    expect(tester.widget<AppSwitch>(switchOf('Preview "Wish b"')).onChanged, isNull);

    await tester.tap(switchOf('Preview "Wish a"'));
    await settle(tester);
    expect(find.text('2 wishes, 1 previewed'), findsOneWidget);
    await tester.tap(inside(BudgetsScreen, find.text('Budgets')).last);
    await settle(tester);
    expect(find.text('€30.00 over with the wish'), findsOneWidget);
    await close(tester);
  });

  testWidgets('a pasted link fills in only what is empty', (tester) async {
    reader.page = const LinkMetadata(title: 'Web title', description: 'Web text', priceCents: 4990, currency: 'EUR');
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (call) async => call.method == 'Clipboard.getData' ? {'text': 'See https://shop.example/lamp'} : null);
    addTearDown(
        () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, null));
    await open(tester);
    await goTo(tester, 'Budgets');
    await tester.tap(inside(BudgetsScreen, find.text('Wishes')));
    await settle(tester);
    await tester.tap(inside(BudgetsScreen, find.byIcon(LucideIcons.plus300)));
    await settle(tester);

    await tester.tap(find.text('Save'));
    await settle(tester);
    expect(find.text('Missing: Title'), findsOneWidget);

    await tester.enterText(find.byKey(const Key('wish-title')), 'My lamp');
    await tester.tap(find.text('Paste'));
    await settle(tester);
    expect(find.text('Filled in: Price, Description'), findsOneWidget);
    expect(find.text('shop.example/lamp'), findsOneWidget);
    await tester.tap(find.text('Save'));
    await settle(tester);

    final saved = (await db.select(db.wishes).get()).single;
    expect((saved.title, saved.price, saved.description), ('My lamp', 4990, 'Web text'));
    expect((await db.select(db.wishLinks).get()).single.url, 'https://shop.example/lamp');
    await close(tester);
  });

  testWidgets('a page that cannot be read still leaves the wish and its link', (tester) async {
    await open(tester);
    await goTo(tester, 'Budgets');
    await tester.tap(inside(BudgetsScreen, find.text('Wishes')));
    await settle(tester);
    await tester.tap(inside(BudgetsScreen, find.byIcon(LucideIcons.plus300)));
    await settle(tester);
    await tester.enterText(find.byKey(const Key('wish-title')), 'Lamp');
    final link = find.widgetWithText(TextField, 'Paste a link');
    await tester.enterText(link, 'not a link');
    await tester.tap(find.text('Save'));
    await settle(tester);
    expect(find.text("This doesn't look like a link."), findsOneWidget);
    await tester.enterText(link, 'shop.example/lamp');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await settle(tester);
    expect(find.text('Could not read the page. The link is saved anyway.'), findsOneWidget);
    await tester.tap(find.text('Save'));
    await settle(tester);
    expect((await db.select(db.wishLinks).get()).single.url, 'https://shop.example/lamp');
    await close(tester);
  });

  testWidgets('buying a wish records the expense and moves it to the bought ones', (tester) async {
    final method = await PaymentMethodRepository(db).create(name: 'Card');
    await db.update(db.profile).write(ProfileCompanion(favoritePaymentMethodId: Value(method)));
    await wish('a', 5000, category: food);
    await open(tester);
    await goTo(tester, 'Budgets');
    await tester.tap(inside(BudgetsScreen, find.text('Wishes')));
    await settle(tester);
    await tester.tap(find.text('Wish a'));
    await settle(tester);
    expect(find.byType(WishEntryScreen), findsOneWidget);
    await tester.tap(find.text('I bought it'));
    await settle(tester);
    await tester.tap(find.text('Save').last);
    await settle(tester);

    expect(find.byType(WishEntryScreen), findsNothing);
    final bought = (await db.select(db.expenses).get()).singleWhere((e) => e.description == 'Wish a');
    expect((bought.amount, bought.categoryId, bought.paymentMethodId), (5000, food, method));
    expect(find.text('No wishes yet.'), findsOneWidget);
    expect(clear, findsNothing, reason: 'its preview ends');
    await tester.tap(find.byTooltip('Show bought'));
    await settle(tester);
    expect(find.text('Wish a'), findsOneWidget);
    expect(find.text('1 bought'), findsOneWidget);
    await close(tester);
  });
}
