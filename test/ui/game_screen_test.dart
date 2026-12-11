import 'package:chess/chess.dart' as ch;
import 'package:flutter/gestures.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:chessx/automation/adapters/platform_adapter.dart';
import 'package:chessx/automation/bridge/webview_bridge.dart';
import 'package:chessx/board/chess_board.dart';
import 'package:chessx/game/app_controller.dart';
import 'package:chessx/game/credential_store.dart';
import 'package:chessx/game/game_phase.dart';
import 'package:chessx/objectives/objective_defs.dart';
import 'package:chessx/objectives/models.dart';
import 'package:chessx/openings/opening_repository.dart';
import 'package:chessx/tactics/move_insight.dart';
import 'package:chessx/ui/feedback/feedback_intent.dart';
import 'package:chessx/ui/feedback/feedback_system.dart';
import 'package:chessx/ui/screens/game_screen.dart';
import 'package:chessx/ui/widgets/opening_cards_panel.dart';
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

  const french =
      'r1bqkbnr/pp3ppp/2n1p3/2ppP3/3P4/2P2N2/PP3PPP/RNBQKB1R w KQkq - 0 6';

  void middlegame(SessionHarness h, List<Objective> objectives) {
    h.session.objectives
      ..trained = objectives
      ..states = {}
      ..refresh(
        chess: ch.Chess()..load(french),
        phase: GamePhase.middlegame,
        playerIsWhite: true,
        uciMoves: List.filled(12, 'a1a1'),
        openings: OpeningRepository(),
      );
  }

  testWidgets('a quick check is one click and steers the objective', (
    tester,
  ) async {
    final h = await pumpGame(tester, const Size(1440, 900));
    middlegame(h, const [Objective.maneuvering]);
    await tester.pump(const Duration(milliseconds: 300));

    expect(
      find.byKey(const ValueKey('quick-check-maneuvering')),
      findsOneWidget,
    );
    expect(find.textContaining('Open or closed?'), findsOneWidget);
    // Actions mode: the pending check replaces the objective cards.
    expect(find.byKey(const ValueKey('actions-mode')), findsOneWidget);
    expect(find.byKey(const ValueKey('objective-maneuvering')), findsNothing);
    expect(find.text('OBJECTIVES'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('quick-maneuvering-open')));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byKey(const ValueKey('quick-check-maneuvering')), findsNothing);
    expect(find.byKey(const ValueKey('actions-mode')), findsNothing);
    expect(find.text('Open · bishops & lines'), findsOneWidget);
    expect(find.textContaining('BOARD READS CLOSED'), findsOneWidget);
    expect(find.byKey(const ValueKey('task-fixBadBishop')), findsOneWidget);

    // Reading it again flips the branch and its tasks.
    await tester.tap(
      find.byKey(const ValueKey('objective-reread-maneuvering')),
    );
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.byKey(const ValueKey('quick-maneuvering-closed')));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Closed · knights & space'), findsOneWidget);
    expect(find.textContaining('BOARD AGREES'), findsOneWidget);
    expect(find.byKey(const ValueKey('task-occupyOutpost')), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pump(const Duration(seconds: 5));
  });

  testWidgets('later moves the check aside without blocking the board', (
    tester,
  ) async {
    final h = await pumpGame(tester, const Size(390, 844));
    middlegame(h, const [Objective.maneuvering, Objective.attacking]);
    await tester.pump(const Duration(milliseconds: 300));
    expect(h.session.objectives.dueCheck, Objective.maneuvering);
    // On phones the check sits above the tabs, whatever tab is open.
    await tester.tap(find.text('MOVES'));
    await tester.pump(const Duration(milliseconds: 300));
    expect(
      find.byKey(const ValueKey('quick-check-maneuvering')),
      findsOneWidget,
    );

    await tester.tap(
      find.byKey(const ValueKey('quick-check-later-maneuvering')),
    );
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byKey(const ValueKey('quick-check-maneuvering')), findsNothing);
    expect(h.session.objectives.dueCheck, Objective.attacking);
    expect(tester.takeException(), isNull);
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

    await tester.ensureVisible(find.text('REVIEW BOARD'));
    await tester.pump();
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
    final lead = h.session.objectives.trained.first;
    final panel = find
        .descendant(
          of: find.byType(GoalsPanel),
          matching: find.byType(Scrollable),
        )
        .first;
    final scroll = tester.state<ScrollableState>(panel).position;
    await tester.scrollUntilVisible(
      find.byKey(ValueKey('objective-${lead.name}')),
      120,
      scrollable: panel,
    );
    expect(find.byKey(ValueKey('objective-${lead.name}')), findsOneWidget);
    // The title and stage stay pinned while the cards scroll.
    scroll.jumpTo(scroll.maxScrollExtent);
    await tester.pump();
    expect(find.text('OBJECTIVES').hitTestable(), findsOneWidget);
    scroll.jumpTo(0);
    await tester.pump();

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
    // Pending checks hold the panel in actions mode; set them aside.
    for (final c in h.session.objectives.dueChecks) {
      h.session.objectives.snoozeCheck(c);
    }
    h.session.objectives.notifyListeners();
    await tester.pump(const Duration(milliseconds: 300));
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

  testWidgets('the accuracy letter sounds its rises and drops', (tester) async {
    final heard = <FeedbackIntent>[];
    FeedbackSystem.instance.debugSink = heard.add;
    final h = await pumpGame(tester, const Size(1440, 900));
    await tester.runAsync(() => h.play(['e4', 'Nf6']));
    await tester.pump(const Duration(milliseconds: 300));
    heard.clear();

    await tester.runAsync(() => h.play(['Qg4']));
    await tester.pump(const Duration(milliseconds: 300));
    expect(
      heard.where((i) => i.name.startsWith('accuracyDown')),
      hasLength(1),
      reason: 'hanging the queen drops the letter',
    );
    expect(tester.takeException(), isNull);
    await tester.pump(const Duration(seconds: 2));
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
