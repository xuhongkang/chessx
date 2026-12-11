import 'package:flutter/foundation.dart';
import 'package:uuid/uuid.dart';

import 'package:chess/chess.dart' as ch;

import 'package:chessx/coach/coach_cast.dart';
import 'package:chessx/game/game_phase.dart';
import 'package:chessx/objectives/objective_engine.dart';
import 'package:chessx/objectives/objective_defs.dart';
import 'package:chessx/objectives/models.dart';
import 'package:chessx/objectives/objectives_store.dart';
import 'package:chessx/objectives/position_heuristics.dart';
import 'package:chessx/openings/opening_repository.dart';
import 'package:chessx/tactics/move_insight.dart';

/// Live state of one objective in the current game.
class ObjectiveState {
  ObjectiveState(this.objective);

  final Objective objective;

  /// The player's latest quick-check answer, and when it was given.
  String? read;
  int? readPly;

  /// What the board said when the player answered.
  BoardRead? boardAtRead;

  /// The board's read right now, and the ply its answer last changed.
  BoardRead? board;
  int _boardSince = 0;

  /// Ply of the last ask (answered or let lapse).
  int? askedPly;
  int? dueSince;
  int? snoozedUntil;

  /// The quick check is waiting for a click.
  bool due = false;
  String? dueReason;

  bool awake = false;
  String sleep = '';
  String branch = '';

  /// Visible tasks (at most [ObjectivesController.maxTasks]).
  List<LiveTask> tasks = const [];

  /// Armed tasks that did not fit on screen.
  int hidden = 0;

  /// Tasks completed this game.
  int done = 0;

  final TaskMemory memory = {};
  final Map<String, int> _doneAt = {};
  final Set<String> _seenOpen = {};
  final Set<String> _counted = {};

  BranchDef get branchDef => objective.def.branch(branch);

  /// The branch came from the board, not from a read.
  bool get boardBranch => read == null && objective != Objective.fundamentals;

  /// Plies since the last answer (null before the first one).
  int? sinceRead(int plies) => readPly == null ? null : plies - readPly!;
}

/// Per-game objectives: the objectives the coach trains, their quick checks,
/// and the tasks each objective's branch arms from the live position.
class ObjectivesController extends ChangeNotifier {
  ObjectivesController({required this.store});

  final ObjectivesStore store;

  /// Tasks shown per objective card.
  static const maxTasks = 3;

  /// Plies a finished task stays on screen before handing over.
  static const flashPlies = 3;

  /// Plies an unanswered quick check waits before it lapses.
  static const lapsePlies = 8;

  /// Re-asks come no sooner than this after an answer, even if the board
  /// changed.
  static const minGap = 4;

  String gameId = const Uuid().v4();

  /// The objectives this game trains, in card order (see [objectivesFor]).
  List<Objective> trained = defaultObjectives;

  /// How deep the facts go.
  CoachLevel level = CoachLevel.club;

  Map<Objective, ObjectiveState> states = {};

  bool _playerIsWhite = true;
  PositionHeuristics? heuristics;
  OpeningTrap? activeTrap;

  /// Book plan tags for the deepest book position reached (kept out of book).
  PlanInfo? planInfo;

  /// Plan the player would get by playing a hovered book card.
  ({String san, PlanInfo info})? planPreview;

  /// Material edge for the player once pending captures are resolved
  /// (so a half-finished exchange doesn't read as an imbalance).
  int settledDelta = 0;

  /// Task keys completed on the latest refresh.
  Set<String> completedNow = {};
  GamePhase _phase = GamePhase.opening;
  int _plies = 0;
  int? _lastAnswerPly;
  ch.Chess? _chess;
  List<OpeningTag> openingTags = [];
  OpeningLine? currentLine;

  /// Deepest named book line reached this game (survives leaving book).
  OpeningLine? lastBookLine;

  /// The player's book plan, if the game has touched the book.
  OpeningPlan? get plan => planInfo?.forSide(_playerIsWhite);

  bool get playerIsWhite => _playerIsWhite;
  int get plies => _plies;

  bool get checksEnabled => store.questsEnabled;

  set checksEnabled(bool value) {
    store.questsEnabled = value;
    store.save();
    if (!value) {
      for (final s in states.values) {
        s.due = false;
      }
    }
    _recompute();
    notifyListeners();
  }

  ObjectiveState stateOf(Objective c) =>
      states.putIfAbsent(c, () => ObjectiveState(c));

  /// The objective whose quick check is waiting, if any (one at a time).
  Objective? get dueCheck =>
      trained.where((c) => states[c]?.due == true).firstOrNull;

  /// Every quick check waiting for an answer.
  List<Objective> get dueChecks => [
    for (final c in trained)
      if (states[c]?.due == true) c,
  ];

  int get tasksDone => states.values.fold(0, (n, s) => n + s.done);

  Map<Objective, int> get doneByObjective => {
    for (final c in trained) c: states[c]?.done ?? 0,
  };

  /// Reads answered this game, and how many the board agreed with.
  ({int made, int agreed}) get readTally {
    var made = 0;
    var agreed = 0;
    for (final s in states.values) {
      if (s.read == null) continue;
      made++;
      if (s.boardAtRead?.agrees(s.read) != false) agreed++;
    }
    return (made: made, agreed: agreed);
  }

  /// The trap applies to the player's side.
  bool get trapThreatens => _trapThreatensPlayer(activeTrap);

  void setPlanPreview(String? san, PlanInfo? info) {
    final next = san == null || info == null ? null : (san: san, info: info);
    if (next?.san == planPreview?.san && next?.info == planPreview?.info) {
      return;
    }
    planPreview = next;
    notifyListeners();
  }

  Future<void> beginGame() async {
    gameId = const Uuid().v4();
    settledDelta = 0;
    states = {for (final c in trained) c: ObjectiveState(c)};
    planInfo = null;
    planPreview = null;
    completedNow = {};
    heuristics = null;
    activeTrap = null;
    openingTags = [];
    currentLine = null;
    lastBookLine = null;
    _chess = null;
    _plies = 0;
    _lastAnswerPly = null;
    _phase = GamePhase.opening;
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

    _recompute();
    notifyListeners();
  }

  ObjectiveContext? get context {
    final chess = _chess;
    final h = heuristics;
    if (chess == null || h == null) return null;
    return ObjectiveContext(
      chess: chess,
      h: h,
      playerIsWhite: _playerIsWhite,
      phase: _phase,
      plies: _plies,
      settledDelta: settledDelta,
      level: level,
      trap: trapThreatens ? activeTrap : null,
    );
  }

  void _recompute() {
    final x = context;
    if (x == null) return;
    completedNow = {};
    for (final c in trained) {
      final s = stateOf(c);
      s.awake = objectiveAwake(c, x);
      s.sleep = s.awake ? '' : sleepNote(c, x);
      final board = readBoard(c, x);
      if (board.answer != s.board?.answer) s._boardSince = _plies;
      s.board = board;
      if (!s.awake) {
        s.due = false;
        s.tasks = const [];
        s.hidden = 0;
        continue;
      }
      final branch = branchFor(c, x, s.read, s.board!);
      if (branch != s.branch) {
        s.memory.clear();
        s.branch = branch;
      }
      _ledger(s, tasksFor(c, branch, x, s.memory, read: s.read));
    }
    _schedule(x);
  }

  /// Tracks completions: a task counts once when it turns done after being
  /// seen open; done tasks flash for [flashPlies], then make room.
  void _ledger(ObjectiveState s, List<LiveTask> all) {
    for (final t in all) {
      if (t.watch) continue;
      if (t.done) {
        s._doneAt.putIfAbsent(t.key, () => _plies);
        if (s._seenOpen.contains(t.key) && s._counted.add(t.key)) {
          s.done++;
          completedNow = {...completedNow, t.key};
        }
      } else {
        s._doneAt.remove(t.key);
        s._seenOpen.add(t.key);
      }
    }
    bool flashing(LiveTask t) =>
        t.done &&
        s._seenOpen.contains(t.key) &&
        _plies - (s._doneAt[t.key] ?? _plies) <= flashPlies;
    final live = [
      for (final t in all)
        if (flashing(t) ||
            t.status == TaskStatus.open ||
            t.status == TaskStatus.alert)
          t,
    ];
    final ok = all.where((t) => t.status == TaskStatus.ok);
    final pick = <LiveTask>{...live.take(maxTasks)};
    for (final t in ok) {
      if (pick.length >= maxTasks) break;
      pick.add(t);
    }
    s.tasks = [
      for (final t in all)
        if (pick.contains(t)) t,
    ];
    s.hidden = (live.length - maxTasks).clamp(0, live.length);
  }

  /// Opens at most one quick check: the first objective due for a read.
  void _schedule(ObjectiveContext x) {
    for (final c in trained) {
      final s = stateOf(c);
      if (!s.due) continue;
      if (!checksEnabled || !checkRelevant(c, x)) {
        s.due = false;
      } else if (_plies - (s.dueSince ?? _plies) >= lapsePlies) {
        s.due = false;
        s.askedPly = _plies;
      } else {
        return;
      }
    }
    if (!checksEnabled) return;
    final last = _lastAnswerPly;
    if (last != null && _plies - last < 2) return;
    for (final c in trained) {
      final s = stateOf(c);
      if (!checkRelevant(c, x)) continue;
      if (s.snoozedUntil != null && _plies < s.snoozedUntil!) continue;
      final reason = _askReason(s);
      if (reason == null) continue;
      s
        ..due = true
        ..dueSince = _plies
        ..dueReason = reason;
      return;
    }
  }

  String? _askReason(ObjectiveState s) {
    final def = s.objective.def.check;
    final asked = s.askedPly;
    if (asked == null) return firstAskReason(s.objective);
    if (def.everyPlies == 0) return null;
    final since = _plies - asked;
    if (since >= def.everyPlies) return 'A few moves on: read it again.';
    // A changed board asks early, once the change has held for a move
    // (reads near a threshold would otherwise flip back and forth).
    final then = s.boardAtRead?.answer;
    final now = s.board?.answer;
    final held = _plies - s._boardSince >= 2;
    if (s.read != null &&
        since >= minGap &&
        held &&
        now != null &&
        then != now) {
      return 'The position changed since your last read.';
    }
    return null;
  }

  /// One click on a quick-check option.
  void answerCheck(Objective c, String option) {
    final s = stateOf(c);
    final x = context;
    _lastAnswerPly = _plies;
    s
      ..read = option
      ..readPly = _plies
      ..askedPly = _plies
      ..due = false
      ..snoozedUntil = null
      ..boardAtRead = x == null ? s.board : readBoard(c, x);
    store.addRead(
      ReadRecord(
        game: gameId,
        objective: c,
        read: option,
        board: s.boardAtRead?.answer,
        ply: _plies,
      ),
    );
    store.save();
    _recompute();
    notifyListeners();
  }

  /// "Later": the check steps aside for a couple of moves.
  void snoozeCheck(Objective c) {
    final s = stateOf(c);
    s
      ..due = false
      ..snoozedUntil = _plies + minGap;
    final x = context;
    if (x != null) _schedule(x);
    notifyListeners();
  }

  /// Opens an objective's quick check on demand (tapping its read).
  void askNow(Objective c) {
    final x = context;
    if (x == null || !checkRelevant(c, x)) return;
    for (final s in states.values) {
      s.due = false;
    }
    final s = stateOf(c)
      ..due = true
      ..dueSince = _plies
      ..dueReason = 'You asked to read it again.';
    s.snoozedUntil = null;
    notifyListeners();
  }

  bool _trapThreatensPlayer(OpeningTrap? trap) {
    if (trap == null) return false;
    final side = trap.forSide.toLowerCase();
    return side == 'either' || side == (_playerIsWhite ? 'white' : 'black');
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

/// The objectives a game trains when no coach is picked.
const defaultObjectives = [Objective.maneuvering, Objective.attacking];

/// Objectives for a game: the coach's own, or a pair that fits the level.
List<Objective> objectivesFor(CoachId? coach, CoachLevel level) =>
    coach?.objectives ??
    switch (level) {
      CoachLevel.beginner => const [
        Objective.fundamentals,
        Objective.pieceSafety,
      ],
      CoachLevel.club => defaultObjectives,
      CoachLevel.advanced => const [
        Objective.maneuvering,
        Objective.space,
        Objective.defending,
      ],
    };
