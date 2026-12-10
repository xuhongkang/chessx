import 'package:chess/chess.dart' as ch;

import 'package:chessx/board/board_arrow.dart';
import 'package:chessx/board/board_lines.dart';
import 'package:chessx/coach/coach_cast.dart';
import 'package:chessx/game/game_phase.dart';
import 'package:chessx/objectives/models.dart';
import 'package:chessx/objectives/position_heuristics.dart';
import 'package:chessx/tactics/move_insight.dart';

/// The feedback loop around a call (a choose-one decision).
///
/// Before the call: [readClues] lays out neutral facts from the board, each
/// tied to squares and arrows, so the player can reason it out. Clues never
/// rank the options.
///
/// After the call: [checkCall] re-reads the board every move and says
/// whether the call is still holding, has been challenged by what happened
/// (with the evidence), or has played out. It never says what to switch to.

/// A fact from the board, shown while deciding. Hover previews it.
class Clue {
  const Clue(this.text, {this.squares = const {}, this.arrows = const []});

  final String text;
  final Set<String> squares;
  final List<BoardArrow> arrows;
}

enum CallHealth {
  /// Nothing on the board argues with the call.
  holding,

  /// The position moved under the call; worth a second look.
  challenged,

  /// The call did its job or its moment is over.
  settled,
}

class CallCheck {
  const CallCheck(
    this.health,
    this.note, {
    this.squares = const {},
    this.arrows = const [],
  });

  final CallHealth health;
  final String note;
  final Set<String> squares;
  final List<BoardArrow> arrows;

  static const quiet = CallCheck(CallHealth.holding, 'Nothing has changed.');
}

/// What the reader sees of the game.
class CallContext {
  const CallContext({
    required this.chess,
    required this.h,
    required this.playerIsWhite,
    required this.phase,
    required this.settledDelta,
    this.level = CoachLevel.club,
    this.plies = 0,
  });

  final ch.Chess chess;
  final PositionHeuristics h;
  final bool playerIsWhite;
  final GamePhase phase;
  final int settledDelta;

  /// Half-moves played so far (to tell a slow plan from a dead one).
  final int plies;

  /// Beginners get fewer, plainer clues; advanced players one more.
  final CoachLevel level;

  ch.Color get me => playerIsWhite ? ch.Color.WHITE : ch.Color.BLACK;
  ch.Color get them => playerIsWhite ? ch.Color.BLACK : ch.Color.WHITE;

  /// Enemy pieces lined up on the player's king.
  List<BoardArrow> get onMyKing => aimedAtKing(chess, them);

  /// Player pieces lined up on the enemy king.
  List<BoardArrow> get onTheirKing =>
      aimedAtKing(chess, me, color: ArrowTone.plan);
}

// ------------------------------------------------------------------- clues

List<Clue> readClues(QuestId id, CallContext c) {
  final clues = switch (id) {
    QuestId.chooseStance => [
      ..._stanceClues(c),
      if (c.level == CoachLevel.advanced) _spaceClue(c),
    ],
    QuestId.openOrClosed => _structureClues(c),
    QuestId.strategicSquares => _squareClues(c),
    QuestId.trapAwareness => const <Clue>[],
    QuestId.kingHome => _kingClues(c),
    QuestId.pawnBreak => _breakClues(c),
    QuestId.pieceToFix => _pieceClues(c),
    QuestId.rookPlan => _rookClues(c),
    QuestId.endgamePlan => _endgameClues(c),
  };
  return c.level == CoachLevel.beginner ? clues.take(2).toList() : clues;
}

/// Pawns past the middle of the board, each side.
Clue _spaceClue(CallContext c) {
  int past(ch.Color side) {
    var n = 0;
    for (final sq in _squaresOf(c.chess, side, ch.Chess.PAWN)) {
      final r = int.parse(sq[1]);
      if (side == ch.Color.WHITE ? r >= 5 : r <= 4) n++;
    }
    return n;
  }

  return Clue(
    'Pawns past the middle: you ${past(c.me)}, them ${past(c.them)}',
    squares: {
      for (final sq in _squaresOf(c.chess, c.me, ch.Chess.PAWN))
        if (c.playerIsWhite ? int.parse(sq[1]) >= 5 : int.parse(sq[1]) <= 4) sq,
    },
  );
}

const _wings = {
  'queenside': ['a', 'b', 'c'],
  'center': ['d', 'e'],
  'kingside': ['f', 'g', 'h'],
};

/// Enemy pieces (not pawns) hitting the first two ranks of [files].
List<BoardArrow> _aimedAtWing(CallContext c, List<String> files) {
  final home = c.playerIsWhite ? const [1, 2] : const [8, 7];
  final zone = {
    for (final f in files)
      for (final r in home) '$f$r',
  };
  final out = <BoardArrow>[];
  for (final from in [
    for (final t in const [
      ch.Chess.KNIGHT,
      ch.Chess.BISHOP,
      ch.Chess.ROOK,
      ch.Chess.QUEEN,
    ])
      ..._squaresOf(c.chess, c.them, t),
  ]) {
    final hits = _attacks(c.chess, from).where(zone.contains).toList();
    if (hits.isNotEmpty) {
      out.add(BoardArrow(from: from, to: hits.first, color: ArrowTone.threat));
    }
  }
  return out;
}

List<Clue> _kingClues(CallContext c) {
  final rank = c.playerIsWhite ? '1' : '8';
  final shield = c.playerIsWhite ? '2' : '7';
  Clue side(String name, List<String> between, List<String> pawns) {
    final blockers = [
      for (final f in between)
        if (c.chess.get('$f$rank') != null) '$f$rank',
    ];
    final moved = [
      for (final f in pawns)
        if (c.chess.get('$f$shield') case final p
            when p?.type != ch.Chess.PAWN || p?.color != c.me)
          '$f$shield',
    ];
    final aimed = _aimedAtWing(c, pawns);
    return Clue(
      [
        '$name: ${blockers.isEmpty ? 'path clear' : '${blockers.length} '
                  '${blockers.length == 1 ? 'piece' : 'pieces'} in the way'}',
        moved.isEmpty
            ? 'pawn cover untouched'
            : '${moved.length} cover ${moved.length == 1 ? 'pawn' : 'pawns'} '
                  'moved',
        if (aimed.isNotEmpty) '${aimed.length} enemy aimed there',
      ].join(', '),
      squares: {...blockers, ...moved},
      arrows: aimed,
    );
  }

  return [
    side('Short side', const ['f', 'g'], const ['f', 'g', 'h']),
    side('Long side', const ['b', 'c', 'd'], const ['a', 'b', 'c']),
    Clue(
      c.h.openFiles.any((f) => f == 'd' || f == 'e')
          ? 'A central file is already open'
          : 'The central files are still closed',
      squares: {
        for (final f in c.h.openFiles.where((f) => f == 'd' || f == 'e'))
          for (var r = 1; r <= 8; r++) '$f$r',
      },
    ),
  ];
}

List<Clue> _breakClues(CallContext c) {
  final locked = lockedPawnPairs(c.chess);
  final theirKing = kingSquare(c.chess, c.them);
  final mobile = <String, List<String>>{
    for (final e in _wings.entries)
      e.key: [
        for (final sq in _squaresOf(c.chess, c.me, ch.Chess.PAWN))
          if (e.value.contains(sq[0]) && _canPush(c, sq)) sq,
      ],
  };
  return [
    Clue(
      'Locked pawns: ${[for (final (a, b) in locked) '$a/$b'].join(', ')}',
      squares: {
        for (final (a, b) in locked) ...[a, b],
      },
    ),
    Clue(
      'Pawns you can still push: queenside ${mobile['queenside']!.length}, '
      'center ${mobile['center']!.length}, '
      'kingside ${mobile['kingside']!.length}',
      squares: {for (final l in mobile.values) ...l},
    ),
    if (theirKing != null)
      Clue(
        'Their king lives on the ${_wingOf(theirKing)}',
        squares: {theirKing},
        arrows: aimedAtKing(c.chess, c.me, color: ArrowTone.plan),
      ),
  ];
}

String _wingOf(String sq) =>
    _wings.entries.firstWhere((e) => e.value.contains(sq[0])).key;

bool _canPush(CallContext c, String sq) {
  final r = int.parse(sq[1]) + (c.playerIsWhite ? 1 : -1);
  return r >= 1 && r <= 8 && c.chess.get('${sq[0]}$r') == null;
}

List<String> _attacks(ch.Chess chess, String from) {
  final p = chess.get(from);
  if (p == null) return const [];
  final f = from.codeUnitAt(0) - 97;
  final r = int.parse(from[1]) - 1;
  final out = <String>[];
  void ray(int df, int dr, {bool slide = true}) {
    var ff = f + df;
    var rr = r + dr;
    while (ff >= 0 && ff < 8 && rr >= 0 && rr < 8) {
      final sq = '${String.fromCharCode(97 + ff)}${rr + 1}';
      out.add(sq);
      if (!slide || chess.get(sq) != null) break;
      ff += df;
      rr += dr;
    }
  }

  const diag = [(1, 1), (1, -1), (-1, 1), (-1, -1)];
  const ortho = [(1, 0), (-1, 0), (0, 1), (0, -1)];
  switch (p.type) {
    case ch.Chess.KNIGHT:
      for (final (df, dr) in const [
        (1, 2),
        (2, 1),
        (2, -1),
        (1, -2),
        (-1, -2),
        (-2, -1),
        (-2, 1),
        (-1, 2),
      ]) {
        ray(df, dr, slide: false);
      }
    case ch.Chess.BISHOP:
      for (final (df, dr) in diag) {
        ray(df, dr);
      }
    case ch.Chess.ROOK:
      for (final (df, dr) in ortho) {
        ray(df, dr);
      }
    case ch.Chess.QUEEN:
      for (final (df, dr) in [...diag, ...ortho]) {
        ray(df, dr);
      }
    default:
      break;
  }
  return out;
}

List<Clue> _stanceClues(CallContext c) {
  final out = <Clue>[];
  final myKing = kingSquare(c.chess, c.me);
  final theirKing = kingSquare(c.chess, c.them);
  final mineSafe = c.h.kingSafeFor(c.playerIsWhite);
  final theirsSafe = c.h.kingSafeFor(!c.playerIsWhite);
  final onMe = c.onMyKing;
  final onThem = c.onTheirKing;
  out.add(
    Clue(
      [
        mineSafe ? 'Your king is tucked away' : 'Your king is still exposed',
        if (onMe.isNotEmpty)
          '${onMe.length} enemy ${_pieces(onMe.length)} aimed at it',
      ].join(', '),
      squares: {?myKing},
      arrows: onMe,
    ),
  );
  out.add(
    Clue(
      [
        theirsSafe ? 'Their king is tucked away' : 'Their king is exposed',
        if (onThem.isNotEmpty)
          '${onThem.length} of your ${_pieces(onThem.length)} aimed at it',
      ].join(', '),
      squares: {?theirKing},
      arrows: onThem,
    ),
  );
  final mine = c.h.minorsDevelopedFor(c.playerIsWhite);
  final theirs = c.h.minorsDevelopedFor(!c.playerIsWhite);
  out.add(
    Clue(
      'Minor pieces out: you $mine/4, them $theirs/4',
      squares: _minorSquares(c.chess, c.me),
    ),
  );
  return out;
}

List<Clue> _structureClues(CallContext c) {
  final out = <Clue>[];
  final locked = lockedPawnPairs(c.chess);
  if (locked.isEmpty) {
    out.add(const Clue('No center pawns are locked head to head'));
  } else {
    final names = [for (final (a, b) in locked) '$a/$b'];
    out.add(
      Clue(
        'Locked pawn pairs: ${names.join(', ')}',
        squares: {
          for (final (a, b) in locked) ...[a, b],
        },
      ),
    );
  }
  final files = c.h.openFiles;
  out.add(
    Clue(
      files.isEmpty
          ? 'No fully open files yet'
          : 'Open files: ${files.join(', ')}',
      squares: {
        for (final f in files)
          for (var r = 1; r <= 8; r++) '$f$r',
      },
      arrows: fileRuns(c.chess, files),
    ),
  );
  final b = _count(c.chess, c.me, ch.Chess.BISHOP);
  final n = _count(c.chess, c.me, ch.Chess.KNIGHT);
  out.add(
    Clue(
      'You have $b ${b == 1 ? 'bishop' : 'bishops'} and '
      '$n ${n == 1 ? 'knight' : 'knights'}',
      squares: {
        ..._squaresOf(c.chess, c.me, ch.Chess.BISHOP),
        ..._squaresOf(c.chess, c.me, ch.Chess.KNIGHT),
      },
    ),
  );
  return out;
}

// ------------------------------------------------------- piece to fix

/// A minor piece of the player's with little room, worst first.
class StuckPiece {
  const StuckPiece(this.square, this.type, this.room, this.blockers);

  final String square;
  final ch.PieceType type;

  /// Squares it can go to right now.
  final int room;

  /// The player's own pawns in its way.
  final List<String> blockers;

  String get name => _typeName(type);
  String get label => '${name[0].toUpperCase()}${name.substring(1)} $square';
}

/// The player's knights and bishops with at most [maxRoom] squares to go to.
List<StuckPiece> stuckPieces(CallContext c, {int maxRoom = 2}) {
  final scan = BoardScan(c.chess.fen);
  final out = <StuckPiece>[];
  for (final type in const [ch.Chess.BISHOP, ch.Chess.KNIGHT]) {
    for (final sq in _squaresOf(c.chess, c.me, type)) {
      final room = scan.mobility(sq).length;
      if (room > maxRoom) continue;
      out.add(
        StuckPiece(sq, type, room, [
          for (final t in scan.attacksFrom(sq))
            if (c.chess.get(t) case final p?
                when p.color == c.me && p.type == ch.Chess.PAWN)
              t,
        ]),
      );
    }
  }
  out.sort((a, b) => a.room.compareTo(b.room));
  return out;
}

List<Clue> _pieceClues(CallContext c) {
  final scan = BoardScan(c.chess.fen);
  final out = <Clue>[
    for (final s in stuckPieces(c).take(2))
      Clue(
        '${s.label}: ${s.room} ${s.room == 1 ? 'square' : 'squares'} to go to'
        '${s.blockers.isEmpty ? '' : ', your pawn on ${s.blockers.join(' and ')} in the way'}',
        squares: {s.square, ...s.blockers},
      ),
  ];
  String? best;
  var most = -1;
  for (final type in const [
    ch.Chess.KNIGHT,
    ch.Chess.BISHOP,
    ch.Chess.ROOK,
    ch.Chess.QUEEN,
  ]) {
    for (final sq in _squaresOf(c.chess, c.me, type)) {
      final n = scan.mobility(sq).length;
      if (n > most) (best, most) = (sq, n);
    }
  }
  if (best != null) {
    final p = c.chess.get(best)!;
    out.add(
      Clue(
        'Your busiest piece: the ${_typeName(p.type)} on $best, '
        '$most squares',
        squares: {best},
      ),
    );
  }
  return out;
}

CallCheck _checkPiece(Map<String, dynamic>? payload, CallContext c) {
  final sq = payload?['square'] as String?;
  final type = _typeFrom(payload?['type'] as String?);
  if (sq == null || type == null) return CallCheck.quiet;
  final room = (payload?['room'] as num?)?.toInt() ?? 0;
  final count = (payload?['count'] as num?)?.toInt() ?? 1;
  final since = c.plies - ((payload?['ply'] as num?)?.toInt() ?? c.plies);
  final name = _typeName(type);
  final scan = BoardScan(c.chess.fen);
  final here = c.chess.get(sq);
  final stillThere = here != null && here.color == c.me && here.type == type;
  if (stillThere) {
    final now = scan.mobility(sq).length;
    if (now >= room + 3) {
      return CallCheck(
        CallHealth.settled,
        'The pawns moved: your $name on $sq has $now squares now.',
        squares: {sq},
      );
    }
    if (since >= 10) {
      return CallCheck(
        CallHealth.challenged,
        'Your $name on $sq is still boxed in, ${since ~/ 2} moves later.',
        squares: {sq},
      );
    }
    return CallCheck.quiet;
  }
  final left = _squaresOf(c.chess, c.me, type);
  if (left.length < count) {
    return CallCheck(
      CallHealth.settled,
      'Your $name from $sq was traded off. Problem solved another way.',
    );
  }
  final best = left
      .map((s) => (s, scan.mobility(s).length))
      .fold<(String, int)?>(null, (a, b) => a == null || b.$2 > a.$2 ? b : a);
  if (best != null && best.$2 >= room + 3) {
    return CallCheck(
      CallHealth.settled,
      'Your $name got out: from ${best.$1} it reaches ${best.$2} squares.',
      squares: {best.$1},
    );
  }
  return CallCheck(
    CallHealth.challenged,
    'Your $name moved, but still has only ${best?.$2 ?? 0} squares.',
    squares: {?best?.$1},
  );
}

// ---------------------------------------------------------------- rooks

const _seventhNote = 'the 7th rank';

int _seventh(CallContext c) => c.playerIsWhite ? 7 : 2;

List<String> _myPassers(CallContext c) =>
    c.playerIsWhite ? c.h.whitePassedPawns : c.h.blackPassedPawns;

List<String> _theirPassers(CallContext c) =>
    c.playerIsWhite ? c.h.blackPassedPawns : c.h.whitePassedPawns;

List<Clue> _rookClues(CallContext c) {
  final rooks = _squaresOf(c.chess, c.me, ch.Chess.ROOK);
  final semi = c.playerIsWhite
      ? c.h.semiOpenFilesWhite
      : c.h.semiOpenFilesBlack;
  final files = [...c.h.openFiles, ...semi];
  final onFile = rooks.where((r) => files.contains(r[0])).toList();
  final seventh = _seventh(c);
  final theirPawns = [
    for (final sq in _squaresOf(c.chess, c.them, ch.Chess.PAWN))
      if (int.parse(sq[1]) == seventh) sq,
  ];
  final passers = [..._myPassers(c), ..._theirPassers(c)];
  return [
    Clue(
      files.isEmpty
          ? 'No open files yet'
          : 'Files without your pawns: ${files.join(', ')}'
                '${onFile.isEmpty ? ', none has a rook of yours' : ''}',
      squares: {
        for (final f in files)
          for (var r = 1; r <= 8; r++) '$f$r',
      },
      arrows: fileRuns(c.chess, files),
    ),
    Clue(
      'Their pawns still on $_seventhNote: ${theirPawns.length}',
      squares: theirPawns.toSet(),
    ),
    Clue(
      'Your rooks: ${rooks.join(', ')}'
      '${rooks.length == 2 ? (c.h.rooksConnectedFor(c.playerIsWhite) ? ', connected' : ', not connected yet') : ''}',
      squares: rooks,
    ),
    if (passers.isNotEmpty)
      Clue(
        'Passed pawns on the board: ${passers.join(', ')}',
        squares: passers.toSet(),
        arrows: passerRuns(c.chess, passers),
      ),
  ];
}

CallCheck _checkRooks(
  String answer,
  Map<String, dynamic>? payload,
  CallContext c,
) {
  final rooks = _squaresOf(c.chess, c.me, ch.Chess.ROOK);
  if (rooks.isEmpty) {
    return const CallCheck(CallHealth.settled, 'Your rooks are off the board.');
  }
  final since = c.plies - ((payload?['ply'] as num?)?.toInt() ?? c.plies);
  final stale = since >= 16;
  final semi = c.playerIsWhite
      ? c.h.semiOpenFilesWhite
      : c.h.semiOpenFilesBlack;
  final files = {...c.h.openFiles, ...semi};
  CallCheck slow(String what) => CallCheck(
    CallHealth.challenged,
    '${since ~/ 2} moves on, and no rook has $what yet.',
    squares: rooks,
  );
  switch (answer) {
    case 'open_file':
      final on = rooks.where((r) => files.contains(r[0])).firstOrNull;
      if (on != null) {
        return CallCheck(
          CallHealth.settled,
          'Your rook owns the ${on[0]}-file.',
          squares: {on},
          arrows: fileRuns(c.chess, [on[0]]),
        );
      }
      if (files.isEmpty) {
        return const CallCheck(
          CallHealth.challenged,
          'The pawns closed every file again.',
        );
      }
      if (stale) return slow('reached an open file');
    case 'seventh':
      final there = rooks
          .where((r) => int.parse(r[1]) == _seventh(c))
          .firstOrNull;
      if (there != null) {
        return CallCheck(
          CallHealth.settled,
          'Your rook is on $_seventhNote at $there.',
          squares: {there},
        );
      }
      if (stale) return slow('reached $_seventhNote');
    case 'double':
      final queens = _squaresOf(c.chess, c.me, ch.Chess.QUEEN);
      final heavy = [...rooks, ...queens];
      final doubled = heavy
          .map((s) => s[0])
          .where((f) => heavy.where((s) => s[0] == f).length >= 2)
          .firstOrNull;
      if (doubled != null && rooks.any((r) => r[0] == doubled)) {
        return CallCheck(
          CallHealth.settled,
          'Doubled on the $doubled-file.',
          squares: {
            for (final s in heavy)
              if (s[0] == doubled) s,
          },
        );
      }
      if (rooks.length < 2 && queens.isEmpty) {
        return const CallCheck(
          CallHealth.settled,
          'Only one heavy piece left, so no doubling.',
        );
      }
      if (stale) return slow('doubled up');
    case 'behind_passer':
      final passers = [
        for (final p in _myPassers(c)) (p, c.playerIsWhite),
        for (final p in _theirPassers(c)) (p, !c.playerIsWhite),
      ];
      if (passers.isEmpty) {
        return const CallCheck(
          CallHealth.challenged,
          'No passed pawns are left to get behind.',
        );
      }
      for (final (pawn, white) in passers) {
        for (final r in rooks) {
          if (r[0] != pawn[0]) continue;
          final behind = white
              ? int.parse(r[1]) < int.parse(pawn[1])
              : int.parse(r[1]) > int.parse(pawn[1]);
          if (behind) {
            return CallCheck(
              CallHealth.settled,
              'Your rook stands behind the passed pawn on $pawn.',
              squares: {r, pawn},
            );
          }
        }
      }
      if (stale) return slow('got behind a passed pawn');
  }
  return CallCheck.quiet;
}

// -------------------------------------------------------------- endgame

const _center = {'d4', 'e4', 'd5', 'e5'};

/// King steps (diagonals count as one) from [sq] to the four center squares.
int _stepsToCenter(String sq) => _center
    .map(
      (t) => [
        (sq.codeUnitAt(0) - t.codeUnitAt(0)).abs(),
        (int.parse(sq[1]) - int.parse(t[1])).abs(),
      ].reduce((a, b) => a > b ? a : b),
    )
    .reduce((a, b) => a < b ? a : b);

List<String> _weakPawnsOf(CallContext c, ch.Color side) => [
  for (final sq in c.h.weakPawnSquares)
    if (c.chess.get(sq)?.color == side) sq,
];

List<Clue> _endgameClues(CallContext c) {
  final mine = kingSquare(c.chess, c.me);
  final theirs = kingSquare(c.chess, c.them);
  final passers = _myPassers(c);
  final enemy = _theirPassers(c);
  final weak = _weakPawnsOf(c, c.them);
  final myWeak = _weakPawnsOf(c, c.me);
  return [
    if (mine != null && theirs != null)
      Clue(
        'Steps to the center: your king ${_stepsToCenter(mine)}, '
        'theirs ${_stepsToCenter(theirs)}',
        squares: {mine, theirs, ..._center},
      ),
    Clue(
      passers.isEmpty && enemy.isEmpty
          ? 'No passed pawns yet'
          : [
              if (passers.isNotEmpty)
                'Your passed pawns: ${passers.join(', ')}',
              if (enemy.isNotEmpty) 'theirs: ${enemy.join(', ')}',
            ].join('; '),
      squares: {...passers, ...enemy},
      arrows: passerRuns(c.chess, [...passers, ...enemy]),
    ),
    Clue(
      weak.isEmpty && myWeak.isEmpty
          ? 'No weak pawns on either side'
          : [
              if (weak.isNotEmpty) 'Their weak pawns: ${weak.join(', ')}',
              if (myWeak.isNotEmpty) 'yours: ${myWeak.join(', ')}',
            ].join('; '),
      squares: {...weak, ...myWeak},
      arrows: attackArrows(c.chess, weak, c.me, color: ArrowTone.plan),
    ),
  ];
}

CallCheck _checkEndgame(
  String answer,
  Map<String, dynamic>? payload,
  CallContext c,
) {
  final since = c.plies - ((payload?['ply'] as num?)?.toInt() ?? c.plies);
  switch (answer) {
    case 'king':
      final k = kingSquare(c.chess, c.me);
      final theirs = kingSquare(c.chess, c.them);
      if (k == null) return CallCheck.quiet;
      final steps = _stepsToCenter(k);
      if (steps <= 1) {
        return CallCheck(
          CallHealth.settled,
          'Your king made it to the middle ($k).',
          squares: {k},
        );
      }
      if (since >= 8 &&
          theirs != null &&
          _stepsToCenter(theirs) <= 1 &&
          steps >= 3) {
        return CallCheck(
          CallHealth.challenged,
          'Their king got to the center first; yours is $steps steps away.',
          squares: {k, theirs},
        );
      }
    case 'passer':
      final passers = _myPassers(c);
      final far = passers
          .where(
            (p) =>
                c.playerIsWhite ? int.parse(p[1]) >= 6 : int.parse(p[1]) <= 3,
          )
          .firstOrNull;
      if (far != null) {
        return CallCheck(
          CallHealth.settled,
          'Your passed pawn on $far is close to queening.',
          squares: {far},
          arrows: passerRuns(c.chess, [far]),
        );
      }
      if (passers.isEmpty && since >= 10) {
        return CallCheck(
          CallHealth.challenged,
          'Still no passed pawn of yours, ${since ~/ 2} moves later.',
        );
      }
    case 'target':
      final before = {...?(payload?['weak'] as List?)?.cast<String>()};
      final gone = before.where((sq) {
        final p = c.chess.get(sq);
        return p == null || p.color == c.me || p.type != ch.Chess.PAWN;
      }).toList();
      final theirPawns = _squaresOf(c.chess, c.them, ch.Chess.PAWN).length;
      final had = (payload?['pawns'] as num?)?.toInt() ?? theirPawns;
      if (gone.isNotEmpty && theirPawns < had) {
        return CallCheck(
          CallHealth.settled,
          'You picked up the weak pawn on ${gone.first}.',
          squares: {gone.first},
        );
      }
      if (since >= 12) {
        return CallCheck(
          CallHealth.challenged,
          'The weak pawns are still standing after ${since ~/ 2} moves.',
          squares: {
            for (final sq in before)
              if (c.chess.get(sq)?.color == c.them) sq,
          },
        );
      }
  }
  return CallCheck.quiet;
}

String _typeName(ch.PieceType t) => switch (t) {
  ch.Chess.KNIGHT => 'knight',
  ch.Chess.BISHOP => 'bishop',
  ch.Chess.ROOK => 'rook',
  ch.Chess.QUEEN => 'queen',
  ch.Chess.KING => 'king',
  _ => 'pawn',
};

ch.PieceType? _typeFrom(String? name) => switch (name) {
  'knight' => ch.Chess.KNIGHT,
  'bishop' => ch.Chess.BISHOP,
  'rook' => ch.Chess.ROOK,
  'queen' => ch.Chess.QUEEN,
  _ => null,
};

List<Clue> _squareClues(CallContext c) {
  final out = <Clue>[];
  final outposts = c.h.outpostsFor(c.playerIsWhite);
  if (outposts.isNotEmpty) {
    out.add(
      Clue(
        'Enemy pawns can no longer chase a piece from ${outposts.join(', ')}',
        squares: outposts.toSet(),
        arrows: routesTo(c.chess, outposts, c.me),
      ),
    );
  }
  final semi = c.playerIsWhite
      ? c.h.semiOpenFilesWhite
      : c.h.semiOpenFilesBlack;
  final files = [...c.h.openFiles, ...semi];
  if (files.isNotEmpty) {
    out.add(
      Clue(
        'Files without your pawns: ${files.join(', ')}',
        squares: {
          for (final f in files)
            for (var r = 1; r <= 8; r++) '$f$r',
        },
        arrows: fileRuns(c.chess, files),
      ),
    );
  }
  final weak = [
    for (final sq in c.h.weakPawnSquares)
      if (c.chess.get(sq)?.color == c.them) sq,
  ];
  if (weak.isNotEmpty) {
    out.add(
      Clue(
        'Their weak pawns: ${weak.join(', ')}',
        squares: weak.toSet(),
        arrows: attackArrows(c.chess, weak, c.me, color: ArrowTone.plan),
      ),
    );
  }
  return out.take(3).toList();
}

// ------------------------------------------------------------------ checks

/// How the call [q] is faring in the current position.
CallCheck checkCall(QuestState q, CallContext c) {
  final answer = q.answer;
  if (answer == null) return CallCheck.quiet;
  if (c.phase == GamePhase.endgame &&
      (q.id == QuestId.chooseStance || q.id == QuestId.openOrClosed)) {
    return const CallCheck(
      CallHealth.settled,
      'The endgame is here; this call has done its job.',
    );
  }
  return switch (q.id) {
    QuestId.chooseStance => _checkStance(answer, c),
    QuestId.openOrClosed => _checkStructure(answer, c),
    QuestId.strategicSquares => _checkSquare(answer, c),
    QuestId.trapAwareness => const CallCheck(
      CallHealth.settled,
      'You know the trap.',
    ),
    QuestId.kingHome => _checkKing(answer, c),
    QuestId.pawnBreak => _checkBreak(answer, q.payload, c),
    QuestId.pieceToFix => _checkPiece(q.payload, c),
    QuestId.rookPlan => _checkRooks(answer, q.payload, c),
    QuestId.endgamePlan => _checkEndgame(answer, q.payload, c),
  };
}

CallCheck _checkStance(String answer, CallContext c) {
  final onMe = c.onMyKing;
  final onThem = c.onTheirKing;
  final myKing = kingSquare(c.chess, c.me);
  final theirKing = kingSquare(c.chess, c.them);
  final exposed = !c.h.kingSafeFor(c.playerIsWhite) && onMe.length >= 2;
  switch (answer) {
    case 'attack':
      if (exposed) {
        return CallCheck(
          CallHealth.challenged,
          '${onMe.length} enemy pieces are now lined up on your own king.',
          squares: {?myKing},
          arrows: onMe,
        );
      }
    case 'defend':
      if (c.settledDelta >= 3 && onMe.isEmpty) {
        return CallCheck(
          CallHealth.challenged,
          'You are up ${c.settledDelta} and nothing is aimed at your king.',
          squares: {?myKing},
        );
      }
      if (onThem.length >= 2 && !c.h.kingSafeFor(!c.playerIsWhite)) {
        return CallCheck(
          CallHealth.challenged,
          'Their king is exposed and ${onThem.length} of your pieces '
          'point at it.',
          squares: {?theirKing},
          arrows: onThem,
        );
      }
    case 'strategic':
      if (exposed) {
        return CallCheck(
          CallHealth.challenged,
          '${onMe.length} enemy pieces are lined up on your king.',
          squares: {?myKing},
          arrows: onMe,
        );
      }
      if (onThem.length >= 2 && !c.h.kingSafeFor(!c.playerIsWhite)) {
        return CallCheck(
          CallHealth.challenged,
          'Their king is exposed and ${onThem.length} of your pieces '
          'point at it.',
          squares: {?theirKing},
          arrows: onThem,
        );
      }
  }
  return CallCheck.quiet;
}

CallCheck _checkStructure(String answer, CallContext c) {
  final called = switch (answer) {
    'open' => PositionCharacter.open,
    'closed' => PositionCharacter.closed,
    'semi_open' => PositionCharacter.semiOpen,
    _ => null,
  };
  final now = c.h.character;
  if (called == null || now == PositionCharacter.unknown || now == called) {
    return CallCheck.quiet;
  }
  final locked = lockedPawnPairs(c.chess);
  final what = switch (now) {
    PositionCharacter.open =>
      'Pawns have come off: open files on ${c.h.openFiles.join(', ')}.',
    PositionCharacter.closed => 'The center pawns have locked up.',
    _ => 'The center is half open now.',
  };
  return CallCheck(
    CallHealth.challenged,
    'Since your call: $what',
    squares: {
      for (final (a, b) in locked) ...[a, b],
      for (final f in c.h.openFiles)
        for (var r = 1; r <= 8; r++) '$f$r',
    },
  );
}

CallCheck _checkSquare(String answer, CallContext c) {
  if (answer.startsWith('outpost_')) {
    final sq = answer.substring(8);
    final p = c.chess.get(sq);
    if (p != null && p.color == c.me && p.type != ch.Chess.PAWN) {
      return CallCheck(
        CallHealth.settled,
        'You planted a piece on $sq.',
        squares: {sq},
      );
    }
    if (!c.h.outpostsFor(c.playerIsWhite).contains(sq)) {
      return CallCheck(
        CallHealth.challenged,
        '$sq is no longer safe from enemy pawns.',
        squares: {sq},
      );
    }
    return CallCheck.quiet;
  }
  if (answer.startsWith('file_')) {
    final f = answer.substring(5);
    final semi = c.playerIsWhite
        ? c.h.semiOpenFilesWhite
        : c.h.semiOpenFilesBlack;
    final file = {for (var r = 1; r <= 8; r++) '$f$r'};
    if (!c.h.openFiles.contains(f) && !semi.contains(f)) {
      return CallCheck(
        CallHealth.challenged,
        'Your own pawn is back on the $f-file.',
        squares: file,
      );
    }
    for (final sq in file) {
      final p = c.chess.get(sq);
      if (p != null && p.color == c.me && p.type == ch.Chess.ROOK) {
        return CallCheck(
          CallHealth.settled,
          'Your rook owns the $f-file.',
          squares: file,
          arrows: fileRuns(c.chess, [f]),
        );
      }
    }
  }
  return CallCheck.quiet;
}

CallCheck _checkKing(String answer, CallContext c) {
  final king = kingSquare(c.chess, c.me);
  if (king == null) return CallCheck.quiet;
  final home = king[1] == (c.playerIsWhite ? '1' : '8');
  final short = home && 'gh'.contains(king[0]);
  final long = home && 'abc'.contains(king[0]);
  final fen = c.chess.fen.split(' ');
  final rights = fen.length > 2 ? fen[2] : '-';
  final canShort = rights.contains(c.playerIsWhite ? 'K' : 'k');
  final canLong = rights.contains(c.playerIsWhite ? 'Q' : 'q');
  switch (answer) {
    case 'short' || 'long':
      final wantShort = answer == 'short';
      if (wantShort ? short : long) {
        final aimed = _aimedAtWing(
          c,
          wantShort ? const ['f', 'g', 'h'] : const ['a', 'b', 'c'],
        );
        if (aimed.length >= 3) {
          return CallCheck(
            CallHealth.challenged,
            '${aimed.length} enemy pieces now aim at your king\'s side.',
            squares: {king},
            arrows: aimed,
          );
        }
        return CallCheck(
          CallHealth.settled,
          'Your king is castled ${wantShort ? 'short' : 'long'}.',
          squares: {king},
        );
      }
      if (short || long) {
        return CallCheck(
          CallHealth.settled,
          'Your king went to the other side.',
          squares: {king},
        );
      }
      if (!(wantShort ? canShort : canLong)) {
        return CallCheck(
          CallHealth.challenged,
          'You can no longer castle ${wantShort ? 'short' : 'long'}.',
          squares: {king},
        );
      }
    case 'center':
      if (short || long) {
        return CallCheck(
          CallHealth.settled,
          'You castled after all.',
          squares: {king},
        );
      }
      final file = king[0];
      if (c.h.openFiles.contains(file)) {
        return CallCheck(
          CallHealth.challenged,
          'The $file-file opened with your king still on it.',
          squares: {for (var r = 1; r <= 8; r++) '$file$r'},
          arrows: fileRuns(c.chess, [file]),
        );
      }
  }
  return CallCheck.quiet;
}

CallCheck _checkBreak(
  String answer,
  Map<String, dynamic>? payload,
  CallContext c,
) {
  final files = _wings[answer];
  if (files == null) return CallCheck.quiet;
  final before = {...?(payload?['open'] as List?)?.cast<String>()};
  final semi = c.playerIsWhite
      ? c.h.semiOpenFilesWhite
      : c.h.semiOpenFilesBlack;
  final opened = [
    for (final f in {...c.h.openFiles, ...semi})
      if (files.contains(f) && !before.contains(f)) f,
  ];
  if (opened.isNotEmpty) {
    return CallCheck(
      CallHealth.settled,
      'The break happened: the ${opened.first}-file is open for you now.',
      squares: {for (var r = 1; r <= 8; r++) '${opened.first}$r'},
      arrows: fileRuns(c.chess, [opened.first]),
    );
  }
  if (lockedPawnPairs(c.chess).isEmpty) {
    return const CallCheck(
      CallHealth.challenged,
      'The center is no longer locked; the structure changed.',
    );
  }
  final pushable = [
    for (final sq in _squaresOf(c.chess, c.me, ch.Chess.PAWN))
      if (files.contains(sq[0]) && _canPush(c, sq)) sq,
  ];
  if (pushable.isEmpty) {
    return CallCheck(
      CallHealth.challenged,
      'None of your pawns on the $answer can move forward any more.',
      squares: {
        for (final sq in _squaresOf(c.chess, c.me, ch.Chess.PAWN))
          if (files.contains(sq[0])) sq,
      },
    );
  }
  return CallCheck.quiet;
}

// ----------------------------------------------------------------- helpers

/// Pawns standing nose to nose on the c–f files: (white, black).
List<(String, String)> lockedPawnPairs(ch.Chess chess) {
  final out = <(String, String)>[];
  for (final f in 'cdef'.split('')) {
    for (var r = 2; r <= 6; r++) {
      final w = chess.get('$f$r');
      final b = chess.get('$f${r + 1}');
      if (w != null &&
          b != null &&
          w.type == ch.Chess.PAWN &&
          b.type == ch.Chess.PAWN &&
          w.color == ch.Color.WHITE &&
          b.color == ch.Color.BLACK) {
        out.add(('$f$r', '$f${r + 1}'));
      }
    }
  }
  return out;
}

/// Knights, bishops, rooks and queens of [side].
int piecesLeft(ch.Chess chess, ch.Color side) => [
  ch.Chess.KNIGHT,
  ch.Chess.BISHOP,
  ch.Chess.ROOK,
  ch.Chess.QUEEN,
].fold(0, (n, t) => n + _count(chess, side, t));

int _count(ch.Chess chess, ch.Color side, ch.PieceType type) =>
    _squaresOf(chess, side, type).length;

Set<String> _squaresOf(ch.Chess chess, ch.Color side, ch.PieceType type) => {
  for (final f in 'abcdefgh'.split(''))
    for (var r = 1; r <= 8; r++)
      if (chess.get('$f$r') case final p?
          when p.color == side && p.type == type)
        '$f$r',
};

Set<String> _minorSquares(ch.Chess chess, ch.Color side) => {
  ..._squaresOf(chess, side, ch.Chess.KNIGHT),
  ..._squaresOf(chess, side, ch.Chess.BISHOP),
};

String _pieces(int n) => n == 1 ? 'piece' : 'pieces';
