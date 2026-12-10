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
import 'package:chessx/ui/widgets/relics.dart';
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
            padding: const EdgeInsets.all(12),
            child: Text(
              'Out of book. Your objectives keep tracking the position.',
              style: AppType.bodySecondary(size: AppType.minBody),
            ),
          );
        }
        return ListView.separated(
          padding: const EdgeInsets.all(12),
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
                              _Tag(card.eco, AppColors.accentBlue),
                              if (card.isTrap)
                                _Tag(
                                  avoid ? 'TRAP' : 'WARN',
                                  AppColors.accentHot,
                                ),
                              if (plan case final p?)
                                _Tag(p.label.toUpperCase(), planColor(p)),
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

class _Tag extends StatelessWidget {
  const _Tag(this.text, this.color);
  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
      decoration: BoxDecoration(
        border: Border.all(color: color, width: Px.border),
      ),
      child: Text(
        text,
        maxLines: 1,
        overflow: TextOverflow.clip,
        softWrap: false,
        style: AppType.mono(color: color, height: 1),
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

/// Objectives first: the book plan for the player's side, what it means
/// right now, and the checklist it produces. The calls shelf follows when
/// [showRelics] (phone layout, where the sidebar shelf isn't visible).
class GoalsPanel extends StatefulWidget {
  const GoalsPanel({
    super.key,
    required this.session,
    this.compact = false,
    this.showRelics = false,
  });

  final GameSession session;
  final bool compact;
  final bool showRelics;

  @override
  State<GoalsPanel> createState() => _GoalsPanelState();
}

class _GoalsPanelState extends State<GoalsPanel> {
  Set<ObjectiveId>? _chimed;

  void _maybeChime(Set<ObjectiveId> done) {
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
        final list = objs.objectives.take(compact ? 5 : 8).toList();
        final done = list.where((o) => o.done).length;
        _maybeChime(objs.completedNow);

        return ListView(
          padding: const EdgeInsets.all(12),
          children: [
            Row(
              children: [
                Text(
                  'OBJECTIVES',
                  style: AppType.display(size: 16, color: accent),
                ),
                const Spacer(),
                if (list.isNotEmpty)
                  Text(
                    '$done/${list.length}',
                    key: const ValueKey('objectives-progress'),
                    style: AppType.display(
                      size: 16,
                      color: done == list.length
                          ? AppColors.accentGreen
                          : AppColors.textSecondary,
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 4),
            Row(
              children: [
                _Tag(phase.label.toUpperCase(), accent),
                if (objs.effectiveStance != PlayerStance.undecided) ...[
                  const SizedBox(width: 6),
                  _Tag(
                    objs.effectiveStance.label.toUpperCase(),
                    AppColors.textSecondary,
                  ),
                ],
              ],
            ),
            const SizedBox(height: 8),
            // A hovered book move's plan takes the top slot so it is
            // always in view.
            if (objs.planPreview case final preview?)
              _PlanCard(
                plan: preview.info.forSide(white),
                title: 'IF YOU PLAY ${preview.san}',
                text: preview.info.explain(white),
                preview: true,
              )
            else if (objs.planInfo case final info?)
              _PlanCard(
                plan: info.forSide(white),
                title: objs.lastBookLine?.name,
                text: info.explain(white),
              )
            else if (!compact)
              InteractiveKeywordText(
                text: phase.blurb,
                session: session,
                baseStyle: AppType.bodySecondary(size: AppType.minBody),
              ),
            const SizedBox(height: 10),
            for (final o in list)
              if (objs.completedNow.contains(o.id))
                InteractiveObjectiveTile(
                      item: o,
                      session: session,
                      compact: compact,
                    )
                    .animate()
                    .shimmer(
                      color: AppColors.accentGreen,
                      duration: const Duration(milliseconds: 900),
                    )
                    .scaleXY(
                      begin: 1.04,
                      end: 1,
                      duration: AppMotion.normal,
                      curve: Curves.easeOutBack,
                    )
              else
                InteractiveObjectiveTile(
                  item: o,
                  session: session,
                  compact: compact,
                ),
            if (widget.showRelics) ...[
              const SizedBox(height: 12),
              RelicShelf(session: session, compact: true),
            ],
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
