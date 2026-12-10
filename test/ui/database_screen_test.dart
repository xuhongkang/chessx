import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:chessx/automation/bridge/webview_bridge.dart';
import 'package:chessx/game/app_controller.dart';
import 'package:chessx/game/credential_store.dart';
import 'package:chessx/objectives/models.dart';
import 'package:chessx/openings/opening_repository.dart';
import 'package:chessx/ui/feedback/feedback_system.dart';
import 'package:chessx/ui/screens/database_screen.dart';
import 'package:chessx/ui/theme/app_theme.dart';

import '../support/fake_session.dart';

void main() {
  setUp(() => FeedbackSystem.instance.debugSink = (_) {});

  Future<void> pumpDb(
    WidgetTester tester,
    Size size, {
    DbSection section = DbSection.openings,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final openings = OpeningRepository();
    await tester.runAsync(openings.initFromAssets);
    final controller = AppController(
      bridge: WebViewBridge(),
      credentials: CredentialStore(),
      openings: openings,
      objectivesStore: MemObjectivesStore(),
    )..openingsReady = true;
    await tester.pumpWidget(
      ProviderScope(
        overrides: [appControllerProvider.overrideWith((_) => controller)],
        child: MaterialApp(
          theme: AppTheme.dark(),
          home: DatabaseScreen(initial: section),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 300));
  }

  test('every objective is listed in a database group', () {
    final listed = {for (final g in objectiveGroups()) ...g.$3};
    expect(listed, containsAll(ObjectiveId.values));
    expect(objectiveGroups().any((g) => g.$1 == 'Other'), isFalse);
  });

  for (final (name, size) in [
    ('phone', const Size(390, 844)),
    ('desktop', const Size(1440, 900)),
  ]) {
    testWidgets('every section renders on $name', (tester) async {
      await pumpDb(tester, size);
      for (final s in DbSection.values) {
        await tester.tap(find.byKey(ValueKey('db-${s.name}')));
        await tester.pump(const Duration(milliseconds: 200));
        expect(tester.takeException(), isNull, reason: s.name);
      }
      await tester.pump(const Duration(seconds: 2));
    });
  }

  testWidgets('the explorer hops from position to position', (tester) async {
    await pumpDb(tester, const Size(1440, 900));
    expect(find.text('STARTING POSITION'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('db-move-e2e4')));
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.byKey(const ValueKey('db-move-e7e5')), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('db-move-e7e5')));
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.textContaining('1.e4'), findsOneWidget);
    expect(find.byKey(const ValueKey('db-move-g1f3')), findsOneWidget);

    // Jump back to the start from the move trail.
    await tester.tap(find.text('START'));
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.text('STARTING POSITION'), findsOneWidget);
    await tester.pump(const Duration(seconds: 2));
  });

  testWidgets('search jumps straight to a named line', (tester) async {
    await pumpDb(tester, const Size(1440, 900));
    await tester.enterText(find.byType(TextField), 'najdorf');
    await tester.pump(const Duration(milliseconds: 200));
    final hit = find.textContaining('Najdorf').first;
    await tester.tap(hit);
    await tester.pump(const Duration(milliseconds: 200));
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('db-position')),
        matching: find.textContaining('Najdorf'),
      ),
      findsWidgets,
    );
    await tester.pump(const Duration(seconds: 2));
  });
}
