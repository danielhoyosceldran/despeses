import 'dart:math';

import 'package:drift/drift.dart';
import 'package:uuid/uuid.dart';

import '../../data/database.dart';
import 'errors.dart';

const _uuid = Uuid();
const ungroupedKey = 'tag_group.ungrouped';

class TagGroupRepository {
  TagGroupRepository(this._db);

  final AppDatabase _db;

  Future<List<TagGroup>> listAll() => _all().get();

  /// Live [listAll]: emits again after any write to the table.
  Stream<List<TagGroup>> watchAll() => _all().watch();

  SimpleSelectStatement<$TagGroupsTable, TagGroup> _all() {
    return _db.select(_db.tagGroups)
      ..orderBy([
        (g) => OrderingTerm(expression: g.position),
        (g) => OrderingTerm(expression: g.id),
      ]);
  }

  Future<TagGroup> ungrouped() async {
    return (_db.select(_db.tagGroups)..where((g) => g.name.equals(ungroupedKey)))
        .getSingle();
  }

  Future<String> create(String name) async {
    final id = _uuid.v4();
    final all = await listAll();
    final position = all.isEmpty ? 0 : all.map((g) => g.position).reduce(max) + 1;
    await guardUniqueName(name, () => _db.into(_db.tagGroups).insert(
          TagGroupsCompanion.insert(id: id, name: name, position: Value(position)),
        ));
    return id;
  }

  Future<void> rename(String id, String newName) async {
    await guardUniqueName(newName, () => (_db.update(_db.tagGroups)..where((g) => g.id.equals(id))).write(
      TagGroupsCompanion(name: Value(newName), updatedAt: Value(DateTime.now())),
    ));
  }

  /// Deleting a group first reassigns its tags to "ungrouped", then deletes it
  /// (the group->tag FK is RESTRICT, so it would otherwise fail). Remaining
  /// groups are recompacted to a contiguous 0..n-1 position range so a later
  /// `create` (which appends at `max(position)+1`) can't collide with the gap.
  Future<void> delete(String id) async {
    final target = await ungrouped();
    if (target.id == id) {
      throw StateError('The default "ungrouped" tag group cannot be deleted.');
    }
    await (_db.update(_db.tags)..where((t) => t.tagGroupId.equals(id))).write(
      TagsCompanion(tagGroupId: Value(target.id)),
    );
    await (_db.delete(_db.tagGroups)..where((g) => g.id.equals(id))).go();
    final remaining = await listAll();
    await _db.batch((batch) {
      for (var i = 0; i < remaining.length; i++) {
        batch.update(
          _db.tagGroups,
          TagGroupsCompanion(position: Value(i)),
          where: (g) => g.id.equals(remaining[i].id),
        );
      }
    });
  }

  Future<void> reorder(List<String> orderedIds) async {
    await _db.batch((batch) {
      for (var i = 0; i < orderedIds.length; i++) {
        batch.update(
          _db.tagGroups,
          TagGroupsCompanion(position: Value(i)),
          where: (g) => g.id.equals(orderedIds[i]),
        );
      }
    });
  }
}

class TagRepository {
  TagRepository(this._db);

  final AppDatabase _db;

  Future<List<Tag>> listAll() => _all().get();

  /// Live [listAll]: emits again after any write to the table.
  Stream<List<Tag>> watchAll() => _all().watch();

  SimpleSelectStatement<$TagsTable, Tag> _all() {
    return _db.select(_db.tags)
      ..orderBy([
        (t) => OrderingTerm(expression: t.position),
        (t) => OrderingTerm(expression: t.id),
      ]);
  }

  Future<List<Tag>> listByGroup(String tagGroupId) {
    return (_db.select(_db.tags)
          ..where((t) => t.tagGroupId.equals(tagGroupId))
          ..orderBy([
            (t) => OrderingTerm(expression: t.position),
            (t) => OrderingTerm(expression: t.id),
          ]))
        .get();
  }

  Future<String> create({
    required String name,
    required String tagGroupId,
    String? color,
    String? icon,
  }) async {
    final id = _uuid.v4();
    final siblings = await listByGroup(tagGroupId);
    final position =
        siblings.isEmpty ? 0 : siblings.map((s) => s.position).reduce(max) + 1;
    await guardUniqueName(name, () => _db.into(_db.tags).insert(
          TagsCompanion.insert(
            id: id,
            tagGroupId: tagGroupId,
            name: name,
            color: Value(color),
            icon: Value(icon),
            position: Value(position),
          ),
        ));
    return id;
  }

  Future<void> rename(String id, String newName) async {
    await guardUniqueName(newName, () => (_db.update(_db.tags)..where((t) => t.id.equals(id))).write(
      TagsCompanion(
        name: Value(newName),
        isDefault: const Value(false),
        updatedAt: Value(DateTime.now()),
      ),
    ));
  }

  Future<void> updateAppearance(String id, {String? color, String? icon}) async {
    await (_db.update(_db.tags)..where((t) => t.id.equals(id))).write(
      TagsCompanion(color: Value(color), icon: Value(icon), updatedAt: Value(DateTime.now())),
    );
  }

  Future<int> budgetCount(String id) async {
    final count = _db.budgets.id.count();
    final query = _db.selectOnly(_db.budgets)
      ..addColumns([count])
      ..where(_db.budgets.tagId.equals(id));
    final row = await query.getSingle();
    return row.read(count) ?? 0;
  }

  /// Deletes [id] and recompacts the remaining tags in its group to a
  /// contiguous 0..n-1 position range, so a later `create` (which appends at
  /// `max(position)+1`) can't collide with the gap left by this delete.
  Future<void> delete(String id) async {
    final target = await (_db.select(_db.tags)..where((t) => t.id.equals(id))).getSingleOrNull();
    await (_db.delete(_db.tags)..where((t) => t.id.equals(id))).go();
    if (target == null) return;
    final siblings = await listByGroup(target.tagGroupId);
    await _db.batch((batch) {
      for (var i = 0; i < siblings.length; i++) {
        batch.update(
          _db.tags,
          TagsCompanion(position: Value(i)),
          where: (t) => t.id.equals(siblings[i].id),
        );
      }
    });
  }

  Future<void> reorder(String tagGroupId, List<String> orderedIds) async {
    await _db.batch((batch) {
      for (var i = 0; i < orderedIds.length; i++) {
        batch.update(
          _db.tags,
          TagsCompanion(position: Value(i)),
          where: (t) => t.id.equals(orderedIds[i]),
        );
      }
    });
  }
}
