import 'package:material_ui/material_ui.dart';

import 'package:chessx/game/game_session.dart';
import 'package:chessx/keywords/keyword_definition.dart';
import 'package:chessx/objectives/call_reader.dart';
import 'package:chessx/objectives/models.dart';
import 'package:chessx/objectives/quest_catalog.dart';
import 'package:chessx/ui/arcade/px_button.dart';
import 'package:chessx/ui/arcade/px_dialog.dart';
import 'package:chessx/ui/arcade/px_icons.dart';
import 'package:chessx/ui/arcade/px_sprite.dart';
import 'package:chessx/ui/arcade/px_tokens.dart';
import 'package:chessx/ui/feedback/feedback_intent.dart';
import 'package:chessx/ui/feedback/feedback_system.dart';
import 'package:chessx/ui/theme/app_colors.dart';
import 'package:chessx/ui/theme/app_motion.dart';
import 'package:chessx/ui/theme/app_type.dart';
import 'package:chessx/ui/widgets/decision_badges.dart';
import 'package:chessx/ui/widgets/interactive_keywords.dart';
import 'package:chessx/ui/widgets/relics.dart';

const _previewOwner = 'quest';

/// Non-modal call card. The board stays live; clicking anywhere else (or
/// ✕) puts the call back on the shelf, where it keeps glowing.
class QuestPopupHost extends StatefulWidget {
  const QuestPopupHost({super.key, required this.session});

  final GameSession session;

  @override
  State<QuestPopupHost> createState() => _QuestPopupHostState();
}

class _QuestPopupHostState extends State<QuestPopupHost> {
  QuestId? _announced;

  void _later() {
    final objs = widget.session.objectives;
    if (objs.activeQuest == null) return;
    widget.session.clearKeywordEffect(owner: _previewOwner);
    FeedbackSystem.instance.emit(FeedbackIntent.questClose);
    objs.skipActiveQuest();
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.session,
      builder: (context, _) {
        final id = widget.session.objectives.activeQuest;
        if (id == null) {
          _announced = null;
          return const SizedBox.shrink();
        }
        if (questCatalog[id] == null) return const SizedBox.shrink();

        if (_announced != id) {
          _announced = id;
          WidgetsBinding.instance.addPostFrameCallback((_) {
            FeedbackSystem.instance.emit(FeedbackIntent.questOpen);
          });
        }

        // Wide: over the sidebar deck so the whole board (and square
        // previews) and both clocks stay in view. Narrow: over the tab deck.
        return LayoutBuilder(
          builder: (context, c) {
            final wide = c.maxWidth >= 980 && c.maxHeight >= 560;
            return Padding(
              padding: EdgeInsets.only(bottom: wide ? 176 : 0),
              child: Align(
                alignment: wide
                    ? Alignment.bottomRight
                    : Alignment.bottomCenter,
                child: ConstrainedBox(
                  constraints: BoxConstraints(
                    maxWidth: wide ? (c.maxWidth * 0.42).clamp(440, 640) : 460,
                    maxHeight: c.maxHeight - (wide ? 176 : 0),
                  ),
                  child: TapRegion(
                    groupId: decisionTapGroup,
                    onTapOutside: (_) => _later(),
                    child: TweenAnimationBuilder<double>(
                      key: ValueKey(id),
                      tween: Tween(begin: 0, end: 1),
                      duration: AppMotion.slow,
                      curve: AppMotion.pop,
                      builder: (context, t, child) => Opacity(
                        opacity: t < 0.2 ? 0 : 1,
                        child: Transform.translate(
                          offset: Offset(0, 24 * (1 - t)),
                          child: child,
                        ),
                      ),
                      child: _DecisionCard(
                        session: widget.session,
                        id: id,
                        onLater: _later,
                      ),
                    ),
                  ),
                ),
              ),
            );
          },
        );
      },
    );
  }
}

class _DecisionCard extends StatelessWidget {
  const _DecisionCard({
    required this.session,
    required this.id,
    required this.onLater,
  });

  final GameSession session;
  final QuestId id;
  final VoidCallback onLater;

  static String _choiceIcon(QuestId quest, String option) =>
      badgeAssetForQuest(quest, option) ??
      switch (option) {
        'understood' || 'study' => 'assets/badges/trap.svg',
        _ => 'assets/badges/squares.svg',
      };

  void _preview(Set<String> squares, [List<BoardArrow> arrows = const []]) {
    if (squares.isEmpty && arrows.isEmpty) {
      session.clearKeywordEffect(owner: _previewOwner);
      return;
    }
    session.setKeywordEffect(
      KeywordBoardEffect(
        mode: KeywordBoardMode.highlight,
        highlightSquares: squares,
        arrows: arrows,
      ),
      owner: _previewOwner,
    );
  }

  void _unpreview() => _preview(const {});

  Future<void> _choose(QuestOption o) async {
    final objs = session.objectives;
    session.clearKeywordEffect(owner: _previewOwner);
    FeedbackSystem.instance.emit(FeedbackIntent.questConfirm);
    objs.answerActiveQuest(o.id);
    objs.refresh(
      chess: session.chess,
      phase: session.gamePhase,
      playerIsWhite: session.orientationWhite,
      uciMoves: session.uciMoves,
      openings: session.openings,
    );
    await Future<void>.delayed(const Duration(milliseconds: 80));
    FeedbackSystem.instance.emit(FeedbackIntent.badgeEarn);
  }

  @override
  Widget build(BuildContext context) {
    final objs = session.objectives;
    final spec = relics[id]!;
    final current = objs.quests[id]?.answer;
    final options = objs.optionsFor(id);
    final trap = id == QuestId.trapAwareness
        ? objs.activeTrap?.rationale
        : null;
    final body = trap?.isNotEmpty == true ? trap! : id.prompt;
    final challenge = objs.callChecks[id];
    final changed = challenge?.health == CallHealth.challenged
        ? challenge
        : null;
    final reason = objs.questReasons[id];
    final clues = objs.cluesFor(id);
    final bodyStyle = AppType.bodyPrimary(size: AppType.body, height: 1.2);

    final header = Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        PxSprite(spec.sprite, size: 40),
        const SizedBox(width: 10),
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
            ],
          ),
        ),
        PxIconButton(
          icon: PxIcons.close,
          tooltip: 'Later (waits on the shelf)',
          onPressed: onLater,
        ),
      ],
    );

    final prompt = <Widget>[
      if (changed != null) ...[
        MouseRegion(
          onEnter: (_) => _preview(changed.squares, changed.arrows),
          onExit: (_) => _unpreview(),
          child: _Note(
            key: const ValueKey('quest-changed'),
            label: 'WHAT CHANGED',
            text: changed.note,
            accent: AppColors.accentHot,
          ),
        ),
        const SizedBox(height: 8),
      ] else if (reason != null) ...[
        _Note(
          key: const ValueKey('quest-reason'),
          label: 'WHY NOW',
          text: reason,
          accent: spec.accent,
        ),
        const SizedBox(height: 8),
      ],
      PxTypewriter(
        text: body,
        style: bodyStyle,
        done: InteractiveKeywordText(
          text: body,
          session: session,
          baseStyle: bodyStyle,
        ),
      ),
    ];

    final clueList = <Widget>[
      Text(
        'WHAT THE BOARD SAYS',
        style: AppType.label(color: AppColors.textSecondary),
      ),
      const SizedBox(height: 4),
      for (final (i, clue) in clues.take(3).indexed)
        _ClueRow(
          key: ValueKey('quest-clue-$i'),
          clue: clue,
          accent: spec.accent,
          onHover: (on) =>
              on ? _preview(clue.squares, clue.arrows) : _unpreview(),
        ),
    ];

    Widget optionButton(int i, QuestOption opt) => MouseRegion(
      onEnter: (_) => _preview(opt.squares.toSet()),
      onExit: (_) => _unpreview(),
      child: PxButton(
        key: ValueKey('quest-option-${opt.id}'),
        title: opt.label,
        dense: true,
        focusOnHover: true,
        selected: opt.id == current,
        autofocus: i == 0,
        onPressed: () => _choose(opt),
        trailing: PxSprite(_choiceIcon(id, opt.id), size: 24),
      ),
    );

    return Padding(
      padding: const EdgeInsets.all(12),
      child: Material(
        type: MaterialType.transparency,
        child: PxBox(
          fill: PixelPalette.ink,
          edge: spec.accent,
          edgeWidth: Px.borderThick,
          shadowDepth: Px.drop * 2,
          padding: const EdgeInsets.fromLTRB(14, 10, 10, 12),
          child: LayoutBuilder(
            builder: (context, c) {
              // Wide cards put the prompt beside the clues and every option
              // on one row, so the card stays short.
              final wide = c.maxWidth >= 520;
              final shortLabels = options.every((o) => o.label.length <= 18);
              final perRow = wide && options.length <= 4 && shortLabels
                  ? options.length
                  : (options.length > 2 && c.maxWidth >= 300 && shortLabels
                        ? 2
                        : 1);
              final optionWidth = (c.maxWidth - 6 * (perRow - 1)) / perRow;
              return SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    header,
                    const SizedBox(height: 8),
                    if (wide && clues.isNotEmpty)
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            flex: 5,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: prompt,
                            ),
                          ),
                          const SizedBox(width: 14),
                          Expanded(
                            flex: 4,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: clueList,
                            ),
                          ),
                        ],
                      )
                    else ...[
                      ...prompt,
                      if (clues.isNotEmpty) ...[
                        const SizedBox(height: 10),
                        ...clueList,
                      ],
                    ],
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        for (final (i, opt) in options.indexed)
                          SizedBox(
                            width: optionWidth,
                            child: optionButton(i, opt),
                          ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'No right answer. The board will judge it. Click away '
                      'to decide later.',
                      textAlign: TextAlign.center,
                      style: AppType.bodySecondary(size: AppType.minCaption),
                    ),
                  ],
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}

class _Note extends StatelessWidget {
  const _Note({
    super.key,
    required this.label,
    required this.text,
    required this.accent,
  });

  final String label;
  final String text;
  final Color accent;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.fromLTRB(8, 4, 8, 4),
    color: accent.withValues(alpha: 0.14),
    child: Text.rich(
      TextSpan(
        children: [
          TextSpan(
            text: '$label  ',
            style: AppType.label(color: accent),
          ),
          TextSpan(
            text: text,
            style: AppType.bodySecondary(
              size: AppType.minBody,
              color: AppColors.textPrimary,
            ),
          ),
        ],
      ),
    ),
  );
}

/// One board fact. Hovering shows it on the board.
class _ClueRow extends StatelessWidget {
  const _ClueRow({
    super.key,
    required this.clue,
    required this.accent,
    required this.onHover,
  });

  final Clue clue;
  final Color accent;
  final ValueChanged<bool> onHover;

  @override
  Widget build(BuildContext context) {
    final live = clue.squares.isNotEmpty || clue.arrows.isNotEmpty;
    return MouseRegion(
      cursor: live ? SystemMouseCursors.help : MouseCursor.defer,
      onEnter: live ? (_) => onHover(true) : null,
      onExit: live ? (_) => onHover(false) : null,
      child: Padding(
        padding: const EdgeInsets.only(top: 3),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.only(top: 4, right: 8),
              child: Container(
                width: 6,
                height: 6,
                color: live ? accent : AppColors.textSecondary,
              ),
            ),
            Expanded(
              child: Text(
                clue.text,
                style: AppType.bodySecondary(
                  size: AppType.minBody,
                  color: AppColors.textPrimary,
                  height: 1.2,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
