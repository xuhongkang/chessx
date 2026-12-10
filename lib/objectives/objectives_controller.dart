import 'package:flutter/foundation.dart';
import 'package:uuid/uuid.dart';

import 'package:chess/chess.dart' as ch;

import 'package:chessx/coach/coach_cast.dart';
import 'package:chessx/game/game_phase.dart';
import 'package:chessx/objectives/call_reader.dart';
import 'package:chessx/objectives/models.dart';
import 'package:chessx/objectives/objective_composer.dart';
import 'package:chessx/objectives/objectives_store.dart';
import 'package:chessx/objectives/position_heuristics.dart';
import 'package:chessx/objectives/quest_catalog.dart';
import 'package:chessx/objectives/quest_trigger_bus.dart';
import 'package:chessx/openings/opening_repository.dart';
import 'package:chessx/tactics/move_insight.dart';

/// Per-game harness state owned by [GameSession].
class ObjectivesController extends ChangeNotifier {
  ObjectivesController({
    required this.store,
    ObjectiveComposer? composer,
    QuestTriggerBus? triggers,
  }) : composer = composer ?? ObjectiveComposer(),
       triggers = triggers ?? QuestTriggerBus();

  final ObjectivesStore store;
  final ObjectiveComposer composer;
  final QuestTriggerBus triggers;

  String gameId = const Uuid().v4();
  PlayerStance stance = PlayerStance.undecided;
  PositionCharacter? playerCharacterCall;
  Map<QuestId, QuestState> quests = {};
  QuestId? activeQuest;

  /// True when the player opened [activeQuest] themselves (vs. it unlocking).
  bool activeFromUser = false;

  /// When false, unlocked quests wait as pending instead of opening.
  bool autoOpen = true;

  /// The calls this game can bring up, in shelf order (set per coach and
  /// level, see [callsFor]).
  List<QuestId> callSet = defaultCalls;

  /// How deep the clues go.
  CoachLevel level = CoachLevel.club;

  bool _playerIsWhite = true;
  List<ObjectiveItem> objectives = [];
  PositionHeuristics? heuristics;
  OpeningTrap? activeTrap;

  /// Book plan tags for the deepest book position reached (kept out of book).
  PlanInfo? planInfo;

  /// Plan the player would get by playing a hovered book card.
  ({String san, PlanInfo info})? planPreview;

  /// Why each decision unlocked (shown on its card).
  Map<QuestId, String> questReasons = {};

  /// How each answered call is faring on the board (see [checkCall]).
  Map<QuestId, CallCheck> callChecks = {};

  /// Challenge notes the player has already looked at and kept their call.
  Map<QuestId, String> _keptDespite = {};

  /// Material edge for the player once pending captures are resolved
  /// (so a half-finished exchange doesn't read as an imbalance).
  int settledDelta = 0;

  /// Objectives that flipped to done on the latest refresh.
  Set<ObjectiveId> completedNow = {};
  bool _primed = false;
  GamePhase _phase = GamePhase.opening;
  int _plies = 0;
  ch.Chess? _chess;
  List<OpeningTag> openingTags = [];
  OpeningLine? currentLine;

  /// Deepest named book line reached this game (survives leaving book).
  OpeningLine? lastBookLine;

  /// The player's book plan, if the game has touched the book.
  OpeningPlan? get plan => planInfo?.forSide(_playerIsWhite);

  /// Chosen stance, or the one the book plan implies.
  PlayerStance get effectiveStance => stance != PlayerStance.undecided
      ? stance
      : (plan?.stance ?? PlayerStance.undecided);

  bool get playerIsWhite => _playerIsWhite;

  void setPlanPreview(String? san, PlanInfo? info) {
    final next = san == null || info == null ? null : (san: san, info: info);
    if (next?.san == planPreview?.san && next?.info == planPreview?.info) {
      return;
    }
    planPreview = next;
    notifyListeners();
  }

  bool get questsEnabled => store.questsEnabled;

  set questsEnabled(bool value) {
    store.questsEnabled = value;
    store.save();
    if (!value) {
      _parkActive();
    }
    notifyListeners();
  }

  /// Unlocked but undecided quests (glowing on the calls shelf).
  List<QuestState> get revisitQuests => quests.values
      .where(
        (q) =>
            q.status == QuestStatus.skipped || q.status == QuestStatus.pending,
      )
      .toList();

  Future<void> beginGame({PlayerStance? seedStance}) async {
    gameId = const Uuid().v4();
    settledDelta = 0;
    stance = seedStance ?? PlayerStance.undecided;
    playerCharacterCall = null;
    quests = {};
    questReasons = {};
    callChecks = {};
    _keptDespite = {};
    planInfo = null;
    planPreview = null;
    completedNow = {};
    _primed = false;
    activeQuest = null;
    activeFromUser = false;
    objectives = [];
    heuristics = null;
    activeTrap = null;
    openingTags = [];
    currentLine = null;
    lastBookLine = null;
    store.lastGameId = gameId;
    await store.save();
    notifyListeners();
  }

  void refresh({
    required ch.Chess chess,
    required GamePhase phase,
    required bool playerIsWhite,
    required List<String> uciMoves,
    required OpeningRepository openings,
  }) {
    final h = analyzePosition(chess);
    heuristics = h;
    _playerIsWhite = playerIsWhite;

    currentLine = openings.currentLine(uciMoves);
    lastBookLine = openings.deepestLine(uciMoves) ?? lastBookLine;
    openingTags = openings.tagsFor(uciMoves);
    planInfo = openings.planFor(uciMoves) ?? planInfo;
    planPreview = null;
    activeTrap = openings.trapFor(uciMoves) ?? openings.trapAmongNext(uciMoves);
    _phase = phase;
    _chess = chess;
    _plies = uciMoves.length;
    final gain = pendingCaptureGain(chess.fen);
    final playerToMove = (chess.turn == ch.Color.WHITE) == playerIsWhite;
    settledDelta =
        h.materialDeltaFor(playerIsWhite) + (playerToMove ? gain : -gain);

    _expireStale(h);
    _recompose();
    _checkCalls();

    if (activeQuest == null && questsEnabled) {
      final next = triggers.nextQuest(
        phase: phase,
        h: h,
        chess: chess,
        playerIsWhite: playerIsWhite,
        quests: quests,
        questsEnabled: questsEnabled,
        allowed: callSet.toSet(),
        settledDelta: settledDelta,
        trapAhead: _trapThreatensPlayer(activeTrap) ? activeTrap : null,
      );
      if (next != null) {
        questReasons = {...questReasons, next.id: next.reason};
        _unlock(next.id);
      }
    }
    notifyListeners();
  }

  /// Waiting decisions whose moment has passed fade out instead of lingering
  /// (e.g. a key-square call once there are no outposts or open files left).
  void _expireStale(PositionHeuristics h) {
    for (final q in quests.values.toList()) {
      final waiting =
          q.status == QuestStatus.pending || q.status == QuestStatus.skipped;
      if (!waiting || isRelevant(q.id, h)) continue;
      quests = {...quests, q.id: q.copyWith(status: QuestStatus.expired)};
    }
  }

  /// Whether decision [id] still matters in the current position.
  bool isRelevant(QuestId id, [PositionHeuristics? heur]) {
    final h = heur ?? heuristics;
    if (h == null) return true;
    final me = _playerIsWhite;
    return switch (id) {
      QuestId.chooseStance ||
      QuestId.openOrClosed => _phase != GamePhase.endgame,
      QuestId.strategicSquares =>
        _phase != GamePhase.endgame &&
            (h.outpostsFor(me).isNotEmpty ||
                h.openFiles.isNotEmpty ||
                (me ? h.semiOpenFilesWhite : h.semiOpenFilesBlack).isNotEmpty),
      QuestId.trapAwareness => _trapThreatensPlayer(activeTrap),
      QuestId.kingHome => _phase == GamePhase.opening && h.canCastleFor(me),
      QuestId.pawnBreak =>
        _phase != GamePhase.endgame &&
            _chess != null &&
            lockedPawnPairs(_chess!).isNotEmpty,
      QuestId.pieceToFix =>
        _phase != GamePhase.endgame &&
            _callContext != null &&
            stuckPieces(_callContext!).isNotEmpty,
      QuestId.rookPlan =>
        _phase != GamePhase.opening &&
            _chess != null &&
            piecesOf(_chess!, me, ch.Chess.ROOK) > 0,
      QuestId.endgamePlan => _phase == GamePhase.endgame,
    };
  }

  bool _trapThreatensPlayer(OpeningTrap? trap) {
    if (trap == null) return false;
    final side = trap.forSide.toLowerCase();
    return side == 'either' || side == (_playerIsWhite ? 'white' : 'black');
  }

  /// Rebuilds objectives from the last position (also after decisions).
  void _recompose() {
    final chess = _chess;
    final h = heuristics;
    if (chess == null || h == null) return;
    final before = {for (final o in objectives) o.id: o.done};
    objectives = composer.compose(
      phase: _phase,
      h: h,
      chess: chess,
      playerIsWhite: _playerIsWhite,
      stance: effectiveStance,
      plan: plan,
      playerCharacterCall: playerCharacterCall,
      openingTags: openingTags,
      quests: quests,
      settledDelta: settledDelta,
      activeTrap: _trapThreatensPlayer(activeTrap) ? activeTrap : null,
    );
    completedNow = _primed
        ? {
            for (final o in objectives)
              if (o.done && before[o.id] == false) o.id,
          }
        : {};
    _primed = true;
  }

  CallContext? get _callContext {
    final chess = _chess;
    final h = heuristics;
    if (chess == null || h == null) return null;
    return CallContext(
      chess: chess,
      h: h,
      playerIsWhite: _playerIsWhite,
      phase: _phase,
      settledDelta: settledDelta,
      level: level,
      plies: _plies,
    );
  }

  /// Board facts for deciding [id]. Neutral: they never rank the options.
  List<Clue> cluesFor(QuestId id) {
    final c = _callContext;
    return c == null ? const [] : readClues(id, c);
  }

  void _checkCalls() {
    final c = _callContext;
    if (c == null) return;
    callChecks = {
      for (final q in quests.values)
        if (q.answer != null) q.id: checkCall(q, c),
    };
  }

  /// The board argues with this call and the player hasn't looked yet.
  bool isChallenged(QuestId id) {
    final check = callChecks[id];
    return check != null &&
        check.health == CallHealth.challenged &&
        _keptDespite[id] != check.note;
  }

  List<QuestId> get challengedCalls => [
    for (final id in callSet)
      if (isChallenged(id)) id,
  ];

  /// "Keep": the player saw the challenge and stands by the call.
  void keepCall(QuestId id) {
    final note = callChecks[id]?.note;
    if (note == null) return;
    _keptDespite = {..._keptDespite, id: note};
    notifyListeners();
  }

  /// A quest became relevant: open it, or leave it glowing on the shelf.
  void unlock(QuestId id) {
    _unlock(id);
    notifyListeners();
  }

  void _unlock(QuestId id) {
    if (autoOpen && activeQuest == null) {
      _activate(id, fromUser: false);
    } else {
      quests = {...quests, id: QuestState(id: id, status: QuestStatus.pending)};
    }
  }

  void _activate(QuestId id, {required bool fromUser}) {
    if (activeQuest != null && activeQuest != id) _parkActive();
    activeQuest = id;
    activeFromUser = fromUser;
    final existing = quests[id];
    quests = {
      ...quests,
      id: QuestState(
        id: id,
        status: QuestStatus.active,
        answer: existing?.answer,
        payload: existing?.payload,
      ),
    };
  }

  /// Player opens a quest from the shelf (to decide, or to rethink).
  void revisit(QuestId id) {
    _activate(id, fromUser: true);
    notifyListeners();
  }

  /// Puts the open quest back: answered ones keep their answer.
  void _parkActive() {
    final id = activeQuest;
    if (id == null) return;
    final s = quests[id];
    quests = {
      ...quests,
      id: s?.answer != null
          ? s!.copyWith(status: QuestStatus.answered)
          : QuestState(id: id, status: QuestStatus.skipped),
    };
    activeQuest = null;
    activeFromUser = false;
  }

  /// "Later": the quest stays on the shelf, glowing until decided.
  void skipActiveQuest() {
    final id = activeQuest;
    if (id == null) return;
    _parkActive();
    store.questHistory['$gameId:${id.name}'] = quests[id]!;
    store.save();
    notifyListeners();
  }

  /// Choices for [id]. Key-square options come from the live position.
  List<QuestOption> optionsFor(QuestId id) {
    switch (id) {
      case QuestId.strategicSquares:
        break;
      case QuestId.pieceToFix:
        final c = _callContext;
        if (c == null) return const [];
        return [
          for (final s in stuckPieces(c).take(3))
            QuestOption(
              id: 'piece_${s.square}',
              label: s.label,
              squares: [s.square],
            ),
        ];
      case QuestId.rookPlan:
        final chess = _chess;
        final h = heuristics;
        final rooks = chess == null
            ? 0
            : piecesOf(chess, _playerIsWhite, ch.Chess.ROOK);
        final passers =
            (h?.whitePassedPawns.length ?? 0) +
            (h?.blackPassedPawns.length ?? 0);
        return [
          for (final o in questCatalog[id]!.options)
            if ((o.id != 'double' || rooks >= 2) &&
                (o.id != 'behind_passer' || passers > 0))
              o,
        ];
      default:
        return questCatalog[id]?.options ?? const [];
    }
    final h = heuristics;
    if (h == null) return const [];
    final out = <QuestOption>[];
    for (final sq in h.outpostsFor(_playerIsWhite).take(2)) {
      out.add(
        QuestOption(id: 'outpost_$sq', label: 'Outpost $sq', squares: [sq]),
      );
    }
    final semi = _playerIsWhite ? h.semiOpenFilesWhite : h.semiOpenFilesBlack;
    final files = [
      for (final f in h.openFiles) (f, 'Open'),
      for (final f in semi) (f, 'Half-open'),
    ];
    for (final (f, kind) in files.take(2)) {
      out.add(
        QuestOption(
          id: 'file_$f',
          label: '$kind $f-file',
          squares: [for (var r = 1; r <= 8; r++) '$f$r'],
        ),
      );
    }
    out.add(
      const QuestOption(
        id: 'center',
        label: 'The center',
        squares: ['d4', 'e4', 'd5', 'e5'],
      ),
    );
    // Wings keep it a real choice in quiet positions.
    for (final wing in const [
      QuestOption(
        id: 'kingside',
        label: 'Kingside',
        squares: ['f4', 'g4', 'h4', 'f5', 'g5', 'h5'],
      ),
      QuestOption(
        id: 'queenside',
        label: 'Queenside',
        squares: ['a4', 'b4', 'c4', 'a5', 'b5', 'c5'],
      ),
    ]) {
      if (out.length < 3) out.add(wing);
    }
    return out.take(4).toList();
  }

  void answerActiveQuest(String answerId, {Map<String, dynamic>? payload}) {
    final id = activeQuest;
    if (id == null) return;

    var mergedPayload = payload;
    if (id == QuestId.strategicSquares) {
      final option = optionsFor(id).where((o) => o.id == answerId).firstOrNull;
      final suggested = heuristics?.strategicSquares.toList() ?? <String>[];
      suggested.sort();
      mergedPayload = {
        ...?payload,
        'squares': payload?['squares'] ?? option?.squares ?? const <String>[],
        'label': option?.label,
        'suggested': suggested,
      };
    }
    if (id == QuestId.pawnBreak) {
      final h = heuristics;
      mergedPayload = {
        ...?payload,
        'open': [
          ...?h?.openFiles,
          ...?(_playerIsWhite ? h?.semiOpenFilesWhite : h?.semiOpenFilesBlack),
        ],
      };
    }

    if (id == QuestId.pieceToFix && _chess != null) {
      final sq = answerId.replaceFirst('piece_', '');
      final piece = _chess!.get(sq);
      if (piece != null) {
        final stuck = _callContext == null
            ? null
            : stuckPieces(
                _callContext!,
                maxRoom: 99,
              ).where((s) => s.square == sq).firstOrNull;
        mergedPayload = {
          ...?payload,
          'square': sq,
          'type': stuck?.name ?? '',
          'room': stuck?.room ?? 0,
          'count': piecesOf(_chess!, _playerIsWhite, piece.type),
          'ply': _plies,
        };
      }
    }
    if (id == QuestId.rookPlan) {
      mergedPayload = {...?payload, 'ply': _plies};
    }
    if (id == QuestId.endgamePlan && _chess != null) {
      final them = _playerIsWhite ? ch.Color.BLACK : ch.Color.WHITE;
      mergedPayload = {
        ...?payload,
        'ply': _plies,
        'weak': [
          for (final sq in heuristics?.weakPawnSquares ?? const <String>[])
            if (_chess!.get(sq)?.color == them) sq,
        ],
        'pawns': piecesOf(_chess!, !_playerIsWhite, ch.Chess.PAWN),
      };
    }

    quests = {
      ...quests,
      id: QuestState(
        id: id,
        status: QuestStatus.answered,
        answer: answerId,
        payload: mergedPayload,
      ),
    };

    _applyAnswer(id, answerId);
    _keptDespite = {..._keptDespite}..remove(id);
    activeQuest = null;
    activeFromUser = false;
    store.questHistory['$gameId:${id.name}'] = quests[id]!;
    store.preferredStance = stance;
    if (playerCharacterCall != null) {
      store.lastPositionCharacter = playerCharacterCall;
    }
    store.save();
    _recompose();
    _checkCalls();
    completedNow = {};
    notifyListeners();
  }

  void _applyAnswer(QuestId id, String answerId) {
    switch (id) {
      case QuestId.chooseStance:
        stance = switch (answerId) {
          'attack' => PlayerStance.attack,
          'defend' => PlayerStance.defend,
          'strategic' => PlayerStance.strategic,
          _ => stance,
        };
      case QuestId.openOrClosed:
        playerCharacterCall = switch (answerId) {
          'open' => PositionCharacter.open,
          'closed' => PositionCharacter.closed,
          'semi_open' => PositionCharacter.semiOpen,
          _ => playerCharacterCall,
        };
      case QuestId.strategicSquares:
      case QuestId.trapAwareness:
      case QuestId.kingHome:
      case QuestId.pawnBreak:
      case QuestId.pieceToFix:
      case QuestId.rookPlan:
      case QuestId.endgamePlan:
        break;
    }
  }

  MaterialSnapshot materialSnapshot(ch.Chess chess, bool playerIsWhite) {
    final h = heuristics ?? analyzePosition(chess);
    return MaterialSnapshot(
      deltaForPlayer: h.materialDeltaFor(playerIsWhite),
      whitePoints: _sidePoints(chess, ch.Color.WHITE),
      blackPoints: _sidePoints(chess, ch.Color.BLACK),
    );
  }
}

class MaterialSnapshot {
  const MaterialSnapshot({
    required this.deltaForPlayer,
    required this.whitePoints,
    required this.blackPoints,
  });

  final int deltaForPlayer;
  final int whitePoints;
  final int blackPoints;
}

int _sidePoints(ch.Chess chess, ch.Color color) {
  var total = 0;
  for (final f in 'abcdefgh'.split('')) {
    for (var r = 1; r <= 8; r++) {
      final p = chess.get('$f$r');
      if (p == null || p.color != color) continue;
      total += switch (p.type) {
        ch.Chess.PAWN => 1,
        ch.Chess.KNIGHT => 3,
        ch.Chess.BISHOP => 3,
        ch.Chess.ROOK => 5,
        ch.Chess.QUEEN => 9,
        _ => 0,
      };
    }
  }
  return total;
}

/// The calls a game brings up when no coach is picked.
const defaultCalls = [
  QuestId.chooseStance,
  QuestId.openOrClosed,
  QuestId.pieceToFix,
  QuestId.strategicSquares,
  QuestId.rookPlan,
  QuestId.endgamePlan,
  QuestId.trapAwareness,
];

/// Calls for a game: the coach's own set, or one that fits the level.
List<QuestId> callsFor(CoachId? coach, CoachLevel level) =>
    coach?.calls ??
    switch (level) {
      CoachLevel.beginner => const [
        QuestId.kingHome,
        QuestId.chooseStance,
        QuestId.pieceToFix,
        QuestId.endgamePlan,
        QuestId.trapAwareness,
      ],
      CoachLevel.club => defaultCalls,
      CoachLevel.advanced => const [
        QuestId.chooseStance,
        QuestId.openOrClosed,
        QuestId.pawnBreak,
        QuestId.strategicSquares,
        QuestId.pieceToFix,
        QuestId.rookPlan,
        QuestId.endgamePlan,
      ],
    };

/// How many [type] pieces the white (or black) side has.
int piecesOf(ch.Chess chess, bool white, ch.PieceType type) {
  final color = white ? ch.Color.WHITE : ch.Color.BLACK;
  var n = 0;
  for (final f in 'abcdefgh'.split('')) {
    for (var r = 1; r <= 8; r++) {
      final p = chess.get('$f$r');
      if (p != null && p.color == color && p.type == type) n++;
    }
  }
  return n;
}
