import '../../../core/format/money.dart';
import '../../../core/i18n/translations.dart';
import '../../../domain/investments/interest.dart';
import '../../../domain/repositories/investment_repository.dart';

/// "+12.00 €", "-3.00 €", or "0.00 €" without a sign.
String formatSigned(int cents, String currency) =>
    '${cents > 0 ? '+' : cents < 0 ? '-' : ''}${formatMoney(cents.abs(), currency)}';

/// Hundredths of a percent as "2.50 %".
String formatPercent(int hundredths) => '${formatDecimal(hundredths)} %';

/// "+12.00 € (1.20 %)"; only the amount without contributions.
String formatGain(InvestmentStatus status, String currency) {
  final ratio = status.gainRatio;
  final amount = formatSigned(status.gain, currency);
  return ratio == null ? amount : '$amount (${formatPercent((ratio * 10000).round())})';
}

/// Where [InvestmentStatus.value] comes from.
String valueSource(Translations? t, InvestmentStatus status, String Function(DateTime) formatDay) {
  final noted = status.lastValuation;
  final key = switch ((noted != null, status.estimated)) {
    (true, true) => 'investments.value_estimated_since',
    (true, false) => 'investments.value_noted',
    (false, true) => 'investments.value_estimated',
    (false, false) => 'investments.value_contributed',
  };
  return (t?.t(key) ?? key).replaceAll('{{date}}', noted == null ? '' : formatDay(noted));
}

/// The figures of several investments added up.
({int value, int contributed}) investmentTotals(Iterable<InvestmentDetail> details, DateTime today) {
  var value = 0;
  var contributed = 0;
  for (final d in details) {
    final status = d.statusOn(today);
    value += status.value;
    contributed += status.contributed;
  }
  return (value: value, contributed: contributed);
}
