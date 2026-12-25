import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:despeses/core/haptics/haptics.dart';
import 'package:despeses/presentation/widgets/drag_up_fab.dart';
import 'package:despeses/presentation/widgets/unsaved_changes_guard.dart';

class _NoHaptics implements HapticsService {
  @override
  Future<void> light() async {}
  @override
  Future<void> medium() async {}
  @override
  Future<void> heavy() async {}
  @override
  Future<void> selection() async {}
  @override
  Future<void> vibrate() async {}
}

Widget _app({ValueChanged<Object?>? onResult}) => ProviderScope(
      overrides: [hapticsProvider.overrideWithValue(_NoHaptics())],
      child: MaterialApp(
        home: Scaffold(
          floatingActionButton: DragUpFab(
            onResult: onResult,
            pageBuilder: (context, close) => Scaffold(
              key: const Key('page'),
              body: Center(
                child: ElevatedButton(
                  onPressed: () => close(true),
                  child: const Text('SAVE'),
                ),
              ),
            ),
            child: const Icon(Icons.add),
          ),
        ),
      ),
    );

void main() {
  testWidgets('drag keeps gesture alive: FAB follows and sheet rises then opens',
      (tester) async {
    Object? result;
    await tester.pumpWidget(_app(onResult: (r) => result = r));

    final start = tester.getCenter(find.byType(FloatingActionButton));
    final iconY0 = tester.getCenter(find.byType(Icon)).dy;

    final g = await tester.startGesture(start);
    // Slow drag well past the 72px threshold, WITHOUT releasing.
    for (var i = 0; i < 10; i++) {
      await g.moveBy(const Offset(0, -60));
      await tester.pump(const Duration(milliseconds: 16));
    }

    // Gesture stayed alive → FAB icon followed the finger up.
    final iconY1 = tester.getCenter(find.byType(Icon)).dy;
    expect(iconY1, lessThan(iconY0 - 100), reason: 'FAB should follow finger');

    // Sheet is present and slid up from the bottom (past threshold).
    final page = find.byKey(const Key('page'));
    expect(page, findsOneWidget, reason: 'sheet should be shown while dragging');
    final screenH = tester.getSize(find.byType(MaterialApp)).height;
    expect(tester.getTopLeft(page).dy, lessThan(screenH - 100),
        reason: 'sheet should track finger, not sit at the bottom');

    // Release past threshold → completes open.
    await g.up();
    await tester.pumpAndSettle();
    expect(tester.getTopLeft(page).dy, moveToZero(), reason: 'fully open');

    // Close via the page callback → removed + result reported.
    await tester.tap(find.text('SAVE'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('page')), findsNothing);
    expect(result, isTrue);
  });

  testWidgets('discard dialog opened from the sheet shows on top and closes it',
      (tester) async {
    Object? result = 'unset';
    await tester.pumpWidget(ProviderScope(
      overrides: [hapticsProvider.overrideWithValue(_NoHaptics())],
      child: MaterialApp(
        home: Scaffold(
          floatingActionButton: DragUpFab(
            onResult: (r) => result = r,
            pageBuilder: (context, close) => Scaffold(
              key: const Key('page'),
              body: Center(
                child: Builder(
                  builder: (context) => ElevatedButton(
                    onPressed: () async {
                      if (await confirmDiscardChanges(context, null)) close(null);
                    },
                    child: const Text('CLOSE'),
                  ),
                ),
              ),
            ),
            child: const Icon(Icons.add),
          ),
        ),
      ),
    ));

    await tester.tap(find.byType(FloatingActionButton));
    await tester.pumpAndSettle();
    await tester.tap(find.text('CLOSE'));
    await tester.pumpAndSettle();

    // The dialog must be above the sheet, not hidden behind it.
    expect(find.text('Discard').hitTestable(), findsOneWidget);
    await tester.tap(find.text('Discard'));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('page')), findsNothing);
    expect(result, isNull);
  });

  testWidgets('release below threshold cancels (no result)', (tester) async {
    Object? result = 'unset';
    await tester.pumpWidget(_app(onResult: (r) => result = r));

    final start = tester.getCenter(find.byType(FloatingActionButton));
    final g = await tester.startGesture(start);
    // Tiny drag, below 72px threshold.
    await g.moveBy(const Offset(0, -40));
    await tester.pump(const Duration(milliseconds: 16));
    await g.up();
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('page')), findsNothing, reason: 'cancelled');
    expect(result, isNot(true), reason: 'cancel must not signal a save');
  });

  testWidgets('a drag moves the button and the sheet without rebuilding anything', (tester) async {
    var pageBuilds = 0;
    var buttonBuilds = 0;
    await tester.pumpWidget(ProviderScope(
      overrides: [hapticsProvider.overrideWithValue(_NoHaptics())],
      child: MaterialApp(
        home: Scaffold(
          floatingActionButton: DragUpAction(
            pageBuilder: (context, close) => Builder(builder: (_) {
              pageBuilds++;
              return const Scaffold(key: Key('page'));
            }),
            builder: (context, onTap) => Builder(builder: (_) {
              buttonBuilds++;
              return const SizedBox(key: Key('button'), width: 56, height: 56, child: ColoredBox(color: Colors.green));
            }),
          ),
        ),
      ),
    ));
    final button = find.byKey(const Key('button'));
    final page = find.byKey(const Key('page'), skipOffstage: false);
    final screenH = tester.getSize(find.byType(MaterialApp)).height;

    final g = await tester.startGesture(tester.getCenter(button));
    await tester.pump();
    expect(page, findsOneWidget, reason: 'built on touch down, before the finger moves');
    expect(tester.getTopLeft(page).dy, moreOrLessEquals(screenH));
    await g.moveBy(const Offset(0, -30));
    await tester.pump();

    pageBuilds = buttonBuilds = 0;
    final y0 = tester.getCenter(button).dy;
    for (var i = 0; i < 10; i++) {
      await g.moveBy(const Offset(0, -20));
      await tester.pump(const Duration(milliseconds: 16));
    }
    expect(tester.getCenter(button).dy, moreOrLessEquals(y0 - 200, epsilon: 0.5));
    expect(pageBuilds, 0);
    expect(buttonBuilds, 0);
    await g.up();
    await tester.pumpAndSettle();
  });

  testWidgets('opened work waits for the sheet to settle', (tester) async {
    var opened = 0;
    await tester.pumpWidget(ProviderScope(
      overrides: [hapticsProvider.overrideWithValue(_NoHaptics())],
      child: MaterialApp(
        home: Scaffold(
          floatingActionButton: DragUpFab(
            pageBuilder: (context, close) => _OnOpened(() => opened++),
            child: const Icon(Icons.add),
          ),
        ),
      ),
    ));
    final g = await tester.startGesture(tester.getCenter(find.byType(FloatingActionButton)));
    for (var i = 0; i < 10; i++) {
      await g.moveBy(const Offset(0, -30));
      await tester.pump(const Duration(milliseconds: 16));
    }
    expect(opened, 0, reason: 'the keyboard must not come up under the finger');
    await g.up();
    await tester.pumpAndSettle();
    expect(opened, 1);
  });

  testWidgets('a quick downward fling cancels even past the threshold', (tester) async {
    await tester.pumpWidget(_app());
    final g = await tester.startGesture(tester.getCenter(find.byType(FloatingActionButton)));
    var t = Duration.zero;
    Future<void> move(double dy) async {
      t += const Duration(milliseconds: 16);
      await g.moveBy(Offset(0, dy), timeStamp: t);
      await tester.pump(const Duration(milliseconds: 16));
    }

    for (var i = 0; i < 10; i++) {
      await move(-40);
    }
    for (var i = 0; i < 6; i++) {
      await move(25);
    }
    await g.up(timeStamp: t);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('page')), findsNothing);
  });

  testWidgets('a sheet on its way back can be caught again', (tester) async {
    await tester.pumpWidget(_app());
    final home = tester.getCenter(find.byType(FloatingActionButton));
    final g = await tester.startGesture(home);
    await g.moveBy(const Offset(0, -30));
    await g.moveBy(const Offset(0, -40));
    await tester.pump(const Duration(milliseconds: 100));
    await g.up();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    final page = find.byKey(const Key('page'));
    expect(page, findsOneWidget);

    // The button's place takes the touch, wherever the button itself is.
    final g2 = await tester.startGesture(home);
    for (var i = 0; i < 6; i++) {
      await g2.moveBy(const Offset(0, -40));
      await tester.pump(const Duration(milliseconds: 100));
    }
    await g2.up();
    await tester.pumpAndSettle();
    expect(tester.getTopLeft(page).dy, moveToZero());
  });

  testWidgets('touching without tapping or dragging leaves nothing behind', (tester) async {
    Object? result = 'unset';
    await tester.pumpWidget(_app(onResult: (r) => result = r));
    final g = await tester.startGesture(tester.getCenter(find.byType(FloatingActionButton)));
    await tester.pump();
    await g.cancel();
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('page'), skipOffstage: false), findsNothing);
    expect(result, 'unset');
  });
}

class _OnOpened extends StatefulWidget {
  const _OnOpened(this.action);
  final VoidCallback action;

  @override
  State<_OnOpened> createState() => _OnOpenedState();
}

class _OnOpenedState extends State<_OnOpened> {
  @override
  void initState() {
    super.initState();
    SheetOpening.whenOpened(context, widget.action);
  }

  @override
  Widget build(BuildContext context) => const Scaffold();
}

Matcher moveToZero() => lessThan(1.0);
