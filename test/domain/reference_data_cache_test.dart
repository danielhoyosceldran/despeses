import 'dart:async';
import 'dart:io';

import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

import 'package:despeses/core/providers/app_providers.dart';
import 'package:despeses/data/database.dart';
import 'package:despeses/domain/repositories/reference_data_cache.dart';
import 'package:despeses/presentation/screens/analytics/analytics_data_providers.dart';

/// One kind of configuration data: how to change it and what the cache shows.
class _Entity {
  const _Entity({
    required this.names,
    required this.create,
    required this.rename,
    required this.delete,
    this.reorder,
  });

  final Future<List<String>> Function(ReferenceDataCache cache) names;
  final Future<String> Function(ProviderContainer c, String name) create;
  final Future<void> Function(ProviderContainer c, String id, String name) rename;
  final Future<void> Function(ProviderContainer c, String id) delete;
  final Future<void> Function(ProviderContainer c, List<String> ids)? reorder;
}

final _entities = <String, _Entity>{
  'categories': _Entity(
    names: (cache) async => [for (final x in await cache.categories()) x.name],
    create: (c, name) => c.read(categoryRepositoryProvider).create(name: name),
    rename: (c, id, name) => c.read(categoryRepositoryProvider).rename(id, name),
    delete: (c, id) => c.read(categoryRepositoryProvider).delete(id),
    reorder: (c, ids) => c.read(categoryRepositoryProvider).reorder(null, ids),
  ),
  'tags': _Entity(
    names: (cache) async => [for (final x in await cache.tags()) x.name],
    create: (c, name) async => c
        .read(tagRepositoryProvider)
        .create(name: name, tagGroupId: (await c.read(tagGroupRepositoryProvider).ungrouped()).id),
    rename: (c, id, name) => c.read(tagRepositoryProvider).rename(id, name),
    delete: (c, id) => c.read(tagRepositoryProvider).delete(id),
    reorder: (c, ids) async => c
        .read(tagRepositoryProvider)
        .reorder((await c.read(tagGroupRepositoryProvider).ungrouped()).id, ids),
  ),
  'tag groups': _Entity(
    names: (cache) async => [for (final x in await cache.tagGroups()) x.name],
    create: (c, name) => c.read(tagGroupRepositoryProvider).create(name),
    rename: (c, id, name) => c.read(tagGroupRepositoryProvider).rename(id, name),
    delete: (c, id) => c.read(tagGroupRepositoryProvider).delete(id),
    reorder: (c, ids) => c.read(tagGroupRepositoryProvider).reorder(ids),
  ),
  'payment methods': _Entity(
    names: (cache) async => [for (final x in await cache.paymentMethods()) x.name],
    create: (c, name) => c.read(paymentMethodRepositoryProvider).create(name: name),
    rename: (c, id, name) => c.read(paymentMethodRepositoryProvider).rename(id, name),
    delete: (c, id) => c.read(paymentMethodRepositoryProvider).delete(id),
    reorder: (c, ids) => c.read(paymentMethodRepositoryProvider).reorder(ids),
  ),
  'events': _Entity(
    names: (cache) async => [for (final x in await cache.events()) x.name],
    create: (c, name) => c.read(eventRepositoryProvider).create(name: name),
    rename: (c, id, name) => c.read(eventRepositoryProvider).update(id, name: name),
    delete: (c, id) => c.read(eventRepositoryProvider).delete(id),
  ),
  'projects': _Entity(
    names: (cache) async => [for (final x in await cache.projects()) x.name],
    create: (c, name) => c.read(projectRepositoryProvider).create(name: name),
    rename: (c, id, name) => c.read(projectRepositoryProvider).update(id, name: name),
    delete: (c, id) => c.read(projectRepositoryProvider).delete(id),
  ),
};

/// Every SELECT run, and a way to hold back the result of the next one.
class _ReadLog extends QueryInterceptor {
  final reads = <String>[];
  Completer<void>? hold;

  @override
  Future<List<Map<String, Object?>>> runSelect(QueryExecutor executor, String statement, List<Object?> args) async {
    reads.add(statement);
    final gate = hold;
    hold = null;
    final rows = await super.runSelect(executor, statement, args);
    await gate?.future;
    return rows;
  }
}

void main() {
  late _ReadLog log;
  late AppDatabase db;
  late ProviderContainer container;

  setUp(() {
    log = _ReadLog();
    db = AppDatabase(NativeDatabase.memory().interceptWith(log));
    container = ProviderContainer(overrides: [databaseProvider.overrideWithValue(db)]);
  });

  tearDown(() async {
    container.dispose();
    await db.close();
  });

  for (final MapEntry(key: kind, value: entity) in _entities.entries) {
    test('$kind: the read right after each write shows it', () async {
      final cache = container.read(referenceDataCacheProvider);
      Future<List<String>> mine() async {
        return (await entity.names(cache)).where((n) => n.startsWith('my ')).toList();
      }

      expect(await mine(), isEmpty);

      final a = await entity.create(container, 'my a');
      expect(await mine(), ['my a']);
      final b = await entity.create(container, 'my b');
      expect(await mine(), ['my a', 'my b']);

      if (entity.reorder case final reorder?) {
        await reorder(container, [b, a]);
        expect(await mine(), ['my b', 'my a']);
      }
      await entity.rename(container, a, 'my c');
      expect(await mine(), unorderedEquals(['my b', 'my c']));
      await entity.delete(container, b);
      expect(await mine(), ['my c']);
    });
  }

  Future<List<Object>> readAll(ReferenceDataCache cache) async => [
        await cache.categories(),
        await cache.tags(),
        await cache.tagGroups(),
        await cache.paymentMethods(),
        await cache.events(),
        await cache.projects(),
      ];

  Future<void> addExpense() => container
      .read(expenseRepositoryProvider)
      .create(amountCents: 100, currency: 'EUR', type: 'expense', date: DateTime(2026, 3, 1));

  test('reads each list once, and writes to expenses do not read them again', () async {
    final cache = container.read(referenceDataCacheProvider);
    await readAll(cache);
    log.reads.clear();

    await readAll(cache);
    expect(log.reads, isEmpty);

    await addExpense();
    await pumpEventQueue();
    await readAll(cache);
    final tables = ['categories', 'tags', 'tag_groups', 'payment_methods', 'events', 'projects'];
    expect(log.reads.where((sql) => tables.any((t) => sql.contains('FROM "$t"'))), isEmpty);
  });

  test('a write to one table leaves the other lists alone', () async {
    final cache = container.read(referenceDataCacheProvider);
    await readAll(cache);
    log.reads.clear();

    await container.read(eventRepositoryProvider).create(name: 'Trip');
    await readAll(cache);
    expect(log.reads, [contains('FROM "events"')]);
  });

  test('a write that lands during a read does not leave the old list behind', () async {
    final cache = container.read(referenceDataCacheProvider);
    await container.read(eventRepositoryProvider).create(name: 'Before');
    final gate = log.hold = Completer<void>();
    final early = cache.events();
    await pumpEventQueue();
    expect(log.hold, isNull, reason: 'the read is in flight, with the old rows');

    await container.read(eventRepositoryProvider).create(name: 'During');
    gate.complete();
    await early;
    await pumpEventQueue();

    expect((await cache.events()).map((e) => e.name), ['Before', 'During']);
  });

  test('a write made inside a transaction is seen once it commits', () async {
    final cache = container.read(referenceDataCacheProvider);
    await cache.categories();
    final repo = container.read(categoryRepositoryProvider);
    final parent = await repo.create(name: 'Parent');

    final child = await repo.createSubcategory(name: 'Child', parentId: parent, othersName: 'Others');

    expect((await cache.categories()).map((c) => c.id), containsAll([parent, child.id]));
  });

  test('a failed read is not kept', () async {
    final cache = container.read(referenceDataCacheProvider);
    await db.customStatement('ALTER TABLE events RENAME TO events_away');
    await expectLater(cache.events(), throwsA(anything));

    await db.customStatement('ALTER TABLE events_away RENAME TO events');
    expect(await cache.events(), isEmpty);
  });

  test('the providers refresh by themselves, without going back to loading', () async {
    final categories = <AsyncValue<List<Category>>>[];
    final events = <AsyncValue<List<Event>>>[];
    container.listen(categoriesListProvider, (_, next) => categories.add(next));
    container.listen(eventListProvider, (_, next) => events.add(next));
    await container.read(categoriesListProvider.future);
    await container.read(eventListProvider.future);
    categories.clear();
    events.clear();

    await container.read(categoryRepositoryProvider).create(name: 'Mine');
    await container.read(eventRepositoryProvider).create(name: 'Trip');
    await pumpEventQueue();

    expect(categories.any((v) => v.isLoading), isFalse);
    expect(categories.last.requireValue.map((c) => c.name), contains('Mine'));
    expect(events.any((v) => v.isLoading), isFalse);
    expect(events.last.requireValue.map((e) => e.name), ['Trip']);

    categories.clear();
    events.clear();
    await addExpense();
    await pumpEventQueue();
    expect(categories, isEmpty);
    expect(events, isEmpty);
  });

  test('a new connection, as after a restore, starts from its own data', () async {
    final opened = <AppDatabase>[];
    final restarted = ProviderContainer(overrides: [
      databaseProvider.overrideWith((ref) {
        final db = AppDatabase(NativeDatabase.memory());
        opened.add(db);
        ref.onDispose(db.close);
        return db;
      }),
    ]);
    addTearDown(restarted.dispose);
    await restarted.read(eventRepositoryProvider).create(name: 'Old');
    expect(await restarted.read(referenceDataCacheProvider).events(), hasLength(1));

    restarted.invalidate(databaseProvider);

    expect(await restarted.read(referenceDataCacheProvider).events(), isEmpty);
    await opened.first.close();
    await restarted.read(eventRepositoryProvider).create(name: 'New');
    expect((await restarted.read(referenceDataCacheProvider).events()).single.name, 'New');
  });

  test('also through a background connection that is still opening, like the real one', () async {
    final dir = await Directory.systemTemp.createTemp('despeses_reference_cache');
    addTearDown(() => dir.delete(recursive: true));
    final real = AppDatabase(DatabaseConnection.delayed(Future(
      () => NativeDatabase.createBackgroundConnection(File(p.join(dir.path, 'despeses.sqlite'))),
    )));
    final app = ProviderContainer(overrides: [databaseProvider.overrideWithValue(real)]);
    final cache = app.read(referenceDataCacheProvider);
    final repo = app.read(eventRepositoryProvider);

    expect(await cache.events(), isEmpty);
    for (var i = 1; i <= 20; i++) {
      await repo.create(name: 'Trip $i');
      expect(await cache.events(), hasLength(i));
    }

    app.dispose();
    await real.close();
  });
}
