import 'package:chess/chess.dart' as ch;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import 'package:chessx/board/board_arrow.dart';
import 'package:chessx/board/board_lines.dart';
import 'package:chessx/coach/coach_cast.dart';
import 'package:chessx/game/app_controller.dart';
import 'package:chessx/history/famous_games.dart';
import 'package:chessx/keywords/keyword_definition.dart';
import 'package:chessx/keywords/keyword_registry.dart';
import 'package:chessx/objectives/models.dart';
import 'package:chessx/objectives/quest_catalog.dart';
import 'package:chessx/openings/book_stars.dart';
import 'package:chessx/openings/opening_repository.dart';
import 'package:chessx/tactics/move_insight.dart';
import 'package:chessx/tactics/position_grade.dart';
import 'package:chessx/ui/arcade/px_button.dart';
import 'package:chessx/ui/arcade/px_controls.dart';
import 'package:chessx/ui/arcade/px_icons.dart';
import 'package:chessx/ui/arcade/px_panel.dart';
import 'package:chessx/ui/arcade/px_pressable.dart';
import 'package:chessx/ui/arcade/px_scaffold.dart';
import 'package:chessx/ui/arcade/px_sprite.dart';
import 'package:chessx/ui/arcade/px_tokens.dart';
import 'package:chessx/ui/theme/app_colors.dart';
import 'package:chessx/ui/theme/app_type.dart';
import 'package:chessx/ui/widgets/coach_panel.dart';
import 'package:chessx/ui/widgets/decision_badges.dart';
import 'package:chessx/ui/widgets/material_strip.dart';
import 'package:chessx/ui/widgets/mini_board.dart';
import 'package:chessx/ui/widgets/move_marks.dart';
import 'package:chessx/ui/widgets/opening_cards_panel.dart';
import 'package:chessx/ui/widgets/relics.dart';
import 'package:chessx/ui/widgets/settings_dialog.dart';

enum DbSection {
  openings('Openings'),
  keywords('Keywords'),
  decisions('Calls'),
  objectives('Objectives'),
  grades('Grades'),
  coaches('Coaches'),
  famous('Famous'),
  tips('Tips');

  const DbSection(this.label);
  final String label;
}

/// The collection: every opening position, keyword, decision, objective,
/// grade and coach, browsable outside a game.
class DatabaseScreen extends ConsumerStatefulWidget {
  const DatabaseScreen({super.key, this.initial = DbSection.openings});

  final DbSection initial;

  @override
  ConsumerState<DatabaseScreen> createState() => _DatabaseScreenState();
}

class _DatabaseScreenState extends ConsumerState<DatabaseScreen> {
  late DbSection _section = widget.initial;
  bool _ready = false;

  @override
  void initState() {
    super.initState();
    final controller = ref.read(appControllerProvider);
    if (controller.openingsReady) {
      _ready = true;
    } else {
      controller.bootstrap().whenComplete(() {
        if (mounted) setState(() => _ready = true);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final openings = ref.watch(appControllerProvider).openings;
    final body = switch (_section) {
      DbSection.openings =>
        _ready
            ? _OpeningsSection(openings: openings)
            : Center(
                child: PxBlink(
                  child: Text('LOADING...', style: AppType.display(size: 16)),
                ),
              ),
      DbSection.keywords => const _KeywordsSection(),
      DbSection.decisions => const _DecisionsSection(),
      DbSection.objectives => const _ObjectivesSection(),
      DbSection.grades => const _GradesSection(),
      DbSection.coaches => const _CoachesSection(),
      DbSection.famous => const _FamousSection(),
      DbSection.tips => const _TipsSection(),
    };
    return PxScaffold(
      top: PxTopBar(
        title: 'Database',
        onBack: () => context.go('/'),
        actions: const [SettingsButton()],
      ),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1200),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                LayoutBuilder(
                  builder: (context, c) {
                    final chips = [
                      for (final s in DbSection.values)
                        PxChip(
                          key: ValueKey('db-${s.name}'),
                          label: s.label,
                          width: 112,
                          focusOnHover: true,
                          selected: s == _section,
                          onPressed: () => setState(() => _section = s),
                        ),
                    ];
                    if (c.maxWidth >= 760) {
                      return Wrap(spacing: 8, runSpacing: 8, children: chips);
                    }
                    return SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(
                        children: [
                          for (final chip in chips) ...[
                            chip,
                            const SizedBox(width: 8),
                          ],
                        ],
                      ),
                    );
                  },
                ),
                const SizedBox(height: 12),
                Expanded(child: body),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// ------------------------------------------------------------------ shared

/// Board-side panel beside a scrolling list; one scroll on narrow screens.
class _Wide extends StatelessWidget {
  const _Wide({required this.side, required this.main, this.sideWidth = 360});

  final Widget side;
  final List<Widget> main;
  final double sideWidth;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, c) {
      if (c.maxWidth < 760) {
        return ListView(
          key: const ValueKey('db-scroll'),
          children: [side, const SizedBox(height: 12), ...main],
        );
      }
      return Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: sideWidth,
            child: SingleChildScrollView(child: side),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: ListView(key: const ValueKey('db-scroll'), children: main),
          ),
        ],
      );
    },
  );
}

class _Tag extends StatelessWidget {
  const _Tag(this.text, this.color);
  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
    decoration: BoxDecoration(
      border: Border.all(color: color, width: Px.border),
    ),
    child: Text(text, style: AppType.mono(color: color, height: 1)),
  );
}

String _tagLabel(OpeningTag t) => t.wire.replaceAll('_', ' ').toUpperCase();

Color _tagColor(OpeningTag t) => switch (t) {
  OpeningTag.gambit || OpeningTag.counterGambit => AppColors.accentHot,
  OpeningTag.aggressive || OpeningTag.trappy => AppColors.accent,
  OpeningTag.kingSafetyCritical => AppColors.danger,
  _ => AppColors.accentBlue,
};

TextStyle get _body => AppType.bodyPrimary(size: AppType.minBody, height: 1.25);
TextStyle get _dim =>
    AppType.bodySecondary(size: AppType.minBody, height: 1.25);

// ---------------------------------------------------------------- openings

class _OpeningsSection extends StatefulWidget {
  const _OpeningsSection({required this.openings});
  final OpeningRepository openings;

  @override
  State<_OpeningsSection> createState() => _OpeningsSectionState();
}

class _OpeningsSectionState extends State<_OpeningsSection> {
  final _query = TextEditingController();
  List<String> _uci = [];
  List<String> _san = [];

  OpeningRepository get _book => widget.openings;

  @override
  void initState() {
    super.initState();
    _query.addListener(() => setState(() {}));
    BookStars.instance.addListener(_onStars);
  }

  void _onStars() => setState(() {});

  @override
  void dispose() {
    BookStars.instance.removeListener(_onStars);
    _query.dispose();
    super.dispose();
  }

  void _push(OpeningCard c) => setState(() {
    _uci = [..._uci, c.uci];
    _san = [..._san, c.moveSan];
  });

  void _jump(int plies) => setState(() {
    _uci = _uci.sublist(0, plies);
    _san = _san.sublist(0, plies);
  });

  void _open(OpeningLine line) => setState(() {
    _uci = [...line.uci];
    _san = [...line.moves];
    _query.clear();
  });

  String get _fen {
    final b = ch.Chess();
    for (final u in _uci) {
      b.move({
        'from': u.substring(0, 2),
        'to': u.substring(2, 4),
        if (u.length > 4) 'promotion': u[4],
      });
    }
    return b.fen;
  }

  @override
  Widget build(BuildContext context) {
    final line = _book.deepestLine(_uci);
    final here = _book.currentLine(_uci);
    final tags = _book.tagsFor(_uci);
    final plan = _book.planFor(_uci);
    final trap = _book.trapFor(_uci);
    final next = _book.nextMoves(_uci, starred: BookStars.instance.paths);
    final hits = _book.search(_query.text);

    final side = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        MiniBoard(
          key: const ValueKey('db-board'),
          fen: _fen,
          lastMove: _uci.isEmpty ? null : _uci.last,
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            PxIconButton(
              icon: PxIcons.back,
              tooltip: 'Back one move',
              enabled: _uci.isNotEmpty,
              onPressed: () => _jump(_uci.length - 1),
            ),
            const SizedBox(width: 8),
            PxButton(
              title: 'Start',
              dense: true,
              expand: false,
              onPressed: _uci.isEmpty ? null : () => _jump(0),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 4,
          runSpacing: 4,
          children: [
            for (final (i, san) in _san.indexed)
              PxPressable(
                onPressed: () => _jump(i + 1),
                builder: (context, s) => Text(
                  '${i.isEven ? '${i ~/ 2 + 1}.' : ''}$san',
                  style: AppType.mono(
                    color: i == _san.length - 1
                        ? AppColors.accent
                        : s.active
                        ? AppColors.textPrimary
                        : AppColors.textSecondary,
                  ),
                ),
              ),
          ],
        ),
      ],
    );

    final info = PxBox(
      key: const ValueKey('db-position'),
      fill: PixelPalette.ink,
      edge: AppColors.accent,
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            _uci.isEmpty
                ? 'STARTING POSITION'
                : (here?.name ?? line?.name ?? 'Off the named lines'),
            style: AppType.bodyPrimary(
              size: AppType.questTitle,
              color: AppColors.textPrimary,
              height: 1.1,
            ),
          ),
          const SizedBox(height: 6),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              if (here != null || line != null)
                _Tag((here ?? line)!.eco, AppColors.textSecondary),
              for (final t in {...tags, ...?plan?.tags})
                _Tag(_tagLabel(t), _tagColor(t)),
              if (trap != null)
                _Tag(
                  trap.severity == TrapSeverity.avoid ? 'TRAP' : 'WARN',
                  AppColors.accentHot,
                ),
            ],
          ),
          if (plan != null) ...[
            const SizedBox(height: 10),
            for (final white in const [true, false])
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SizedBox(
                      width: 64,
                      child: Text(
                        white ? 'WHITE' : 'BLACK',
                        style: AppType.label(),
                      ),
                    ),
                    _Tag(
                      plan.forSide(white).label.toUpperCase(),
                      planColor(plan.forSide(white)),
                    ),
                    const SizedBox(width: 8),
                    Expanded(child: Text(plan.explain(white), style: _dim)),
                  ],
                ),
              ),
            if (plan.structure.isNotEmpty)
              Text(
                'Structure: ${plan.structure.replaceAll('_', ' ')}',
                style: _dim,
              ),
          ],
          if (trap != null && trap.rationale.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(trap.rationale, style: _body),
          ],
        ],
      ),
    );

    final main = <Widget>[
      PxTextField(controller: _query, label: 'Search openings (name or ECO)'),
      if (hits.isNotEmpty) ...[
        const SizedBox(height: 8),
        for (final l in hits.take(12))
          _LineRow(line: l, onPressed: () => _open(l)),
        const SizedBox(height: 8),
      ],
      const SizedBox(height: 12),
      info,
      const SizedBox(height: 12),
      PxHeader(
        next.isEmpty ? 'End of book' : 'Book moves (${next.length})',
        accent: AppColors.accent,
      ),
      const SizedBox(height: 8),
      for (final c in next)
        Padding(
          padding: const EdgeInsets.only(bottom: 6),
          child: _NextMoveRow(
            card: c,
            plan: _book.planAfter(_uci, c.uci),
            whiteToMove: _uci.length.isEven,
            onPressed: () => _push(c),
          ),
        ),
    ];

    return _Wide(side: side, main: main, sideWidth: 380);
  }
}

class _LineRow extends StatelessWidget {
  const _LineRow({required this.line, required this.onPressed});
  final OpeningLine line;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => PxPressable(
    onPressed: onPressed,
    builder: (context, s) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        children: [
          SizedBox(
            width: 44,
            child: Text(line.eco, style: AppType.mono(color: AppColors.accent)),
          ),
          Expanded(
            child: Text(
              line.name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: s.active ? _body : _dim,
            ),
          ),
        ],
      ),
    ),
  );
}

class _NextMoveRow extends StatelessWidget {
  const _NextMoveRow({
    required this.card,
    required this.plan,
    required this.whiteToMove,
    required this.onPressed,
  });

  final OpeningCard card;
  final PlanInfo? plan;
  final bool whiteToMove;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final side = plan?.forSide(whiteToMove);
    return PxPressable(
      key: ValueKey('db-move-${card.uci}'),
      onPressed: onPressed,
      focusOnHover: true,
      builder: (context, s) => PxBox(
        fill: s.active ? AppColors.surfaceElevated : AppColors.surface,
        edge: card.isTrap
            ? AppColors.accentHot
            : (s.active ? AppColors.accent : AppColors.border),
        pressed: s.pressed,
        padding: const EdgeInsets.fromLTRB(10, 6, 10, 6),
        child: Row(
          children: [
            SizedBox(
              width: 64,
              child: Text(
                card.moveSan,
                style: AppType.display(size: 14, color: AppColors.accent),
              ),
            ),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    card.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: _body,
                  ),
                  const SizedBox(height: 2),
                  Wrap(
                    spacing: 4,
                    runSpacing: 4,
                    children: [
                      _Tag(card.eco, AppColors.textSecondary),
                      if (side != null)
                        _Tag(side.label.toUpperCase(), planColor(side)),
                      for (final t in card.tags.take(2))
                        _Tag(_tagLabel(t), _tagColor(t)),
                      if (card.trap != null)
                        _Tag(
                          card.trap!.severity == TrapSeverity.avoid
                              ? 'TRAP'
                              : 'WARN',
                          AppColors.accentHot,
                        ),
                    ],
                  ),
                ],
              ),
            ),
            if (card.starred)
              const PxIcon(PxIcons.star, size: 12, color: AppColors.accent),
          ],
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------- keywords

const _startFen = 'rnbqkbnr/pppppppp/8/8/8/8/PPPPPPPP/RNBQKBNR w KQkq - 0 1';

class _KeywordsSection extends StatefulWidget {
  const _KeywordsSection();

  @override
  State<_KeywordsSection> createState() => _KeywordsSectionState();
}

class _KeywordsSectionState extends State<_KeywordsSection> {
  int _index = 0;

  @override
  Widget build(BuildContext context) {
    final all = KeywordRegistry.all;
    final def = all[_index];
    final effect = def.example ?? KeywordBoardEffect.none;

    final preview = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        MiniBoard(
          key: ValueKey('kw-board-${def.id}'),
          fen: effect.demoFen ?? _startFen,
          highlights: effect.highlightSquares,
          arrows: effect.arrows,
        ),
        const SizedBox(height: 10),
        Text(
          def.id.toUpperCase(),
          style: AppType.display(size: 16, color: AppColors.accentGreen),
        ),
        const SizedBox(height: 6),
        Text(def.gloss, style: _body),
        if (effect.demoCaption != null) ...[
          const SizedBox(height: 6),
          Text(effect.demoCaption!, style: _dim),
        ],
        if (def.aliases.isNotEmpty) ...[
          const SizedBox(height: 6),
          Text('Also: ${def.aliases.join(', ')}', style: _dim),
        ],
      ],
    );

    final list = <Widget>[
      Text(
        'Hover a keyword to preview it on the board. In games, these words '
        'glow inside objectives and calls.',
        style: _dim,
      ),
      const SizedBox(height: 8),
      Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          for (final (i, k) in all.indexed)
            MouseRegion(
              onEnter: (_) => setState(() => _index = i),
              child: PxChip(
                label: k.id,
                selected: i == _index,
                accent: AppColors.accentGreen,
                onPressed: () => setState(() => _index = i),
              ),
            ),
        ],
      ),
    ];
    return _Wide(side: preview, main: list, sideWidth: 380);
  }
}

// --------------------------------------------------------------- decisions

String _fadesWhen(QuestId id) => switch (id) {
  QuestId.chooseStance ||
  QuestId.openOrClosed => 'Fades if still undecided when the endgame arrives.',
  QuestId.strategicSquares =>
    'Fades when no outposts or open files are left, or in the endgame.',
  QuestId.trapAwareness => 'Fades once the trap line is off the board.',
  QuestId.kingHome =>
    'Fades once you can no longer castle, or past the '
        'opening.',
  QuestId.pawnBreak => 'Fades once the center unlocks, or in the endgame.',
  QuestId.pieceToFix =>
    'Fades once none of your knights or bishops is stuck, or in the endgame.',
  QuestId.rookPlan => 'Fades once your rooks are gone.',
  QuestId.endgamePlan => 'Only comes up in the endgame, so it never fades.',
};

String? _checkedBy(QuestId id) => switch (id) {
  QuestId.chooseStance =>
    'Challenged when pieces line up on the king you were not watching.',
  QuestId.openOrClosed =>
    'Challenged when the pawns open or lock up differently from your call.',
  QuestId.strategicSquares =>
    'Challenged when your square can be hit by pawns or your file closes. '
        'Played out once a piece gets there.',
  QuestId.trapAwareness => null,
  QuestId.kingHome =>
    'Challenged when you lose the right to castle that way, the file opens '
        'on a central king, or enemy pieces mass on your castled side.',
  QuestId.pawnBreak =>
    'Challenged when the center unlocks or your pawns on that side can no '
        'longer move. Played out once the break opens a file.',
  QuestId.pieceToFix =>
    'Played out once the piece reaches three more squares or is traded. '
        'Challenged if it is still stuck five moves later.',
  QuestId.rookPlan =>
    'Played out when a rook gets there. Challenged if the files close, the '
        'passed pawns vanish, or eight moves pass without it.',
  QuestId.endgamePlan =>
    'Played out when the king reaches the center, your passer nears the '
        'last ranks, or you win the weak pawn. Challenged when their king '
        'gets there first or the plan stalls.',
};

class _DecisionsSection extends StatelessWidget {
  const _DecisionsSection();

  @override
  Widget build(BuildContext context) {
    return ListView(
      children: [
        Text(
          'Calls come up from the board, never on a timer. Nothing tells you '
          'the right answer: the card lays out what the board says, you make '
          'the call, and it turns into objectives. After that the board keeps '
          'checking it. A call that still fits is holding; one the game has '
          'moved past gets challenged, with what changed, so you can rethink '
          'or keep it. Skip one and it waits on the shelf until the moment '
          'passes. Each coach brings their own calls: lower-rated coaches '
          'ask about king safety and traps, stronger ones about structure '
          'and pawn breaks.',
          style: _dim,
        ),
        const SizedBox(height: 12),
        for (final id in QuestId.values) ...[
          _DecisionCard(id: id),
          const SizedBox(height: 10),
        ],
      ],
    );
  }
}

class _DecisionCard extends StatelessWidget {
  const _DecisionCard({required this.id});
  final QuestId id;

  @override
  Widget build(BuildContext context) {
    final spec = relics[id]!;
    final options = questCatalog[id]?.options ?? const <QuestOption>[];
    return PxBox(
      key: ValueKey('db-decision-${id.name}'),
      fill: PixelPalette.ink,
      edge: spec.accent,
      padding: const EdgeInsets.all(12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          PxSprite(spec.sprite, size: 48),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  spec.name.toUpperCase(),
                  style: AppType.label(color: spec.accent),
                ),
                Text(
                  id.title,
                  style: AppType.bodyPrimary(
                    size: AppType.questTitle,
                    color: AppColors.textPrimary,
                    height: 1.1,
                  ),
                ),
                const SizedBox(height: 4),
                Text(id.prompt, style: _body),
                const SizedBox(height: 6),
                Text('COMES UP  ${spec.hint}', style: _dim),
                Text('FADES  ${_fadesWhen(id)}', style: _dim),
                if (_checkedBy(id) case final check?)
                  Text('CHECKED  $check', style: _dim),
                Text(
                  'COACHES  ${[for (final c in CoachId.values)
                    if (c.calls.contains(id)) c.title].join(', ')}',
                  style: _dim,
                ),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    if (options.isEmpty)
                      _Tag('CHOICES COME FROM THE POSITION', spec.accent)
                    else
                      for (final o in options)
                        _Tag(o.label.toUpperCase(), spec.accent),
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  spec.lore,
                  style: _dim.copyWith(fontStyle: FontStyle.italic),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// -------------------------------------------------------------- objectives

const _objectiveGroups = <(String, String, List<ObjectiveId>)>[
  (
    'Opening',
    'Shaped by the book plan you are playing.',
    [
      ObjectiveId.fightForCenter,
      ObjectiveId.developMinors,
      ObjectiveId.castleKingSafety,
      ObjectiveId.strikeCenter,
      ObjectiveId.openLinesToKing,
      ObjectiveId.holdMaterial,
      ObjectiveId.tradeAttackers,
      ObjectiveId.prepareBreak,
    ],
  ),
  (
    'Middlegame',
    'Follow your stance and the pawn structure.',
    [
      ObjectiveId.pawnStorm,
      ObjectiveId.respectKingSafety,
      ObjectiveId.preferKnightsClosed,
      ObjectiveId.openFiles,
      ObjectiveId.controlFiles,
      ObjectiveId.claimOutposts,
      ObjectiveId.protectWeaknesses,
      ObjectiveId.connectRooks,
      ObjectiveId.liquidateWhenAhead,
      ObjectiveId.seekStrategicAdvantage,
      ObjectiveId.maneuverFocus,
      ObjectiveId.punishDevelopmentLead,
    ],
  ),
  (
    'Minor pieces',
    'Read automatically: they name the exact piece and vanish once it is '
        'traded.',
    [
      ObjectiveId.tradeBadBishop,
      ObjectiveId.keepGoodBishop,
      ObjectiveId.rerouteKnight,
    ],
  ),
  (
    'Endgame',
    'Kings come out, pawns run.',
    [ObjectiveId.activateKing, ObjectiveId.pushPassedPawns],
  ),
  (
    'From your calls',
    'Made by answering a call; shown while it still applies.',
    [
      ObjectiveId.fightForSquares,
      ObjectiveId.tradePieces,
      ObjectiveId.keepPiecesOn,
      ObjectiveId.avoidTrap,
    ],
  ),
];

/// Groups for the database, with anything unlisted under "Other".
List<(String, String, List<ObjectiveId>)> objectiveGroups() {
  final listed = {for (final g in _objectiveGroups) ...g.$3};
  final rest = ObjectiveId.values.where((o) => !listed.contains(o)).toList();
  return [..._objectiveGroups, if (rest.isNotEmpty) ('Other', '', rest)];
}

class _ObjectivesSection extends StatelessWidget {
  const _ObjectivesSection();

  @override
  Widget build(BuildContext context) {
    return ListView(
      children: [
        for (final (title, blurb, ids) in objectiveGroups()) ...[
          PxHeader(title, accent: AppColors.accentGreen),
          if (blurb.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(blurb, style: _dim),
          ],
          const SizedBox(height: 8),
          for (final o in ids)
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  PxSprite(
                    badgeAssetForObjective(o) ?? 'quest_pending',
                    size: 24,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(o.label, style: _body),
                        Text(o.blurb, style: _dim),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          const SizedBox(height: 14),
        ],
      ],
    );
  }
}

// ------------------------------------------------------------------ grades

String _gradeRule(MoveGrade g) => switch (g) {
  MoveGrade.brilliant =>
    'A sacrifice that wins the material back (or more) by force.',
  MoveGrade.great => 'The only move that wins, a strong fork, or mate.',
  MoveGrade.interesting =>
    'A bold sacrifice near the king that does not win back right away.',
  MoveGrade.dubious =>
    'Breaks a principle: an early queen sortie or a king walk.',
  MoveGrade.mistake =>
    'Loses about two points of material when better existed.',
  MoveGrade.blunder => 'Loses three or more points, or allows mate in one.',
  MoveGrade.book => 'A known opening move from the book.',
};

String _tacticRule(TacticKind k) => switch (k) {
  TacticKind.fork => 'One piece attacks two valuable targets at once.',
  TacticKind.pin =>
    'A piece cannot move without exposing something bigger behind it.',
  TacticKind.skewer =>
    'A big piece is attacked and must move, exposing the one behind.',
  TacticKind.discovered =>
    'Moving one piece unmasks an attack from another behind it.',
  TacticKind.doubleCheck =>
    'Two pieces give check at once. Only a king move escapes.',
  TacticKind.checkmate => 'The king is in check and has no way out.',
};

/// Position, squares in danger, and the lines of force (tactic color first,
/// then what sits behind).
typedef _Demo = ({
  String fen,
  Set<String> hit,
  List<String> lines,
  List<String> behind,
});

const _tacticDemo = <TacticKind, _Demo>{
  TacticKind.fork: (
    fen: 'r3k3/2N5/8/8/8/8/8/4K3 b - - 0 1',
    hit: {'a8', 'e8'},
    lines: ['c7a8', 'c7e8'],
    behind: [],
  ),
  TacticKind.pin: (
    fen: 'r3k3/8/2n5/1B6/8/8/8/4K3 w - - 0 1',
    hit: {'c6', 'e8'},
    lines: ['b5c6'],
    behind: ['c6e8'],
  ),
  TacticKind.skewer: (
    fen: '4q3/8/8/4k3/8/8/8/4R1K1 b - - 0 1',
    hit: {'e5', 'e8'},
    lines: ['e1e5'],
    behind: ['e5e8'],
  ),
  TacticKind.discovered: (
    fen: 'k6r/8/8/8/3N4/8/1B6/K7 w - - 0 1',
    hit: {'h8'},
    lines: ['b2h8'],
    behind: ['d4c6'],
  ),
  TacticKind.doubleCheck: (
    fen: '4k3/8/3N4/8/8/8/8/4R1K1 b - - 0 1',
    hit: {'e8'},
    lines: ['d6e8', 'e1e8'],
    behind: [],
  ),
  TacticKind.checkmate: (
    fen: '3R2k1/5ppp/8/8/8/8/8/6K1 b - - 0 1',
    hit: {'g8', 'f7', 'g7', 'h7'},
    lines: ['d8g8'],
    behind: [],
  ),
};

/// Mistakes drawn on the board: the bad move, and what it ignored.
const _errorDemos =
    <
      ({
        MoveGrade grade,
        String fen,
        String bad,
        List<String> answer,
        String note,
      })
    >[
      (
        grade: MoveGrade.blunder,
        fen:
            'r1bqkbnr/pppp1ppp/2n5/4p2Q/2B1P3/8/PPPP1PPP/RNB1K1NR b KQkq - 3 3',
        bad: 'g8f6',
        answer: ['h5f7', 'c4f7'],
        note:
            'Nf6?? develops, but ignores two pieces aimed at f7. Qxf7 is mate.',
      ),
      (
        grade: MoveGrade.dubious,
        fen: 'rnbqkbnr/pppp1ppp/8/4p2Q/4P3/8/PPPP1PPP/RNB1KBNR b KQkq - 1 2',
        bad: 'd1h5',
        answer: ['g8f6', 'b8c6'],
        note: 'Qh5 comes out early. Black develops with tempo, hitting the queen.',
      ),
    ];

String _gradeRange(PositionGrade g) => switch (g) {
  PositionGrade.aPlus => 'up 5+ pawns',
  PositionGrade.a => 'up 2.5–5',
  PositionGrade.b => 'up about 1–2.5',
  PositionGrade.c => 'within a pawn',
  PositionGrade.d => 'down about 1–2.5',
  PositionGrade.dMinus => 'down 2.5–5',
  PositionGrade.f => 'down 5+ or getting mated',
};

class _GradesSection extends StatelessWidget {
  const _GradesSection();

  @override
  Widget build(BuildContext context) {
    return ListView(
      children: [
        const PxHeader('Move grades', accent: AppColors.accent),
        const SizedBox(height: 8),
        for (final g in MoveGrade.values)
          Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: Row(
              children: [
                GradeCoin(g, size: 24),
                const SizedBox(width: 10),
                SizedBox(
                  width: 120,
                  child: Text(
                    g.label,
                    style: AppType.bodyPrimary(
                      size: AppType.minBody,
                      color: gradeColor(g),
                    ),
                  ),
                ),
                Expanded(child: Text(_gradeRule(g), style: _dim)),
              ],
            ),
          ),
        const SizedBox(height: 16),
        const PxHeader('Tactics', accent: AppColors.accentHot),
        const SizedBox(height: 8),
        Wrap(
          spacing: 12,
          runSpacing: 12,
          children: [
            for (final k in TacticKind.values)
              SizedBox(
                width: 200,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    MiniBoard(
                      fen: _tacticDemo[k]!.fen,
                      highlights: _tacticDemo[k]!.hit,
                      arrows: [
                        ...arrowsFromUci(_tacticDemo[k]!.lines, tacticColor(k)),
                        ...arrowsFromUci(
                          _tacticDemo[k]!.behind,
                          ArrowTone.threat.withValues(alpha: 0.55),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Text(
                      '${k.label}!',
                      style: AppType.display(size: 12, color: tacticColor(k)),
                    ),
                    const SizedBox(height: 2),
                    Text(_tacticRule(k), style: _dim),
                  ],
                ),
              ),
          ],
        ),
        const SizedBox(height: 16),
        const PxHeader('Reading a mistake', accent: AppColors.danger),
        const SizedBox(height: 6),
        Text(
          'Red is the move that went wrong. Orange is what it ignored, or how '
          'the other side answers.',
          style: _dim,
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 12,
          runSpacing: 12,
          children: [
            for (final e in _errorDemos)
              SizedBox(
                width: 200,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    MiniBoard(
                      key: ValueKey('db-error-${e.grade.name}'),
                      fen: e.fen,
                      highlights: {e.bad.substring(2, 4)},
                      arrows: [
                        ...arrowsFromUci([e.bad], gradeColor(e.grade)),
                        ...arrowsFromUci(e.answer, AppColors.accentHot),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Row(
                      children: [
                        GradeCoin(e.grade, size: 16),
                        const SizedBox(width: 6),
                        Text(
                          e.grade.label.toUpperCase(),
                          style: AppType.display(
                            size: 12,
                            color: gradeColor(e.grade),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(e.note, style: _dim),
                  ],
                ),
              ),
          ],
        ),
        const SizedBox(height: 16),
        const PxHeader('Position grade', accent: AppColors.accentBlue),
        const SizedBox(height: 6),
        Text(
          'The letter next to the material bar. A quick read of material, '
          'pawns, king safety and loose pieces — not an engine, so it is '
          'cheap enough to run in every game.',
          style: _dim,
        ),
        const SizedBox(height: 8),
        for (final g in PositionGrade.values)
          Padding(
            padding: const EdgeInsets.only(bottom: 4),
            child: Row(
              children: [
                Container(
                  width: 32,
                  alignment: Alignment.center,
                  padding: const EdgeInsets.symmetric(vertical: 2),
                  color: gradeLetterColor(g),
                  child: Text(
                    g.letter,
                    style: AppType.display(size: 12, color: PixelPalette.ink),
                  ),
                ),
                const SizedBox(width: 10),
                SizedBox(width: 130, child: Text(g.label, style: _body)),
                Expanded(child: Text(_gradeRange(g), style: _dim)),
              ],
            ),
          ),
      ],
    );
  }
}

// ----------------------------------------------------------------- coaches

class _CoachesSection extends StatelessWidget {
  const _CoachesSection();

  @override
  Widget build(BuildContext context) {
    return ListView(
      children: [
        Text(
          'Pick a coach in the lobby. They chat a dozen times a game at most '
          'and bring two challenges. You can hide them any time.',
          style: _dim,
        ),
        const SizedBox(height: 12),
        for (final c in CoachId.values) ...[
          PxBox(
            fill: PixelPalette.ink,
            edge: c.accent,
            padding: const EdgeInsets.all(12),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                CoachPortrait(coach: c, size: 96),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        c.title.toUpperCase(),
                        style: AppType.label(color: c.accent),
                      ),
                      Text('${c.role} · ${c.eloLabel}', style: _dim),
                      const SizedBox(height: 4),
                      Text(c.blurb, style: _body),
                      const SizedBox(height: 4),
                      Text(
                        '“${c.lines(CoachCue.start).first}”',
                        style: _dim.copyWith(fontStyle: FontStyle.italic),
                      ),
                      const SizedBox(height: 6),
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: [
                          for (final ch in c.challenges)
                            _Tag(ch.label.toUpperCase(), c.accent),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
        ],
      ],
    );
  }
}

// ------------------------------------------------------------ famous games

class _FamousSection extends StatefulWidget {
  const _FamousSection();

  @override
  State<_FamousSection> createState() => _FamousSectionState();
}

class _FamousSectionState extends State<_FamousSection> {
  FamousEra? _era;

  @override
  Widget build(BuildContext context) {
    return ListView(
      key: const ValueKey('db-scroll'),
      children: [
        Text(
          'Games every player ends up seeing, from 1750 to the latest world '
          'championship. Open one in Playback and watch it with any coach.',
          style: _dim,
        ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            PxChip(
              key: const ValueKey('era-all'),
              label: 'All ${famousGames.length}',
              selected: _era == null,
              accent: AppColors.accentHot,
              onPressed: () => setState(() => _era = null),
            ),
            for (final e in FamousEra.values)
              PxChip(
                key: ValueKey('era-${e.name}'),
                label: '${e.label} · ${e.span}',
                selected: _era == e,
                accent: AppColors.accentHot,
                onPressed: () => setState(() => _era = e),
              ),
          ],
        ),
        const SizedBox(height: 12),
        for (final f in famousGames.where(
          (f) => _era == null || f.era == _era,
        )) ...[
          PxBox(
            key: ValueKey('famous-card-${f.id}'),
            fill: PixelPalette.ink,
            edge: AppColors.accentHot,
            padding: const EdgeInsets.all(12),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  width: 120,
                  child: MiniBoard(
                    fen: f.record.positions().last,
                    lastMove: f.record.uci.last,
                    flipped: f.result == '0-1',
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        f.title.toUpperCase(),
                        style: AppType.label(color: AppColors.accentHot),
                      ),
                      Text(
                        '${f.white} vs ${f.black} · ${f.event} ${f.year} · '
                        '${f.result}',
                        style: _dim,
                      ),
                      const SizedBox(height: 4),
                      Text(f.summary, style: _body),
                      const SizedBox(height: 4),
                      Text(
                        f.why,
                        style: _dim.copyWith(fontStyle: FontStyle.italic),
                      ),
                      const SizedBox(height: 8),
                      PxButton(
                        key: ValueKey('famous-open-${f.id}'),
                        title: 'Open in playback',
                        dense: true,
                        expand: false,
                        accent: PixelPalette.cyan,
                        trailing: const PxIcon(
                          PxIcons.play,
                          size: 12,
                          color: AppColors.textPrimary,
                        ),
                        onPressed: () => context.go('/replay?famous=${f.id}'),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
        ],
      ],
    );
  }
}

// -------------------------------------------------------------------- tips

const _tips = [
  'Hover any glowing keyword to see it on the board.',
  'Hover a book move to preview the plan it leads to.',
  'Star a book move to pin it to the top of the list, every game.',
  'Skipped a call? It waits on the shelf until it stops mattering — then '
      'it fades.',
  'Objectives tick themselves off from the board. You never have to mark '
      'them.',
  'The letter grade is a quick read, not an engine. Trust your eyes first.',
  'Ahead in material? Liquidate: trade pieces, not pawns, until the '
      'win is simple. Behind? Keep pieces on and make threats.',
  'Five moves into a plan with a piece still stuck? Fix that piece first.',
  'Rooks belong on open files, the 7th rank, or behind passed pawns.',
  'Before every move: checks, captures, threats — for both sides.',
  'A bishop stuck behind its own pawns is a bad bishop. Trade it or free '
      'it.',
  'A knight on the rim is dim. Bring it toward the center.',
  'Press M anywhere to mute.',
  'Turn grades, the position letter, or auto-opening calls off in '
      'Settings.',
];

class _TipsSection extends StatelessWidget {
  const _TipsSection();

  @override
  Widget build(BuildContext context) {
    return ListView(
      children: [
        for (final (i, t) in _tips.indexed)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  width: 32,
                  child: Text(
                    '${i + 1}'.padLeft(2, '0'),
                    style: AppType.display(size: 12, color: AppColors.accent),
                  ),
                ),
                Expanded(child: Text(t, style: _body)),
              ],
            ),
          ),
      ],
    );
  }
}
