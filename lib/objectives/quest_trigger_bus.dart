import 'package:chess/chess.dart' as ch;

import 'package:chessx/game/game_phase.dart';
import 'package:chessx/objectives/call_reader.dart';
import 'package:chessx/objectives/models.dart';
import 'package:chessx/objectives/position_heuristics.dart';

/// A decision that just became relevant, and why (shown on the card).
class QuestTrigger {
  const QuestTrigger(this.id, this.reason);
  final QuestId id;
  final String reason;
}

/// Decides which decision unlocks next. Triggers read the board and the stage
/// of the game — the moments a strong player would stop and think — never a
/// move number. Each decision unlocks at most once per game.
class QuestTriggerBus {
  QuestTrigger? nextQuest({
    required GamePhase phase,
    required PositionHeuristics h,
    required ch.Chess chess,
    required bool playerIsWhite,
    required Map<QuestId, QuestState> quests,
    required bool questsEnabled,
    Set<QuestId>? allowed,
    int? settledDelta,
    OpeningTrap? trapAhead,
  }) {
    if (!questsEnabled) return null;
    // Expired decisions may come back if their moment returns.
    bool unseen(QuestId id) =>
        (allowed == null || allowed.contains(id)) &&
        (quests[id] == null || quests[id]!.status == QuestStatus.expired);
    final endgame = phase == GamePhase.endgame;
    final me = playerIsWhite;
    final dev = h.minorsDevelopedFor(me);
    final settled =
        phase != GamePhase.opening || quests[QuestId.chooseStance] != null;

    // A book move nearby walks into a known trap for this side.
    if (trapAhead != null && unseen(QuestId.trapAwareness)) {
      return const QuestTrigger(
        QuestId.trapAwareness,
        'A known trap is one move away in this line.',
      );
    }

    // Few pieces left: endgames run on different rules.
    if (unseen(QuestId.endgamePlan) && endgame) {
      return const QuestTrigger(
        QuestId.endgamePlan,
        'The endgame has started. Kings come out and pawns become queens.',
      );
    }

    // Pieces are coming out and the king still has every option.
    if (unseen(QuestId.kingHome) &&
        phase == GamePhase.opening &&
        dev >= 2 &&
        h.canCastleFor(me) &&
        !h.kingSafeFor(me)) {
      return const QuestTrigger(
        QuestId.kingHome,
        'Your pieces are coming out. Decide where your king will live.',
      );
    }

    // Development done and king safe: the opening is over for you — pick a plan.
    if (unseen(QuestId.chooseStance) && !endgame) {
      if (dev >= 3 && h.kingSafeFor(me) && !h.canCastleFor(me)) {
        return const QuestTrigger(
          QuestId.chooseStance,
          'Your pieces are out and your king is safe. Time to choose a plan.',
        );
      }
      if (phase != GamePhase.opening) {
        return const QuestTrigger(
          QuestId.chooseStance,
          'The opening is over. Choose how you want to play the middlegame.',
        );
      }
    }

    // The pawn center took shape: locked, or opened by central trades.
    if (unseen(QuestId.openOrClosed) && !endgame && (settled || dev >= 3)) {
      final mine = {
        ...h.openFiles,
        ...(me ? h.semiOpenFilesWhite : h.semiOpenFilesBlack),
      };
      if (h.pawnChainLocked) {
        return const QuestTrigger(
          QuestId.openOrClosed,
          'The center just locked. That changes which pieces are good.',
        );
      }
      if (mine.contains('d') || mine.contains('e')) {
        return const QuestTrigger(
          QuestId.openOrClosed,
          'Central pawns were traded. Read the structure before your next plan.',
        );
      }
      if (phase == GamePhase.middlegame) {
        return const QuestTrigger(
          QuestId.openOrClosed,
          'Middlegame: the pawn structure decides the plan.',
        );
      }
    }

    // Locked center: the game turns on which side gets opened.
    if (unseen(QuestId.pawnBreak) && !endgame && settled && h.pawnChainLocked) {
      return const QuestTrigger(
        QuestId.pawnBreak,
        'The center is locked. Games like this turn on pawn breaks.',
      );
    }

    // A knight or bishop with nowhere to go.
    if (unseen(QuestId.pieceToFix) &&
        settled &&
        phase == GamePhase.middlegame) {
      final stuck = stuckPieces(
        CallContext(
          chess: chess,
          h: h,
          playerIsWhite: me,
          phase: phase,
          settledDelta: settledDelta ?? 0,
        ),
        maxRoom: 1,
      );
      if (stuck.isNotEmpty) {
        final s = stuck.first;
        return QuestTrigger(
          QuestId.pieceToFix,
          'Your ${s.name} on ${s.square} has '
          '${s.room == 0 ? 'no squares' : 'one square'} to go to.',
        );
      }
    }

    // A real outpost or an open file appeared.
    if (unseen(QuestId.strategicSquares) && settled && !endgame) {
      final outposts = h.outpostsFor(me);
      if (outposts.isNotEmpty && _has(chess, ch.Chess.KNIGHT, me)) {
        return QuestTrigger(
          QuestId.strategicSquares,
          '${outposts.first} is a hole their pawns can never attack, and your pawn guards it.',
        );
      }
      if (h.openFiles.isNotEmpty && _has(chess, ch.Chess.ROOK, me)) {
        return QuestTrigger(
          QuestId.strategicSquares,
          'The ${h.openFiles.first}-file is open. Rooks love open files.',
        );
      }
    }

    // A line opened and no rook of yours is on it yet.
    if (unseen(QuestId.rookPlan) &&
        phase != GamePhase.opening &&
        _has(chess, ch.Chess.ROOK, me)) {
      final semi = me ? h.semiOpenFilesWhite : h.semiOpenFilesBlack;
      final files = {...h.openFiles, ...semi};
      final rooksOnFiles = [
        for (final f in files)
          for (var r = 1; r <= 8; r++)
            if (chess.get('$f$r') case final p?
                when p.type == ch.Chess.ROOK &&
                    p.color == (me ? ch.Color.WHITE : ch.Color.BLACK))
              f,
      ];
      if (files.isNotEmpty && rooksOnFiles.isEmpty) {
        return QuestTrigger(
          QuestId.rookPlan,
          'The ${files.first}-file is free of your pawns, and no rook of '
          'yours is on it.',
        );
      }
    }

    return null;
  }

  static bool _has(ch.Chess chess, ch.PieceType type, bool white) {
    final color = white ? ch.Color.WHITE : ch.Color.BLACK;
    for (final f in 'abcdefgh'.split('')) {
      for (var r = 1; r <= 8; r++) {
        final p = chess.get('$f$r');
        if (p != null && p.type == type && p.color == color) return true;
      }
    }
    return false;
  }
}
