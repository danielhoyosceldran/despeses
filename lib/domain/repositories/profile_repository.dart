import 'package:drift/drift.dart';

import '../../data/database.dart';

const supportedLanguages = ['en', 'es', 'ca', 'fr', 'it'];

class ProfileRepository {
  ProfileRepository(this._db);

  final AppDatabase _db;

  Stream<ProfileData> watch() {
    return (_db.select(_db.profile)..where((p) => p.id.equals(1))).watchSingle();
  }

  Future<ProfileData> get() {
    return (_db.select(_db.profile)..where((p) => p.id.equals(1))).getSingle();
  }

  Future<void> setLanguage(String language) async {
    assert(supportedLanguages.contains(language));
    await (_db.update(_db.profile)..where((p) => p.id.equals(1))).write(
      ProfileCompanion(language: Value(language), updatedAt: Value(DateTime.now())),
    );
  }

  Future<void> setTheme(String theme) async {
    assert(theme == 'light' || theme == 'dark' || theme == 'system');
    await (_db.update(_db.profile)..where((p) => p.id.equals(1))).write(
      ProfileCompanion(theme: Value(theme), updatedAt: Value(DateTime.now())),
    );
  }

  Future<void> setHapticsEnabled(bool enabled) async {
    await (_db.update(_db.profile)..where((p) => p.id.equals(1))).write(
      ProfileCompanion(hapticsEnabled: Value(enabled), updatedAt: Value(DateTime.now())),
    );
  }

  Future<void> setCategoryIconsEnabled(bool enabled) async {
    await (_db.update(_db.profile)..where((p) => p.id.equals(1))).write(
      ProfileCompanion(categoryIconsEnabled: Value(enabled), updatedAt: Value(DateTime.now())),
    );
  }

  /// Marks [paymentMethodId] as the favorite preselected on new transactions,
  /// or clears the favorite when null. Only one can be favorite at a time.
  Future<void> setFavoritePaymentMethod(String? paymentMethodId) async {
    await (_db.update(_db.profile)..where((p) => p.id.equals(1))).write(
      ProfileCompanion(favoritePaymentMethodId: Value(paymentMethodId), updatedAt: Value(DateTime.now())),
    );
  }
}
