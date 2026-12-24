import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:despeses/main.dart';

void main() {
  final events = <String>[];
  final probe = Provider<int>((ref) {
    ref.onDispose(() => events.add('disposed'));
    return 0;
  });
  late BuildContext inner;

  setUp(events.clear);

  Future<void> pumpApp(WidgetTester tester) => tester.pumpWidget(AppRestartScope(
        child: MaterialApp(
          home: Consumer(builder: (context, ref, _) {
            ref.watch(probe);
            inner = context;
            return const Text('app');
          }),
        ),
      ));

  testWidgets('the providers are disposed before the teardown runs', (tester) async {
    await pumpApp(tester);
    final done = AppRestartScope.restart(inner, () async => events.add('teardown'));
    await tester.pump();
    await done;
    await tester.pump();
    expect(events, ['disposed', 'teardown']);
    expect(find.text('app'), findsOneWidget);
  });

  testWidgets('a failed teardown rebuilds the app and reports the error', (tester) async {
    await pumpApp(tester);
    final done = expectLater(
      AppRestartScope.restart(inner, () async => throw StateError('boom')),
      throwsStateError,
    );
    await tester.pump();
    await done;
    await tester.pump();
    expect(find.byType(CircularProgressIndicator), findsNothing);
    expect(find.text('app'), findsOneWidget);
  });
}
