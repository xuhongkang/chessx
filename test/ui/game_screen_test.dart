import 'package:flutter/gestures.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:chessx/objectives/objectives_controller.dart';
import 'package:material_ui/material_ui.dart';

import 'package:chessx/automation/adapters/platform_adapter.dart';
import 'package:chessx/automation/bridge/webview_bridge.dart';
import 'package:chessx/board/chess_board.dart';
import 'package:chessx/game/app_controller.dart';
import 'package:chessx/game/credential_store.dart';
import 'package:chessx/objectives/models.dart';
import 'package:chessx/openings/opening_repository.dart';
import 'package:chessx/tactics/move_insight.dart';
import 'package:chessx/ui/feedback/feedback_system.dart';
import 'package:chessx/ui/screens/game_screen.dart';
import 'package:chessx/ui/theme/app_theme.dart';

import '../support/fake_session.dart';

void main() {
  setUp(() => FeedbackSystem.instance.debugSink = (_) {});
  tearDown(() => FeedbackSystem.instance.debugSink = null);

  Future<SessionHarness> pumpGame(
    WidgetTester tester,
    Size size, {
    bool book = false,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final h = (await tester.runAsync(() => SessionHarness.start(book: book)))!;
    addTearDown(() => tester.runAsync(h.dispose));
    final controller = AppController(
      bridge: WebViewBridge(),
      credentials: CredentialStore(),
      openings: OpeningRepository(),
      objectivesStore: MemObjectivesStore(),
    )..session = h.session;

    await tester.pumpWidget(
      ProviderScope(
        overrides: [appControllerProvider.overrideWith((_) => controller)],
        child: MaterialApp(theme: AppTheme.dark(), home: const GameScreen()),
      ),
    );
    await tester.pump(const Duration(milliseconds: 300));
    return h;
  }

  for (final (name, size) in [
    ('phone', const Size(390, 844)),
    ('tablet', const Size(820, 1180)),
    ('desktop', const Size(1440, 900)),
  ]) {
    testWidgets('lays out without overflow on $name', (tester) async {
      final h = await pumpGame(tester, size);
      await tester.runAsync(() => h.play(['e4', 'e5']));
      await tester.pump(const Duration(milliseconds: 300));

      expect(tester.takeException(), isNull);
      expect(find.byType(ChessBoardView), findsOneWidget);
      expect(find.text('YOUR MOVE'), findsOneWidget);
      final board = tester.getSize(find.byType(ChessBoardView));
      expect(board.width, board.height);
      expect(board.width % 8, 0);
      await tester.pump(const Duration(seconds: 5));
    });
  }

  testWidgets('resign asks for confirmation first', (tester) async {
    final h = await pumpGame(tester, const Size(1440, 900));

    await tester.tap(find.byTooltip('Resign'));
    await tester.pump();
    expect(find.text('SURE?'), findsOneWidget);
    expect(h.adapter.resigns, 0);

    await tester.tap(find.byTooltip('Resign'));
    await tester.pump();
    expect(find.text('SURE?'), findsNothing);
    expect(h.adapter.resigns, 1);
    await tester.pump(const Duration(seconds: 4));
  });

  testWidgets('clicking away defers a call to its glowing shelf slot', (
    tester,
  ) async {
    final h = await pumpGame(tester, const Size(1440, 900));

    h.session.objectives
      ..callSet = defaultCalls
      ..unlock(QuestId.chooseStance);
    await tester.pump(const Duration(seconds: 2));
    expect(find.text('Choose your stance'), findsOneWidget);

    await tester.tapAt(
      tester.getTopLeft(find.byType(ChessBoardView)) + const Offset(40, 40),
    );
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Choose your stance'), findsNothing);
    expect(h.session.objectives.revisitQuests.single.id, QuestId.chooseStance);
    expect(find.text('1 WAITING'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('relic-chooseStance')));
    await tester.pump(const Duration(seconds: 2));
    expect(find.text('Choose your stance'), findsOneWidget);

    await tester.tap(find.text('ATTACK'));
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('Choose your stance'), findsNothing);
    expect(h.session.objectives.stance, PlayerStance.attack);
    expect(
      find.text('1/${h.session.objectives.callSet.length}'),
      findsOneWidget,
    );
    await tester.pump(const Duration(seconds: 5));
  });

  testWidgets('a call shows board clues, then the board checks it', (
    tester,
  ) async {
    final h = await pumpGame(tester, const Size(1440, 900));
    final objs = h.session.objectives;

    objs.unlock(QuestId.chooseStance);
    await tester.pump(const Duration(seconds: 2));
    expect(find.text('WHAT THE BOARD SAYS'), findsOneWidget);
    expect(find.byKey(const ValueKey('quest-clue-0')), findsOneWidget);
    expect(find.text('FITS PLAN'), findsNothing);
    await tester.tap(find.text('ATTACK'));
    await tester.pump(const Duration(seconds: 1));

    // Called "take a file" with every file shut: the board disagrees.
    objs.unlock(QuestId.rookPlan);
    await tester.pump(const Duration(seconds: 2));
    await tester.tap(find.text('TAKE A FILE'));
    await tester.pump(const Duration(seconds: 1));
    expect(objs.isChallenged(QuestId.rookPlan), isTrue);
    expect(find.text('BOARD CHANGED'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('relic-rookPlan')));
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('WHAT CHANGED'), findsOneWidget);
    expect(find.text('The pawns closed every file again.'), findsOneWidget);
    await tester.tap(find.text('KEEP'));
    await tester.pump(const Duration(seconds: 1));
    expect(objs.isChallenged(QuestId.rookPlan), isFalse);
    expect(find.text('BOARD CHANGED'), findsNothing);
    await tester.pump(const Duration(seconds: 5));
  });

  testWidgets('game over shows results; review hides them', (tester) async {
    final h = await pumpGame(tester, const Size(1440, 900));
    await tester.runAsync(
      () => h.emit(const GameOverEvent(result: 'You won by resignation')),
    );
    await tester.pump(const Duration(seconds: 1));

    expect(find.text('VICTORY'), findsOneWidget);
    expect(find.text('PLAY AGAIN'), findsOneWidget);

    await tester.tap(find.text('REVIEW BOARD'));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('VICTORY'), findsNothing);

    await tester.tap(find.byTooltip('Results'));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('VICTORY'), findsOneWidget);
    await tester.pump(const Duration(seconds: 2));
  });

  testWidgets('objectives stay in view and follow the book plan', (
    tester,
  ) async {
    final h = await pumpGame(tester, const Size(1440, 900), book: true);
    await tester.runAsync(() => h.play(['e4', 'e5']));
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.text('OBJECTIVES'), findsOneWidget);
    expect(find.text('BOOK MOVES'), findsOneWidget);

    // Hovering a book card previews the plan that move leads to.
    final first = h.session.openingCards.first.moveSan;
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: Offset.zero);
    addTearDown(mouse.removePointer);
    await mouse.moveTo(tester.getCenter(find.text(first).first));
    await tester.pump();
    expect(find.byKey(const ValueKey('plan-preview')), findsOneWidget);
    expect(find.text('IF YOU PLAY $first'), findsOneWidget);

    await mouse.moveTo(Offset.zero);
    await tester.pump();
    expect(find.byKey(const ValueKey('plan-preview')), findsNothing);

    await tester.runAsync(() => h.play(['f4', 'exf4']));
    await tester.pump(const Duration(milliseconds: 300));
    expect(h.session.objectives.plan, OpeningPlan.aggro);
    expect(find.byKey(const ValueKey('plan-card')), findsOneWidget);
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('plan-card')),
        matching: find.text('AGGRO'),
      ),
      findsOneWidget,
    );
    await tester.pump(const Duration(seconds: 5));
  });

  testWidgets('a fork gets called out and graded on the board', (tester) async {
    final h = await pumpGame(tester, const Size(1440, 900));
    await tester.runAsync(() => h.play(['Nc3', 'e5', 'Nb5', 'd6', 'Nxc7+']));
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.text('FORK!'), findsOneWidget);
    expect(find.byKey(const ValueKey('grade-coin')), findsOneWidget);
    expect(h.session.lastInsight?.grade, MoveGrade.mistake);
    await tester.pump(const Duration(seconds: 3));
  });
}
