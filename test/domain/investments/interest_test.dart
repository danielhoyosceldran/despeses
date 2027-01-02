import 'package:despeses/data/database.dart';
import 'package:despeses/domain/investments/interest.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final created = DateTime(2026);
  InvestmentMove put(DateTime d, int cents) => InvestmentMove.contribution(d, cents, createdAt: created);
  InvestmentMove worth(DateTime d, int cents, {int order = 0}) =>
      InvestmentMove.valuation(d, cents, createdAt: created.add(Duration(seconds: order)));

  var ids = 0;
  InvestmentRate rate(
    int bps,
    DateTime from, {
    DateTime? to,
    bool compound = true,
    bool enabled = true,
    InterestPeriod calculation = InterestPeriod.daily,
    InterestPeriod payment = InterestPeriod.monthly,
  }) =>
      InvestmentRate(
        id: '${ids++}',
        investmentId: 'i',
        enabled: enabled,
        startsOn: from,
        endsOn: to,
        rateBps: bps,
        compound: compound,
        calculation: calculation.id,
        payment: payment.id,
        createdAt: created,
      );

  InvestmentStatus run(List<InvestmentMove> moves, List<InvestmentRate> rates, DateTime today, {bool auto = true}) =>
      computeInvestment(moves: moves, rates: rates, autoInterest: auto, today: today);

  final jan1 = DateTime(2026);

  test('nothing noted down yet', () {
    final s = run([], [rate(200, jan1)], jan1);
    expect((s.value, s.gain, s.gainRatio), (0, 0, null));
    expect(s.history, isEmpty);
  });

  test('without automatic calculation: the last value plus what went in since', () {
    final s = run([
      put(jan1, 100000),
      worth(DateTime(2026, 2), 110000),
      put(DateTime(2026, 3), 5000),
      put(DateTime(2027), 99999),
    ], [
      rate(200, jan1)
    ], DateTime(2026, 4), auto: false);
    expect(s.value, 115000);
    expect(s.contributed, 105000, reason: 'the one of next year does not count yet');
    expect(s.gain, 10000);
    expect(s.interest, 0);
    expect(s.estimated, isFalse);
  });

  test('a valuation includes that day\'s contributions, and the last one written stands', () {
    final day = DateTime(2026, 2);
    final s = run([worth(day, 7000, order: 1), worth(day, 6000), put(day, 5000)], [], day);
    expect(s.value, 7000);
    expect(s.contributed, 5000);
  });

  test('simple interest over a year is the plain rate, and stays in the value', () {
    final r = rate(200, jan1, compound: false);
    final s = run([put(jan1, 1000000)], [r], DateTime(2027));
    // 10,000 at 2 %: 200, give or take the rounding of twelve payments.
    expect(s.interest, closeTo(20000, 6));
    expect(s.value, 1000000 + s.interest);
    final later = run([put(jan1, 1000000)], [r], DateTime(2028));
    expect(later.interest, closeTo(40000, 12), reason: 'paid interest earns nothing');
  });

  test('compound interest earns on what was paid', () {
    final s = run([put(jan1, 1000000)], [rate(200, jan1)], DateTime(2027));
    // 10,000 × (1 + 2 % / 12)^12 = 10,201.84.
    expect(s.value, closeTo(1020184, 10));
    final yearly = run([put(jan1, 1000000)], [rate(200, jan1, payment: InterestPeriod.yearly)], DateTime(2028));
    expect(yearly.value, closeTo(1040400, 1));
  });

  test('interest shows up when worked out, and joins the value when paid', () {
    final r = rate(365, jan1, calculation: InterestPeriod.weekly, payment: InterestPeriod.monthly);
    final moves = [put(jan1, 1000000)]; // 1.00 a day
    expect(run(moves, [r], DateTime(2026, 1, 7)).interest, 0);
    final week = run(moves, [r], DateTime(2026, 1, 8));
    expect((week.interest, week.pending, week.value), (700, 700, 1000000));
    // The payment also works out the days since the last week.
    final month = run(moves, [r], DateTime(2026, 2));
    expect((month.interest, month.pending, month.value), (3100, 0, 1003100));
  });

  test('a rate counts from its first day to its last one', () {
    final r = rate(365, DateTime(2026, 1, 11), to: DateTime(2026, 1, 20), compound: false, payment: InterestPeriod.atEnd);
    expect(run([put(jan1, 1000000)], [r], DateTime(2026, 1, 20)).value, 1000000);
    expect(run([put(jan1, 1000000)], [r], DateTime(2026, 1, 21)).value, 1001000);
    expect(run([put(jan1, 1000000)], [r], DateTime(2026, 6)).value, 1001000);
  });

  test('a rate older than the first contribution keeps its payment days', () {
    final r = rate(365, DateTime(2025, 1, 15));
    final moves = [put(DateTime(2026, 1, 5), 1000000)];
    expect(run(moves, [r], DateTime(2026, 1, 14)).value, 1000000);
    expect(run(moves, [r], DateTime(2026, 1, 15)).value, 1001000);
  });

  test('one rate follows another; a disabled one counts for nothing', () {
    final a = rate(365, jan1, to: DateTime(2026, 1, 10), compound: false);
    final b = rate(730, DateTime(2026, 1, 11), to: DateTime(2026, 1, 20), compound: false);
    final moves = [put(jan1, 1000000)];
    expect(run(moves, [a, b], DateTime(2026, 2)).interest, 3000);
    expect(run(moves, [a, b.copyWith(enabled: false)], DateTime(2026, 2)).interest, 1000);
  });

  test('the calculation goes on from a noted value', () {
    final r = rate(365, jan1, payment: InterestPeriod.daily);
    final s = run([put(jan1, 1000000), worth(DateTime(2026, 1, 11), 2000000)], [r], DateTime(2026, 1, 12));
    expect(s.value, 2000200);
    expect(s.estimated, isTrue);
    expect(s.lastValuation, DateTime.utc(2026, 1, 11));
  });

  test('months without the starting day pay on their last one', () {
    final start = DateTime.utc(2026, 1, 31);
    expect(InterestPeriod.monthly.boundary(start, 1), DateTime.utc(2026, 2, 28));
    expect(InterestPeriod.monthly.boundary(start, 2), DateTime.utc(2026, 3, 31));
    expect(InterestPeriod.quarterly.boundary(start, 1), DateTime.utc(2026, 4, 30));
  });

  test('years of daily interest still draw few points, ending today', () {
    final s = run([put(DateTime(2016), 1000000)], [rate(200, DateTime(2016), payment: InterestPeriod.daily)], jan1);
    expect(s.history.length, lessThan(250));
    expect(s.history.last, (DateTime.utc(2026), s.value));
  });
}
