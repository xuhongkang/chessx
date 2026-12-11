import 'package:flutter_animate/flutter_animate.dart';
import 'package:material_ui/material_ui.dart';

import 'package:chessx/game/game_phase.dart';
import 'package:chessx/game/game_session.dart';
import 'package:chessx/objectives/models.dart';
import 'package:chessx/openings/book_stars.dart';
import 'package:chessx/openings/opening_repository.dart';
import 'package:chessx/ui/arcade/px_icons.dart';
import 'package:chessx/ui/arcade/px_pressable.dart';
import 'package:chessx/ui/arcade/px_tokens.dart';
import 'package:chessx/ui/feedback/feedback_intent.dart';
import 'package:chessx/ui/feedback/feedback_system.dart';
import 'package:chessx/ui/theme/app_colors.dart';
import 'package:chessx/ui/theme/app_motion.dart';
import 'package:chessx/ui/theme/app_type.dart';
import 'package:chessx/objectives/objective_defs.dart';
import 'package:chessx/ui/widgets/objective_cards.dart';
import 'package:chessx/ui/widgets/tag_chip.dart';
import 'package:chessx/ui/widgets/interactive_keywords.dart';

Color phaseAccent(GamePhase phase) => switch (phase) {
  GamePhase.opening => AppColors.accentGreen,
  GamePhase.middlegame => AppColors.accentBlue,
  GamePhase.endgame => AppColors.accentHot,
};

/// Book continuations as "cartridge" cards. Number keys 1–9 play them
/// (wired in the game screen).
class BookPanel extends StatelessWidget {
  const BookPanel({super.key, required this.session});

  final GameSession session;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: session,
      builder: (context, _) {
        final cards = session.openingCards;
        final canPlay = session.isPlayerToMove;
        if (cards.isEmpty) {
          return Padding(
            padding: const EdgeInsets.all(8),
            child: Text(
              'Out of book. Your objectives keep tracking the position.',
              style: AppType.bodySecondary(size: AppType.minBody),
            ),
          );
        }
        return ListView.separated(
          padding: const EdgeInsets.all(8),
          itemCount: cards.length,
          separatorBuilder: (_, _) => const SizedBox(height: 8),
          itemBuilder: (context, i) {
            final info = session.openings.planAfter(
              session.uciMoves,
              cards[i].uci,
            );
            return MouseRegion(
              onEnter: (_) =>
                  session.objectives.setPlanPreview(cards[i].moveSan, info),
              onExit: (_) => session.objectives.setPlanPreview(null, null),
              child: Stack(
                children: [
                  _MoveCard(
                    card: cards[i],
                    index: i,
                    enabled: canPlay,
                    plan: info?.forSide(session.orientationWhite),
                    onTap: () {
                      session.objectives.setPlanPreview(null, null);
                      session.playOpeningCard(cards[i]);
                    },
                  ),
                  Positioned(
                    right: 4,
                    bottom: 6,
                    child: _StarToggle(
                      key: ValueKey('star-${cards[i].path}'),
                      starred: cards[i].starred,
                      onTap: () => BookStars.instance.toggle(cards[i].path),
                    ),
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }
}

class _MoveCard extends StatelessWidget {
  const _MoveCard({
    required this.card,
    required this.index,
    required this.enabled,
    required this.onTap,
    this.plan,
  });

  final OpeningCard card;
  final int index;
  final bool enabled;
  final VoidCallback onTap;

  /// The player's plan if this move is played.
  final OpeningPlan? plan;

  @override
  Widget build(BuildContext context) {
    final avoid = card.trap?.severity == TrapSeverity.avoid;
    final tone = card.isTrap ? AppColors.accentHot : AppColors.accent;
    return PxPressable(
          enabled: enabled,
          onPressed: onTap,
          builder: (context, s) {
            final dim = !s.enabled;
            return Opacity(
              opacity: dim ? 0.5 : 1,
              child: PxBox(
                fill: s.active ? AppColors.surfaceElevated : AppColors.surface,
                edge: s.active || card.isTrap ? tone : AppColors.border,
                shadowDepth: Px.drop,
                pressed: s.pressed,
                padding: const EdgeInsets.fromLTRB(8, 8, 30, 8),
                child: Row(
                  children: [
                    Container(
                      width: 28,
                      height: 28,
                      alignment: Alignment.center,
                      color: dim ? AppColors.surfaceElevated : tone,
                      child: Text(
                        index < 9 ? '${index + 1}' : '·',
                        style: AppType.display(
                          size: 16,
                          color: PixelPalette.ink,
                          height: 1,
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Wrap(
                            spacing: 6,
                            runSpacing: 4,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              Text(
                                card.moveSan,
                                style: AppType.display(
                                  size: 16,
                                  color: tone,
                                  height: 1.2,
                                ),
                              ),
                              TagChip(card.eco, color: AppColors.accentBlue),
                              if (card.isTrap)
                                TagChip(
                                  avoid ? 'TRAP' : 'WARN',
                                  color: AppColors.accentHot,
                                ),
                              if (plan case final p?)
                                TagChip(p.label, color: planColor(p)),
                              if (dim) Text('WAIT', style: AppType.label()),
                            ],
                          ),
                          const SizedBox(height: 2),
                          Text(
                            avoid
                                ? 'Trap — study, don’t blunder into it'
                                : card.name,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: AppType.bodySecondary(size: AppType.minBody),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        )
        .animate()
        .fadeIn(duration: AppMotion.fast, delay: (30 * index).ms)
        .slideX(
          begin: 0.05,
          curve: AppMotion.snappy,
          duration: AppMotion.normal,
        );
  }
}

/// Pins a book move to the top of the list for this position.
class _StarToggle extends StatefulWidget {
  const _StarToggle({super.key, required this.starred, required this.onTap});

  final bool starred;
  final VoidCallback onTap;

  @override
  State<_StarToggle> createState() => _StarToggleState();
}

class _StarToggleState extends State<_StarToggle> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final on = widget.starred;
    return Tooltip(
      message: on ? 'Unstar' : 'Star: always list this move first',
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hover = true),
        onExit: (_) => setState(() => _hover = false),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () {
            FeedbackSystem.instance.emit(FeedbackIntent.uiPress);
            widget.onTap();
          },
          child: Padding(
            padding: const EdgeInsets.all(4),
            child: PxIcon(
              PxIcons.star,
              size: 14,
              color: on
                  ? AppColors.accent
                  : (_hover ? AppColors.textSecondary : AppColors.border),
            ),
          ),
        ),
      ),
    );
  }
}

Color planColor(OpeningPlan p) => switch (p) {
  OpeningPlan.aggro => AppColors.accentHot,
  OpeningPlan.defend => AppColors.accentBlue,
  OpeningPlan.counter => PixelPalette.lime,
  OpeningPlan.center => AppColors.accent,
  OpeningPlan.maneuver => PixelPalette.mist,
};

/// Objectives: the book plan while it applies, a trap alert, then one card
/// per objective the game trains, each with its quick check and live tasks.
class GoalsPanel extends StatefulWidget {
  const GoalsPanel({
    super.key,
    required this.session,
    this.compact = false,
    this.showCheck = true,
  });

  final GameSession session;
  final bool compact;

  /// Pin the due quick check at the top (off when the layout shows it
  /// elsewhere).
  final bool showCheck;

  @override
  State<GoalsPanel> createState() => _GoalsPanelState();
}

class _GoalsPanelState extends State<GoalsPanel> {
  Set<String>? _chimed;

  void _maybeChime(Set<String> done) {
    if (identical(done, _chimed)) return;
    _chimed = done;
    if (done.isEmpty) return;
    FeedbackSystem.instance.emit(FeedbackIntent.objectiveDone);
  }

  @override
  Widget build(BuildContext context) {
    final session = widget.session;
    final compact = widget.compact;
    return ListenableBuilder(
      listenable: session,
      builder: (context, _) {
        final phase = session.gamePhase;
        final objs = session.objectives;
        final accent = phaseAccent(phase);
        final white = session.orientationWhite;
        _maybeChime(objs.completedNow);
        final awake = [
          for (final c in objs.trained)
            if (objs.stateOf(c).awake) c,
        ];
        final plan = <Widget>[
          if (objs.planPreview == null)
            if (objs.planInfo case final info?
                when phase == GamePhase.opening) ...[
              _PlanCard(
                plan: info.forSide(white),
                title: objs.lastBookLine?.name,
                text: info.explain(white),
              ),
              const SizedBox(height: 8),
            ] else if (!compact && awake.isEmpty) ...[
              InteractiveKeywordText(
                text: phase.blurb,
                session: session,
                baseStyle: AppType.bodySecondary(size: AppType.minBody),
              ),
              const SizedBox(height: 8),
            ],
        ];
        final trap =
            objs.trapThreatens && !objs.trained.contains(Objective.fundamentals)
            ? objs.activeTrap
            : null;

        // Actions mode: pending quick checks take the whole body until
        // they are answered; the objectives come back after.
        final actions = widget.showCheck ? objs.dueChecks : const <Objective>[];
        final acting = actions.isNotEmpty;

        // A hovered book move's plan takes the top slot so it is always in
        // view.
        final preview = [
          if (objs.planPreview case final preview?) ...[
            _PlanCard(
              plan: preview.info.forSide(white),
              title: 'IF YOU PLAY ${preview.san}',
              text: preview.info.explain(white),
              preview: true,
            ),
            const SizedBox(height: 8),
          ],
        ];

        final header = Padding(
          padding: const EdgeInsets.fromLTRB(8, 8, 8, 6),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Text(
                    'OBJECTIVES',
                    style: AppType.display(size: 16, color: accent),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: objs.tasksDone == 0
                        ? const SizedBox.shrink()
                        : Tooltip(
                            message: 'Tasks completed this game',
                            child: Text(
                              '${objs.tasksDone} DONE',
                              key: const ValueKey('objectives-progress'),
                              textAlign: TextAlign.right,
                              maxLines: 1,
                              overflow: TextOverflow.fade,
                              softWrap: false,
                              style: AppType.label(
                                color: AppColors.accentGreen,
                              ),
                            ),
                          ),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              Wrap(
                spacing: 6,
                runSpacing: 4,
                children: [
                  TagChip(phase.label, color: accent),
                  if (acting) ...[
                    TagChip(
                      actions.length == 1
                          ? 'ACTION PENDING'
                          : '${actions.length} ACTIONS PENDING',
                      key: const ValueKey('actions-mode'),
                      color: AppColors.accent,
                    ),
                  ],
                ],
              ),
            ],
          ),
        );

        const listPadding = EdgeInsets.fromLTRB(8, 2, 8, 8);
        final body = acting
            ? ListView(
                key: const ValueKey('goals-actions'),
                padding: listPadding,
                children: [
                  for (final c in actions) ...[
                    QuickCheckBar(session: session, objective: c),
                    const SizedBox(height: 8),
                  ],
                  ...preview,
                  Text(
                    'Your objectives come back once these are answered.',
                    style: AppType.bodySecondary(size: AppType.minCaption),
                  ),
                ],
              )
            : ListView(
                key: const ValueKey('goals-objectives'),
                padding: listPadding,
                children: [
                  ...preview,
                  if (trap != null) ...[
                    PxBox(
                      key: const ValueKey('trap-alert'),
                      fill: PixelPalette.ink,
                      edge: AppColors.accentHot,
                      padding: const EdgeInsets.all(8),
                      child: Text.rich(
                        TextSpan(
                          children: [
                            TextSpan(
                              text: 'TRAP AHEAD  ',
                              style: AppType.label(color: AppColors.accentHot),
                            ),
                            TextSpan(
                              text: trap.rationale.isEmpty
                                  ? 'A known trap is one book move away.'
                                  : trap.rationale,
                              style: AppType.bodySecondary(
                                size: AppType.minBody,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 8),
                  ],
                  // On phones live objectives come before the book plan;
                  // sleeping objectives always go last.
                  if (!compact) ...plan,
                  for (final c in awake)
                    ObjectiveCard(
                      session: session,
                      objective: c,
                      compact: compact,
                    ),
                  if (compact) ...plan,
                  for (final c in objs.trained)
                    if (!awake.contains(c))
                      ObjectiveCard(
                        session: session,
                        objective: c,
                        compact: compact,
                      ),
                ],
              );

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            header,
            Expanded(
              child: AnimatedSwitcher(
                duration: AppMotion.slow,
                switchInCurve: AppMotion.snappy,
                transitionBuilder: (child, a) => FadeTransition(
                  opacity: a,
                  child: SlideTransition(
                    position: Tween(
                      begin: const Offset(0, 0.03),
                      end: Offset.zero,
                    ).animate(a),
                    child: child,
                  ),
                ),
                child: body,
              ),
            ),
          ],
        );
      },
    );
  }
}

class _PlanCard extends StatelessWidget {
  const _PlanCard({
    required this.plan,
    required this.text,
    this.title,
    this.preview = false,
  });

  final OpeningPlan plan;
  final String text;
  final String? title;
  final bool preview;

  @override
  Widget build(BuildContext context) {
    final color = planColor(plan);
    return PxBox(
      key: ValueKey(preview ? 'plan-preview' : 'plan-card'),
      fill: preview ? PixelPalette.ink : AppColors.surface,
      edge: preview ? color.withValues(alpha: 0.6) : color,
      padding: const EdgeInsets.fromLTRB(8, 6, 8, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                color: color,
                child: Text(
                  plan.label.toUpperCase(),
                  style: AppType.display(
                    size: 16,
                    color: PixelPalette.ink,
                    height: 1,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              if (title != null)
                Expanded(
                  child: Text(
                    title!,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: AppType.label(color: color),
                  ),
                )
              else
                const Spacer(),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            text,
            style: AppType.bodySecondary(
              size: AppType.minBody,
              color: preview ? AppColors.textSecondary : AppColors.textPrimary,
            ),
          ),
        ],
      ),
    );
  }
}
