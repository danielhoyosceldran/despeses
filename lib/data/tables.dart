import 'package:drift/drift.dart';

import 'civil_date_time.dart';

// CRITICAL: adding a column to any EXISTING table below? See database.dart's
// onUpgrade (near `_devReseedOnUpgrade`) — you MUST also bump schemaVersion
// and add a matching `if (from < N) await m.addColumn(table, table.column);`
// step there in the SAME change, and the new column MUST declare
// withDefault(...)/clientDefault. Skipping this crashes every existing
// install with "no such column" on next launch after upgrade.
//
// Dates: accounting dates (when a transaction/occurrence happens, schedules,
// spans, deadlines) use `customType(civilDateTimeType)` so they don't shift
// with the device's time zone (BL-042, see civil_date_time.dart). Only
// instants (createdAt, updatedAt, lastPostedAt) use `dateTime()`.

class Profile extends Table {
  IntColumn get id => integer().withDefault(const Constant(1))();
  TextColumn get language => text().withDefault(const Constant('en'))();
  TextColumn get currency => text().withDefault(const Constant('EUR'))();
  TextColumn get theme => text().withDefault(const Constant('light'))();
  BoolColumn get hapticsEnabled => boolean().withDefault(const Constant(true))();
  /// Feedback intensity: 0 = soft, 1 = medium (default), 2 = strong.
  /// Currently unused but kept on purpose (the setting may come back) — don't
  /// drop it in a migration; see docs/database_baseline.md.
  IntColumn get hapticsStrength => integer().withDefault(const Constant(1))();
  /// Payment method preselected on every new transaction (BL-024); null when
  /// none is marked. Cleared by the database when that method is deleted.
  /// Added in schema v10.
  TextColumn get favoritePaymentMethodId => text()
      .nullable()
      .customConstraint('REFERENCES payment_methods(id) ON DELETE SET NULL')();
  /// Whether transaction rows show their category's icon. Added in schema v14.
  BoolColumn get categoryIconsEnabled => boolean().withDefault(const Constant(true))();
  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();
  DateTimeColumn get updatedAt => dateTime().withDefault(currentDateAndTime)();

  @override
  Set<Column> get primaryKey => {id};
}

class TagGroups extends Table {
  TextColumn get id => text()();
  TextColumn get name => text().withLength(max: 100)();
  IntColumn get position => integer().withDefault(const Constant(0))();
  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();
  DateTimeColumn get updatedAt => dateTime().withDefault(currentDateAndTime)();

  @override
  Set<Column> get primaryKey => {id};

  @override
  List<Set<Column>> get uniqueKeys => [
        {name},
      ];
}

class Tags extends Table {
  TextColumn get id => text()();
  TextColumn get tagGroupId => text().customConstraint(
      'NOT NULL REFERENCES tag_groups(id) ON DELETE RESTRICT')();
  TextColumn get name => text().withLength(max: 100)();
  TextColumn get color => text().nullable()();
  TextColumn get icon => text().withLength(max: 50).nullable()();
  BoolColumn get isDefault => boolean().withDefault(const Constant(false))();
  IntColumn get position => integer().withDefault(const Constant(0))();
  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();
  DateTimeColumn get updatedAt => dateTime().withDefault(currentDateAndTime)();

  @override
  Set<Column> get primaryKey => {id};

  @override
  List<Set<Column>> get uniqueKeys => [
        {name},
      ];
}

class Categories extends Table {
  TextColumn get id => text()();
  // Which transaction-type tree this category belongs to: each type has its own
  // forest (rule: categories per transaction type).
  TextColumn get type => text()
      .customConstraint(
          "NOT NULL DEFAULT 'expense' CHECK (type IN ('expense', 'income', 'refund', 'ahorro'))")
      .clientDefault(() => 'expense')();
  TextColumn get parentId => text()
      .nullable()
      .customConstraint('REFERENCES categories(id) ON DELETE CASCADE')();
  TextColumn get name => text().withLength(max: 100)();
  TextColumn get color => text().nullable()();
  TextColumn get icon => text().withLength(max: 50).nullable()();
  BoolColumn get isDefault => boolean().withDefault(const Constant(false))();
  IntColumn get position => integer().withDefault(const Constant(0))();
  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();
  DateTimeColumn get updatedAt => dateTime().withDefault(currentDateAndTime)();

  @override
  Set<Column> get primaryKey => {id};

  @override
  List<Set<Column>> get uniqueKeys => [
        {type, parentId, name},
      ];
}

class PaymentMethods extends Table {
  TextColumn get id => text()();
  TextColumn get name => text().withLength(max: 100)();
  TextColumn get icon => text().withLength(max: 50).nullable()();
  BoolColumn get isDefault => boolean().withDefault(const Constant(false))();
  IntColumn get position => integer().withDefault(const Constant(0))();
  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();
  DateTimeColumn get updatedAt => dateTime().withDefault(currentDateAndTime)();

  @override
  Set<Column> get primaryKey => {id};

  @override
  List<Set<Column>> get uniqueKeys => [
        {name},
      ];
}

class Events extends Table {
  TextColumn get id => text()();
  TextColumn get name => text().withLength(max: 150)();
  TextColumn get description => text().withLength(max: 500).nullable()();
  Column<DateTime> get startsAt => customType(civilDateTimeType).nullable()();
  Column<DateTime> get endsAt => customType(civilDateTimeType).nullable()();
  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();
  DateTimeColumn get updatedAt => dateTime().withDefault(currentDateAndTime)();

  @override
  Set<Column> get primaryKey => {id};

  @override
  List<Set<Column>> get uniqueKeys => [
        {name},
      ];
}

class Projects extends Table {
  TextColumn get id => text()();
  TextColumn get name => text().withLength(max: 150)();
  TextColumn get description => text().withLength(max: 500).nullable()();
  Column<DateTime> get startsAt => customType(civilDateTimeType).nullable()();
  Column<DateTime> get endsAt => customType(civilDateTimeType).nullable()();
  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();
  DateTimeColumn get updatedAt => dateTime().withDefault(currentDateAndTime)();

  @override
  Set<Column> get primaryKey => {id};

  @override
  List<Set<Column>> get uniqueKeys => [
        {name},
      ];
}

/// What the transaction search reads of a row, so that it can run on rows that
/// have not been turned into an `Expense`.
abstract interface class SearchableExpense {
  int get amount;
  String get type;
  String? get description;
  String? get notes;
  String? get categoryId;
}

@DataClassName.custom(name: 'Expense', implementing: [SearchableExpense])
class Expenses extends Table {
  TextColumn get id => text()();
  IntColumn get amount => integer().customConstraint('NOT NULL CHECK (amount > 0)')();
  TextColumn get currency => text().withLength(min: 3, max: 3)();
  TextColumn get type =>
      text().customConstraint("NOT NULL CHECK (type IN ('expense', 'income', 'refund', 'ahorro'))")();
  Column<DateTime> get date => customType(civilDateTimeType)();
  TextColumn get description => text().withLength(max: 300).nullable()();
  TextColumn get notes => text().withLength(max: 1000).nullable()();
  TextColumn get categoryId => text()
      .nullable()
      .customConstraint('REFERENCES categories(id) ON DELETE SET NULL')();
  TextColumn get paymentMethodId => text()
      .nullable()
      .customConstraint('REFERENCES payment_methods(id) ON DELETE SET NULL')();
  TextColumn get eventId => text()
      .nullable()
      .customConstraint('REFERENCES events(id) ON DELETE SET NULL')();
  TextColumn get projectId => text()
      .nullable()
      .customConstraint('REFERENCES projects(id) ON DELETE SET NULL')();
  // `ahorro` only: the investment this money went to (schema v15).
  TextColumn get investmentId => text()
      .nullable()
      .customConstraint('REFERENCES investments(id) ON DELETE SET NULL')();
  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();
  DateTimeColumn get updatedAt => dateTime().withDefault(currentDateAndTime)();

  @override
  Set<Column> get primaryKey => {id};
}

class ExpenseTags extends Table {
  TextColumn get expenseId =>
      text().customConstraint('NOT NULL REFERENCES expenses(id) ON DELETE CASCADE')();
  TextColumn get tagId =>
      text().customConstraint('NOT NULL REFERENCES tags(id) ON DELETE CASCADE')();

  @override
  Set<Column> get primaryKey => {expenseId, tagId};
}

/// Optional many-to-many link between a refund and the expenses it refunds
/// (schema v12, BL-071). Both ends are [Expenses] rows: [refundId] must be of
/// type 'refund' and [expenseId] of type 'expense', both dated in the same
/// calendar month (enforced by ExpenseRepository, not by SQL). Deleting either
/// row removes the link, leaving the other side unlinked. Informational only:
/// analytics and budgets ignore it.
class ExpenseRefundLinks extends Table {
  TextColumn get refundId =>
      text().customConstraint('NOT NULL REFERENCES expenses(id) ON DELETE CASCADE')();
  TextColumn get expenseId =>
      text().customConstraint('NOT NULL REFERENCES expenses(id) ON DELETE CASCADE')();

  @override
  Set<Column> get primaryKey => {refundId, expenseId};
}

/// A recurring-transaction template (feature 3.13). Holds the same payload as
/// an [Expenses] row plus a schedule. It never appears in listings/analytics
/// itself; instead the materializer turns due dates into [RecurringOccurrences]
/// that the user confirms into real [Expenses]. Amount is stored positive; sign
/// is derived from [type] like everywhere else.
class Recurrings extends Table {
  TextColumn get id => text()();
  IntColumn get amount => integer().customConstraint('NOT NULL CHECK (amount > 0)')();
  TextColumn get currency => text().withLength(min: 3, max: 3)();
  TextColumn get type =>
      text().customConstraint("NOT NULL CHECK (type IN ('expense', 'income', 'refund', 'ahorro'))")();
  TextColumn get description => text().withLength(max: 300).nullable()();
  TextColumn get notes => text().withLength(max: 1000).nullable()();
  TextColumn get categoryId => text()
      .nullable()
      .customConstraint('REFERENCES categories(id) ON DELETE SET NULL')();
  TextColumn get paymentMethodId => text()
      .nullable()
      .customConstraint('REFERENCES payment_methods(id) ON DELETE SET NULL')();
  TextColumn get eventId => text()
      .nullable()
      .customConstraint('REFERENCES events(id) ON DELETE SET NULL')();
  TextColumn get projectId => text()
      .nullable()
      .customConstraint('REFERENCES projects(id) ON DELETE SET NULL')();
  TextColumn get frequency => text()
      .customConstraint("NOT NULL CHECK (frequency IN ('monthly', 'weekly', 'yearly'))")();
  // First occurrence date; also the monthly day-of-month / yearly month+day
  // anchor used when advancing [nextDate].
  Column<DateTime> get startDate => customType(civilDateTimeType)();
  // Next date this template is due to fire. Advanced by the materializer.
  Column<DateTime> get nextDate => customType(civilDateTimeType)();
  // Optional inclusive stop date. When [nextDate] passes it, the template is
  // deactivated.
  Column<DateTime> get endDate => customType(civilDateTimeType).nullable()();
  BoolColumn get active => boolean().withDefault(const Constant(true))();
  // Bookkeeping: when the materializer last produced an occurrence.
  DateTimeColumn get lastPostedAt => dateTime().nullable()();
  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();
  DateTimeColumn get updatedAt => dateTime().withDefault(currentDateAndTime)();

  @override
  Set<Column> get primaryKey => {id};
}

class RecurringTags extends Table {
  TextColumn get recurringId =>
      text().customConstraint('NOT NULL REFERENCES recurrings(id) ON DELETE CASCADE')();
  TextColumn get tagId =>
      text().customConstraint('NOT NULL REFERENCES tags(id) ON DELETE CASCADE')();

  @override
  Set<Column> get primaryKey => {recurringId, tagId};
}

/// A materialized due occurrence awaiting the user's confirmation (the pending
/// inbox). Scalar fields are a snapshot taken when the occurrence was
/// materialized, so a later edit to the template does not silently change what
/// was due. Confirming one creates a real [Expenses] row (copying the
/// template's current tags) and deletes the occurrence; skipping just deletes
/// it. The `{recurringId, dueDate}` unique key makes materialization idempotent.
class RecurringOccurrences extends Table {
  TextColumn get id => text()();
  TextColumn get recurringId =>
      text().customConstraint('NOT NULL REFERENCES recurrings(id) ON DELETE CASCADE')();
  Column<DateTime> get dueDate => customType(civilDateTimeType)();
  IntColumn get amount => integer().customConstraint('NOT NULL CHECK (amount > 0)')();
  TextColumn get currency => text().withLength(min: 3, max: 3)();
  TextColumn get type =>
      text().customConstraint("NOT NULL CHECK (type IN ('expense', 'income', 'refund', 'ahorro'))")();
  TextColumn get description => text().withLength(max: 300).nullable()();
  TextColumn get notes => text().withLength(max: 1000).nullable()();
  TextColumn get categoryId => text().nullable()();
  TextColumn get paymentMethodId => text().nullable()();
  TextColumn get eventId => text().nullable()();
  TextColumn get projectId => text().nullable()();
  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();

  @override
  Set<Column> get primaryKey => {id};

  @override
  List<Set<Column>> get uniqueKeys => [
        {recurringId, dueDate},
      ];
}

class Budgets extends Table {
  TextColumn get id => text()();
  TextColumn get name => text().withLength(max: 150)();
  TextColumn get categoryId => text()
      .nullable()
      .customConstraint('REFERENCES categories(id) ON DELETE CASCADE')();
  TextColumn get tagId =>
      text().nullable().customConstraint('REFERENCES tags(id) ON DELETE CASCADE')();
  TextColumn get projectId => text()
      .nullable()
      .customConstraint('REFERENCES projects(id) ON DELETE CASCADE')();
  TextColumn get eventId =>
      text().nullable().customConstraint('REFERENCES events(id) ON DELETE CASCADE')();
  IntColumn get amount => integer().customConstraint('NOT NULL CHECK (amount > 0)')();
  TextColumn get currency => text().withLength(min: 3, max: 3)();
  TextColumn get budgetType => text().customConstraint(
      "NOT NULL CHECK (budget_type IN ('monthly', 'range'))")();
  // Range budgets only. `monthly` budgets recur every month and leave both null.
  TextColumn get startsMonth => text().nullable()();
  TextColumn get endsMonth => text().nullable()();
  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();
  DateTimeColumn get updatedAt => dateTime().withDefault(currentDateAndTime)();

  @override
  Set<Column> get primaryKey => {id};
}

/// A savings goal (feature 3.14). Reuses the existing `ahorro` transaction type
/// and savings category trees: progress is the running sum of every `ahorro`
/// transaction filed under [categoryId] (and its descendants), so a goal fills
/// up as the user records savings — the inverse read of a [Budgets] limit.
/// Unlike a budget it has no period window; the sum is cumulative from the
/// day the goal was created ([createdAt]), and no two goals may track
/// overlapping category trees (see SavingsGoalRepository). [targetAmount] is the meta (positive cents);
/// [deadline] is optional and only powers the "needed per month" pace hint.
class SavingsGoals extends Table {
  TextColumn get id => text()();
  TextColumn get name => text().withLength(max: 150)();
  // The savings category whose `ahorro` transactions accrue toward this goal.
  // Cascades: deleting the category removes the goal (same as budgets).
  TextColumn get categoryId => text()
      .customConstraint('NOT NULL REFERENCES categories(id) ON DELETE CASCADE')();
  IntColumn get targetAmount => integer().customConstraint('NOT NULL CHECK (target_amount > 0)')();
  TextColumn get currency => text().withLength(min: 3, max: 3)();
  Column<DateTime> get deadline => customType(civilDateTimeType).nullable()();
  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();
  DateTimeColumn get updatedAt => dateTime().withDefault(currentDateAndTime)();

  @override
  Set<Column> get primaryKey => {id};
}
/// Something the user would like to buy (schema v13). It is not a transaction:
/// it never counts as spent. While [previewed], screens show next to the real
/// figures what buying it this month would do. [boughtAt] archives it.
@DataClassName('Wish')
class Wishes extends Table {
  TextColumn get id => text()();
  TextColumn get title => text().withLength(max: 300)();
  IntColumn get price => integer().nullable().customConstraint('CHECK (price > 0)')();
  TextColumn get currency => text().withLength(min: 3, max: 3)();
  TextColumn get description => text().withLength(max: 1000).nullable()();
  // Always of the `expense` tree.
  TextColumn get categoryId => text()
      .nullable()
      .customConstraint('REFERENCES categories(id) ON DELETE SET NULL')();
  BoolColumn get previewed => boolean().withDefault(const Constant(false))();
  DateTimeColumn get boughtAt => dateTime().nullable()();
  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();
  DateTimeColumn get updatedAt => dateTime().withDefault(currentDateAndTime)();

  @override
  Set<Column> get primaryKey => {id};
}

class WishTags extends Table {
  TextColumn get wishId =>
      text().customConstraint('NOT NULL REFERENCES wishes(id) ON DELETE CASCADE')();
  TextColumn get tagId =>
      text().customConstraint('NOT NULL REFERENCES tags(id) ON DELETE CASCADE')();

  @override
  Set<Column> get primaryKey => {wishId, tagId};
}

class WishLinks extends Table {
  TextColumn get wishId =>
      text().customConstraint('NOT NULL REFERENCES wishes(id) ON DELETE CASCADE')();
  IntColumn get position => integer()();
  TextColumn get url => text()();

  @override
  Set<Column> get primaryKey => {wishId, position};
}

/// The photo of a wish, shrunk (see `shrinkPhoto`). In the database so that it
/// is seen offline and goes into the backups, which copy only this file; in a
/// table of its own so that listing wishes doesn't read it.
class WishPhotos extends Table {
  TextColumn get wishId =>
      text().customConstraint('NOT NULL REFERENCES wishes(id) ON DELETE CASCADE')();
  BlobColumn get bytes => blob()();

  @override
  Set<Column> get primaryKey => {wishId};
}

/// Something the user has money invested in (schema v15). A ledger of its own:
/// no spending, balance, budget or analytics figure reads these tables.
@DataClassName('Investment')
class Investments extends Table {
  TextColumn get id => text()();
  TextColumn get name => text().withLength(max: 150)();
  TextColumn get currency => text().withLength(min: 3, max: 3)();
  // Whether its interest rates are applied to estimate today's value.
  BoolColumn get autoInterest => boolean().withDefault(const Constant(false))();
  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();
  DateTimeColumn get updatedAt => dateTime().withDefault(currentDateAndTime)();

  @override
  Set<Column> get primaryKey => {id};
}

/// What the user notes down about an investment on a day: money put in, or what
/// it was worth (`valuation`, at the end of that day). Savings sent to it
/// ([Expenses.investmentId]) also count as money put in.
@DataClassName('InvestmentEntry')
class InvestmentEntries extends Table {
  TextColumn get id => text()();
  TextColumn get investmentId =>
      text().customConstraint('NOT NULL REFERENCES investments(id) ON DELETE CASCADE')();
  TextColumn get kind => text().customConstraint(
      "NOT NULL CHECK (kind IN ('contribution', 'valuation'))")();
  Column<DateTime> get date => customType(civilDateTimeType)();
  // Positive cents; only a valuation may be 0.
  IntColumn get amount => integer()
      .customConstraint("NOT NULL CHECK (amount > 0 OR (amount = 0 AND kind = 'valuation'))")();
  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();

  @override
  Set<Column> get primaryKey => {id};
}

/// An interest rate of an investment between two days, both included. The
/// enabled ones of an investment never overlap (see InvestmentRepository).
@DataClassName('InvestmentRate')
class InvestmentRates extends Table {
  TextColumn get id => text()();
  TextColumn get investmentId =>
      text().customConstraint('NOT NULL REFERENCES investments(id) ON DELETE CASCADE')();
  BoolColumn get enabled => boolean().withDefault(const Constant(true))();
  Column<DateTime> get startsOn => customType(civilDateTimeType)();
  // Null: still in force.
  Column<DateTime> get endsOn => customType(civilDateTimeType).nullable()();
  // Nominal yearly rate (TIN), in hundredths of a percent: 2.50 % is 250.
  IntColumn get rateBps =>
      integer().customConstraint('NOT NULL CHECK (rate_bps > 0 AND rate_bps <= 10000)')();
  // Whether paid interest earns interest too. It stays in either way.
  BoolColumn get compound => boolean().withDefault(const Constant(true))();
  TextColumn get calculation => text().customConstraint(
      "NOT NULL CHECK (calculation IN ('daily', 'weekly', 'monthly', 'quarterly', 'half_yearly', 'yearly'))")();
  // `at_end` needs an end date.
  TextColumn get payment => text().customConstraint(
      "NOT NULL CHECK (payment IN ('daily', 'weekly', 'monthly', 'quarterly', 'half_yearly', 'yearly', 'at_end'))")();
  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();

  @override
  Set<Column> get primaryKey => {id};
}
