import '../../data/tables.dart';

/// Comparison applied to a transaction's amount by an amount filter token.
enum AmountOp { eq, neq, lt, lte, gt, gte }

/// A single amount condition, e.g. `>50` → (gt, 5000 cents).
class AmountFilter {
  const AmountFilter(this.op, this.cents);

  final AmountOp op;
  final int cents;

  bool matches(int amount) => switch (op) {
    AmountOp.eq => amount == cents,
    AmountOp.neq => amount != cents,
    AmountOp.lt => amount < cents,
    AmountOp.lte => amount <= cents,
    AmountOp.gt => amount > cents,
    AmountOp.gte => amount >= cents,
  };
}

/// Parsed free-form transaction search (Transactions tab search box).
///
/// Whitespace-separated tokens, all of which must match (AND):
/// - `>50`, `<20`, `>=10`, `<=10`, `=12,5`, `!=3` → amount comparison. The
///   amount is the absolute value (no sign); `,` or `.` work as decimal mark.
/// - a bare number (`12,50`) → matches the exact amount **or** the text.
/// - anything else → case- and accent-insensitive substring of the title
///   (description, or [matches]' `fallbackTitle` without one) or notes.
class TransactionQuery {
  TransactionQuery._(this.terms, this.amountFilters, this.numericTerms);

  /// Folded text terms, matched against title + notes.
  final List<String> terms;
  final List<AmountFilter> amountFilters;

  /// Bare numbers: (folded text, cents) — match either the text or the amount.
  final List<(String, int)> numericTerms;

  bool get isEmpty => terms.isEmpty && amountFilters.isEmpty && numericTerms.isEmpty;

  static final RegExp _opToken = RegExp(r'^(>=|<=|!=|<>|=|>|<)\s*(.+)$');

  factory TransactionQuery.parse(String input) {
    final terms = <String>[];
    final filters = <AmountFilter>[];
    final numeric = <(String, int)>[];
    // Glue a detached operator to its number ("> 50" → ">50").
    final normalized = input.trim().replaceAllMapped(RegExp(r'(>=|<=|!=|<>|=|>|<)\s+'), (m) => m[1]!);
    for (final token in normalized.split(RegExp(r'\s+'))) {
      if (token.isEmpty) continue;
      final opMatch = _opToken.firstMatch(token);
      if (opMatch != null) {
        final cents = parseAmountCents(opMatch[2]!);
        if (cents != null) {
          filters.add(AmountFilter(_opFor(opMatch[1]!), cents));
          continue;
        }
      }
      final cents = parseAmountCents(token);
      if (cents != null) {
        numeric.add((foldForSearch(token), cents));
        continue;
      }
      terms.add(foldForSearch(token));
    }
    return TransactionQuery._(terms, filters, numeric);
  }

  static AmountOp _opFor(String op) => switch (op) {
    '>=' => AmountOp.gte,
    '<=' => AmountOp.lte,
    '!=' || '<>' => AmountOp.neq,
    '>' => AmountOp.gt,
    '<' => AmountOp.lt,
    _ => AmountOp.eq,
  };

  /// Folded title + notes per expense instance: a snapshot is searched again
  /// on every keystroke, so each row is folded once, not once per keystroke.
  static final Expando<String> _haystacks = Expando<String>('transactionHaystack');

  static String _haystackOf(SearchableExpense expense) =>
      _haystacks[expense] ??= foldForSearch('${expense.description ?? ''}\n${expense.notes ?? ''}');

  /// [fallbackTitle] is what the list shows as the title of an expense without
  /// a description, so that what is on screen can be found.
  bool matches(SearchableExpense expense, {String? fallbackTitle}) {
    if (isEmpty) return true;
    for (final filter in amountFilters) {
      if (!filter.matches(expense.amount)) return false;
    }
    var haystack = _haystackOf(expense);
    if (fallbackTitle != null && (expense.description?.trim() ?? '').isEmpty) {
      // Not cached with the rest: it changes with the language and categories.
      haystack = '${foldForSearch(fallbackTitle)}\n$haystack';
    }
    for (final term in terms) {
      if (!haystack.contains(term)) return false;
    }
    for (final (text, cents) in numericTerms) {
      if (expense.amount != cents && !haystack.contains(text)) return false;
    }
    return true;
  }
}

/// Parses a user-typed amount ("12", "12,5", "12.50", "1.234,56", "€30") into
/// cents, or null when it isn't a number. With both separators present the
/// last one is the decimal mark; a single separator followed by 1–2 digits is
/// decimal, otherwise it's a thousands separator.
int? parseAmountCents(String raw) {
  var s = raw.replaceAll(RegExp(r'[\s€$£¥]'), '');
  if (s.isEmpty || !RegExp(r'^[0-9.,]+$').hasMatch(s) || !RegExp(r'[0-9]').hasMatch(s)) return null;
  final lastDot = s.lastIndexOf('.');
  final lastComma = s.lastIndexOf(',');
  final decimalAt = lastDot > lastComma ? lastDot : lastComma;
  String intPart;
  var fracPart = '';
  if (decimalAt >= 0) {
    final after = s.substring(decimalAt + 1);
    final bothUsed = lastDot >= 0 && lastComma >= 0;
    if (bothUsed || (after.length <= 2 && s.indexOf(s[decimalAt]) == decimalAt)) {
      intPart = s.substring(0, decimalAt).replaceAll(RegExp(r'[.,]'), '');
      fracPart = after;
    } else {
      intPart = s.replaceAll(RegExp(r'[.,]'), '');
    }
  } else {
    intPart = s;
  }
  if (fracPart.length > 2 || fracPart.contains(RegExp(r'[.,]'))) return null;
  final whole = int.tryParse(intPart.isEmpty ? '0' : intPart);
  if (whole == null) return null;
  final frac = fracPart.isEmpty ? 0 : int.parse(fracPart.padRight(2, '0'));
  return whole * 100 + frac;
}

const Map<String, String> _accentMap = {
  'à': 'a',
  'á': 'a',
  'â': 'a',
  'ä': 'a',
  'ã': 'a',
  'è': 'e',
  'é': 'e',
  'ê': 'e',
  'ë': 'e',
  'ì': 'i',
  'í': 'i',
  'î': 'i',
  'ï': 'i',
  'ò': 'o',
  'ó': 'o',
  'ô': 'o',
  'ö': 'o',
  'õ': 'o',
  'ù': 'u',
  'ú': 'u',
  'û': 'u',
  'ü': 'u',
  'ç': 'c',
  'ñ': 'n',
};

/// [_accentMap] keyed by UTF-16 code unit (every accented letter in it is a
/// single BMP unit), so folding needs no per-character `String`.
final Map<int, int> _accentCodes = {
  for (final e in _accentMap.entries) e.key.codeUnitAt(0): e.value.codeUnitAt(0),
};

/// Lowercases and strips the common Latin accents so "cafe" finds "Café".
String foldForSearch(String input) {
  var s = input.toLowerCase();
  if (s.contains('l·l')) s = s.replaceAll('l·l', 'll');
  final buffer = StringBuffer();
  for (final unit in s.codeUnits) {
    buffer.writeCharCode(unit < 128 ? unit : (_accentCodes[unit] ?? unit));
  }
  return buffer.toString();
}
