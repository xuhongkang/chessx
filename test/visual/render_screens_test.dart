@Tags(['visual'])
library;

import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:chessx/automation/adapters/mock_dom_adapter.dart';
import 'package:chessx/automation/adapters/platform_adapter.dart';
import 'package:chessx/automation/bridge/webview_bridge.dart';
import 'package:chessx/coach/coach_cast.dart';
import 'package:chessx/game/app_controller.dart';
import 'package:chessx/game/credential_store.dart';
import 'package:chessx/game/game_session.dart';
import 'package:chessx/history/famous_games.dart';
import 'package:chessx/history/game_history.dart';
import 'package:chessx/history/game_record.dart';
import 'package:chessx/keywords/keyword_definition.dart';
import 'package:chessx/ui/arcade/px_button.dart';
import 'package:chessx/tactics/move_insight.dart';
import 'package:chessx/objectives/models.dart';
import 'package:chessx/openings/opening_repository.dart';
import 'package:chessx/practice/practice_opponents.dart';
import 'package:chessx/practice/practice_progress.dart';
import 'package:chessx/ui/feedback/feedback_system.dart';
import 'package:chessx/ui/screens/database_screen.dart';
import 'package:chessx/ui/screens/game_screen.dart';
import 'package:chessx/ui/screens/home_screen.dart';
import 'package:chessx/ui/screens/lobby_screen.dart';
import 'package:chessx/ui/screens/playback_screen.dart';
import 'package:chessx/ui/theme/app_theme.dart';
import 'package:chessx/ui/theme/app_type.dart';

import '../support/fake_session.dart';

/// Renders screens with the bundled pixel fonts into build/screens/*.png.
/// Run: flutter test --tags visual test/visual
Future<void> _loadFonts() async {
  for (final (family, path) in [
    (AppType.displayFamily, 'assets/fonts/PressStart2P-Regular.ttf'),
    (AppType.bodyFamily, 'assets/fonts/Jersey10-Regular.ttf'),
  ]) {
    final bytes = File(path).readAsBytesSync();
    final loader = FontLoader(family)
      ..addFont(Future.value(ByteData.sublistView(bytes)));
    await loader.load();
  }
}

Future<void> _capture(WidgetTester tester, String name) async {
  final boundary = tester.renderObject<RenderRepaintBoundary>(
    find.byKey(const ValueKey('shot')),
  );
  await tester.runAsync(() async {
    final image = await boundary.toImage();
    final png = await image.toByteData(format: ui.ImageByteFormat.png);
    final out = File('build/screens/$name.png')..createSync(recursive: true);
    out.writeAsBytesSync(png!.buffer.asUint8List());
  });
}

void main() {
  setUpAll(_loadFonts);
  setUp(() => FeedbackSystem.instance.debugSink = (_) {});

  Future<void> pump(
    WidgetTester tester,
    Widget screen,
    Size size, {
    GameSession? session,
    ChessPlatform? platform,
    OpeningRepository? openings,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final controller =
        AppController(
            bridge: WebViewBridge(),
            credentials: CredentialStore(),
            openings: openings ?? OpeningRepository(),
            objectivesStore: MemObjectivesStore(),
          )
          ..session = session
          ..platform = platform
          ..openingsReady = openings != null;
    await tester.pumpWidget(
      RepaintBoundary(
        key: const ValueKey('shot'),
        child: ProviderScope(
          overrides: [appControllerProvider.overrideWith((_) => controller)],
          child: MaterialApp(
            debugShowCheckedModeBanner: false,
            theme: AppTheme.dark(),
            home: screen,
          ),
        ),
      ),
    );
    await tester.runAsync(() async {
      final context = tester.element(find.byType(Scaffold).first);
      for (final c in CoachId.values) {
        await precacheImage(
          AssetImage('assets/coaches/${c.sprite}.png'),
          context,
        );
      }
      for (final o in PracticeOpponent.values) {
        await precacheImage(AssetImage(o.asset), context);
      }
    });
    for (var i = 0; i < 20; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
  }

  for (final (name, size) in [
    ('desktop', const Size(1440, 900)),
    ('phone', const Size(390, 844)),
  ]) {
    testWidgets('home $name', (tester) async {
      await pump(tester, const HomeScreen(), size);
      await _capture(tester, 'home_$name');
    });

    testWidgets('lobby $name', (tester) async {
      final adapter = MockDomAdapter();
      addTearDown(() => tester.runAsync(adapter.dispose));
      final session = GameSession(
        adapter: adapter,
        openings: OpeningRepository(),
        objectivesStore: MemObjectivesStore(),
      )..enterLobbyLocally('You');
      session.selectTimeControl(adapter.timeControls().first);
      PracticeProgress.instance.reset([
        PracticeOpponent.tommy,
        PracticeOpponent.kai,
        PracticeOpponent.aisha,
      ]);
      addTearDown(PracticeProgress.instance.reset);
      session.selectPracticeOpponent(PracticeOpponent.bea);
      await pump(
        tester,
        const LobbyScreen(),
        size,
        session: session,
        platform: ChessPlatform.practice,
      );
      await _capture(tester, 'lobby_$name');
      await tester.ensureVisible(
        find.byKey(const ValueKey('opponent-profile')),
      );
      await tester.pump(const Duration(milliseconds: 100));
      await _capture(tester, 'lobby_opponents_$name');
      await tester.ensureVisible(find.byKey(const ValueKey('tier-rook')));
      await tester.pump(const Duration(milliseconds: 100));
      await _capture(tester, 'lobby_tiers_$name');
    });

    testWidgets('game $name', (tester) async {
      final h = (await tester.runAsync(
        () => SessionHarness.start(book: true),
      ))!;
      addTearDown(() => tester.runAsync(h.dispose));
      await pump(
        tester,
        const GameScreen(),
        size,
        session: h.session,
        platform: ChessPlatform.practice,
      );
      await tester.runAsync(
        () => h.play(['e4', 'e5', 'Nf3', 'Nc6', 'Bc4', 'Bc5']),
      );
      await tester.runAsync(
        () => h.emit(const ClocksEvent(white: '4:31', black: '0:08')),
      );
      h.session.onSquareTap('f3');
      h.session.toggleHighlight('f7');
      h.session.beginArrow('f3');
      h.session.endArrow('g5');
      await tester.runAsync(h.session.coach.hint);
      for (var i = 0; i < 20; i++) {
        await tester.pump(const Duration(milliseconds: 50));
      }
      await _capture(tester, 'game_$name');
      await tester.pump(const Duration(seconds: 5));
    });

    testWidgets('tactic $name', (tester) async {
      final h = (await tester.runAsync(
        () => SessionHarness.start(book: true),
      ))!;
      addTearDown(() => tester.runAsync(h.dispose));
      await pump(
        tester,
        const GameScreen(),
        size,
        session: h.session,
        platform: ChessPlatform.practice,
      );
      final objs = h.session.objectives;
      await tester.runAsync(
        () => h.play([
          'e4', 'e5', 'Nf3', 'Nc6', 'Bc4', 'Nd4', 'Nxe5', 'Qg5', //
        ]),
      );
      if (objs.activeQuest != null) objs.skipActiveQuest();
      await tester.runAsync(() => h.play(['Nxf7']));
      if (objs.activeQuest != null) objs.skipActiveQuest();
      for (var i = 0; i < 8; i++) {
        await tester.pump(const Duration(milliseconds: 50));
      }
      await _capture(tester, 'tactic_$name');
      await tester.pump(const Duration(seconds: 5));
    });

    Future<SessionHarness> midgame(WidgetTester tester) async {
      final h = (await tester.runAsync(
        () => SessionHarness.start(book: true),
      ))!;
      addTearDown(() => tester.runAsync(h.dispose));
      await pump(
        tester,
        const GameScreen(),
        size,
        session: h.session,
        platform: ChessPlatform.practice,
      );
      await tester.runAsync(
        () => h.play([
          'e4',
          'e5',
          'Nf3',
          'Nc6',
          'Bc4',
          'Bc5',
          'O-O',
          'Nf6',
          'd3',
          'd6',
        ]),
      );
      final objs = h.session.objectives;
      if (objs.activeQuest != null) objs.skipActiveQuest();
      objs.unlock(QuestId.chooseStance);
      objs.answerActiveQuest('strategic');
      objs.unlock(QuestId.openOrClosed);
      objs.skipActiveQuest();
      return h;
    }

    testWidgets('decision $name', (tester) async {
      final h = await midgame(tester);
      final objs = h.session.objectives;
      objs.revisit(QuestId.chooseStance);
      for (var i = 0; i < 40; i++) {
        await tester.pump(const Duration(milliseconds: 50));
      }
      final clue = objs.cluesFor(QuestId.chooseStance).first;
      h.session.setKeywordEffect(
        KeywordBoardEffect(
          mode: KeywordBoardMode.highlight,
          highlightSquares: clue.squares,
          arrows: clue.arrows,
        ),
        owner: 'quest',
      );
      await tester.pump(const Duration(milliseconds: 100));
      await _capture(tester, 'decision_$name');
      await tester.pump(const Duration(seconds: 5));
    });

    testWidgets('challenged $name', (tester) async {
      final h = await midgame(tester);
      final objs = h.session.objectives;
      objs.unlock(QuestId.rookPlan);
      objs.answerActiveQuest('behind_passer');
      objs.revisit(QuestId.rookPlan);
      for (var i = 0; i < 40; i++) {
        await tester.pump(const Duration(milliseconds: 50));
      }
      await _capture(tester, 'challenged_$name');
      await tester.pump(const Duration(seconds: 5));
    });

    testWidgets('postgame $name', (tester) async {
      final h = await midgame(tester);
      await tester.runAsync(
        () => h.emit(const GameOverEvent(result: 'You won on time')),
      );
      for (var i = 0; i < 30; i++) {
        await tester.pump(const Duration(milliseconds: 50));
      }
      await _capture(tester, 'postgame_$name');
      await tester.pump(const Duration(seconds: 5));
    });

    testWidgets('settings $name', (tester) async {
      await pump(tester, const HomeScreen(), size);
      await tester.tap(find.byTooltip('Settings'));
      for (var i = 0; i < 10; i++) {
        await tester.pump(const Duration(milliseconds: 50));
      }
      await _capture(tester, 'settings_$name');
    });

    for (final section in [
      DbSection.openings,
      DbSection.keywords,
      DbSection.decisions,
      DbSection.grades,
      DbSection.coaches,
      DbSection.famous,
    ]) {
      testWidgets('database ${section.name} $name', (tester) async {
        final openings = OpeningRepository();
        await tester.runAsync(openings.initFromAssets);
        await pump(
          tester,
          DatabaseScreen(initial: section),
          size,
          openings: openings,
        );
        if (section == DbSection.openings) {
          await tester.enterText(find.byType(TextField), 'najdorf');
          await tester.pump(const Duration(milliseconds: 100));
          await tester.tap(find.textContaining('Najdorf').first);
          await tester.pump(const Duration(milliseconds: 300));
        }
        await _capture(tester, 'database_${section.name}_$name');
        if (section == DbSection.keywords && name == 'desktop') {
          for (final id in ['storm', 'space', 'initiative', 'trap']) {
            await tester.tap(find.widgetWithText(PxChip, id).first);
            await tester.pump(const Duration(milliseconds: 200));
            await _capture(tester, 'keyword_${id}_$name');
          }
        }
        await tester.pump(const Duration(seconds: 2));
      });
    }

    for (final view in ['mine', 'famous', 'link']) {
      testWidgets('playback $view $name', (tester) async {
        final history = GameHistory(persist: false);
        final mine = GameRecord.fromPgn(
          '1. e4 e5 2. Nf3 Nc6 3. Bc4 Nd4 4. Nxe5 Qg5 5. Nxf7 Qxg2 '
          '6. Rf1 Qxe4+ 7. Be2 Nf3# 0-1',
          source: GameSource.local,
          id: 'demo',
          playedAt: DateTime(2026, 12, 9),
        )!;
        await history.save(
          GameRecord(
            id: 'demo',
            playedAt: mine.playedAt,
            white: 'Stockfish 1500',
            black: 'You',
            result: '0-1',
            resultText: 'You won by checkmate',
            playerWhite: false,
            uci: mine.uci,
            san: mine.san,
            opening: 'Blackburne Shilling Gambit',
            event: 'Practice · Intermediate',
            coach: CoachId.lee.title,
            opponent: PracticeOpponent.tony.name,
            dialogue: const [
              SpokenLine(
                0,
                'A new game. Take your time, I am not going anywhere.',
              ),
              SpokenLine(
                0,
                'You\'re at Tony\'s table now. Show some respect.',
                speaker: Speaker.opponent,
              ),
              SpokenLine(6, 'That knight jumped in early. Watch your e5 pawn.'),
              SpokenLine(
                9,
                'Their queen is out hunting. Count what she attacks.',
              ),
              SpokenLine(
                12,
                'Ha! Forget about it. That piece is mine.',
                speaker: Speaker.opponent,
              ),
              SpokenLine(14, 'Now where did that come from? Beautiful.'),
            ],
            grades: [
              for (var i = 0; i < mine.uci.length; i++)
                switch (i) {
                  < 5 => MoveGrade.book,
                  8 => MoveGrade.mistake,
                  13 => MoveGrade.brilliant,
                  _ => null,
                },
            ],
            review:
                'Smothered right in front of him! That knight never let go.\n'
                'You turned a trap line into a mate in 7. Keep the queen '
                'active like that.',
          ),
        );
        final screen = switch (view) {
          'famous' => PlaybackScreen(history: history, famous: 'opera'),
          'link' => PlaybackScreen(
            history: history,
            link: famousById('reti-tartakower')!.record.shareLink(),
          ),
          _ => PlaybackScreen(history: history, id: 'demo'),
        };
        await pump(tester, screen, size);
        if (view == 'famous') {
          await tester.tap(find.byKey(const ValueKey('pb-next')));
          for (var i = 0; i < 18; i++) {
            await tester.tap(find.byKey(const ValueKey('pb-next')));
          }
          await tester.pump(const Duration(milliseconds: 100));
          await tester.pump(const Duration(milliseconds: 300));
        }
        await _capture(tester, 'playback_${view}_$name');
      });
    }
  }
}
