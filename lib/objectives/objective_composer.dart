import 'package:chess/chess.dart' as ch;

import 'package:chessx/game/game_phase.dart';
import 'package:chessx/objectives/models.dart';
import 'package:chessx/objectives/position_heuristics.dart';

/// Builds the player's objective list. Sources, in priority order:
/// the opening plan (from book tags), calls, and the position.
/// `done` is read off the board wherever that is possible.
class ObjectiveComposer {
  List<ObjectiveItem> compose({
    required GamePhase phase,
    required PositionHeuristics h,
    required ch.Chess chess,
    required bool playerIsWhite,
    required PlayerStance stance,
    required OpeningPlan? plan,
    required PositionCharacter? playerCharacterCall,
    required List<OpeningTag> openingTags,
    Map<QuestId, QuestState> quests = const {},
    int? settledDelta,
    OpeningTrap? activeTrap,
  }) {
    final b = _Board(chess, playerIsWhite);
    final delta = settledDelta ?? h.materialDeltaFor(playerIsWhite);
    final character = playerCharacterCall ?? h.character;
    final items = <ObjectiveItem>[
      if (activeTrap != null &&
          quests[QuestId.trapAwareness]?.status != QuestStatus.answered)
        ObjectiveItem(
          id: ObjectiveId.avoidTrap,
          done: false,
          detail: activeTrap.rationale.isEmpty ? null : activeTrap.rationale,
        ),
      ...switch (phase) {
        GamePhase.opening => _opening(
          h,
          b,
          plan ?? OpeningPlan.center,
          openingTags,
        ),
        GamePhase.middlegame => _middlegame(h, b, stance, character),
        GamePhase.endgame => _endgame(h, b),
      },
      ..._fromDecisions(b, quests, delta),
      if (phase == GamePhase.middlegame) ..._minorPieces(b),
    ];

    final seen = <ObjectiveId>{};
    return [
      for (final o in items)
        if (seen.add(o.id)) o,
    ];
  }

  // ---------------------------------------------------------------- opening

  List<ObjectiveItem> _opening(
    PositionHeuristics h,
    _Board b,
    OpeningPlan plan,
    List<OpeningTag> tags,
  ) {
    final me = b.white;
    final dev = h.minorsDevelopedFor(me);
    final theirDev = h.minorsDevelopedFor(!me);
    final develop = ObjectiveItem(
      id: ObjectiveId.developMinors,
      done: dev >= 4 || (dev >= 3 && !h.canCastleFor(me)),
      detail: 'You $dev/4 · them $theirDev/4',
    );
    final castle = ObjectiveItem(
      id: ObjectiveId.castleKingSafety,
      done: b.castled,
      detail: b.castled
          ? 'King tucked away'
          : h.canCastleFor(me)
          ? 'Castling is still available'
          : 'Castling rights are gone — keep the king covered',
    );
    final center = ObjectiveItem(
      id: ObjectiveId.fightForCenter,
      done: b.ownPawnOnAny(const ['d4', 'e4', 'd5', 'e5']),
    );
    final delta = h.materialDeltaFor(me);

    return switch (plan) {
      OpeningPlan.aggro => [
        develop,
        ObjectiveItem(
          id: ObjectiveId.openLinesToKing,
          done: b.linesOpenNearEnemyKing(h),
          detail: delta < 0
              ? 'You are ${-delta} down — speed is your compensation'
              : null,
        ),
        castle,
        center,
      ],
      OpeningPlan.defend => [
        castle,
        if (delta > 0 || tags.contains(OpeningTag.gambit))
          ObjectiveItem(
            id: ObjectiveId.holdMaterial,
            done: delta >= 0,
            detail: delta > 0
                ? 'Up $delta — keep it only if it is safe'
                : delta == 0
                ? 'Material is level — just finish developing'
                : 'Down ${-delta} — win it back or get play for it',
          ),
        develop,
        ObjectiveItem(
          id: ObjectiveId.tradeAttackers,
          done: !b.enemyHasQueen,
          detail: b.enemyHasQueen
              ? 'Their queen is the main attacker'
              : 'Queens are off',
        ),
      ],
      OpeningPlan.counter => [
        develop,
        ObjectiveItem(id: ObjectiveId.strikeCenter, done: b.struckCenter(h)),
        castle,
      ],
      OpeningPlan.center => [center, develop, castle],
      OpeningPlan.maneuver => [
        develop,
        castle,
        ObjectiveItem(
          id: ObjectiveId.prepareBreak,
          done: b.madeBreak,
          detail: me
              ? 'Typical breaks: c4, f4, e4'
              : 'Typical breaks: …c5, …f5, …e5',
        ),
      ],
    };
  }

  // ------------------------------------------------------------- middlegame

  List<ObjectiveItem> _middlegame(
    PositionHeuristics h,
    _Board b,
    PlayerStance stance,
    PositionCharacter character,
  ) {
    final me = b.white;
    final out = <ObjectiveItem>[];

    switch (stance) {
      case PlayerStance.attack:
        out
          ..add(
            ObjectiveItem(
              id: ObjectiveId.openLinesToKing,
              done: b.linesOpenNearEnemyKing(h),
            ),
          )
          ..add(ObjectiveItem(id: ObjectiveId.pawnStorm, done: b.stormStarted));
      case PlayerStance.defend:
        out
          ..add(
            ObjectiveItem(
              id: ObjectiveId.respectKingSafety,
              done: h.kingSafeFor(me),
            ),
          )
          ..add(
            ObjectiveItem(
              id: ObjectiveId.tradeAttackers,
              done: !b.enemyHasQueen,
            ),
          );
      case PlayerStance.strategic:
      case PlayerStance.undecided:
        break;
    }

    if (character == PositionCharacter.closed) {
      out
        ..add(ObjectiveItem(id: ObjectiveId.prepareBreak, done: b.madeBreak))
        ..add(
          ObjectiveItem(
            id: ObjectiveId.preferKnightsClosed,
            done: b.count(ch.Chess.KNIGHT) >= b.count(ch.Chess.BISHOP),
            detail: 'Closed center — knights often outshine bishops',
          ),
        );
    }

    if (h.openFiles.isNotEmpty) {
      out.add(
        ObjectiveItem(
          id: ObjectiveId.controlFiles,
          done: b.heavyPieceOnFile(h.openFiles),
          detail: 'Open files: ${h.openFiles.join(", ")}',
        ),
      );
    } else if (character != PositionCharacter.closed) {
      out.add(ObjectiveItem(id: ObjectiveId.openFiles, done: false));
    }

    final outposts = h.outpostsFor(me);
    if (outposts.isNotEmpty) {
      out.add(
        ObjectiveItem(
          id: ObjectiveId.claimOutposts,
          done: b.knightOnAny(outposts),
          detail: 'Holes: ${outposts.take(4).join(", ")}',
        ),
      );
    }

    final weak = b.ownWeakPawns(h);
    if (weak.isNotEmpty || stance == PlayerStance.defend) {
      out.add(
        ObjectiveItem(
          id: ObjectiveId.protectWeaknesses,
          done: weak.isEmpty,
          detail: weak.isEmpty ? null : 'Isolated: ${weak.take(3).join(", ")}',
        ),
      );
    }

    out.add(
      ObjectiveItem(
        id: ObjectiveId.connectRooks,
        done: h.rooksConnectedFor(me),
      ),
    );

    final delta = h.materialDeltaFor(me);
    if (delta >= 3) {
      out.add(
        ObjectiveItem(
          id: ObjectiveId.liquidateWhenAhead,
          done: false,
          detail: 'Up $delta: liquidate. Trade pieces, not pawns.',
        ),
      );
    }
    return out;
  }

  // ---------------------------------------------------------------- endgame

  List<ObjectiveItem> _endgame(PositionHeuristics h, _Board b) {
    final me = b.white;
    final passers = me ? h.whitePassedPawns : h.blackPassedPawns;
    return [
      ObjectiveItem(id: ObjectiveId.activateKing, done: b.kingActive),
      ObjectiveItem(
        id: ObjectiveId.pushPassedPawns,
        done: b.passerAdvanced(passers),
        detail: passers.isEmpty
            ? 'Create a passed pawn'
            : 'Passed: ${passers.join(", ")}',
      ),
      if (h.materialDeltaFor(me) >= 2)
        const ObjectiveItem(
          id: ObjectiveId.liquidateWhenAhead,
          done: false,
          detail: 'Trade into a winning pawn ending when safe',
        ),
    ];
  }

  // -------------------------------------------------------------- decisions

  /// Each answered call becomes a concrete objective, shown only
  /// while it still applies.
  /// Automatic read of your minor pieces: a hemmed-in bishop, a bishop with
  /// no rival, a knight on the rim. Each line names the piece and disappears
  /// once that piece is gone.
  List<ObjectiveItem> _minorPieces(_Board b) {
    final out = <ObjectiveItem>[];
    for (final sq in b.bishops(mine: true)) {
      final light = _Board.isLight(sq);
      final color = light ? 'light' : 'dark';
      final same = b.centerPawns(light: light);
      final other = b.centerPawns(light: !light);
      if (same >= 3 && same > other) {
        out.add(
          ObjectiveItem(
            id: ObjectiveId.tradeBadBishop,
            done: false,
            detail:
                'Your $sq bishop is stuck behind pawns on $color squares. '
                'Trade it, or bring it outside the chain.',
          ),
        );
      } else if (same <= 1 &&
          !b.bishops(mine: false).any((s) => _Board.isLight(s) == light)) {
        out.add(
          ObjectiveItem(
            id: ObjectiveId.keepGoodBishop,
            done: true,
            detail:
                'Your $sq bishop has no rival on $color squares. '
                'Don\'t trade it cheaply.',
          ),
        );
      }
    }
    final rim = b.rimKnights;
    if (rim.isNotEmpty) {
      out.add(
        ObjectiveItem(
          id: ObjectiveId.rerouteKnight,
          done: false,
          detail: 'Knight on ${rim.first} sees few squares. Bring it closer.',
        ),
      );
    }
    return out.take(2).toList();
  }

  List<ObjectiveItem> _fromDecisions(
    _Board b,
    Map<QuestId, QuestState> quests,
    int delta,
  ) {
    final out = <ObjectiveItem>[];

    final squares = quests[QuestId.strategicSquares];
    final picked =
        (squares?.payload?['squares'] as List?)?.cast<String>() ??
        const <String>[];
    if (squares?.status == QuestStatus.answered && picked.isNotEmpty) {
      final file =
          picked.length == 8 && picked.every((s) => s[0] == picked.first[0]);
      out.add(
        ObjectiveItem(
          id: ObjectiveId.fightForSquares,
          done: file
              ? b.heavyPieceOnFile([picked.first[0]])
              : b.pieceOnAny(picked),
          detail: squares!.payload?['label'] as String? ?? picked.join(' '),
        ),
      );
    }
    return out;
  }
}

/// Board queries from the player's side.
class _Board {
  _Board(this.chess, this.white);

  final ch.Chess chess;
  final bool white;

  ch.Color get _me => white ? ch.Color.WHITE : ch.Color.BLACK;
  ch.Color get _them => white ? ch.Color.BLACK : ch.Color.WHITE;

  bool _is(String sq, ch.PieceType type, ch.Color color) {
    final p = chess.get(sq);
    return p != null && p.type == type && p.color == color;
  }

  Iterable<String> get _squares sync* {
    for (final f in 'abcdefgh'.split('')) {
      for (var r = 1; r <= 8; r++) {
        yield '$f$r';
      }
    }
  }

  String? _find(ch.PieceType type, ch.Color color) {
    for (final sq in _squares) {
      if (_is(sq, type, color)) return sq;
    }
    return null;
  }

  int count(ch.PieceType type) =>
      _squares.where((s) => _is(s, type, _me)).length;

  bool ownPawnOnAny(List<String> sqs) =>
      sqs.any((s) => _is(s, ch.Chess.PAWN, _me));

  bool pieceOnAny(List<String> sqs) => sqs.any((s) {
    final p = chess.get(s);
    return p != null && p.color == _me && p.type != ch.Chess.PAWN;
  });

  bool knightOnAny(List<String> sqs) =>
      sqs.any((s) => _is(s, ch.Chess.KNIGHT, _me));

  bool heavyPieceOnFile(List<String> files) => files.any(
    (f) => [for (var r = 1; r <= 8; r++) '$f$r']
        .any((s) => _is(s, ch.Chess.ROOK, _me) || _is(s, ch.Chess.QUEEN, _me)),
  );

  bool get enemyHasQueen => _find(ch.Chess.QUEEN, _them) != null;

  bool get castled {
    final k = _find(ch.Chess.KING, _me);
    if (k == null) return false;
    final home = white ? '1' : '8';
    return k[1] == home &&
        (k[0] == 'g' || k[0] == 'h' || k[0] == 'b' || k[0] == 'c');
  }

  /// A file next to their king is open or half-open for us.
  bool linesOpenNearEnemyKing(PositionHeuristics h) {
    final k = _find(ch.Chess.KING, _them);
    if (k == null) return false;
    final kf = k.codeUnitAt(0);
    final mine = {
      ...h.openFiles,
      ...(white ? h.semiOpenFilesWhite : h.semiOpenFilesBlack),
    };
    for (var d = -1; d <= 1; d++) {
      final f = String.fromCharCode(kf + d);
      if (mine.contains(f)) return true;
    }
    return false;
  }

  /// A central file opened for us, or a pawn of ours is in contact on rank 5/4.
  bool struckCenter(PositionHeuristics h) {
    final mine = {
      ...h.openFiles,
      ...(white ? h.semiOpenFilesWhite : h.semiOpenFilesBlack),
    };
    if (mine.contains('d') || mine.contains('e') || mine.contains('c')) {
      return true;
    }
    final rank = white ? '5' : '4';
    return ['c', 'd', 'e', 'f'].any((f) => _is('$f$rank', ch.Chess.PAWN, _me));
  }

  bool get madeBreak {
    final ranks = white ? ['4', '5'] : ['5', '4'];
    return [
      'c',
      'f',
    ].any((f) => ranks.any((r) => _is('$f$r', ch.Chess.PAWN, _me)));
  }

  /// Two of our pawns advanced on their king's wing.
  bool get stormStarted {
    final k = _find(ch.Chess.KING, _them);
    if (k == null) return false;
    final files = k.codeUnitAt(0) >= 'e'.codeUnitAt(0)
        ? ['f', 'g', 'h']
        : ['a', 'b', 'c'];
    final ranks = white ? ['4', '5', '6'] : ['5', '4', '3'];
    var n = 0;
    for (final f in files) {
      if (ranks.any((r) => _is('$f$r', ch.Chess.PAWN, _me))) n++;
    }
    return n >= 2;
  }

  static bool isLight(String s) =>
      (s.codeUnitAt(0) - 97 + int.parse(s[1])) % 2 == 0;

  List<String> bishops({required bool mine}) => [
    for (final s in _squares)
      if (_is(s, ch.Chess.BISHOP, mine ? _me : _them)) s,
  ];

  /// Own c–f pawns standing on squares of that color.
  int centerPawns({required bool light}) => _squares
      .where(
        (s) =>
            'cdef'.contains(s[0]) &&
            _is(s, ch.Chess.PAWN, _me) &&
            isLight(s) == light,
      )
      .length;

  List<String> get rimKnights => [
    for (final s in _squares)
      if ((s[0] == 'a' || s[0] == 'h') && _is(s, ch.Chess.KNIGHT, _me)) s,
  ];

  /// Non-pawn, non-king pieces on the board, both sides.
  int get piecesLeft => _squares.where((s) {
    final p = chess.get(s);
    return p != null && p.type != ch.Chess.PAWN && p.type != ch.Chess.KING;
  }).length;

  List<String> ownWeakPawns(PositionHeuristics h) =>
      h.weakPawnSquares.where((s) => _is(s, ch.Chess.PAWN, _me)).toList();

  bool get kingActive {
    final k = _find(ch.Chess.KING, _me);
    if (k == null) return false;
    final r = int.parse(k[1]);
    return white ? r >= 3 : r <= 6;
  }

  bool passerAdvanced(List<String> passers) =>
      passers.any((s) => white ? int.parse(s[1]) >= 5 : int.parse(s[1]) <= 4);
}
