import 'package:chess/chess.dart' as ch;
import 'package:flutter_test/flutter_test.dart';

import 'package:chessx/game/game_phase.dart';
import 'package:chessx/objectives/models.dart';
import 'package:chessx/objectives/objective_composer.dart';
import 'package:chessx/objectives/position_heuristics.dart';

void main() {
  final composer = ObjectiveComposer();

  ch.Chess play(List<String> sans) {
    final chess = ch.Chess();
    for (final san in sans) {
      expect(chess.move(san), isTrue, reason: san);
    }
    return chess;
  }

  List<ObjectiveItem> compose(
    ch.Chess chess, {
    GamePhase phase = GamePhase.opening,
    bool white = true,
    OpeningPlan? plan,
    PlayerStance stance = PlayerStance.undecided,
    List<OpeningTag> tags = const [],
    Map<QuestId, QuestState> quests = const {},
  }) => composer.compose(
    phase: phase,
    h: analyzePosition(chess),
    chess: chess,
    playerIsWhite: white,
    stance: stance,
    plan: plan,
    playerCharacterCall: null,
    openingTags: tags,
    quests: quests,
  );

  Iterable<ObjectiveId> ids(List<ObjectiveItem> items) =>
      items.map((e) => e.id);

  test(
    'classical opening: center, develop, castle — nothing about liquidation',
    () {
      final items = compose(ch.Chess());
      expect(ids(items).take(3), [
        ObjectiveId.fightForCenter,
        ObjectiveId.developMinors,
        ObjectiveId.castleKingSafety,
      ]);
      expect(ids(items), isNot(contains(ObjectiveId.liquidateWhenAhead)));
      expect(items.first.done, isFalse);
    },
  );

  test('King\'s Gambit Accepted: gambiteer attacks, acceptor consolidates', () {
    final chess = play(['e4', 'e5', 'f4', 'exf4']);
    final white = compose(
      chess,
      plan: OpeningPlan.aggro,
      tags: const [OpeningTag.gambit],
    );
    expect(ids(white), contains(ObjectiveId.openLinesToKing));
    expect(
      white.firstWhere((o) => o.id == ObjectiveId.openLinesToKing).detail,
      contains('1 down'),
    );

    final black = compose(
      chess,
      white: false,
      plan: OpeningPlan.defend,
      tags: const [OpeningTag.gambit],
    );
    expect(ids(black).first, ObjectiveId.castleKingSafety);
    final hold = black.firstWhere((o) => o.id == ObjectiveId.holdMaterial);
    expect(hold.done, isTrue);
    expect(hold.detail, contains('Up 1'));
  });

  test('objectives tick off from the board', () {
    final chess = play(['e4', 'e5', 'Nf3', 'Nc6', 'Bc4', 'Bc5', 'O-O', 'Nf6']);
    final items = compose(chess, plan: OpeningPlan.center);
    expect(
      items.firstWhere((o) => o.id == ObjectiveId.fightForCenter).done,
      isTrue,
    );
    expect(
      items.firstWhere((o) => o.id == ObjectiveId.castleKingSafety).done,
      isTrue,
    );
  });

  test('attack stance drives middlegame objectives', () {
    final chess = play([
      'e4',
      'e5',
      'Nf3',
      'Nc6',
      'Bc4',
      'Nf6',
      'd3',
      'Bc5',
      'O-O',
      'O-O',
    ]);
    final items = compose(
      chess,
      phase: GamePhase.middlegame,
      stance: PlayerStance.attack,
    );
    expect(
      ids(items),
      containsAll([ObjectiveId.openLinesToKing, ObjectiveId.pawnStorm]),
    );
  });

  test('the minor-piece read names a hemmed-in bishop by square', () {
    // Advance French: Black's c8 bishop sits behind e6/d5.
    final chess = play(['e4', 'e6', 'd4', 'd5', 'e5', 'c5', 'c3', 'Nc6']);
    final items = compose(chess, phase: GamePhase.middlegame, white: false);
    final bad = items.firstWhere((o) => o.id == ObjectiveId.tradeBadBishop);
    expect(bad.detail, contains('c8'));
    expect(bad.detail, contains('light'));
  });

  test('the minor-piece read is gone once the bishop is', () {
    final chess = ch.Chess()..load('4k3/pp6/4p3/3pP3/3P4/8/PP6/4K3 b - - 0 1');
    final items = compose(chess, phase: GamePhase.middlegame, white: false);
    expect(ids(items), isNot(contains(ObjectiveId.tradeBadBishop)));
  });

  test('being clearly ahead brings up the liquidate tip, not a call', () {
    final up = ch.Chess()..load('4k3/pppp4/8/8/8/8/PPPP4/RN2K3 w - - 0 1');
    final items = compose(up, phase: GamePhase.middlegame);
    final tip = items.firstWhere((o) => o.id == ObjectiveId.liquidateWhenAhead);
    expect(tip.detail, contains('liquidate'));
    final level = ch.Chess()..load('rn2k3/pppp4/8/8/8/8/PPPP4/RN2K3 w - - 0 1');
    expect(
      ids(compose(level, phase: GamePhase.middlegame)),
      isNot(contains(ObjectiveId.liquidateWhenAhead)),
    );
  });
}
