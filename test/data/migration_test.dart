import 'dart:io';

import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sqlite3/sqlite3.dart';
import 'package:despeses/data/database.dart';
import 'package:despeses/domain/backup/backup_service.dart';

/// Guards the schema baseline (docs/database_baseline.md).
///
/// v9 is the oldest schema any install carries, so onUpgrade has no steps for
/// earlier versions. A pre-baseline file must be refused — never silently
/// migrated half-way or wiped — and the pre-migration auto-backup must still
/// be taken first.
void main() {
  late Directory tempDir;
  late BackupService service;

  String dbPath() => p.join(tempDir.path, 'despeses.sqlite');

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('despeses_migration_test');
    service = BackupService(documentsDirProvider: () async => tempDir);
  });

  tearDown(() async {
    if (await tempDir.exists()) await tempDir.delete(recursive: true);
  });

  /// Rebuilds `profile` without the v10 column (BL-024), keeping its row, so
  /// the file really has the v9 shape. SQLite can't DROP a column that holds a
  /// foreign key, hence the table rebuild.
  Future<void> stripProfileToV9(AppDatabase db) async {
    final createSql = (await db
            .customSelect("SELECT sql FROM sqlite_master WHERE type = 'table' AND name = 'profile'")
            .getSingle())
        .read<String>('sql');
    final v9Sql = createSql.replaceFirst(
        RegExp(r',\s*"favorite_payment_method_id" TEXT REFERENCES payment_methods\(id\) ON DELETE SET NULL'), '');
    expect(v9Sql, isNot(contains('favorite_payment_method_id')));
    const v9Columns = 'id, language, currency, theme, haptics_enabled, haptics_strength, created_at, updated_at';
    await db.customStatement('ALTER TABLE profile RENAME TO profile_v10');
    await db.customStatement(v9Sql);
    await db.customStatement('INSERT INTO profile ($v9Columns) SELECT $v9Columns FROM profile_v10');
    await db.customStatement('DROP TABLE profile_v10');
  }

  /// Rebuilds `expenses` without the v15 column, which holds a foreign key.
  Future<void> stripExpensesToV14(AppDatabase db) async {
    final createSql = (await db
            .customSelect("SELECT sql FROM sqlite_master WHERE type = 'table' AND name = 'expenses'")
            .getSingle())
        .read<String>('sql');
    final v14Sql =
        createSql.replaceFirst(RegExp(r',\s*"investment_id" TEXT REFERENCES investments\(id\) ON DELETE SET NULL'), '');
    expect(v14Sql, isNot(contains('investment_id')));
    final columns = AppDatabase.schemaColumnsAt(14)['expenses']!.join(', ');
    await db.customStatement('PRAGMA foreign_keys = OFF');
    await db.customStatement('CREATE TEMP TABLE old_expenses AS SELECT $columns FROM expenses');
    await db.customStatement('DROP TABLE expenses');
    await db.customStatement(v14Sql);
    await db.customStatement('INSERT INTO expenses ($columns) SELECT $columns FROM old_expenses');
    await db.customStatement('DROP TABLE old_expenses');
  }

  final expenseDate = DateTime(2026, 7, 1, 0, 30);

  /// Creates a current-schema database with one expense, then stamps it with
  /// [version] (reshaping tables added to after it) so the next open goes
  /// through onUpgrade from there.
  Future<void> writeDatabaseAt(int version) async {
    final db = AppDatabase(NativeDatabase(File(dbPath())), service);
    final leaf = (await db.select(db.categories).get()).firstWhere((c) => c.type == 'expense');
    await db.into(db.expenses).insert(ExpensesCompanion.insert(
          id: 'e1',
          amount: 1250,
          currency: 'EUR',
          type: 'expense',
          date: expenseDate,
          categoryId: Value(leaf.id),
        ));
    // Before v11 accounting dates held instants (BL-042).
    if (version < 11) {
      await db.customStatement(
          'UPDATE expenses SET date = ?', [expenseDate.millisecondsSinceEpoch ~/ 1000]);
    }
    if (version < 15) await stripExpensesToV14(db);
    if (version < 14) await db.customStatement('ALTER TABLE profile DROP COLUMN category_icons_enabled');
    if (version < 10) await stripProfileToV9(db);
    // Tables created by later versions don't exist yet.
    for (final step in AppDatabase.tablesAddedInVersion.entries) {
      if (step.key > version) {
        for (final table in step.value) {
          await db.customStatement('DROP TABLE $table');
        }
      }
    }
    await db.customStatement('PRAGMA user_version = $version');
    await db.close();
  }

  test('the baseline matches the current schema version', () {
    final db = AppDatabase(NativeDatabase.memory(), service);
    addTearDown(db.close);
    expect(AppDatabase.baselineSchemaVersion, lessThanOrEqualTo(db.schemaVersion));
  });

  test('a database at the baseline opens with its data intact', () async {
    await writeDatabaseAt(AppDatabase.baselineSchemaVersion);

    final db = AppDatabase(NativeDatabase(File(dbPath())), service);
    addTearDown(db.close);

    expect((await db.select(db.expenses).getSingle()).amount, 1250);
    expect(await db.select(db.recurrings).get(), isEmpty);
    expect(await db.select(db.savingsGoals).get(), isEmpty);
  });

  test('an upgrade first copies the old file to backups/; a normal open copies nothing', () async {
    await writeDatabaseAt(AppDatabase.baselineSchemaVersion);
    expect(await service.listBackups(), isEmpty);

    var db = AppDatabase(NativeDatabase(File(dbPath())), service);
    await db.select(db.profile).get();
    await db.close();

    final copy = (await service.listBackups()).single;
    expect(p.dirname(copy.path), p.join(tempDir.path, 'backups'));
    expect(p.basename(copy.path), matches(r'^despeses_pre_migration_\d{4}-\d\d-\d\dT[\d-]+\.sqlite$'));
    final raw = sqlite3.open(copy.path);
    addTearDown(raw.dispose);
    expect(raw.userVersion, AppDatabase.baselineSchemaVersion);
    expect(raw.select('SELECT amount FROM expenses').single['amount'], 1250);

    db = AppDatabase(NativeDatabase(File(dbPath())), service);
    await db.select(db.profile).get();
    await db.close();
    expect(await service.listBackups(), hasLength(1));
  });

  test('without an explicit service, as in the app, the copy goes to the documents folder', () async {
    TestWidgetsFlutterBinding.ensureInitialized();
    const channel = MethodChannel('plugins.flutter.io/path_provider');
    final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(
        channel, (call) async => call.method == 'getApplicationDocumentsDirectory' ? tempDir.path : null);
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    await writeDatabaseAt(AppDatabase.baselineSchemaVersion);

    final db = AppDatabase(NativeDatabase(File(dbPath())));
    await db.select(db.profile).get();
    await db.close();

    expect(p.basename((await service.listBackups()).single.path), startsWith('despeses_pre_migration_'));
  });

  test('v9 → v10 adds profile.favorite_payment_method_id (null, FK set null on delete)', () async {
    await writeDatabaseAt(9);

    final db = AppDatabase(NativeDatabase(File(dbPath())), service);
    addTearDown(db.close);

    final profile = await db.select(db.profile).getSingle();
    expect(profile.favoritePaymentMethodId, isNull);
    expect((await db.select(db.expenses).getSingle()).amount, 1250);

    final method = (await db.select(db.paymentMethods).get()).first;
    await db.update(db.profile).write(ProfileCompanion(favoritePaymentMethodId: Value(method.id)));
    expect((await db.select(db.profile).getSingle()).favoritePaymentMethodId, method.id);

    await (db.delete(db.paymentMethods)..where((m) => m.id.equals(method.id))).go();
    expect((await db.select(db.profile).getSingle()).favoritePaymentMethodId, isNull);
  });

  test('v10 → v11 rewrites accounting dates as civil date/times', () async {
    await writeDatabaseAt(10);
    // A pending occurrence and an event span, stored as instants like v10 did.
    final raw = sqlite3.open(dbPath());
    final dueDate = DateTime(2026, 3, 29); // Europe's DST switch day
    final eventEnd = DateTime(2026, 10, 25, 23, 59);
    raw.execute("INSERT INTO recurrings (id, amount, currency, type, frequency, start_date, next_date) "
        "VALUES ('r1', 500, 'EUR', 'expense', 'monthly', ?, ?)",
        [dueDate.millisecondsSinceEpoch ~/ 1000, dueDate.millisecondsSinceEpoch ~/ 1000]);
    raw.execute("INSERT INTO recurring_occurrences (id, recurring_id, due_date, amount, currency, type) "
        "VALUES ('o1', 'r1', ?, 500, 'EUR', 'expense')", [dueDate.millisecondsSinceEpoch ~/ 1000]);
    raw.execute("INSERT INTO events (id, name, starts_at, ends_at) VALUES ('ev1', 'Trip', NULL, ?)",
        [eventEnd.millisecondsSinceEpoch ~/ 1000]);
    raw.dispose();

    final db = AppDatabase(NativeDatabase(File(dbPath())), service);
    addTearDown(db.close);

    final expense = await db.select(db.expenses).getSingle();
    expect(expense.date, expenseDate);
    expect((await db.select(db.recurringOccurrences).getSingle()).dueDate, dueDate);
    final recurring = await db.select(db.recurrings).getSingle();
    expect(recurring.startDate, dueDate);
    expect(recurring.nextDate, dueDate);
    final event = await db.select(db.events).getSingle();
    expect(event.startsAt, isNull);
    expect(event.endsAt, eventEnd);

    // Stored as the wall-clock components encoded as UTC.
    final stored = await db.customSelect('SELECT date FROM expenses').getSingle();
    expect(stored.read<int>('date'), DateTime.utc(2026, 7, 1, 0, 30).millisecondsSinceEpoch ~/ 1000);
  });

  test('v14 → v15 adds investments and the destination of a saving', () async {
    await writeDatabaseAt(14);

    final db = AppDatabase(NativeDatabase(File(dbPath())), service);
    addTearDown(db.close);

    expect((await db.select(db.expenses).getSingle()).investmentId, isNull);
    await db.into(db.investments).insert(InvestmentsCompanion.insert(id: 'i', name: 'Fund', currency: 'EUR'));
    await db.into(db.investmentEntries).insert(InvestmentEntriesCompanion.insert(
        id: 'n', investmentId: 'i', kind: 'contribution', date: DateTime(2026), amount: 100));
    await db.update(db.expenses).write(const ExpensesCompanion(investmentId: Value('i')));

    await db.delete(db.investments).go();
    expect(await db.select(db.investmentEntries).get(), isEmpty);
    expect((await db.select(db.expenses).getSingle()).investmentId, isNull, reason: 'the saving stays');
  });

  test('v13 → v14 adds profile.category_icons_enabled, on', () async {
    await writeDatabaseAt(13);

    final db = AppDatabase(NativeDatabase(File(dbPath())), service);
    addTearDown(db.close);

    expect((await db.select(db.profile).getSingle()).categoryIconsEnabled, isTrue);
    expect((await db.select(db.expenses).get()).single.id, 'e1');
  });

  test('v12 → v13 creates the wishlist, empty and usable', () async {
    await writeDatabaseAt(12);

    final db = AppDatabase(NativeDatabase(File(dbPath())), service);
    addTearDown(db.close);
    expect(await db.select(db.wishes).get(), isEmpty);
    expect((await db.select(db.expenses).get()).single.id, 'e1');
    await db.into(db.wishes).insert(WishesCompanion.insert(id: 'w', title: 'Lamp', currency: 'EUR'));
    await db.into(db.wishPhotos).insert(WishPhotosCompanion.insert(wishId: 'w', bytes: Uint8List(3)));
    await db.into(db.wishLinks).insert(WishLinksCompanion.insert(wishId: 'w', position: 0, url: 'https://a.example'));
    await (db.delete(db.wishes)).go();
    expect(await db.select(db.wishPhotos).get(), isEmpty);
    expect(await db.select(db.wishLinks).get(), isEmpty);
  });

  test('v11 → v12 creates expense_refund_links; existing refunds stay unlinked (BL-071)', () async {
    await writeDatabaseAt(11);
    final raw = sqlite3.open(dbPath());
    raw.execute("INSERT INTO expenses (id, amount, currency, type, date) VALUES ('r1', 300, 'EUR', 'refund', ?)",
        [DateTime.utc(2026, 7, 2).millisecondsSinceEpoch ~/ 1000]);
    raw.dispose();

    final db = AppDatabase(NativeDatabase(File(dbPath())), service);
    addTearDown(db.close);

    expect(await db.select(db.expenses).get(), hasLength(2));
    expect(await db.select(db.expenseRefundLinks).get(), isEmpty);
    await db.into(db.expenseRefundLinks).insert(ExpenseRefundLinksCompanion.insert(refundId: 'r1', expenseId: 'e1'));
    // Deleting the expense cascades to the link, leaving the refund unlinked.
    await (db.delete(db.expenses)..where((e) => e.id.equals('e1'))).go();
    expect(await db.select(db.expenseRefundLinks).get(), isEmpty);
    expect(await db.select(db.expenses).get(), hasLength(1));
  });

  /// Columns of every app table in the file at [path], read raw. Tables the
  /// file lacks are left out.
  Map<String, Set<String>> fileColumns(String path) {
    final raw = sqlite3.open(path, mode: OpenMode.readOnly);
    try {
      return {
        for (final table in AppDatabase.schemaColumnsAt(AppDatabase.currentSchemaVersion).keys)
          if (raw.select("SELECT 1 FROM sqlite_master WHERE type = 'table' AND name = ?", [table]).isNotEmpty)
            table: {for (final row in raw.select('PRAGMA table_info("$table")')) row['name'] as String},
      };
    } finally {
      raw.dispose();
    }
  }

  test('schemaColumnsAt matches the real schema at the baseline and at the current version', () async {
    await writeDatabaseAt(AppDatabase.baselineSchemaVersion);
    expect(fileColumns(dbPath()), AppDatabase.schemaColumnsAt(AppDatabase.baselineSchemaVersion));

    final db = AppDatabase(NativeDatabase(File(dbPath())), service);
    await db.select(db.profile).get(); // runs onUpgrade
    await db.close();
    expect(fileColumns(dbPath()), AppDatabase.schemaColumnsAt(AppDatabase.currentSchemaVersion));
  });

  test('restoring a v9 backup migrates its missing columns on the next open', () async {
    await writeDatabaseAt(9);
    final backup = await File(dbPath()).copy(p.join(tempDir.path, 'old_backup.sqlite'));
    await File(dbPath()).delete();
    // A live database to replace.
    final live = AppDatabase(NativeDatabase(File(dbPath())), service);
    await live.select(live.profile).get();
    await live.close();

    await service.restoreBackup(backup);

    final db = AppDatabase(NativeDatabase(File(dbPath())), service);
    addTearDown(db.close);
    expect((await db.select(db.profile).getSingle()).favoritePaymentMethodId, isNull);
    expect((await db.select(db.expenses).getSingle()).amount, 1250);
  });

  test('restoring a backup stamped v10 but lacking a v10 column still migrates it', () async {
    await writeDatabaseAt(9);
    final raw = sqlite3.open(dbPath());
    raw.userVersion = 10; // version says v10, columns say v9
    raw.dispose();
    final backup = await File(dbPath()).copy(p.join(tempDir.path, 'mislabelled.sqlite'));
    await File(dbPath()).delete();

    await service.restoreBackup(backup);

    final db = AppDatabase(NativeDatabase(File(dbPath())), service);
    addTearDown(db.close);
    expect((await db.select(db.profile).getSingle()).favoritePaymentMethodId, isNull);
    expect((await db.select(db.expenses).getSingle()).amount, 1250);
    expect(fileColumns(dbPath()), AppDatabase.schemaColumnsAt(AppDatabase.currentSchemaVersion));
  });

  test('a pre-baseline database is refused, backed up and left untouched', () async {
    await writeDatabaseAt(AppDatabase.baselineSchemaVersion - 1);

    final db = AppDatabase(NativeDatabase(File(dbPath())), service);
    await expectLater(db.select(db.profile).get(), throwsA(isA<UnsupportedError>()));
    await db.close();

    final backups = await service.listBackups();
    expect(backups, isNotEmpty, reason: 'no pre-migration snapshot was taken');
    expect(backups.first.path, contains('pre_migration'));

    // The live file keeps its old version and data — nothing was wiped. Read it
    // raw: opening it through AppDatabase would rerun the refused migration.
    final raw = sqlite3.open(dbPath());
    addTearDown(raw.dispose);
    expect(raw.select('PRAGMA user_version').first.values.first,
        AppDatabase.baselineSchemaVersion - 1);
    expect(raw.select('SELECT amount FROM expenses').first['amount'], 1250);
  });
}
