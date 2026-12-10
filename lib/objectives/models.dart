// Frozen IDs / enums for the objectives + quests harness.
// Expand content freely; avoid renaming these without a store migration.

enum PlayerStance {
  undecided,
  attack,
  strategic,
  defend;

  String get label => switch (this) {
    PlayerStance.undecided => 'Undecided',
    PlayerStance.attack => 'Attack',
    PlayerStance.strategic => 'Strategic',
    PlayerStance.defend => 'Defend',
  };
}

enum OpeningTag {
  gambit,
  aggressive,
  trappy,
  solid,
  positional,
  counterGambit,
  kingSafetyCritical,
  openGame,
  closed,
  semiOpen;

  static OpeningTag? tryParse(String raw) {
    final key = raw.trim().toLowerCase().replaceAll('-', '_');
    return switch (key) {
      'gambit' => OpeningTag.gambit,
      'aggressive' => OpeningTag.aggressive,
      'trappy' => OpeningTag.trappy,
      'solid' => OpeningTag.solid,
      'positional' => OpeningTag.positional,
      'counter_gambit' || 'countergambit' => OpeningTag.counterGambit,
      'king_safety_critical' || 'kingsafety' => OpeningTag.kingSafetyCritical,
      'open_game' || 'open' => OpeningTag.openGame,
      'closed' => OpeningTag.closed,
      'semi_open' || 'semiopen' => OpeningTag.semiOpen,
      _ => null,
    };
  }

  String get wire => switch (this) {
    OpeningTag.gambit => 'gambit',
    OpeningTag.aggressive => 'aggressive',
    OpeningTag.trappy => 'trappy',
    OpeningTag.solid => 'solid',
    OpeningTag.positional => 'positional',
    OpeningTag.counterGambit => 'counter_gambit',
    OpeningTag.kingSafetyCritical => 'king_safety_critical',
    OpeningTag.openGame => 'open_game',
    OpeningTag.closed => 'closed',
    OpeningTag.semiOpen => 'semi_open',
  };
}

/// What a side should be doing, given the opening it is in.
enum OpeningPlan {
  aggro,
  defend,
  counter,
  center,
  maneuver;

  static OpeningPlan? tryParse(String raw) =>
      OpeningPlan.values.where((p) => p.name == raw).firstOrNull;

  String get label => switch (this) {
    OpeningPlan.aggro => 'Aggro',
    OpeningPlan.defend => 'Defend',
    OpeningPlan.counter => 'Counter',
    OpeningPlan.center => 'Center',
    OpeningPlan.maneuver => 'Maneuver',
  };

  String get blurb => switch (this) {
    OpeningPlan.aggro =>
      'Develop fast and attack before the opponent consolidates.',
    OpeningPlan.defend =>
      'Consolidate: king safety first, finish development, trade attackers.',
    OpeningPlan.counter =>
      'Let them come, then hit back in the center or on the other wing.',
    OpeningPlan.center => 'Classical play: occupy the center, develop, castle.',
    OpeningPlan.maneuver =>
      'Slow play: improve pieces and prepare the right pawn break.',
  };

  /// Stance this plan implies before the player picks one.
  PlayerStance get stance => switch (this) {
    OpeningPlan.aggro || OpeningPlan.counter => PlayerStance.attack,
    OpeningPlan.defend => PlayerStance.defend,
    OpeningPlan.center || OpeningPlan.maneuver => PlayerStance.strategic,
  };
}

/// Book tagging for one position (see tool/gen_opening_tags.py).
class PlanInfo {
  const PlanInfo({
    required this.white,
    required this.black,
    required this.structure,
    required this.why,
    this.tags = const [],
  });

  final OpeningPlan white;
  final OpeningPlan black;

  /// open | semi | closed
  final String structure;

  /// Reason code, e.g. `gambit_accepted_w`, `countergambit_b`, `family_dutch`.
  final String why;
  final List<OpeningTag> tags;

  OpeningPlan forSide(bool white) => white ? this.white : black;

  /// One-line explanation from the player's side.
  String explain(bool playerIsWhite) {
    final parts = why.split('_');
    final kind = parts.length > 1
        ? parts.sublist(0, parts.length - 1).join('_')
        : why;
    final mine = parts.last == (playerIsWhite ? 'w' : 'b');
    return switch (kind) {
      'gambit_accepted' =>
        mine ? 'You gave material for time. Attack before they consolidate.' : 'You are up material but behind in development. Castle, develop, and give it back if needed.',
      'gambit_offered' =>
        mine
            ? 'You offered material. If it is taken, play fast and go for the king.'
            : 'A gambit is on the table: take it and hold on, or decline and fight for the center.',
      'gambit_declined' =>
        'The gambit was declined. Now it is a fight for the center.',
      'countergambit' =>
        mine ? 'You hit back instead of defending. Keep the initiative.' : 'They hit back with a counter-gambit. You are on defense now: secure the center and your king.',
      'attack' =>
        mine ? 'This line is an attack. Open lines toward their king.' : 'You are facing a known attack. Shore up the king and trade attackers.',
      _ => forSide(playerIsWhite).blurb,
    };
  }
}

enum TrapSeverity { avoid, warn }

class OpeningTrap {
  const OpeningTrap({
    required this.forSide,
    required this.rationale,
    required this.severity,
  });

  /// white | black | either
  final String forSide;
  final String rationale;
  final TrapSeverity severity;

  factory OpeningTrap.fromJson(Map<String, dynamic> json) {
    final sev = (json['severity'] as String?)?.toLowerCase() == 'warn'
        ? TrapSeverity.warn
        : TrapSeverity.avoid;
    return OpeningTrap(
      forSide: (json['for'] as String?) ?? 'either',
      rationale: (json['rationale'] as String?) ?? '',
      severity: sev,
    );
  }

  Map<String, dynamic> toJson() => {
    'for': forSide,
    'rationale': rationale,
    'severity': severity == TrapSeverity.warn ? 'warn' : 'avoid',
  };
}

enum ObjectiveId {
  developMinors,
  castleKingSafety,
  fightForCenter,
  seekStrategicAdvantage,
  preferKnightsClosed,
  keepGoodBishop,
  tradeBadBishop,
  pawnStorm,
  openFiles,
  controlFiles,
  claimOutposts,
  protectWeaknesses,
  maneuverFocus,
  connectRooks,
  liquidateWhenAhead,
  activateKing,
  pushPassedPawns,
  respectKingSafety,
  punishDevelopmentLead,
  holdMaterial,
  strikeCenter,
  openLinesToKing,
  prepareBreak,
  tradeAttackers,
  fightForSquares,
  avoidTrap,
  tradePieces,
  keepPiecesOn,
  rerouteKnight,
}

extension ObjectiveIdX on ObjectiveId {
  String get label => switch (this) {
    ObjectiveId.developMinors => 'Develop your minor pieces',
    ObjectiveId.castleKingSafety => 'Castle for king safety',
    ObjectiveId.fightForCenter => 'Fight for the center',
    ObjectiveId.seekStrategicAdvantage => 'Seek a strategic advantage',
    ObjectiveId.preferKnightsClosed => 'Prefer knights in a closed position',
    ObjectiveId.keepGoodBishop => 'Keep your good bishop',
    ObjectiveId.tradeBadBishop => 'Trade your bad bishop',
    ObjectiveId.pawnStorm => 'Prepare a pawn storm',
    ObjectiveId.openFiles => 'Break open files',
    ObjectiveId.controlFiles => 'Take control of open files',
    ObjectiveId.claimOutposts => 'Claim outposts for knights',
    ObjectiveId.protectWeaknesses => 'Protect weak spots',
    ObjectiveId.maneuverFocus => 'Maneuver toward your focus side',
    ObjectiveId.connectRooks => 'Connect the rooks',
    ObjectiveId.liquidateWhenAhead => 'Liquidate when clearly ahead',
    ObjectiveId.activateKing => 'Activate the king',
    ObjectiveId.pushPassedPawns => 'Push passed pawns',
    ObjectiveId.respectKingSafety => 'Prioritize king safety',
    ObjectiveId.punishDevelopmentLead => 'Use your development lead',
    ObjectiveId.holdMaterial => 'Hold the extra material',
    ObjectiveId.strikeCenter => 'Strike back in the center',
    ObjectiveId.openLinesToKing => 'Open lines toward their king',
    ObjectiveId.prepareBreak => 'Prepare a pawn break',
    ObjectiveId.tradeAttackers => 'Trade off their attackers',
    ObjectiveId.fightForSquares => 'Fight for your key squares',
    ObjectiveId.avoidTrap => 'Steer clear of the trap',
    ObjectiveId.tradePieces => 'Trade pieces, not pawns',
    ObjectiveId.keepPiecesOn => 'Keep pieces on the board',
    ObjectiveId.rerouteKnight => 'Bring the knight back to the center',
  };

  String get blurb => switch (this) {
    ObjectiveId.developMinors =>
      'Get knights and bishops off their home squares.',
    ObjectiveId.castleKingSafety => 'Tuck the king away and connect the rook.',
    ObjectiveId.fightForCenter => 'Contest d4/d5/e4/e5 with pawns and pieces.',
    ObjectiveId.seekStrategicAdvantage =>
      'Improve pieces, fix pawn structure, create targets.',
    ObjectiveId.preferKnightsClosed =>
      'Closed centers favor knights over bishops.',
    ObjectiveId.keepGoodBishop =>
      'The bishop not blocked by your own pawns is an asset.',
    ObjectiveId.tradeBadBishop =>
      'Swap the bishop hemmed in by your pawn chain.',
    ObjectiveId.pawnStorm => 'Advance pawns toward the enemy king.',
    ObjectiveId.openFiles => 'Use pawn breaks to open lines for rooks.',
    ObjectiveId.controlFiles => 'Double or plant a rook on an open file.',
    ObjectiveId.claimOutposts => 'Occupy protected holes on the 4th–6th ranks.',
    ObjectiveId.protectWeaknesses =>
      'Cover isolanis, backward pawns, and soft squares.',
    ObjectiveId.maneuverFocus =>
      'Shift pieces to the wing you chose to fight on.',
    ObjectiveId.connectRooks =>
      'Clear the back rank so rooks support each other.',
    ObjectiveId.liquidateWhenAhead =>
      'Trade pieces (not always pawns) to simplify the win.',
    ObjectiveId.activateKing => 'Bring the king into the fight.',
    ObjectiveId.pushPassedPawns => 'Escort passers toward promotion.',
    ObjectiveId.respectKingSafety =>
      'Traps and counter-gambits punish a loose king.',
    ObjectiveId.punishDevelopmentLead =>
      'Open lines before the opponent catches up.',
    ObjectiveId.holdMaterial =>
      'Keep the extra pawn if it is safe; return it to finish development.',
    ObjectiveId.strikeCenter =>
      'Challenge their center with a pawn break (…c5, …d5, …e5, …f5).',
    ObjectiveId.openLinesToKing =>
      'Pawn breaks and sacrifices that open files near their king.',
    ObjectiveId.prepareBreak =>
      'Line up pieces behind a pawn break (c4/c5 or f4/f5) before pushing.',
    ObjectiveId.tradeAttackers =>
      'Swapping their queen and active pieces takes the sting out.',
    ObjectiveId.fightForSquares => 'Bring pieces to the squares you chose.',
    ObjectiveId.avoidTrap => 'Know the trap line and do not step into it.',
    ObjectiveId.tradePieces =>
      'Ahead in material: every piece trade brings a won endgame closer.',
    ObjectiveId.keepPiecesOn =>
      'Behind in material: avoid trades, keep threats and complications.',
    ObjectiveId.rerouteKnight => 'A knight on the rim is dim.',
  };
}

enum QuestId {
  chooseStance,
  openOrClosed,
  strategicSquares,
  trapAwareness,
  kingHome,
  pawnBreak,
  pieceToFix,
  rookPlan,
  endgamePlan;

  String get title => switch (this) {
    QuestId.chooseStance => 'Choose your stance',
    QuestId.openOrClosed => 'Open or closed?',
    QuestId.strategicSquares => 'Pick a key square',
    QuestId.trapAwareness => 'Trap ahead',
    QuestId.kingHome => 'Where does your king live?',
    QuestId.pawnBreak => 'Pick your pawn break',
    QuestId.pieceToFix => 'Which piece needs work?',
    QuestId.rookPlan => 'Give your rooks a job',
    QuestId.endgamePlan => 'Your endgame plan',
  };

  String get prompt => switch (this) {
    QuestId.chooseStance =>
      'How do you want to play this middlegame — attack, defend, or strategic?',
    QuestId.openOrClosed => 'Is this position open, closed, or semi-open? Your piece trades depend on it.',
    QuestId.strategicSquares =>
      'Which square will you fight for? Hover a choice to see it on the board.',
    QuestId.trapAwareness =>
      'A known trap line is on the board. Study it — don’t fall in blindly.',
    QuestId.kingHome =>
      'Where will your king be safest: castled short, castled long, or in '
          'the middle for now?',
    QuestId.pawnBreak =>
      'The center is locked. On which side will you open the game?',
    QuestId.pieceToFix =>
      'A team is only as strong as its worst piece. Which one will you '
          'bring to life?',
    QuestId.rookPlan => 'Rooks want open lines. What will yours go after?',
    QuestId.endgamePlan =>
      'Fewer pieces, new rules: the king fights and pawns become queens. '
          'What is your plan?',
  };
}

/// [expired]: the decision waited on the shelf until it no longer applied.
enum QuestStatus { pending, active, answered, skipped, expired }

enum PositionCharacter { unknown, open, closed, semiOpen }

class ObjectiveItem {
  const ObjectiveItem({required this.id, required this.done, this.detail});

  final ObjectiveId id;
  final bool done;
  final String? detail;

  String get label => id.label;
  String get blurb => detail ?? id.blurb;
}

class QuestState {
  const QuestState({
    required this.id,
    required this.status,
    this.answer,
    this.payload,
  });

  final QuestId id;
  final QuestStatus status;
  final String? answer;
  final Map<String, dynamic>? payload;

  QuestState copyWith({
    QuestStatus? status,
    String? answer,
    Map<String, dynamic>? payload,
  }) {
    return QuestState(
      id: id,
      status: status ?? this.status,
      answer: answer ?? this.answer,
      payload: payload ?? this.payload,
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id.name,
    'status': status.name,
    if (answer != null) 'answer': answer,
    if (payload != null) 'payload': payload,
  };

  factory QuestState.fromJson(Map<String, dynamic> json) {
    final id = QuestId.values.firstWhere(
      (q) => q.name == json['id'],
      orElse: () => QuestId.chooseStance,
    );
    final status = QuestStatus.values.firstWhere(
      (s) => s.name == json['status'],
      orElse: () => QuestStatus.pending,
    );
    return QuestState(
      id: id,
      status: status,
      answer: json['answer'] as String?,
      payload: (json['payload'] as Map?)?.cast<String, dynamic>(),
    );
  }
}
