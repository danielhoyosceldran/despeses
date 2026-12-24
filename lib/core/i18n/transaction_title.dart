import '../../data/database.dart';
import 'translations.dart';

/// What a transaction is called on screen: its description or, as that is
/// optional, its category ([categoryLabels]: id → name) or else its type.
String transactionTitle(Expense expense, Map<String, String> categoryLabels, Translations? translations) {
  final description = expense.description?.trim() ?? '';
  if (description.isNotEmpty) return description;
  return categoryLabels[expense.categoryId] ??
      translations?.t('expenses.type_${expense.type}') ??
      expense.type;
}
