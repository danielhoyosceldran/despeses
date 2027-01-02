import 'package:drift/drift.dart';
import 'package:uuid/uuid.dart';

import '../../data/database.dart';
import '../investments/interest.dart';

const _uuid = Uuid();

/// Thrown when an enabled rate would be in force on the same days as
/// [other], also enabled.
class RateOverlapException implements Exception {
  const RateOverlapException(this.other);

  final InvestmentRate other;
}

/// An investment with what was noted down about it, the savings sent to it and
/// its rates, all newest first.
class InvestmentDetail {
  const InvestmentDetail(
    this.investment, {
    this.entries = const [],
    this.savings = const [],
    this.rates = const [],
  });

  final Investment investment;
  final List<InvestmentEntry> entries;

  /// The `ahorro` transactions whose destination it is.
  final List<Expense> savings;
  final List<InvestmentRate> rates;

  InvestmentStatus statusOn(DateTime day) => computeInvestment(
        moves: [
          for (final e in entries)
            e.kind == 'valuation'
                ? InvestmentMove.valuation(e.date, e.amount, createdAt: e.createdAt)
                : InvestmentMove.contribution(e.date, e.amount, createdAt: e.createdAt),
          for (final s in savings) InvestmentMove.contribution(s.date, s.amount, createdAt: s.createdAt),
        ],
        rates: rates,
        autoInterest: investment.autoInterest,
        today: day,
      );
}

/// What the user fills in for an interest rate.
class RateDraft {
  const RateDraft({
    required this.rateBps,
    required this.startsOn,
    required this.calculation,
    required this.payment,
    this.endsOn,
    this.compound = true,
  });

  final int rateBps;
  final DateTime startsOn;
  final DateTime? endsOn;
  final bool compound;
  final InterestPeriod calculation;
  final InterestPeriod payment;
}

/// Investments (schema v15), a ledger of its own: nothing here changes what
/// was spent, the balance, the budgets or the analytics. Savings sent to one
/// keep counting there as any other, and here as money put in.
class InvestmentRepository {
  InvestmentRepository(this._db);

  final AppDatabase _db;

  Future<List<InvestmentDetail>> listAll() async {
    final investments = await (_db.select(_db.investments)
          ..orderBy([(i) => OrderingTerm.asc(i.createdAt), (i) => OrderingTerm.asc(i.id)]))
        .get();
    if (investments.isEmpty) return const [];
    final entries = <String, List<InvestmentEntry>>{};
    for (final e in await (_db.select(_db.investmentEntries)
          ..orderBy([(e) => OrderingTerm.desc(e.date), (e) => OrderingTerm.desc(e.createdAt)]))
        .get()) {
      entries.putIfAbsent(e.investmentId, () => []).add(e);
    }
    final savings = <String, List<Expense>>{};
    for (final e in await (_db.select(_db.expenses)
          ..where((e) => e.investmentId.isNotNull())
          ..orderBy([(e) => OrderingTerm.desc(e.date), (e) => OrderingTerm.desc(e.createdAt)]))
        .get()) {
      savings.putIfAbsent(e.investmentId!, () => []).add(e);
    }
    final rates = <String, List<InvestmentRate>>{};
    for (final r in await (_db.select(_db.investmentRates)
          ..orderBy([(r) => OrderingTerm.desc(r.startsOn), (r) => OrderingTerm.desc(r.createdAt)]))
        .get()) {
      rates.putIfAbsent(r.investmentId, () => []).add(r);
    }
    return [
      for (final i in investments)
        InvestmentDetail(
          i,
          entries: entries[i.id] ?? const [],
          savings: savings[i.id] ?? const [],
          rates: rates[i.id] ?? const [],
        ),
    ];
  }

  Stream<List<InvestmentDetail>> watchAll() => _db
      // Its own text: drift shares one stream, tables included, between
      // queries with the same SQL.
      .customSelect('SELECT 1 AS investments',
          readsFrom: {_db.investments, _db.investmentEntries, _db.investmentRates, _db.expenses})
      .watch()
      .asyncMap((_) => listAll());

  /// With [contributionCents], it starts with that much put in on [date].
  Future<String> create({
    required String name,
    required String currency,
    int contributionCents = 0,
    DateTime? date,
  }) =>
      _db.transaction(() async {
        final id = _uuid.v4();
        await _db
            .into(_db.investments)
            .insert(InvestmentsCompanion.insert(id: id, name: name, currency: currency));
        if (contributionCents > 0) {
          await addEntry(id, kind: 'contribution', amountCents: contributionCents, date: date ?? DateTime.now());
        }
        return id;
      });

  Future<void> rename(String id, String name) => (_db.update(_db.investments)..where((i) => i.id.equals(id)))
      .write(InvestmentsCompanion(name: Value(name), updatedAt: Value(DateTime.now())));

  Future<void> setAutoInterest(String id, bool on) => (_db.update(_db.investments)..where((i) => i.id.equals(id)))
      .write(InvestmentsCompanion(autoInterest: Value(on), updatedAt: Value(DateTime.now())));

  /// The savings sent to it stay, without a destination.
  Future<void> delete(String id) => (_db.delete(_db.investments)..where((i) => i.id.equals(id))).go();

  Future<void> addEntry(
    String investmentId, {
    required String kind,
    required int amountCents,
    required DateTime date,
  }) =>
      _db.into(_db.investmentEntries).insert(InvestmentEntriesCompanion.insert(
            id: _uuid.v4(),
            investmentId: investmentId,
            kind: kind,
            amount: amountCents,
            date: _day(date),
          ));

  Future<void> updateEntry(String id, {required String kind, required int amountCents, required DateTime date}) =>
      (_db.update(_db.investmentEntries)..where((e) => e.id.equals(id))).write(InvestmentEntriesCompanion(
        kind: Value(kind),
        amount: Value(amountCents),
        date: Value(_day(date)),
      ));

  Future<void> deleteEntry(String id) => (_db.delete(_db.investmentEntries)..where((e) => e.id.equals(id))).go();

  /// Adds a rate and turns the automatic calculation on. A rate in force
  /// without an end date that started earlier ends the day before the new one
  /// starts, and is returned; any other overlap throws
  /// [RateOverlapException] and saves nothing.
  Future<InvestmentRate?> addRate(String investmentId, RateDraft draft) => _db.transaction(() async {
        final start = _day(draft.startsOn);
        InvestmentRate? closed;
        for (final other in await _enabledRates(investmentId)) {
          if (!_overlap(start, draft.endsOn, other)) continue;
          if (other.endsOn != null || !_day(other.startsOn).isBefore(start)) {
            throw RateOverlapException(other);
          }
          final endsOn = DateTime(start.year, start.month, start.day - 1);
          await (_db.update(_db.investmentRates)..where((r) => r.id.equals(other.id)))
              .write(InvestmentRatesCompanion(endsOn: Value(endsOn)));
          closed = other.copyWith(endsOn: Value(endsOn));
        }
        await _db.into(_db.investmentRates).insert(InvestmentRatesCompanion.insert(
              id: _uuid.v4(),
              investmentId: investmentId,
              startsOn: start,
              endsOn: Value(draft.endsOn == null ? null : _day(draft.endsOn!)),
              rateBps: draft.rateBps,
              compound: Value(draft.compound),
              calculation: draft.calculation.id,
              payment: draft.payment.id,
            ));
        await setAutoInterest(investmentId, true);
        return closed;
      });

  /// Throws [RateOverlapException], saving nothing, if [rate] is enabled and
  /// its new days are taken.
  Future<void> updateRate(InvestmentRate rate, RateDraft draft) => _db.transaction(() async {
        if (rate.enabled) await _checkFree(rate, draft.startsOn, draft.endsOn);
        await (_db.update(_db.investmentRates)..where((r) => r.id.equals(rate.id))).write(InvestmentRatesCompanion(
          startsOn: Value(_day(draft.startsOn)),
          endsOn: Value(draft.endsOn == null ? null : _day(draft.endsOn!)),
          rateBps: Value(draft.rateBps),
          compound: Value(draft.compound),
          calculation: Value(draft.calculation.id),
          payment: Value(draft.payment.id),
        ));
      });

  /// Throws [RateOverlapException] when turning on a rate whose days are
  /// taken.
  Future<void> setRateEnabled(InvestmentRate rate, bool enabled) => _db.transaction(() async {
        if (enabled) await _checkFree(rate, rate.startsOn, rate.endsOn);
        await (_db.update(_db.investmentRates)..where((r) => r.id.equals(rate.id)))
            .write(InvestmentRatesCompanion(enabled: Value(enabled)));
      });

  Future<void> deleteRate(String id) => (_db.delete(_db.investmentRates)..where((r) => r.id.equals(id))).go();

  Future<List<InvestmentRate>> _enabledRates(String investmentId) => (_db.select(_db.investmentRates)
        ..where((r) => r.investmentId.equals(investmentId) & r.enabled.equals(true)))
      .get();

  Future<void> _checkFree(InvestmentRate rate, DateTime start, DateTime? end) async {
    for (final other in await _enabledRates(rate.investmentId)) {
      if (other.id != rate.id && _overlap(start, end, other)) throw RateOverlapException(other);
    }
  }

  static bool _overlap(DateTime start, DateTime? end, InvestmentRate other) {
    final startsBeforeOtherEnds = other.endsOn == null || !_day(start).isAfter(_day(other.endsOn!));
    final endsAfterOtherStarts = end == null || !_day(end).isBefore(_day(other.startsOn));
    return startsBeforeOtherEnds && endsAfterOtherStarts;
  }

  static DateTime _day(DateTime d) => DateTime(d.year, d.month, d.day);
}
