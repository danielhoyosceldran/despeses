import 'dart:math';

import 'package:drift/drift.dart';
import 'package:uuid/uuid.dart';

import '../../data/database.dart';
import 'errors.dart';

const _uuid = Uuid();

class PaymentMethodRepository {
  PaymentMethodRepository(this._db);

  final AppDatabase _db;

  Future<List<PaymentMethod>> listAll() => _all().get();

  /// Live [listAll]: emits again after any write to the table.
  Stream<List<PaymentMethod>> watchAll() => _all().watch();

  SimpleSelectStatement<$PaymentMethodsTable, PaymentMethod> _all() {
    return _db.select(_db.paymentMethods)
      ..orderBy([
        (p) => OrderingTerm(expression: p.position),
        (p) => OrderingTerm(expression: p.id),
      ]);
  }

  Future<String> create({required String name, String? icon}) async {
    final id = _uuid.v4();
    final all = await listAll();
    final position = all.isEmpty ? 0 : all.map((p) => p.position).reduce(max) + 1;
    await guardUniqueName(name, () => _db.into(_db.paymentMethods).insert(
          PaymentMethodsCompanion.insert(
            id: id,
            name: name,
            icon: Value(icon),
            position: Value(position),
          ),
        ));
    return id;
  }

  Future<void> rename(String id, String newName) async {
    await guardUniqueName(newName, () => (_db.update(_db.paymentMethods)..where((p) => p.id.equals(id))).write(
      PaymentMethodsCompanion(
        name: Value(newName),
        isDefault: const Value(false),
        updatedAt: Value(DateTime.now()),
      ),
    ));
  }

  Future<void> updateIcon(String id, String? icon) async {
    await (_db.update(_db.paymentMethods)..where((p) => p.id.equals(id))).write(
      PaymentMethodsCompanion(icon: Value(icon), updatedAt: Value(DateTime.now())),
    );
  }

  /// Deletes [id] and recompacts the remaining methods to a contiguous
  /// 0..n-1 position range, so a later `create` (which appends at
  /// `max(position)+1`) can't collide with the gap left by this delete.
  ///
  /// Throws [LastPaymentMethodException] instead of deleting the only
  /// remaining method. Deleting the favorite clears it (FK ON DELETE SET NULL
  /// on `profile.favorite_payment_method_id`).
  Future<void> delete(String id) async {
    if ((await listAll()).length <= 1) throw const LastPaymentMethodException();
    await (_db.delete(_db.paymentMethods)..where((p) => p.id.equals(id))).go();
    final remaining = await listAll();
    await _db.batch((batch) {
      for (var i = 0; i < remaining.length; i++) {
        batch.update(
          _db.paymentMethods,
          PaymentMethodsCompanion(position: Value(i)),
          where: (p) => p.id.equals(remaining[i].id),
        );
      }
    });
  }

  Future<void> reorder(List<String> orderedIds) async {
    await _db.batch((batch) {
      for (var i = 0; i < orderedIds.length; i++) {
        batch.update(
          _db.paymentMethods,
          PaymentMethodsCompanion(position: Value(i)),
          where: (p) => p.id.equals(orderedIds[i]),
        );
      }
    });
  }
}
