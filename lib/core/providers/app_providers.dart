import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/database.dart';
import '../../domain/backup/auto_backup_service.dart';
import '../../domain/backup/backup_folder.dart';
import '../../domain/backup/backup_service.dart';
import '../../domain/repositories/analytics/analytics_category.dart';
import '../../domain/repositories/analytics/analytics_events.dart';
import '../../domain/repositories/analytics/analytics_history.dart';
import '../../domain/repositories/analytics/analytics_tags.dart';
import '../../domain/repositories/budget_repository.dart';
import '../../domain/repositories/category_repository.dart';
import '../../domain/repositories/event_project_repository.dart';
import '../../domain/repositories/expense_repository.dart';
import '../../domain/repositories/investment_repository.dart';
import '../../domain/repositories/payment_method_repository.dart';
import '../../domain/repositories/profile_repository.dart';
import '../../domain/repositories/recurring_repository.dart';
import '../../domain/repositories/reference_data_cache.dart';
import '../../domain/repositories/savings_goal_repository.dart';
import '../../domain/repositories/tag_repository.dart';
import '../../domain/links/link_reader.dart';
import '../../domain/repositories/wish_repository.dart';
import '../i18n/display_name.dart';
import '../format/date.dart';
import '../i18n/translations.dart';
import 'keep_alive.dart';

final databaseProvider = Provider<AppDatabase>((ref) {
  final db = AppDatabase();
  ref.onDispose(db.close);
  return db;
});

final categoryRepositoryProvider = Provider<CategoryRepository>(
  (ref) => CategoryRepository(ref.watch(databaseProvider)),
);

final tagRepositoryProvider = Provider<TagRepository>(
  (ref) => TagRepository(ref.watch(databaseProvider)),
);

final tagGroupRepositoryProvider = Provider<TagGroupRepository>(
  (ref) => TagGroupRepository(ref.watch(databaseProvider)),
);

final paymentMethodRepositoryProvider = Provider<PaymentMethodRepository>(
  (ref) => PaymentMethodRepository(ref.watch(databaseProvider)),
);

final eventRepositoryProvider = Provider<EventRepository>(
  (ref) => EventRepository(ref.watch(databaseProvider)),
);

final projectRepositoryProvider = Provider<ProjectRepository>(
  (ref) => ProjectRepository(ref.watch(databaseProvider)),
);

final expenseRepositoryProvider = Provider<ExpenseRepository>(
  (ref) => ExpenseRepository(ref.watch(databaseProvider)),
);

final budgetRepositoryProvider = Provider<BudgetRepository>(
  (ref) => BudgetRepository(ref.watch(databaseProvider), ref.watch(categoryRepositoryProvider)),
);

final profileRepositoryProvider = Provider<ProfileRepository>(
  (ref) => ProfileRepository(ref.watch(databaseProvider)),
);

final recurringRepositoryProvider = Provider<RecurringRepository>(
  (ref) => RecurringRepository(ref.watch(databaseProvider)),
);

final savingsGoalRepositoryProvider = Provider<SavingsGoalRepository>(
  (ref) => SavingsGoalRepository(
    ref.watch(databaseProvider),
    ref.watch(categoryRepositoryProvider),
  ),
);

final wishRepositoryProvider = Provider<WishRepository>(
  (ref) => WishRepository(ref.watch(databaseProvider)),
);

final investmentRepositoryProvider = Provider<InvestmentRepository>(
  (ref) => InvestmentRepository(ref.watch(databaseProvider)),
);

/// Every investment with its entries, savings and rates, oldest first.
final investmentsProvider = StreamProvider.autoDispose<List<InvestmentDetail>>(
  (ref) => ref.watch(investmentRepositoryProvider).watchAll(),
);

/// Every wish, the bought ones included, newest first.
final wishesProvider = StreamProvider<List<WishEntry>>(
  (ref) => ref.watch(wishRepositoryProvider).watchAll(),
);

/// The only thing in the app that goes online (see [LinkReader]).
final linkReaderProvider = Provider<LinkReader>((ref) => LinkReader());

final wishPhotoProvider = StreamProvider.autoDispose.family<Uint8List?, String>(
  (ref, wishId) => ref.watch(wishRepositoryProvider).watchPhoto(wishId),
);

/// The wishes whose purchase is being previewed, or [WishPreview.none].
final wishPreviewProvider = Provider<WishPreview>((ref) {
  final wishes = ref.watch(wishesProvider).valueOrNull ?? const [];
  if (!wishes.any((w) => w.isPreviewed)) return WishPreview.none;
  return WishPreview.of(
    wishes,
    categories: ref.watch(categoriesListProvider).valueOrNull ?? const [],
    currency: ref.watch(profileStreamProvider).valueOrNull?.currency ?? 'EUR',
  );
});

/// Live count of pending recurring occurrences — drives the Dashboard banner
/// and the Recurring screen badge, and refreshes as they're confirmed/skipped.
final pendingRecurringCountProvider = StreamProvider<int>(
  (ref) => ref.watch(recurringRepositoryProvider).watchPendingCount(),
);

/// Live list of pending recurring occurrences (the inbox on the Recurring
/// screen), ordered by due date.
final pendingRecurringProvider = StreamProvider<List<RecurringOccurrence>>(
  (ref) => ref.watch(recurringRepositoryProvider).watchPending(),
);

final backupServiceProvider = Provider<BackupService>((ref) => BackupService());

final autoBackupServiceProvider = Provider<AutoBackupService>((ref) {
  final db = ref.watch(databaseProvider);
  final service = AutoBackupService(
    folder: const AndroidBackupFolder(),
    backups: ref.watch(backupServiceProvider),
    // Consistent even while the app keeps writing, and WAL-free.
    snapshot: (path) => db.customStatement('VACUUM INTO ?', [path]),
  );
  ref.onDispose(service.dispose);
  return service;
});

/// Index of the currently selected bottom-nav branch — the shell's
/// IndexedStack keeps every branch's State alive across tab switches, so
/// screens that need to refresh on becoming visible again (e.g. Analytics
/// after an expense was added on another tab) watch this instead of relying
/// on initState.
final currentTabIndexProvider = StateProvider<int>((ref) => 0);

// Analytics v2 engine (section-scoped calculators). Each is a thin Provider over
// the DB (+ CategoryRepository where the tree is needed), mirroring the other
// repository providers.
final categoryAnalyticsProvider = Provider<CategoryAnalytics>(
  (ref) => CategoryAnalytics(ref.watch(databaseProvider), ref.watch(categoryRepositoryProvider)),
);
final tagAnalyticsProvider = Provider<TagAnalytics>(
  (ref) => TagAnalytics(ref.watch(databaseProvider)),
);
final eventAnalyticsProvider = Provider<EventAnalytics>(
  (ref) => EventAnalytics(ref.watch(databaseProvider)),
);
final historyAnalyticsProvider = Provider<HistoryAnalytics>(
  (ref) => HistoryAnalytics(ref.watch(databaseProvider)),
);

const budgetProgressKeepAlive = Duration(seconds: 30);

/// Every budget plus its spent figure for a month, live (BL-063): computed in
/// one batched pass and recomputed whenever budgets, transactions, tags or
/// categories change. Shared by the dashboard, the Budgets screen and
/// Analytics. Key it by the first day of the month (`DateTime(year, month)`).
final budgetProgressProvider =
    StreamProvider.autoDispose.family<BudgetMonthProgress, DateTime>((ref, month) {
  // A kept-alive stream provider stays subscribed to the database, so every
  // write recomputes it even when nobody watches. Keep it only briefly: enough
  // for tab switches and back-and-forth month swipes, not for every month
  // visited in the last ten minutes.
  keepAliveFor(ref, budgetProgressKeepAlive);
  return ref.watch(budgetRepositoryProvider).watchMonthProgress(month);
});

/// Every savings goal with its progress, live. Keyed by today's date: savings
/// scheduled ahead start counting on their day, and the pace depends on it.
final goalProgressProvider =
    StreamProvider.autoDispose.family<List<(SavingsGoal, GoalProgress)>, DateTime>((ref, today) {
  return ref.watch(savingsGoalRepositoryProvider).watchProgress();
});

/// A budget and the transactions it tracks in a month, live.
final budgetMovementsProvider =
    StreamProvider.autoDispose.family<BudgetMovements?, ({String id, DateTime month})>(
  (ref, a) => ref.watch(budgetRepositoryProvider).watchMovements(a.id, a.month),
);

/// A goal and the savings it tracks, live.
final goalMovementsProvider = StreamProvider.autoDispose.family<(SavingsGoal, List<Expense>)?, String>(
  (ref, id) => ref.watch(savingsGoalRepositoryProvider).watchMovements(id),
);

final referenceDataCacheProvider = Provider<ReferenceDataCache>((ref) {
  final cache = ReferenceDataCache(
    categories: ref.watch(categoryRepositoryProvider),
    tags: ref.watch(tagRepositoryProvider),
    tagGroups: ref.watch(tagGroupRepositoryProvider),
    paymentMethods: ref.watch(paymentMethodRepositoryProvider),
    events: ref.watch(eventRepositoryProvider),
    projects: ref.watch(projectRepositoryProvider),
  );
  ref.onDispose(cache.dispose);
  return cache;
});

/// Live category list. Widgets should watch this instead of calling
/// `referenceDataCacheProvider.categories()` inline in `build`, which recreates
/// the future (and re-triggers `FutureBuilder`'s waiting state) on every
/// rebuild.
final categoriesListProvider = StreamProvider<List<Category>>(
  (ref) => ref.watch(categoryRepositoryProvider).watchAll(),
);

/// Category id → translated display name, rebuilt only when the category list
/// or the language changes. List rows look labels up here in O(1) instead of
/// scanning the category list and translating per row on every build (BL-060).
final tagLabelsProvider = StreamProvider<Map<String, String>>((ref) async* {
  final translations = await ref.watch(translationsProvider.future);
  yield* ref.watch(tagRepositoryProvider).watchAll().map((tags) => {
        for (final t in tags) t.id: displayNameFor(translations, name: t.name, isDefault: t.isDefault),
      });
});

final categoryLabelsProvider = Provider<Map<String, String>>((ref) {
  final categories = ref.watch(categoriesListProvider).valueOrNull;
  final translations = ref.watch(translationsProvider).valueOrNull;
  if (categories == null || translations == null) return const {};
  return {
    for (final c in categories) c.id: displayNameFor(translations, name: c.name, isDefault: c.isDefault),
  };
});

/// Live profile row (language/currency/theme) — the single source of truth
/// for app-wide settings, replacing Zustand's profile store.
final profileStreamProvider = StreamProvider<ProfileData>((ref) {
  return ref.watch(profileRepositoryProvider).watch();
});

/// Reloaded whenever the profile's language changes. Also loads that
/// language's date symbols, so once it resolves dates can be formatted in its
/// locale (see `ensureDateLocale`).
final translationsProvider = FutureProvider<Translations>((ref) async {
  final profile = await ref.watch(profileStreamProvider.future);
  final (translations, _) = await (Translations.load(profile.language), ensureDateLocale(profile.language)).wait;
  return translations;
});
