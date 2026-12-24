import 'dart:async';

import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:despeses/data/database.dart';
import 'package:despeses/domain/repositories/category_repository.dart';

/// Every read of `categories`, and a way to hold back the result of the next one.
class _CategoryReads extends QueryInterceptor {
  int count = 0;
  Completer<void>? hold;

  @override
  Future<List<Map<String, Object?>>> runSelect(QueryExecutor executor, String statement, List<Object?> args) async {
    if (!statement.contains('FROM "categories"')) return super.runSelect(executor, statement, args);
    count++;
    final gate = hold;
    hold = null;
    final rows = await super.runSelect(executor, statement, args);
    await gate?.future;
    return rows;
  }
}

void main() {
  late _CategoryReads reads;
  late AppDatabase db;
  late CategoryRepository repo;

  setUp(() {
    reads = _CategoryReads();
    db = AppDatabase(NativeDatabase.memory().interceptWith(reads));
    repo = CategoryRepository(db);
  });

  tearDown(() async => db.close());

  Future<void> insertChild(String id, String parentId) => db.into(db.categories).insert(
        CategoriesCompanion.insert(id: id, name: id, type: const Value('expense'), parentId: Value(parentId)),
      );

  test('the read right after each write sees it', () async {
    final root = await repo.create(name: 'Root');
    expect(await repo.descendantIds(root), isEmpty);

    final child = await repo.create(name: 'Child', parentId: root);
    expect(await repo.descendantIds(root), {child});
    final grandchild = await repo.create(name: 'Grandchild', parentId: child);
    expect(await repo.descendantIds(root), {child, grandchild});
    await insertChild('direct', root);
    expect(await repo.descendantIds(root), {child, grandchild, 'direct'});

    await repo.delete(child);
    expect(await repo.descendantIds(root), {'direct'});
    await (db.delete(db.categories)..where((c) => c.id.equals('direct'))).go();
    expect(await repo.descendantIds(root), isEmpty);
  });

  test('a write that lands during a read does not leave the old tree behind', () async {
    final root = await repo.create(name: 'Root');
    final gate = reads.hold = Completer<void>();
    final early = repo.descendantMap();
    await pumpEventQueue();
    expect(reads.hold, isNull, reason: 'the read is in flight, with the old rows');

    await insertChild('during', root);
    await pumpEventQueue();
    gate.complete();
    await early;
    await pumpEventQueue();

    expect(await repo.descendantIds(root), {'during'});
  });

  test('the table is read again only after it changes', () async {
    final root = await repo.create(name: 'Root');
    await repo.descendantMap();
    reads.count = 0;

    await repo.descendantMap();
    await repo.descendantIds(root);
    await pumpEventQueue();
    await repo.descendantMap();
    expect(reads.count, 0);

    await insertChild('new', root);
    await repo.descendantMap();
    await repo.descendantMap();
    expect(reads.count, 1);
  });
}
