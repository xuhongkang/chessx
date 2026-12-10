import 'package:chess/chess.dart' as ch;
import 'package:flutter_test/flutter_test.dart';

import 'package:chessx/game/game_phase.dart';
import 'package:chessx/objectives/models.dart';
import 'package:chessx/objectives/objectives_controller.dart';
import 'package:chessx/openings/opening_repository.dart';

import '../support/fake_session.dart';

void main() {
  late ObjectivesController objs;

  setUp(() async {
    objs = ObjectivesController(store: MemObjectivesStore());
    await objs.beginGame();
  });

  void refresh(ch.Chess chess, GamePhase phase) => objs.refresh(
    chess: chess,
    phase: phase,
    playerIsWhite: true,
    uciMoves: const [],
    openings: OpeningRepository(),
  );

  test('skipped decisions wait on the shelf instead of reopening', () {
    objs.unlock(QuestId.chooseStance);
    expect(objs.activeQuest, QuestId.chooseStance);
    expect(objs.activeFromUser, isFalse);

    objs.skipActiveQuest();
    expect(objs.quests[QuestId.chooseStance]!.status, QuestStatus.skipped);
    expect(objs.revisitQuests.map((q) => q.id), [QuestId.chooseStance]);

    refresh(ch.Chess(), GamePhase.middlegame);
    expect(objs.activeQuest, isNot(QuestId.chooseStance));
    expect(objs.quests[QuestId.chooseStance]!.status, QuestStatus.skipped);
  });

  test('auto-open off leaves unlocked decisions pending', () {
    objs.autoOpen = false;
    objs.unlock(QuestId.trapAwareness);
    expect(objs.activeQuest, isNull);
    expect(objs.quests[QuestId.trapAwareness]!.status, QuestStatus.pending);

    objs.revisit(QuestId.trapAwareness);
    expect(objs.activeQuest, QuestId.trapAwareness);
    expect(objs.activeFromUser, isTrue);
  });

  test('closing a rethink keeps the earlier answer', () {
    objs.unlock(QuestId.chooseStance);
    objs.answerActiveQuest('attack');
    expect(objs.stance, PlayerStance.attack);

    objs.revisit(QuestId.chooseStance);
    objs.skipActiveQuest();
    final q = objs.quests[QuestId.chooseStance]!;
    expect(q.status, QuestStatus.answered);
    expect(q.answer, 'attack');
  });

  test('opening another decision puts the current one back', () {
    objs.unlock(QuestId.chooseStance);
    objs.revisit(QuestId.trapAwareness);
    expect(objs.activeQuest, QuestId.trapAwareness);
    expect(objs.quests[QuestId.chooseStance]!.status, QuestStatus.skipped);
  });

  test('key-square choices come from the position', () {
    final chess = ch.Chess()..load('4k3/8/8/8/8/8/8/4K3 w - - 0 1');
    objs.autoOpen = false;
    refresh(chess, GamePhase.endgame);

    final options = objs.optionsFor(QuestId.strategicSquares);
    expect(options.length, inInclusiveRange(2, 4));
    expect(options.map((o) => o.id), contains('center'));
    expect(options.any((o) => o.id.startsWith('file_')), isTrue);

    objs.revisit(QuestId.strategicSquares);
    objs.answerActiveQuest('center');
    final q = objs.quests[QuestId.strategicSquares]!;
    expect(q.status, QuestStatus.answered);
    expect(q.payload!['squares'], ['d4', 'e4', 'd5', 'e5']);
    expect(q.payload!['label'], 'The center');
  });

  test('waiting decisions expire once they no longer apply', () {
    objs.unlock(QuestId.chooseStance);
    objs.skipActiveQuest();
    final bare = ch.Chess()..load('4k3/8/8/8/8/8/8/4K3 w - - 0 1');
    refresh(bare, GamePhase.endgame);
    expect(objs.quests[QuestId.chooseStance]!.status, QuestStatus.expired);
    expect(objs.revisitQuests, isEmpty);
  });

  test('a half-finished exchange does not read as an imbalance', () {
    final chess = ch.Chess();
    for (final san in ['e4', 'e5', 'Nf3', 'Nc6', 'Bb5', 'a6', 'Bxc6']) {
      chess.move(san);
    }
    objs.autoOpen = false;
    refresh(chess, GamePhase.opening);
    expect(objs.settledDelta, 0);
    expect(objs.quests.keys, isNot(contains(QuestId.pieceToFix)));
  });
}
