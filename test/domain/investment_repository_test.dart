import 'package:despeses/data/database.dart';
import 'package:despeses/domain/investments/interest.dart';
import 'package:despeses/domain/repositories/expense_repository.dart';
import 'package:despeses/domain/repositories/investment_repository.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late AppDatabase db;
  late InvestmentRepository repo;
  late ExpenseRepository expenses;

  setUp(() {
    db = AppDatabase(NativeDatabase.memory());
    repo = InvestmentRepository(db);
    expenses = ExpenseRepository(db);
  });
  tearDown(() => db.close());

  RateDraft draft(DateTime from, {DateTime? to, int bps = 200}) => RateDraft(
        rateBps: bps,
        startsOn: from,
        endsOn: to,
        calculation: InterestPeriod.daily,
        payment: InterestPeriod.monthly,
      );

  Future<InvestmentDetail> only() async => (await repo.listAll()).single;

  test('a saving sent to an investment counts there, and follows its changes', () async {
    final id = await repo.create(name: 'Fund', currency: 'EUR', contributionCents: 10000, date: DateTime(2026));
    final saving = await expenses.create(
        amountCents: 5000, currency: 'EUR', type: 'ahorro', date: DateTime(2026, 2), investmentId: id);
    final today = DateTime(2026, 6);
    expect((await only()).statusOn(today).contributed, 15000);

    await expenses.update(saving, amountCents: 7000, investmentId: id);
    expect((await only()).statusOn(today).value, 17000);

    // Only savings have a destination.
    await expenses.update(saving, type: 'expense', investmentId: id);
    expect((await only()).savings, isEmpty);

    await expenses.update(saving, type: 'ahorro', investmentId: id);
    await expenses.delete(saving);
    expect((await only()).statusOn(today).value, 10000);
  });

  test('deleting an investment keeps the savings sent to it', () async {
    final id = await repo.create(name: 'Fund', currency: 'EUR');
    final saving = await expenses.create(
        amountCents: 5000, currency: 'EUR', type: 'ahorro', date: DateTime(2026, 2), investmentId: id);
    await repo.addRate(id, draft(DateTime(2026)));
    await repo.delete(id);
    expect((await expenses.byId(saving))!.investmentId, isNull);
    expect(await db.select(db.investmentRates).get(), isEmpty);
  });

  test('a new rate ends the open one the day before, and turns the calculation on', () async {
    final id = await repo.create(name: 'Account', currency: 'EUR');
    expect(await repo.addRate(id, draft(DateTime(2026))), isNull);
    expect((await only()).investment.autoInterest, isTrue);
    final closed = await repo.addRate(id, draft(DateTime(2026, 3)));
    expect(closed!.endsOn, DateTime(2026, 2, 28));
    expect([for (final r in (await only()).rates) r.endsOn], [null, DateTime(2026, 2, 28)]);
  });

  test('enabled rates never overlap', () async {
    final id = await repo.create(name: 'Account', currency: 'EUR');
    await repo.addRate(id, draft(DateTime(2026), to: DateTime(2026, 6)));
    await expectLater(repo.addRate(id, draft(DateTime(2026, 6))), throwsA(isA<RateOverlapException>()));
    final first = (await only()).rates.single;
    await repo.setRateEnabled(first, false);
    await repo.addRate(id, draft(DateTime(2026, 5)));
    await expectLater(repo.setRateEnabled(first, true), throwsA(isA<RateOverlapException>()));
    // Editing a disabled one is free; an enabled one is checked against the rest.
    await repo.updateRate(first.copyWith(enabled: false), draft(DateTime(2026), to: DateTime(2026, 4, 30)));
    final edited = (await only()).rates.last;
    await repo.setRateEnabled(edited, true);
    await expectLater(repo.updateRate(edited.copyWith(enabled: true), draft(DateTime(2026))),
        throwsA(isA<RateOverlapException>()));
  });
}
