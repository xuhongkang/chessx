import 'package:chess/chess.dart' as ch;
import 'package:flutter_test/flutter_test.dart';

import 'package:chessx/game/game_phase.dart';
import 'package:chessx/objectives/models.dart';
import 'package:chessx/objectives/position_heuristics.dart';
import 'package:chessx/objectives/quest_trigger_bus.dart';

void main() {
  final bus = QuestTriggerBus();

  ch.Chess play(List<String> sans) {
    final chess = ch.Chess();
    for (final san in sans) {
      expect(chess.move(san), isTrue, reason: san);
    }
    return chess;
  }

  QuestTrigger? next(
    ch.Chess chess, {
    bool white = true,
    Map<QuestId, QuestState> quests = const {},
    bool enabled = true,
    OpeningTrap? trap,
    int? settled,
  }) => bus.nextQuest(
    phase: detectGamePhase(chess),
    h: analyzePosition(chess),
    chess: chess,
    playerIsWhite: white,
    quests: quests,
    questsEnabled: enabled,
    settledDelta: settled,
    trapAhead: trap,
  );

  QuestState seen(QuestId id) =>
      QuestState(id: id, status: QuestStatus.skipped);

  test('nothing fires while pieces are still at home', () {
    expect(next(play(['e4', 'e5', 'Nf3', 'Nc6'])), isNull);
  });

  test('stance unlocks once development is done and the king is castled', () {
    final chess = play([
      'e4',
      'e5',
      'Nf3',
      'Nc6',
      'Bc4',
      'Bc5',
      'Nc3',
      'Nf6',
      'O-O',
    ]);
    final t = next(chess);
    expect(t?.id, QuestId.chooseStance);
    expect(t?.reason, contains('king is safe'));
    // The same position never re-fires a decision already seen.
    expect(
      next(
        chess,
        quests: {QuestId.chooseStance: seen(QuestId.chooseStance)},
      )?.id,
      isNot(QuestId.chooseStance),
    );
  });

  test('a locked center unlocks the structure decision', () {
    final chess = play([
      'e4',
      'e6',
      'd4',
      'd5',
      'e5',
      'c5',
      'c3',
      'Nc6',
      'Nf3',
    ]);
    final t = next(
      chess,
      quests: {QuestId.chooseStance: seen(QuestId.chooseStance)},
    );
    expect(t?.id, QuestId.openOrClosed);
    expect(t?.reason, contains('locked'));
  });

  test('the endgame starting unlocks the endgame call', () {
    final chess = ch.Chess()..load('8/5k2/8/8/3K4/8/5P2/8 w - - 0 1');
    final t = next(chess);
    expect(t?.id, QuestId.endgamePlan);
  });

  test('a trap ahead wins; disabled decisions never fire', () {
    const trap = OpeningTrap(
      forSide: 'white',
      rationale: 'x',
      severity: TrapSeverity.avoid,
    );
    expect(next(ch.Chess(), trap: trap)?.id, QuestId.trapAwareness);
    expect(next(ch.Chess(), trap: trap, enabled: false), isNull);
  });
}
