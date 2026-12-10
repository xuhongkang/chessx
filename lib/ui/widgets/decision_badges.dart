import 'package:chessx/objectives/models.dart';

String? badgeAssetForQuest(QuestId id, String? answer) {
  switch (id) {
    case QuestId.chooseStance:
      return switch (answer) {
        'attack' => 'assets/badges/stance_attack.svg',
        'defend' => 'assets/badges/stance_defend.svg',
        'strategic' => 'assets/badges/stance_strategic.svg',
        _ => null,
      };
    case QuestId.openOrClosed:
      return switch (answer) {
        'open' => 'assets/badges/char_open.svg',
        'closed' => 'assets/badges/char_closed.svg',
        'semi_open' => 'assets/badges/char_semi.svg',
        _ => null,
      };
    case QuestId.strategicSquares:
      return 'assets/badges/squares.svg';
    case QuestId.trapAwareness:
      return 'assets/badges/trap.svg';
    case QuestId.kingHome:
      return 'assets/badges/obj_castle.svg';
    case QuestId.pawnBreak:
      return 'assets/badges/char_closed.svg';
    case QuestId.pieceToFix:
      return 'assets/badges/relic_wrench.svg';
    case QuestId.rookPlan:
      return 'assets/badges/relic_tower.svg';
    case QuestId.endgamePlan:
      return 'assets/badges/relic_hourglass.svg';
  }
}

String? badgeAssetForObjective(ObjectiveId id) {
  return switch (id) {
    ObjectiveId.developMinors => 'assets/badges/obj_develop.svg',
    ObjectiveId.castleKingSafety => 'assets/badges/obj_castle.svg',
    ObjectiveId.preferKnightsClosed => 'assets/badges/char_closed.svg',
    ObjectiveId.keepGoodBishop ||
    ObjectiveId.tradeBadBishop => 'assets/badges/bishop.svg',
    ObjectiveId.claimOutposts ||
    ObjectiveId.controlFiles ||
    ObjectiveId.openFiles => 'assets/badges/squares.svg',
    ObjectiveId.pawnStorm ||
    ObjectiveId.punishDevelopmentLead => 'assets/badges/stance_attack.svg',
    ObjectiveId.protectWeaknesses ||
    ObjectiveId.respectKingSafety => 'assets/badges/stance_defend.svg',
    ObjectiveId.seekStrategicAdvantage ||
    ObjectiveId.maneuverFocus => 'assets/badges/stance_strategic.svg',
    ObjectiveId.liquidateWhenAhead => 'assets/badges/char_open.svg',
    ObjectiveId.strikeCenter ||
    ObjectiveId.openLinesToKing => 'assets/badges/stance_attack.svg',
    ObjectiveId.holdMaterial ||
    ObjectiveId.tradeAttackers => 'assets/badges/stance_defend.svg',
    ObjectiveId.prepareBreak => 'assets/badges/char_closed.svg',
    ObjectiveId.fightForSquares => 'assets/badges/squares.svg',
    ObjectiveId.avoidTrap => 'assets/badges/trap.svg',
    ObjectiveId.tradePieces ||
    ObjectiveId.keepPiecesOn => 'assets/badges/scales.svg',
    ObjectiveId.rerouteKnight => 'assets/badges/obj_develop.svg',
    _ => 'assets/badges/quest_pending.svg',
  };
}

String badgeLabelForQuest(QuestId id, String? answer) {
  return switch (id) {
    QuestId.chooseStance => switch (answer) {
      'attack' => 'Attack',
      'defend' => 'Defend',
      'strategic' => 'Strategic',
      _ => 'Stance',
    },
    QuestId.openOrClosed => switch (answer) {
      'open' => 'Open',
      'closed' => 'Closed',
      'semi_open' => 'Semi-open',
      _ => 'Structure',
    },
    QuestId.strategicSquares => 'Squares',
    QuestId.trapAwareness => 'Trap-wise',
    QuestId.kingHome => switch (answer) {
      'short' => 'Castle short',
      'long' => 'Castle long',
      'center' => 'King central',
      _ => 'King home',
    },
    QuestId.pawnBreak => switch (answer) {
      'queenside' => 'Queenside break',
      'kingside' => 'Kingside break',
      'center' => 'Central break',
      _ => 'Break',
    },
    QuestId.pieceToFix => switch (answer) {
      final String a when a.startsWith('piece_') => 'Free ${a.substring(6)}',
      _ => 'Fix a piece',
    },
    QuestId.rookPlan => switch (answer) {
      'open_file' => 'Rook on a file',
      'seventh' => 'Rook to the 7th',
      'double' => 'Doubled rooks',
      'behind_passer' => 'Rook behind passer',
      _ => 'Rooks',
    },
    QuestId.endgamePlan => switch (answer) {
      'king' => 'King in',
      'passer' => 'Passer run',
      'target' => 'Pawn hunt',
      _ => 'Endgame',
    },
  };
}
