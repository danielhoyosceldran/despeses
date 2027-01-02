import 'dart:math' as math;

import '../../data/database.dart';

/// How often interest is worked out or paid, counted from the day its rate
/// starts.
enum InterestPeriod {
  daily('daily'),
  weekly('weekly'),
  monthly('monthly'),
  quarterly('quarterly'),
  halfYearly('half_yearly'),
  yearly('yearly'),

  /// Once, when the rate ends. Only for payments.
  atEnd('at_end');

  const InterestPeriod(this.id);

  /// As stored, and in the translation keys.
  final String id;

  static InterestPeriod of(String id) => values.firstWhere((p) => p.id == id);

  static const calculations = [daily, weekly, monthly, quarterly, halfYearly, yearly];

  /// First day of the [n]th period after the one starting on [start]. Months
  /// keep the day of [start], or their last one when they are shorter.
  DateTime? boundary(DateTime start, int n) => switch (this) {
        daily => start.add(Duration(days: n)),
        weekly => start.add(Duration(days: 7 * n)),
        monthly => _addMonths(start, n),
        quarterly => _addMonths(start, 3 * n),
        halfYearly => _addMonths(start, 6 * n),
        yearly => _addMonths(start, 12 * n),
        atEnd => null,
      };

  static DateTime _addMonths(DateTime d, int months) {
    final lastDay = DateTime.utc(d.year, d.month + months + 1, 0).day;
    return DateTime.utc(d.year, d.month + months, math.min(d.day, lastDay));
  }
}

/// [date]'s day as a UTC midnight: days are counted without clock changes.
DateTime civilDay(DateTime date) => DateTime.utc(date.year, date.month, date.day);

/// Money put in, or what the investment was worth at the end of a day.
class InvestmentMove {
  const InvestmentMove.contribution(this.date, this.cents, {required this.createdAt}) : isValuation = false;
  const InvestmentMove.valuation(this.date, this.cents, {required this.createdAt}) : isValuation = true;

  final DateTime date;
  final int cents;

  /// Settles which valuation of a same day stands: the last one written down.
  final DateTime createdAt;
  final bool isValuation;
}

/// An investment's figures on a day, in cents.
class InvestmentStatus {
  const InvestmentStatus({
    this.value = 0,
    this.contributed = 0,
    this.interest = 0,
    this.pending = 0,
    this.lastValuation,
    this.estimated = false,
    this.history = const [],
  });

  /// What it is worth: the last value noted down, plus what was put in and the
  /// interest paid since. Interest not paid yet is left out, as in a bank's
  /// balance.
  final int value;
  final int contributed;

  /// Interest worked out so far by its rates, [pending] included.
  final int interest;

  /// The part of [interest] not paid yet.
  final int pending;

  /// Day of the last value noted down.
  final DateTime? lastValuation;

  /// Whether [value] includes interest paid after [lastValuation].
  final bool estimated;

  /// [value] over time, oldest first.
  final List<(DateTime, int)> history;

  /// What it has made: paid interest and changes in value.
  int get gain => value - contributed;

  /// [gain] over what was put in, or null without contributions.
  double? get gainRatio => contributed == 0 ? null : gain / contributed;
}

/// A rate while the days go by.
class _RunningRate {
  _RunningRate(this.rate)
      : start = civilDay(rate.startsOn),
        lastDay = rate.endsOn == null ? null : civilDay(rate.endsOn!),
        daily = rate.rateBps / 10000 / 365,
        calculation = InterestPeriod.of(rate.calculation),
        payment = InterestPeriod.of(rate.payment);

  final InvestmentRate rate;
  final DateTime start;
  final DateTime? lastDay;
  final double daily;
  final InterestPeriod calculation;
  final InterestPeriod payment;

  int _calculations = 1;
  int _payments = 1;

  /// Earned since the last calculation, and worked out since the last payment.
  double earned = 0;
  double pending = 0;

  bool covers(DateTime day) => !day.isBefore(start) && (lastDay == null || !day.isAfter(lastDay!));

  bool endedBy(DateTime day) => lastDay != null && day.isAfter(lastDay!);

  /// Whether a period of [period] ends as [day] begins. Days are asked in
  /// order, and may start long after the rate did.
  bool _due(InterestPeriod period, DateTime day, int Function() count, void Function() next) {
    var due = false;
    while (true) {
      final boundary = period.boundary(start, count());
      if (boundary == null || boundary.isAfter(day)) return due;
      due = boundary == day;
      next();
    }
  }

  bool calculationDue(DateTime day) => _due(calculation, day, () => _calculations, () => _calculations++);
  bool paymentDue(DateTime day) => _due(payment, day, () => _payments, () => _payments++);
}

/// Works out an investment's figures as [today] begins.
///
/// - Each day earns `balance × TIN / 365` on that day's closing balance, so
///   money earns from the day it goes in.
/// - What is earned is worked out at the end of each calculation period, and
///   paid at the end of each payment period and when the rate ends. A payment
///   works out first whatever is left.
/// - Paid interest joins the value and stays there. Under a simple rate, the
///   interest that simple rates paid earns nothing.
/// - A valuation replaces the value at the end of its day, after that day's
///   contributions. The interest goes on from there.
///
/// Moves dated after [today] are ignored, and so are [rates] when
/// [autoInterest] is off, or each one that isn't enabled.
InvestmentStatus computeInvestment({
  required List<InvestmentMove> moves,
  required List<InvestmentRate> rates,
  required bool autoInterest,
  required DateTime today,
}) {
  final end = civilDay(today);
  final byDay = <DateTime, List<InvestmentMove>>{};
  for (final m in moves) {
    final day = civilDay(m.date);
    if (!day.isAfter(end)) byDay.putIfAbsent(day, () => []).add(m);
  }
  if (byDay.isEmpty) return const InvestmentStatus();

  var value = 0;
  // The part of the value that is interest paid by simple rates.
  var simpleInterest = 0;
  var contributed = 0;
  var paid = 0;
  var estimated = false;
  DateTime? lastValuation;
  final history = <(DateTime, int)>[];

  void addPoint(DateTime day) {
    if (history.isNotEmpty && history.last.$1 == day) history.removeLast();
    history.add((day, value));
  }

  void applyMoves(DateTime day) {
    final moves = byDay[day];
    if (moves == null) return;
    // The day before keeps its value: money going in is a step, not a slope.
    final before = day.subtract(const Duration(days: 1));
    if (history.isNotEmpty && history.last.$1.isBefore(before)) addPoint(before);
    InvestmentMove? valuation;
    for (final m in moves) {
      if (!m.isValuation) {
        value += m.cents;
        contributed += m.cents;
      } else if (valuation == null || !m.createdAt.isBefore(valuation.createdAt)) {
        valuation = m;
      }
    }
    if (valuation != null) {
      value = valuation.cents;
      simpleInterest = math.min(simpleInterest, value);
      lastValuation = day;
      estimated = false;
    }
    addPoint(day);
  }

  final running = autoInterest ? [for (final r in rates) if (r.enabled) _RunningRate(r)] : <_RunningRate>[];
  if (running.isEmpty) {
    for (final day in byDay.keys.toList()..sort()) {
      applyMoves(day);
    }
  } else {
    final firstDay = byDay.keys.reduce((a, b) => b.isBefore(a) ? b : a);
    for (var day = firstDay; !day.isAfter(end); day = day.add(const Duration(days: 1))) {
      for (final r in running) {
        // Both are always asked, to keep their counts up to date.
        final calculationDue = r.calculationDue(day);
        final paymentDue = r.paymentDue(day) || r.endedBy(day);
        if (calculationDue || paymentDue) {
          r.pending += r.earned;
          r.earned = 0;
        }
        if (!paymentDue) continue;
        final cents = r.pending.round();
        r.pending = 0;
        if (cents == 0) continue;
        value += cents;
        paid += cents;
        if (!r.rate.compound) simpleInterest += cents;
        estimated = true;
        addPoint(day);
      }
      running.removeWhere((r) => r.endedBy(day));
      applyMoves(day);
      if (day == end) break;
      for (final r in running) {
        if (r.covers(day)) r.earned += (r.rate.compound ? value : value - simpleInterest) * r.daily;
      }
    }
  }
  addPoint(end);

  final pending = running.fold(0.0, (sum, r) => sum + r.pending).round();
  return InvestmentStatus(
    value: value,
    contributed: contributed,
    interest: paid + pending,
    pending: pending,
    lastValuation: lastValuation,
    estimated: estimated,
    history: _thinned(history, keep: {
      for (final day in byDay.keys) ...[day, day.subtract(const Duration(days: 1))],
    }),
  );
}

/// Few enough points to draw: daily interest over years would leave thousands.
List<(DateTime, int)> _thinned(List<(DateTime, int)> points, {required Set<DateTime> keep}) {
  const limit = 200;
  if (points.length <= limit) return points;
  final step = (points.length / limit).ceil();
  return [
    for (final (i, p) in points.indexed)
      if (i % step == 0 || i == points.length - 1 || keep.contains(p.$1)) p,
  ];
}
