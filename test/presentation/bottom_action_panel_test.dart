import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:despeses/core/theme/app_theme.dart';
import 'package:despeses/presentation/widgets/bottom_action_panel.dart';

void main() {
  const form = Key('form');

  Widget app(Widget? content) => MaterialApp(
        theme: ThemeData(extensions: const [AppColors.light]),
        home: Scaffold(
          body: Column(
            children: [
              const Expanded(child: SizedBox.expand(key: form)),
              BottomActionPanel(isOpen: content != null, child: content),
            ],
          ),
        ),
      );

  double formHeight(WidgetTester tester) => tester.getSize(find.byKey(form)).height;

  testWidgets('replacing the keyboard never bounces the form', (tester) async {
    tester.view.physicalSize = const Size(400, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    tester.view.viewInsets = const FakeViewPadding(bottom: 300);
    await tester.pumpWidget(app(null));
    expect(formHeight(tester), 500);

    // The panel opens as the keyboard slides out over 250 ms.
    await tester.pumpWidget(app(const Text('Categories')));
    var previous = formHeight(tester);
    for (var ms = 10; ms <= 400; ms += 10) {
      tester.view.viewInsets = FakeViewPadding(bottom: (300 * (1 - ms / 250)).clamp(0, 300).toDouble());
      await tester.pump(const Duration(milliseconds: 10));
      final height = formHeight(tester);
      expect(height, lessThanOrEqualTo(previous + 0.01), reason: 'the form grew back at $ms ms');
      previous = height;
    }
    expect(previous, closeTo(460, 0.01));
    expect(tester.takeException(), isNull);
  });

  testWidgets('steps swap in place and the content stays until closed', (tester) async {
    await tester.pumpWidget(app(const Text('Categories', key: Key('a'))));
    final open = formHeight(tester);
    await tester.pumpWidget(app(const Text('Tags', key: Key('b'))));
    await tester.pump(const Duration(milliseconds: 100));
    expect(formHeight(tester), open);
    expect(find.text('Categories'), findsOneWidget, reason: 'cross-fading');
    await tester.pumpAndSettle();
    expect(find.text('Categories'), findsNothing);

    await tester.pumpWidget(app(null));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text('Tags'), findsOneWidget);
    await tester.pumpAndSettle();
    expect(find.text('Tags'), findsNothing);
    expect(formHeight(tester), open + 340);
  });
}
