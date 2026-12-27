// Performance harness: the real app, driven by itself on a real device in
// profile mode, printing one `PERF {json}` line per scenario to the log.
//
// It writes to the database, so it must never run over the real app. The
// Android build gives this entry point its own application id (`.perf`, see
// android/app/build.gradle.kts), hence its own empty database. Follow the
// procedure in docs/performance.md; do NOT use `flutter run`/`flutter drive`.
import 'dart:async' show unawaited;
import 'dart:convert';
import 'dart:io' show File;
import 'dart:ui' show FrameTiming;

import 'package:drift/drift.dart' show Value;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import 'package:despeses/core/providers/app_providers.dart';
import 'package:despeses/data/database.dart';
import 'package:despeses/dev/perf_seed.dart';
import 'package:despeses/domain/repositories/expense_repository.dart';
import 'package:despeses/main.dart' as app;
import 'package:despeses/presentation/screens/analytics/analytics_data_providers.dart';
import 'package:despeses/presentation/screens/analytics_screen.dart';
import 'package:despeses/presentation/screens/dashboard_screen.dart';
import 'package:despeses/presentation/screens/expenses_screen.dart';
import 'package:despeses/presentation/widgets/day_grouped_list.dart';
import 'package:despeses/presentation/widgets/drag_up_fab.dart';
import 'package:despeses/presentation/widgets/expense_row.dart';
import 'package:despeses/presentation/widgets/thin_progress_bar.dart';

const _eventId = 'perf-event';
const _eventRows = 300;

/// `--dart-define=PERF_ONLY=transactions` runs a single part, or several split
/// by commas (see [_Harness.run]), for quick iterations; everything by default.
const _only = String.fromEnvironment('PERF_ONLY');

bool _runs(String part) => _only.isEmpty || _only.split(',').contains(part);

Future<void> main() async {
  final launch = Stopwatch()..start();
  app.main();
  _measureStartup(launch);
  // Leaves cold starts alone: the launch is over before anything is driven.
  await Future<void>.delayed(const Duration(seconds: 5));
  try {
    if (!kSeedPerfData) throw StateError('Build with --dart-define=SEED_PERF_DATA=true');
    // On Android the process is named after the application id.
    final package = File('/proc/self/cmdline').readAsStringSync().split('\u0000').first;
    if (!package.endsWith('.perf')) throw StateError('Refusing to run over $package');
    _emit('start', {'package': package});
    await _Harness().run();
    _emit('done', {});
  } catch (error, stack) {
    _emit('error', {'error': '$error', 'stack': '$stack'.split('\n').take(6).join(' | ')});
  }
}

/// From `main()` to the first frame on screen, and to the first one that shows
/// the Dashboard's transactions, and its budgets above them. Only means
/// something once the data is seeded.
void _measureStartup(Stopwatch launch) {
  final binding = WidgetsBinding.instance;
  int? firstFrame;
  int? rows;
  int? budgets;
  void report() {
    if (firstFrame == null || rows == null || budgets == null) return;
    // Rows built while the first frame is held back are seen when it is let go.
    int shown(int built) => built > firstFrame! ? built : firstFrame!;
    _emit('startup', {'firstFrame': _ms(firstFrame!), 'data': _ms(shown(rows!)), 'budgets': _ms(shown(budgets!))});
  }

  binding.waitUntilFirstFrameRasterized.then((_) {
    firstFrame = launch.elapsedMicroseconds;
    report();
  });
  final row = find.descendant(of: find.byType(DashboardScreen), matching: find.byType(ExpenseRow));
  final budget = find.descendant(of: find.byType(DashboardScreen), matching: find.byType(ThinProgressBar));
  void check(Duration _) {
    if (rows == null && row.evaluate().isNotEmpty) rows = launch.elapsedMicroseconds;
    if (budget.evaluate().isNotEmpty) {
      budgets = launch.elapsedMicroseconds;
      report();
    } else {
      binding.addPostFrameCallback(check);
    }
  }

  binding.addPostFrameCallback(check);
}

void _emit(String scenario, Map<String, Object?> data) =>
    // ignore: avoid_print
    print('PERF ${jsonEncode({'scenario': scenario, ...data})}');

double _ms(num micros) => (micros / 10).round() / 100;

Map<String, Object?> _stats(List<int> micros) {
  final sorted = [...micros]..sort();
  int at(double p) => sorted[((sorted.length - 1) * p).round()];
  return {'n': sorted.length, 'p50': _ms(at(0.5)), 'p95': _ms(at(0.95)), 'max': _ms(sorted.last)};
}

class _Harness {
  final _tester = LiveWidgetController(WidgetsBinding.instance);
  final _screen = find.byType(ExpensesScreen);

  late final ProviderContainer _container =
      ProviderScope.containerOf(find.byType(DashboardScreen).evaluate().first, listen: false);
  late final AppDatabase _db = _container.read(databaseProvider);
  late final ExpenseRepository _repo = _container.read(expenseRepositoryProvider);

  Future<void> run() async {
    await _prepare();
    if (_runs('queries')) await _queries();
    if (_runs('dashboard')) await _dashboard();
    if (_runs('fab')) await _addSheet();
    if (_runs('transactions')) await _transactions();
    if (_runs('analytics')) await _analytics();
    if (_runs('save')) await _saves();
  }

  Future<int> _count([String where = '1']) async =>
      (await _db.customSelect('SELECT COUNT(*) AS c FROM expenses WHERE $where').getSingle()).read<int>('c');

  Future<void> _prepare() async {
    // The seed is one transaction followed by a few budgets and templates.
    while ((await _db.select(_db.recurrings).get()).length < 4) {
      await Future<void>.delayed(const Duration(milliseconds: 500));
    }
    if (await _count("event_id = '$_eventId'") == 0) {
      final now = DateTime.now();
      await _db.into(_db.events).insert(EventsCompanion.insert(
            id: _eventId,
            name: 'Perf event',
            startsAt: Value(DateTime(now.year - 1, now.month)),
            endsAt: Value(DateTime(now.year, now.month)),
          ));
      await _db.customStatement("UPDATE expenses SET event_id = '$_eventId' WHERE id IN "
          '(SELECT id FROM expenses ORDER BY date DESC, created_at DESC, id DESC LIMIT $_eventRows OFFSET 200)');
      _db.markTablesUpdated([_db.expenses, _db.events]);
    }
    await Future<void>.delayed(const Duration(seconds: 2));
    _emit('dataset', {'rows': await _count()});
  }

  /// Times [body]; the first two runs only warm up.
  Future<void> _time(String name, Future<Object?> Function() body, {int runs = 15}) async {
    final micros = <int>[];
    for (var i = -2; i < runs; i++) {
      // Drift replays a cached stream result until its table changes.
      _db.markTablesUpdated([_db.expenses]);
      await Future<void>.delayed(const Duration(milliseconds: 30));
      final watch = Stopwatch()..start();
      await body();
      if (i >= 0) micros.add(watch.elapsedMicroseconds);
    }
    _emit(name, _stats(micros));
  }

  Future<void> _queries() async {
    final now = DateTime.now();
    final month = DateTime(now.year, now.month - 1);
    await _time(
        'query.month',
        () => _repo
            .watchAll(filters: ExpenseFilters(dateFrom: month, dateTo: DateTime(month.year, month.month + 1, 0)))
            .first);
    for (final page in [1, 5, 20, 50]) {
      await _time('query.window.page$page', () => _repo.list(limit: ExpenseRepository.pageSize * page));
    }
    Expense? cursor;
    for (var i = 0; i < 49; i++) {
      cursor = (await _repo.list(after: cursor)).last;
    }
    await _time('query.keyset.page50', () => _repo.list(after: cursor));
    await _time('query.allRows', () => _repo.watchAll().first, runs: 8);

    final event = await (_db.select(_db.events)..where((e) => e.id.equals(_eventId))).getSingle();
    final args = (eventId: event.id, startsAt: event.startsAt, endsAt: event.endsAt, currency: 'EUR');
    await _time('provider.eventSection', () {
      _container.invalidate(eventSectionProvider);
      return _container.read(eventSectionProvider(args).future);
    });
    await _time('write.create',
        () => _repo.create(amountCents: 100, currency: 'EUR', type: 'expense', date: now));
    await _db.customStatement('DELETE FROM expenses WHERE amount = 100 AND description IS NULL');
    _db.markTablesUpdated([_db.expenses]);
  }

  /// Records every frame produced while [body] runs.
  Future<void> _frames(String name, Future<Map<String, Object?>?> Function() body) async {
    await Future<void>.delayed(const Duration(milliseconds: 1200));
    final timings = <FrameTiming>[];
    void collect(List<FrameTiming> batch) => timings.addAll(batch);
    WidgetsBinding.instance.addTimingsCallback(collect);
    final extra = await body();
    // Timings are reported in batches, up to a second late.
    await Future<void>.delayed(const Duration(milliseconds: 1200));
    WidgetsBinding.instance.removeTimingsCallback(collect);
    final ui = [for (final t in timings) t.buildDuration.inMicroseconds];
    final raster = [for (final t in timings) t.rasterDuration.inMicroseconds];
    int over(int micros) =>
        timings.where((t) => t.buildDuration.inMicroseconds > micros || t.rasterDuration.inMicroseconds > micros).length;
    _emit(name, {
      ...?extra,
      'ui': _stats(ui),
      'raster': _stats(raster),
      'uiTotal': _ms(ui.fold(0, (sum, micros) => sum + micros)),
      'over8ms': over(8333),
      'over16ms': over(16667),
    });
  }

  /// Renders frames until [done], returning how long it took in ms.
  Future<double> _until(bool Function() done, {String what = ''}) async {
    final watch = Stopwatch()..start();
    while (!done()) {
      if (watch.elapsed > const Duration(seconds: 10)) throw StateError('Timed out: $what');
      await _tester.pump();
    }
    return _ms(watch.elapsedMicroseconds);
  }

  Future<void> _flingAndRest(Finder target, Offset offset, double speed, {int ms = 900}) async {
    await _tester.fling(target, offset, speed);
    await Future<void>.delayed(Duration(milliseconds: ms));
  }

  Future<void> _dashboard() async {
    final list = find.descendant(of: find.byType(DashboardScreen), matching: find.byType(CustomScrollView));
    final pages = find.descendant(of: find.byType(DashboardScreen), matching: find.byType(PageView));
    await _frames('frames.dashboard.swipeMonths', () async {
      for (var i = 0; i < 6; i++) {
        await _flingAndRest(pages, const Offset(280, 0), 1800);
      }
      return null;
    });
    await _frames('frames.dashboard.scroll', () async {
      for (var i = 0; i < 4; i++) {
        await _flingAndRest(list.first, const Offset(0, -500), 4000);
        await _flingAndRest(list.first, const Offset(0, 500), 4000);
      }
      return null;
    });
  }

  /// What the interface spends on each saved transaction with the Dashboard on
  /// screen: alone, and with the other tabs already visited and kept behind it.
  Future<void> _saves() async {
    Future<void> save(String name) => _frames(name, () async {
          for (var i = 0; i < 10; i++) {
            await _repo.create(amountCents: 100, currency: 'EUR', type: 'expense', date: DateTime.now());
            await Future<void>.delayed(const Duration(milliseconds: 400));
          }
          return null;
        });
    await save('frames.save.dashboardOnly');
    for (final icon in [
      LucideIcons.receipt300,
      LucideIcons.pieChart300,
      LucideIcons.barChart2300,
      LucideIcons.layers300,
      LucideIcons.house300,
    ]) {
      await _tester.tap(find.byIcon(icon).last);
      await Future<void>.delayed(const Duration(milliseconds: 1200));
    }
    await save('frames.save.allTabsVisited');
    await _db.customStatement('DELETE FROM expenses WHERE amount = 100 AND description IS NULL');
    _db.markTablesUpdated([_db.expenses]);
  }

  /// Pulls the add button up with a steady finger, one move per frame, and lets
  /// go; the entry screen is closed out of the measure. The first pull builds it
  /// cold.
  Future<void> _addSheet() async {
    final button = find.descendant(of: find.byType(DashboardScreen), matching: find.byType(DragUpAction));
    Future<void> pull(String name, int times) => _frames(name, () async {
          for (var i = 0; i < times; i++) {
            final finger = await _tester.startGesture(_tester.getCenter(button));
            for (var j = 0; j < 60; j++) {
              await finger.moveBy(const Offset(0, -5));
              await _tester.pump();
            }
            await finger.up();
            await Future<void>.delayed(const Duration(milliseconds: 1000));
            await _tester.tap(find.descendant(of: find.byType(AppBar), matching: find.byIcon(LucideIcons.chevronDown300)));
            await Future<void>.delayed(const Duration(milliseconds: 900));
          }
          return null;
        });
    // With a favorite payment method, which the form starts with.
    final method = await (_db.select(_db.paymentMethods)..limit(1)).getSingle();
    await _db.update(_db.profile).write(ProfileCompanion(favoritePaymentMethodId: Value(method.id)));
    await pull('frames.addSheet.first', 1);
    await pull('frames.addSheet.again', 8);
  }

  ResultsSummaryHeader? get _header {
    final found = find.descendant(of: _screen, matching: find.byType(ResultsSummaryHeader, skipOffstage: false));
    final elements = found.evaluate();
    return elements.isEmpty ? null : elements.first.widget as ResultsSummaryHeader;
  }

  Future<void> _transactions() async {
    await _tester.tap(find.byIcon(LucideIcons.receipt300));
    await _until(() => _header != null, what: 'transactions tab');
    await _tester.tap(find.descendant(of: _screen, matching: find.byType(FilterChip)));
    await _until(() => _header?.expenses.length == ExpenseRepository.pageSize, what: 'whole history');

    final list = find.descendant(of: _screen, matching: find.byType(CustomScrollView));
    ScrollPosition position() =>
        _tester.state<ScrollableState>(find.descendant(of: list, matching: find.byType(Scrollable)).first).position;

    await _frames('frames.transactions.scroll', () async {
      for (var i = 0; i < 2; i++) {
        await _flingAndRest(list, const Offset(0, -500), 3000);
        await _flingAndRest(list, const Offset(0, 500), 3000);
      }
      return null;
    });

    // Offstage too: after jumping to an estimated end, the list can be out of
    // view for a frame.
    SliverChildBuilderDelegate delegateOf() => _tester
        .widget<SliverList>(find.descendant(
            of: list, matching: find.byType(SliverList, skipOffstage: false), skipOffstage: false))
        .delegate as SliverChildBuilderDelegate;
    // Rows, day headers and gaps: grows with every page, at any scroll offset
    // (the header is not built once scrolled away).
    int items() => delegateOf().childCount!;

    int loadedRows() {
      final delegate = delegateOf();
      final context = _tester.element(list);
      return [
        for (var i = 0; i < delegate.childCount!; i++)
          if (delegate.builder(context, i) is ExpenseRow) i,
      ].length;
    }

    // A steady fast scroll over 3000 rows. Each time is what the user waits:
    // from getting close to the end (when the page is asked for) to its rows
    // being listed. Jumping to the end instead would measure the layout of a
    // whole page in one frame, which no gesture does.
    const speed = 12000; // px/s
    final waits = <double>[];
    await _frames('ui.loadMore', () async {
      Stopwatch? waiting;
      var before = 0;
      while (waits.length < 29) {
        final p = position();
        if (waiting != null && items() > before) {
          waits.add(_ms(waiting.elapsedMicroseconds));
          waiting = null;
        } else if (waiting == null && p.extentAfter < 800) {
          waiting = Stopwatch()..start();
          before = items();
        } else if (waiting != null && waiting.elapsed > const Duration(seconds: 10)) {
          throw StateError('Timed out: page ${waits.length + 2}');
        }
        if (!p.isScrollingNotifier.value && p.extentAfter > 1) {
          unawaited(p.animateTo(p.maxScrollExtent,
              duration: Duration(milliseconds: 1 + p.extentAfter * 1000 ~/ speed), curve: Curves.linear));
        }
        await _tester.pump();
      }
      return {
        'rows': loadedRows(),
        'page2': waits.first,
        'page10': waits[8],
        'page20': waits[18],
        'page30': waits.last,
        'all': _stats([for (final w in waits) (w * 1000).round()]),
      };
    });

    final expected = await _count("description = 'Mercadona'");
    final field = _tester.widget<TextField>(find.descendant(of: _screen, matching: find.byType(TextField)));
    void type(String text) {
      field.controller!.text = text;
      field.onChanged!(text);
    }

    position().jumpTo(0);
    await _tester.pump();
    final searches = <double>[];
    await _frames('ui.searchWholeHistory', () async {
      for (var i = 0; i < 8; i++) {
        type('');
        // Only the unsearched list gets its totals from SQL.
        await _until(() => _header?.count != null, what: 'search cleared');
        await Future<void>.delayed(const Duration(milliseconds: 400));
        type('mercadona');
        final took = await _until(
            () => _header?.count == null && _header?.expenses.length == expected, what: 'search results');
        if (i > 0) searches.add(took); // the first one folds every row's text
      }
      searches.sort();
      return {'results': expected, 'p50': searches[3], 'max': searches.last};
    });
    type('');
  }

  Future<void> _analytics() async {
    final now = DateTime.now();
    final args = (month: DateTime(now.year, now.month), currency: 'EUR', parentId: null);
    await _frames('ui.openAnalytics', () async {
      final watch = Stopwatch()..start();
      await _tester.tap(find.byIcon(LucideIcons.barChart2300));
      await _container.read(categorySectionProvider(args).future);
      await _tester.pump();
      return {'ms': _ms(watch.elapsedMicroseconds)};
    });

    final screen = find.byType(AnalyticsScreen);
    final pages = find.descendant(of: screen, matching: find.byType(PageView));
    final list = find.descendant(of: screen, matching: find.byType(CustomScrollView));
    await _frames('frames.analytics.scroll', () async {
      for (var i = 0; i < 4; i++) {
        await _flingAndRest(list.first, const Offset(0, -400), 3000);
        await _flingAndRest(list.first, const Offset(0, 400), 3000);
      }
      return null;
    });
    await _frames('frames.analytics.swipeMonths', () async {
      for (var i = 0; i < 6; i++) {
        await _flingAndRest(pages, const Offset(280, 0), 1800);
      }
      return null;
    });

    // Across the screen and back, one move per frame.
    final button = find.descendant(of: screen, matching: find.byType(FloatingActionButton));
    final width = _tester.getSize(screen).width;
    await _frames('frames.analytics.moveButton', () async {
      for (var i = 0; i < 6; i++) {
        final from = _tester.getCenter(button);
        final step = (from.dx > width / 2 ? -1 : 1) * width * 0.65 / 40;
        final finger = await _tester.startGesture(from);
        for (var j = 0; j < 40; j++) {
          await finger.moveBy(Offset(step, 0));
          await _tester.pump();
        }
        await finger.up();
        await Future<void>.delayed(const Duration(milliseconds: 900));
        if ((_tester.getCenter(button).dx - (width - from.dx)).abs() > 1) throw StateError('The button did not change sides');
      }
      return null;
    });
  }
}
