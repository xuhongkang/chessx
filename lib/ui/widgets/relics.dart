import 'package:flutter_animate/flutter_animate.dart';
import 'package:material_ui/material_ui.dart';

import 'package:chessx/game/game_session.dart';
import 'package:chessx/objectives/call_reader.dart';
import 'package:chessx/objectives/models.dart';
import 'package:chessx/objectives/objectives_controller.dart';
import 'package:chessx/ui/arcade/px_button.dart';
import 'package:chessx/ui/arcade/px_dialog.dart';
import 'package:chessx/ui/arcade/px_pressable.dart';
import 'package:chessx/ui/arcade/px_sprite.dart';
import 'package:chessx/ui/arcade/px_tokens.dart';
import 'package:chessx/ui/feedback/feedback_intent.dart';
import 'package:chessx/ui/feedback/feedback_system.dart';
import 'package:chessx/ui/theme/app_colors.dart';
import 'package:chessx/ui/theme/app_motion.dart';
import 'package:chessx/ui/theme/app_type.dart';
import 'package:chessx/ui/widgets/decision_badges.dart';

/// One call per decision (shown to players as "calls"; "relic" is the code
/// name). Made by answering; glows while undecided.
class RelicSpec {
  const RelicSpec({
    required this.sprite,
    required this.name,
    required this.accent,
    required this.lore,
    required this.hint,
  });

  final String sprite;
  final String name;
  final Color accent;
  final String lore;

  /// When the call comes up (shown while locked).
  final String hint;
}

const relics = <QuestId, RelicSpec>{
  QuestId.chooseStance: RelicSpec(
    sprite: 'relic_stance',
    name: 'Stance call',
    accent: PixelPalette.red,
    lore:
        'How you mean to play the middlegame: go after the king, hold firm, '
        'or improve slowly.',
    hint: 'Comes up once your pieces are out and your king is safe.',
  ),
  QuestId.openOrClosed: RelicSpec(
    sprite: 'relic_lens',
    name: 'Structure call',
    accent: PixelPalette.cyan,
    lore:
        'Whether the pawns leave roads open for bishops and rooks, or lock '
        'things up for knights.',
    hint: 'Comes up when the center locks or the central files open.',
  ),
  QuestId.strategicSquares: RelicSpec(
    sprite: 'relic_compass',
    name: 'Target call',
    accent: PixelPalette.sky,
    lore: 'The one square or file your pieces should fight for.',
    hint: 'Comes up when an outpost or open file is there to fight for.',
  ),
  QuestId.trapAwareness: RelicSpec(
    sprite: 'relic_lantern',
    name: 'Trap call',
    accent: PixelPalette.orange,
    lore: 'A known trap is near. Know it before the board springs it.',
    hint: 'Comes up when a book move nearby walks into a trap.',
  ),
  QuestId.kingHome: RelicSpec(
    sprite: 'relic_crown',
    name: 'King call',
    accent: PixelPalette.coin,
    lore:
        'Where your king will live: tucked away on one side, or in the '
        'middle while the center stays shut.',
    hint: 'Comes up in the opening, once pieces start coming out.',
  ),
  QuestId.pawnBreak: RelicSpec(
    sprite: 'relic_hammer',
    name: 'Break call',
    accent: PixelPalette.mist,
    lore:
        'Which side you will open with a pawn break once the center '
        'locks.',
    hint: 'Comes up when the center pawns lock head to head.',
  ),
  QuestId.pieceToFix: RelicSpec(
    sprite: 'relic_wrench',
    name: 'Fix-a-piece call',
    accent: PixelPalette.steel,
    lore:
        'Your worst piece decides how strong your team is. Pick the one '
        'that is stuck and free it.',
    hint: 'Comes up when a knight or bishop has almost nowhere to go.',
  ),
  QuestId.rookPlan: RelicSpec(
    sprite: 'relic_tower',
    name: 'Rook call',
    accent: PixelPalette.navy,
    lore:
        'What your rooks go after: an open file, the 7th rank, doubling '
        'up, or the square behind a passed pawn.',
    hint: 'Comes up when a file opens and no rook of yours is on it.',
  ),
  QuestId.endgamePlan: RelicSpec(
    sprite: 'relic_hourglass',
    name: 'Endgame call',
    accent: PixelPalette.orange,
    lore:
        'The plan once the pieces are off: march the king in, push a '
        'passed pawn, or pick off a weak one.',
    hint: 'Comes up when the endgame starts.',
  ),
};

/// Shared by the decision card and the shelf so shelf taps don't count as
/// "clicked away".
const decisionTapGroup = #decisions;

/// [faded]: the decision waited until it no longer applied.
/// [challenged]: made, but the board has since argued with it.
enum RelicState { locked, waiting, active, earned, challenged, faded }

RelicState relicStateOf(QuestState? q) => switch (q?.status) {
  null => RelicState.locked,
  QuestStatus.pending || QuestStatus.skipped => RelicState.waiting,
  QuestStatus.active => RelicState.active,
  QuestStatus.answered => RelicState.earned,
  QuestStatus.expired => RelicState.faded,
};

/// Human label for a decision (works for dynamic key-square answers).
String answerLabel(ObjectivesController objs, QuestState q) {
  if (q.id == QuestId.strategicSquares) {
    return (q.payload?['label'] as String?) ?? 'Key square';
  }
  for (final o in objs.optionsFor(q.id)) {
    if (o.id == q.answer) return o.label;
  }
  return badgeLabelForQuest(q.id, q.answer);
}

/// Shelf of all calls: locked, waiting (blinking — tap to decide), made
/// (tap to see how it is going), or challenged by the board (tap to rethink).
/// This is where every decision lives.
class RelicShelf extends StatelessWidget {
  const RelicShelf({super.key, required this.session, this.compact = false});

  final GameSession session;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final objs = session.objectives;
    return ListenableBuilder(
      listenable: objs,
      builder: (context, _) {
        final earned = objs.quests.values
            .where((q) => q.status == QuestStatus.answered)
            .length;
        final waiting = objs.revisitQuests.length;
        final challenged = objs.challengedCalls.length;
        final enabled = objs.questsEnabled;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                Text('CALLS', style: AppType.label(color: AppColors.accent)),
                const SizedBox(width: 8),
                Text('$earned/${objs.callSet.length}', style: AppType.label()),
                const Spacer(),
                if (!enabled)
                  Text('OFF', style: AppType.label(color: AppColors.border))
                else if (waiting > 0 || challenged > 0)
                  Flexible(
                    child: PxBlink(
                      child: Text(
                        waiting > 0 ? '$waiting WAITING' : 'BOARD CHANGED',
                        maxLines: 1,
                        overflow: TextOverflow.fade,
                        softWrap: false,
                        style: AppType.label(color: AppColors.accentHot),
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 8),
            TapRegion(
              groupId: decisionTapGroup,
              child: LayoutBuilder(
                builder: (context, c) {
                  final count = objs.callSet.length;
                  final fit =
                      ((c.maxWidth - 4 * (count - 1)) / count / 4)
                          .floorToDouble() *
                      4;
                  final size = fit.clamp(32.0, compact ? 40.0 : 56.0);
                  return Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      for (final id in objs.callSet)
                        RelicSlot(
                          key: ValueKey('relic-${id.name}'),
                          id: id,
                          state: objs.isChallenged(id)
                              ? RelicState.challenged
                              : relicStateOf(objs.quests[id]),
                          note: objs.callChecks[id]?.note,
                          size: size,
                          onTap: enabled ? () => _open(context, id) : null,
                        ),
                    ],
                  );
                },
              ),
            ),
          ],
        );
      },
    );
  }

  void _open(BuildContext context, QuestId id) {
    final objs = session.objectives;
    final q = objs.quests[id];
    switch (objs.isChallenged(id) ? RelicState.challenged : relicStateOf(q)) {
      case RelicState.locked:
      case RelicState.faded:
        return;
      case RelicState.waiting:
        FeedbackSystem.instance.emit(FeedbackIntent.questOpen);
        objs.revisit(id);
      case RelicState.active:
        FeedbackSystem.instance.emit(FeedbackIntent.questClose);
        objs.skipActiveQuest();
      case RelicState.earned:
      case RelicState.challenged:
        FeedbackSystem.instance.emit(FeedbackIntent.questOpen);
        showRelicReview(context, session, q!);
    }
  }
}

class RelicSlot extends StatelessWidget {
  const RelicSlot({
    super.key,
    required this.id,
    required this.state,
    required this.size,
    this.note,
    this.onTap,
  });

  final QuestId id;
  final RelicState state;

  /// How the call is going (see [CallCheck.note]).
  final String? note;
  final double size;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final spec = relics[id]!;
    final sprite = size >= 48 ? 48.0 : 24.0;
    final tip = switch (state) {
      RelicState.locked => '${spec.name} — locked\n${spec.hint}',
      RelicState.waiting => '${spec.name} — decide: ${id.title}',
      RelicState.active => '${spec.name} — deciding (tap to put back)',
      RelicState.earned =>
        '${spec.name}${note == null ? '' : '\n$note'}\nTap to review',
      RelicState.challenged =>
        '${spec.name} — the board changed\n${note ?? ''}\nTap to rethink',
      RelicState.faded =>
        '${spec.name} — the moment passed\nIt will return if the position calls for it.',
    };
    final dim = state == RelicState.locked || state == RelicState.faded;

    Widget slot = PxPressable(
      enabled: onTap != null && !dim,
      onPressed: onTap,
      builder: (context, s) {
        final edge = switch (state) {
          RelicState.locked || RelicState.faded => AppColors.surfaceElevated,
          RelicState.waiting => AppColors.accent,
          RelicState.active => AppColors.accentHot,
          RelicState.earned => s.active ? AppColors.textPrimary : spec.accent,
          RelicState.challenged => AppColors.accentHot,
        };
        return SizedBox.square(
          dimension: size,
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              Positioned.fill(
                child: PxBox(
                  fill: dim
                      ? AppColors.background
                      : s.active
                      ? AppColors.surfaceElevated
                      : AppColors.surface,
                  edge: edge,
                  edgeWidth: state == RelicState.active
                      ? Px.borderThick
                      : Px.border,
                  shadowDepth: dim ? 0 : Px.border,
                  pressed: s.pressed,
                  padding: EdgeInsets.zero,
                  child: Center(
                    child: Opacity(
                      opacity: state == RelicState.faded ? 0.3 : 1,
                      child: PxSprite(
                        spec.sprite,
                        size: sprite,
                        tint: state == RelicState.locked
                            ? AppColors.surfaceElevated
                            : null,
                      ),
                    ),
                  ),
                ),
              ),
              if (state == RelicState.waiting || state == RelicState.challenged)
                Positioned(
                  right: -4,
                  top: -4,
                  child: PxBlink(
                    child: Container(
                      width: 14,
                      height: 14,
                      color: state == RelicState.waiting
                          ? AppColors.accentHot
                          : AppColors.accent,
                      alignment: Alignment.center,
                      child: Text(
                        state == RelicState.waiting ? '!' : '?',
                        style: AppType.display(
                          size: 8,
                          color: PixelPalette.ink,
                          height: 1,
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        );
      },
    );

    if (state == RelicState.waiting) {
      slot = slot
          .animate(onPlay: (c) => c.repeat(reverse: true))
          .moveY(begin: 0, end: -3, duration: 600.ms, curve: Curves.easeInOut);
    } else if (state == RelicState.challenged) {
      slot = slot
          .animate(onPlay: (c) => c.repeat())
          .shake(hz: 3, offset: const Offset(1.5, 0), duration: 500.ms)
          .then(delay: 1800.ms);
    } else if (state == RelicState.earned) {
      slot = slot
          .animate()
          .scale(
            begin: const Offset(1.4, 1.4),
            curve: AppMotion.pop,
            duration: AppMotion.slow,
          )
          .shimmer(delay: 120.ms, duration: 500.ms, color: spec.accent);
    }
    return Tooltip(message: tip, child: slot);
  }
}

Future<void> showRelicReview(
  BuildContext context,
  GameSession session,
  QuestState q,
) {
  final spec = relics[q.id]!;
  final objs = session.objectives;
  final badge = badgeAssetForQuest(q.id, q.answer);
  final check = objs.callChecks[q.id];
  final challenged = objs.isChallenged(q.id);
  final (label, tone) = switch (check?.health) {
    CallHealth.challenged => ('WHAT CHANGED', AppColors.accentHot),
    CallHealth.settled => ('PLAYED OUT', AppColors.accentGreen),
    _ => ('HOLDING', AppColors.accentBlue),
  };
  return showPxDialog<void>(
    context: context,
    builder: (context) => PxDialogFrame(
      title: spec.name,
      accent: spec.accent,
      actions: [
        PxButton(
          title: 'Rethink',
          dense: true,
          expand: false,
          onPressed: () {
            Navigator.of(context).pop();
            objs.revisit(q.id);
          },
        ),
        PxButton(
          title: 'Keep',
          primary: true,
          dense: true,
          expand: false,
          autofocus: true,
          onPressed: () {
            Navigator.of(context).pop();
            if (challenged) objs.keepCall(q.id);
          },
        ),
      ],
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          PxSprite(spec.sprite, size: 96).animate().scale(
            begin: const Offset(0.6, 0.6),
            curve: AppMotion.pop,
            duration: AppMotion.slow,
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  spec.lore,
                  style: AppType.bodySecondary(
                    size: AppType.minBody,
                    height: 1.2,
                  ),
                ),
                const SizedBox(height: 14),
                Text(
                  q.id.title.toUpperCase(),
                  style: AppType.label(color: spec.accent),
                ),
                const SizedBox(height: 6),
                Row(
                  children: [
                    if (badge != null) ...[
                      PxSprite(badge, size: 32),
                      const SizedBox(width: 8),
                    ],
                    Expanded(
                      child: Text(
                        answerLabel(objs, q),
                        style: AppType.bodyPrimary(
                          size: AppType.title,
                          color: AppColors.textPrimary,
                        ),
                      ),
                    ),
                  ],
                ),
                if (check != null) ...[
                  const SizedBox(height: 12),
                  Text(label, style: AppType.label(color: tone)),
                  const SizedBox(height: 4),
                  Text(
                    check.note,
                    key: const ValueKey('call-check-note'),
                    style: AppType.bodySecondary(
                      size: AppType.minBody,
                      color: AppColors.textPrimary,
                      height: 1.2,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    ),
  );
}
