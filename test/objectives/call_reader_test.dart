import 'package:chess/chess.dart' as ch;
import 'package:flutter_test/flutter_test.dart';

import 'package:chessx/board/board_lines.dart';
import 'package:chessx/coach/coach_cast.dart';
import 'package:chessx/game/game_phase.dart';
import 'package:chessx/objectives/call_reader.dart';
import 'package:chessx/objectives/models.dart';
import 'package:chessx/objectives/objectives_controller.dart';
import 'package:chessx/objectives/position_heuristics.dart';

CallContext _ctx(
  String fen, {
  bool white = true,
  GamePhase phase = GamePhase.middlegame,
  int delta = 0,
  CoachLevel level = CoachLevel.club,
  int plies = 0,
}) {
  final chess = ch.Chess()..load(fen);
  return CallContext(
    chess: chess,
    h: analyzePosition(chess),
    playerIsWhite: white,
    phase: phase,
    settledDelta: delta,
    level: level,
    plies: plies,
  );
}

QuestState _call(QuestId id, String answer, [Map<String, dynamic>? payload]) =>
    QuestState(
      id: id,
      status: QuestStatus.answered,
      answer: answer,
      payload: payload,
    );

void main() {
  const italian =
      'r1bqk2r/pppp1ppp/2n2n2/2b1p3/2B1P3/3P1N2/PPP2PPP/RNBQ1RK1 b kq - 0 5';

  test('clues describe the board without ranking the options', () {
    for (final id in QuestId.values) {
      final clues = readClues(id, _ctx(italian, delta: 2));
      for (final c in clues) {
        final text = c.text.toLowerCase();
        for (final word in ['should', 'best', 'recommend', 'choose']) {
          expect(text, isNot(contains(word)), reason: '${id.name}: $text');
        }
      }
    }
    final stance = readClues(QuestId.chooseStance, _ctx(italian));
    expect(stance.first.text, startsWith('Your king is tucked away'));
    expect(stance.first.squares, {'g1'});
  });

  group('fix-a-piece', () {
    // White's c1 bishop is shut in by its own b2 and d2 pawns.
    const boxed =
        'r1bqk2r/pppp1ppp/2n2n2/2b1p3/2B1P3/2NP1N2/PPPQ1PPP/R1B1K2R w KQkq - 0 7';

    test('finds the stuck piece and names what blocks it', () {
      final stuck = stuckPieces(_ctx(boxed));
      expect(stuck.first.square, 'c1');
      expect(stuck.first.room, 0);
      expect(stuck.first.blockers, ['b2']);
      final clue = readClues(QuestId.pieceToFix, _ctx(boxed)).first;
      expect(clue.text, startsWith('Bishop c1: 0 squares'));
      expect(clue.text, contains('your pawn on b2'));
    });

    test('holds, then is challenged if the piece stays stuck', () {
      final call = _call(QuestId.pieceToFix, 'piece_c1', {
        'square': 'c1',
        'type': 'bishop',
        'room': 0,
        'count': 2,
        'ply': 12,
      });
      expect(
        checkCall(call, _ctx(boxed, plies: 14)).health,
        CallHealth.holding,
      );
      final late = checkCall(call, _ctx(boxed, plies: 24));
      expect(late.health, CallHealth.challenged);
      expect(late.note, contains('still boxed in'));
    });

    test('is played out once the piece gets out', () {
      const freed =
          'r1bqk2r/pppp1ppp/2n2n2/2b1p1B1/2B1P3/2NP1N2/PPPQ1PPP/R3K2R b KQkq - 1 7';
      final call = _call(QuestId.pieceToFix, 'piece_c1', {
        'square': 'c1',
        'type': 'bishop',
        'room': 0,
        'count': 2,
        'ply': 12,
      });
      final check = checkCall(call, _ctx(freed, plies: 14));
      expect(check.health, CallHealth.settled);
      expect(check.note, contains('got out'));
    });
  });

  group('rook call', () {
    test('an open-file call with every file shut is challenged', () {
      final check = checkCall(
        _call(QuestId.rookPlan, 'open_file', {'ply': 0}),
        _ctx(ch.Chess.DEFAULT_POSITION),
      );
      expect(check.health, CallHealth.challenged);
    });

    test('the 7th rank call is played out when a rook lands there', () {
      const seventh = '6k1/1R3ppp/8/8/8/8/5PPP/6K1 b - - 0 1';
      final check = checkCall(
        _call(QuestId.rookPlan, 'seventh', {'ply': 0}),
        _ctx(seventh, phase: GamePhase.endgame, plies: 4),
      );
      expect(check.health, CallHealth.settled);
      expect(check.note, contains('b7'));
    });

    test('behind a passer: own rook behind own pawn', () {
      const passer = '6k1/5ppp/8/2P5/8/8/5PPP/2R3K1 w - - 0 1';
      final check = checkCall(
        _call(QuestId.rookPlan, 'behind_passer', {'ply': 0}),
        _ctx(passer, phase: GamePhase.endgame),
      );
      expect(check.health, CallHealth.settled);
    });
  });

  group('endgame call', () {
    test('king to the center is played out on d4', () {
      const k = '8/5k2/8/8/3K4/8/5P2/8 w - - 0 1';
      expect(
        checkCall(
          _call(QuestId.endgamePlan, 'king', {'ply': 0}),
          _ctx(k, phase: GamePhase.endgame),
        ).health,
        CallHealth.settled,
      );
    });

    test('clues count king steps and passed pawns', () {
      const k = '8/5k2/8/2P5/8/8/8/K7 w - - 0 1';
      final clues = readClues(
        QuestId.endgamePlan,
        _ctx(k, phase: GamePhase.endgame),
      );
      expect(clues.first.text, contains('your king 3'));
      expect(clues[1].text, contains('c5'));
    });

    test('winning the targeted weak pawn plays it out', () {
      const after = '8/8/4k3/8/3K4/8/8/8 w - - 0 1';
      final check = checkCall(
        _call(QuestId.endgamePlan, 'target', {
          'ply': 0,
          'weak': ['d5'],
          'pawns': 1,
        }),
        _ctx(after, phase: GamePhase.endgame, plies: 6),
      );
      expect(check.health, CallHealth.settled);
      expect(check.note, contains('d5'));
    });
  });

  test('a structure call is challenged when the pawns change shape', () {
    // French advance: the center is locked.
    const locked =
        'rnbqkbnr/pp3ppp/4p3/2ppP3/3P4/8/PPP2PPP/RNBQKBNR w KQkq - 0 4';
    final open = _call(QuestId.openOrClosed, 'open');
    final check = checkCall(open, _ctx(locked));
    expect(check.health, CallHealth.challenged);
    expect(check.note, startsWith('Since your call'));
    expect(check.squares, containsAll(['e5', 'e6']));

    final closed = _call(QuestId.openOrClosed, 'closed');
    expect(checkCall(closed, _ctx(locked)).health, CallHealth.holding);
    expect(
      checkCall(closed, _ctx(locked, phase: GamePhase.endgame)).health,
      CallHealth.settled,
    );
  });

  test('an outpost call plays out once a piece lands there', () {
    const knightOnD5 =
        'r1bq1rk1/pp2bppp/2np1n2/3Np3/4P3/1N6/PPP1BPPP/R1BQ1RK1 b - - 0 9';
    final check = checkCall(
      _call(QuestId.strategicSquares, 'outpost_d5'),
      _ctx(knightOnD5),
    );
    expect(check.health, CallHealth.settled);
    expect(check.squares, {'d5'});
  });

  test('locked pawn pairs are read nose to nose', () {
    final chess = ch.Chess()
      ..load('rnbqkbnr/pp3ppp/4p3/2ppP3/3P4/8/PPP2PPP/RNBQKBNR w KQkq - 0 4');
    expect(lockedPawnPairs(chess), [('d4', 'd5'), ('e5', 'e6')]);
  });

  group('board lines', () {
    test('pieces aimed at a king, through at most one blocker', () {
      final chess = ch.Chess()..load('4k3/8/8/8/8/8/4P3/4R1KB w - - 0 1');
      final arrows = aimedAtKing(chess, ch.Color.WHITE);
      expect(arrows.map((a) => '${a.from}${a.to}'), ['e1e8']);
    });

    test('attackers of a square', () {
      final chess = ch.Chess()
        ..load(
          'r1bqkbnr/pppp1ppp/2n5/4p3/3PP3/5N2/PPP2PPP/RNBQKB1R b KQkq - 0 3',
        );
      final arrows = attackArrows(chess, ['e5'], ch.Color.WHITE);
      expect(arrows.map((a) => a.from).toSet(), {'d4', 'f3'});
    });

    test('passed pawns run to promotion', () {
      final chess = ch.Chess()..load('4k3/8/8/3P4/8/8/8/4K3 w - - 0 1');
      expect(passerRuns(chess, ['d5']).map((a) => '${a.from}${a.to}'), [
        'd5d8',
      ]);
    });
  });

  group('calls per coach and level', () {
    test('every coach brings four to six calls', () {
      for (final c in CoachId.values) {
        expect(c.calls.length, inInclusiveRange(4, 6), reason: c.name);
        expect(c.calls.toSet().length, c.calls.length);
      }
      expect(CoachId.lee.calls, contains(QuestId.kingHome));
      expect(CoachId.lee.calls, isNot(contains(QuestId.pawnBreak)));
      expect(CoachId.volkov.calls, contains(QuestId.pawnBreak));
      expect(CoachId.volkov.calls, isNot(contains(QuestId.kingHome)));
    });

    test('without a coach, the level picks the set', () {
      expect(callsFor(null, CoachLevel.beginner), contains(QuestId.kingHome));
      expect(callsFor(null, CoachLevel.club), defaultCalls);
      expect(callsFor(null, CoachLevel.advanced), contains(QuestId.pawnBreak));
      expect(
        callsFor(CoachId.viktor, CoachLevel.beginner),
        CoachId.viktor.calls,
      );
    });

    test('beginners get fewer clues, advanced players one more', () {
      int count(CoachLevel l) =>
          readClues(QuestId.chooseStance, _ctx(italian, level: l)).length;
      expect(count(CoachLevel.beginner), 2);
      expect(count(CoachLevel.advanced), count(CoachLevel.club) + 1);
    });
  });

  group('king call', () {
    const opening =
        'r1bqkbnr/pppp1ppp/2n5/4p3/2B1P3/5N2/PPPP1PPP/RNBQK2R w KQkq - 4 4';

    test('clues read both sides of the board', () {
      final clues = readClues(
        QuestId.kingHome,
        _ctx(opening, phase: GamePhase.opening),
      );
      expect(clues[0].text, startsWith('Short side: path clear'));
      expect(clues[1].text, startsWith('Long side: 3 pieces in the way'));
    });

    test('castling settles it; losing the right challenges it', () {
      final short = _call(QuestId.kingHome, 'short');
      const castled =
          'r1bqkbnr/pppp1ppp/2n5/4p3/2B1P3/5N2/PPPP1PPP/RNBQ1RK1 b kq - 5 4';
      expect(checkCall(short, _ctx(castled)).health, CallHealth.settled);
      const walked =
          'r1bqkbnr/pppp1ppp/2n5/4p3/2B1P3/5N2/PPPPKPPP/RNBQ3R b kq - 5 4';
      final lost = checkCall(short, _ctx(walked));
      expect(lost.health, CallHealth.challenged);
      expect(lost.note, contains('no longer castle short'));
    });
  });

  group('break call', () {
    const french =
        'r1bqkbnr/pp3ppp/2n1p3/2ppP3/3P4/2P2N2/PP3PPP/RNBQKB1R w KQkq - 0 5';

    test('clues count pushable pawns and find their king', () {
      final clues = readClues(QuestId.pawnBreak, _ctx(french));
      expect(clues[0].text, contains('d4/d5'));
      expect(clues[1].text, startsWith('Pawns you can still push'));
      expect(clues[2].text, 'Their king lives on the center');
    });

    test('a file opening on that side plays it out', () {
      final call = QuestState(
        id: QuestId.pawnBreak,
        status: QuestStatus.answered,
        answer: 'kingside',
        payload: const {'open': <String>[]},
      );
      expect(checkCall(call, _ctx(french)).health, CallHealth.holding);
      // White's f-pawn is gone: the f-file is half-open for White.
      const opened =
          'r1bqkbnr/pp3ppp/2n1p3/2ppP3/3P4/2P2N2/PP4PP/RNBQKB1R w KQkq - 0 7';
      final done = checkCall(call, _ctx(opened));
      expect(done.health, CallHealth.settled);
      expect(done.note, contains('f-file'));
    });
  });
}
