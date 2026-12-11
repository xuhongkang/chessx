import 'package:flutter_animate/flutter_animate.dart';
import 'package:material_ui/material_ui.dart';

import 'package:chessx/game/game_session.dart';
import 'package:chessx/keywords/keyword_definition.dart';
import 'package:chessx/keywords/keyword_registry.dart';
import 'package:chessx/objectives/objective_engine.dart';
import 'package:chessx/objectives/objective_defs.dart';
import 'package:chessx/objectives/objectives_controller.dart';
import 'package:chessx/ui/arcade/px_icons.dart';
import 'package:chessx/ui/arcade/px_pressable.dart';
import 'package:chessx/ui/arcade/px_sprite.dart';
import 'package:chessx/ui/arcade/px_tokens.dart';
import 'package:chessx/ui/feedback/feedback_intent.dart';
import 'package:chessx/ui/feedback/feedback_system.dart';
import 'package:chessx/ui/theme/app_colors.dart';
import 'package:chessx/ui/theme/app_motion.dart';
import 'package:chessx/ui/theme/app_type.dart';
import 'package:chessx/ui/widgets/interactive_keywords.dart';
import 'package:chessx/ui/widgets/tag_chip.dart';

/// Plies the board's verdict on a read stays under the card header.
const _verdictPlies = 6;

String _optionLabel(Objective c, String? id) =>
    c.def.check.options.where((o) => o.id == id).firstOrNull?.label ?? '';

void _preview(
  GameSession session,
  String owner,
  Set<String> squares, [
  List<BoardArrow> arrows = const [],
]) {
  if (squares.isEmpty && arrows.isEmpty) {
    session.clearKeywordEffect(owner: owner);
    return;
  }
  session.setKeywordEffect(
    KeywordBoardEffect(
      mode: KeywordBoardMode.highlight,
      highlightSquares: squares,
      arrows: arrows,
    ),
    owner: owner,
  );
}

/// One objective: the objective, the branch it is on, its quick check when
/// one is due, and up to three live tasks.
class ObjectiveCard extends StatelessWidget {
  const ObjectiveCard({
    super.key,
    required this.session,
    required this.objective,
    this.compact = false,
  });

  final GameSession session;
  final Objective objective;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final objs = session.objectives;
    final s = objs.stateOf(objective);
    final accent = objectiveAccent(objective);
    if (!s.awake) return _Dormant(objective: objective, note: s.sleep);

    final since = s.sinceRead(objs.plies);
    final verdict =
        !s.due && s.read != null && since != null && since <= _verdictPlies;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: PxBox(
        key: ValueKey('objective-${objective.name}'),
        fill: AppColors.surface,
        edge: s.due ? accent : AppColors.surfaceElevated,
        padding: const EdgeInsets.fromLTRB(8, 6, 8, 6),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _Header(objs: objs, state: s, accent: accent),
            if (verdict) ...[
              const SizedBox(height: 4),
              _Verdict(session: session, state: s, accent: accent),
            ],
            const SizedBox(height: 4),
            if (s.tasks.isEmpty)
              Text(
                'Nothing to do here yet: the board has no target for this '
                'branch.',
                style: AppType.bodySecondary(size: AppType.minCaption),
              ),
            for (final t in s.tasks)
              TaskTile(
                key: ValueKey('task-${t.key}'),
                task: t,
                session: session,
                accent: accent,
                fresh: objs.completedNow.contains(t.key),
              ),
            if (s.hidden > 0)
              Text(
                '+${s.hidden} more once these are done',
                key: ValueKey('objective-more-${objective.name}'),
                style: AppType.bodySecondary(size: AppType.minCaption),
              ),
          ],
        ),
      ),
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({
    required this.objs,
    required this.state,
    required this.accent,
  });

  final ObjectivesController objs;
  final ObjectiveState state;
  final Color accent;

  @override
  Widget build(BuildContext context) {
    final c = state.objective;
    final branch = state.branchDef.title;
    return Row(
      children: [
        PxSprite(objectiveSprite(c), size: 24),
        const SizedBox(width: 8),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(c.chip, maxLines: 1, style: AppType.label(color: accent)),
              Tooltip(
                message: state.boardBranch
                    ? 'The board\'s read until you answer the quick check.\n'
                          '${state.branchDef.theory}'
                    : state.branchDef.theory,
                child: Text(
                  branch,
                  key: ValueKey('objective-branch-${c.name}'),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppType.bodySecondary(
                    size: AppType.minBody,
                    color: state.boardBranch
                        ? AppColors.textSecondary
                        : AppColors.textPrimary,
                  ),
                ),
              ),
            ],
          ),
        ),
        if (!state.due && c.def.check.everyPlies > 0 && objs.checksEnabled)
          Tooltip(
            message: 'Read it again now',
            child: PxPressable(
              key: ValueKey('objective-reread-${c.name}'),
              onPressed: () => objs.askNow(c),
              builder: (context, s) => Padding(
                padding: const EdgeInsets.all(4),
                child: PxIcon(
                  PxIcons.replay,
                  size: 10,
                  color: s.active ? AppColors.textPrimary : AppColors.border,
                ),
              ),
            ),
          ),
        if (state.done > 0) ...[
          const SizedBox(width: 4),
          Text(
            '${state.done}',
            key: ValueKey('objective-done-${c.name}'),
            style: AppType.display(size: 16, color: AppColors.accentGreen),
          ),
          const SizedBox(width: 2),
          const PxIcon(PxIcons.check, size: 10, color: AppColors.accentGreen),
        ],
      ],
    );
  }
}

class _Dormant extends StatelessWidget {
  const _Dormant({required this.objective, required this.note});

  final Objective objective;
  final String note;

  @override
  Widget build(BuildContext context) => Padding(
    key: ValueKey('objective-asleep-${objective.name}'),
    padding: const EdgeInsets.only(bottom: 8),
    child: Row(
      children: [
        Opacity(
          opacity: 0.4,
          child: PxSprite(objectiveSprite(objective), size: 16),
        ),
        const SizedBox(width: 8),
        Flexible(
          child: Text(
            objective.chip,
            maxLines: 1,
            softWrap: false,
            overflow: TextOverflow.fade,
            style: AppType.label(),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            note,
            maxLines: 2,
            style: AppType.bodySecondary(size: AppType.minCaption),
          ),
        ),
      ],
    ),
  );
}

/// The recurring one-click read: a question and its answers, pinned above
/// the objectives and never blocking the board. ✕ moves it out of the way
/// for a couple of moves.
class QuickCheckBar extends StatelessWidget {
  const QuickCheckBar({
    super.key,
    required this.session,
    required this.objective,
  });

  final GameSession session;
  final Objective objective;

  @override
  Widget build(BuildContext context) {
    final objs = session.objectives;
    final s = objs.stateOf(objective);
    final check = objective.def.check;
    final accent = objectiveAccent(objective);
    return Container(
      key: ValueKey('quick-check-${objective.name}'),
      padding: const EdgeInsets.fromLTRB(8, 6, 4, 8),
      decoration: BoxDecoration(
        color: accent.withValues(alpha: 0.12),
        border: Border(
          left: BorderSide(color: accent, width: Px.borderThick),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              PxSprite(objectiveSprite(objective), size: 16),
              const SizedBox(width: 6),
              Flexible(
                flex: 12,
                child: Text(
                  objective.chip,
                  maxLines: 1,
                  overflow: TextOverflow.fade,
                  softWrap: false,
                  style: AppType.label(color: accent),
                ),
              ),
              const SizedBox(width: 6),
              Tooltip(
                message:
                    'Quick check: one click, then the board shows its own read',
                child: PxBlink(
                  child: Container(width: 6, height: 6, color: accent),
                ),
              ),
              const Spacer(),
              Tooltip(
                message: 'Later (asks again in a couple of moves)',
                child: PxPressable(
                  key: ValueKey('quick-check-later-${objective.name}'),
                  onPressed: () {
                    FeedbackSystem.instance.emit(FeedbackIntent.questClose);
                    objs.snoozeCheck(objective);
                  },
                  builder: (context, p) => Padding(
                    padding: const EdgeInsets.all(4),
                    child: PxIcon(
                      PxIcons.close,
                      size: 10,
                      color: p.active
                          ? AppColors.textPrimary
                          : AppColors.textSecondary,
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 2),
          Text.rich(
            TextSpan(
              children: [
                TextSpan(
                  text: check.question,
                  style: AppType.bodyPrimary(
                    size: AppType.body,
                    color: AppColors.textPrimary,
                  ),
                ),
                if (s.dueReason case final why?)
                  TextSpan(
                    text: '  $why',
                    style: AppType.bodySecondary(size: AppType.minCaption),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              for (final (i, o) in check.options.indexed) ...[
                if (i > 0) const SizedBox(width: 6),
                Expanded(
                  child: _CheckKey(
                    key: ValueKey('quick-${objective.name}-${o.id}'),
                    label: o.label,
                    accent: accent,
                    onPressed: () {
                      FeedbackSystem.instance.emit(FeedbackIntent.questConfirm);
                      objs.answerCheck(objective, o.id);
                    },
                  ),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }
}

class _CheckKey extends StatelessWidget {
  const _CheckKey({
    super.key,
    required this.label,
    required this.accent,
    required this.onPressed,
  });

  final String label;
  final Color accent;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => PxPressable(
    onPressed: onPressed,
    focusOnHover: true,
    builder: (context, s) => PxBox(
      fill: s.active ? accent : AppColors.surfaceElevated,
      edge: s.active ? PixelPalette.ink : accent,
      shadowDepth: Px.border,
      pressed: s.pressed,
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 5),
      child: Center(
        child: Text(
          label.toUpperCase(),
          maxLines: 1,
          softWrap: false,
          overflow: TextOverflow.fade,
          style: AppType.label(
            color: s.active ? PixelPalette.ink : AppColors.textPrimary,
          ),
        ),
      ),
    ),
  );
}

/// After a read: what the board says, side by side with the answer.
/// Neutral: it reports the board, it never says what to play.
class _Verdict extends StatelessWidget {
  const _Verdict({
    required this.session,
    required this.state,
    required this.accent,
  });

  final GameSession session;
  final ObjectiveState state;
  final Color accent;

  @override
  Widget build(BuildContext context) {
    final c = state.objective;
    final board = state.boardAtRead;
    final agree = board?.agrees(state.read);
    final (label, tone) = switch (agree) {
      true => ('BOARD AGREES', AppColors.accentGreen),
      false => (
        'BOARD READS ${_optionLabel(c, board?.answer).toUpperCase()}',
        AppColors.accentHot,
      ),
      null => ('BOARD: IN BETWEEN', AppColors.textSecondary),
    };
    return MouseRegion(
      cursor: SystemMouseCursors.help,
      onEnter: (_) => _preview(session, 'objective-read', board?.squares ?? {}),
      onExit: (_) => session.clearKeywordEffect(owner: 'objective-read'),
      child: Text.rich(
        key: ValueKey('objective-verdict-${c.name}'),
        TextSpan(
          children: [
            TextSpan(
              text: 'YOU: ${_optionLabel(c, state.read).toUpperCase()}  ',
              style: AppType.label(color: accent),
            ),
            TextSpan(
              text: '$label  ',
              style: AppType.label(color: tone),
            ),
            TextSpan(
              text: board?.facts ?? '',
              style: AppType.bodySecondary(size: AppType.minCaption),
            ),
          ],
        ),
      ),
    );
  }
}

/// One live task. Hovering shows its squares on the board; keywords in the
/// text still teach themselves.
class TaskTile extends StatefulWidget {
  const TaskTile({
    super.key,
    required this.task,
    required this.session,
    required this.accent,
    this.fresh = false,
  });

  final LiveTask task;
  final GameSession session;
  final Color accent;

  /// Completed on this refresh (shimmers once).
  final bool fresh;

  @override
  State<TaskTile> createState() => _TaskTileState();
}

class _TaskTileState extends State<TaskTile> {
  static const _owner = 'task';
  bool _hover = false;

  void _engage() {
    final t = widget.task;
    if (t.squares.isNotEmpty || t.arrows.isNotEmpty) {
      _preview(widget.session, _owner, t.squares, t.arrows);
      FeedbackSystem.instance.emit(FeedbackIntent.keywordBoardEngage);
      return;
    }
    final effect = KeywordRegistry.highlightOnlyFromText(
      t.text,
      widget.session.chess,
    );
    if (effect.mode == KeywordBoardMode.none) return;
    widget.session.setKeywordEffect(effect, owner: _owner);
  }

  void _clear() => widget.session.clearKeywordEffect(owner: _owner);

  @override
  void dispose() {
    if (_hover) _clear();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = widget.task;
    final (icon, color) = switch (t.status) {
      TaskStatus.done => (PxIcons.check, AppColors.accentGreen),
      TaskStatus.alert => (null, AppColors.accentHot),
      TaskStatus.ok => (PxIcons.check, AppColors.border),
      TaskStatus.open => (null, AppColors.border),
    };
    Widget tile = MouseRegion(
      onEnter: (_) {
        setState(() => _hover = true);
        FeedbackSystem.instance.emit(FeedbackIntent.uiHover);
        _engage();
      },
      onExit: (_) {
        setState(() => _hover = false);
        _clear();
      },
      child: Padding(
        padding: const EdgeInsets.only(top: 4),
        child: Tooltip(
          message: '${t.id.title}\n${t.id.why}',
          waitDuration: const Duration(milliseconds: 700),
          child: Container(
            padding: const EdgeInsets.fromLTRB(6, 4, 6, 4),
            color: _hover ? AppColors.surfaceElevated : PixelPalette.ink,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 14,
                  height: 14,
                  margin: const EdgeInsets.only(top: 1),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: t.done ? color : null,
                    border: Border.all(color: color, width: Px.border),
                  ),
                  child: t.status == TaskStatus.alert
                      ? Text(
                          '!',
                          style: AppType.display(
                            size: 8,
                            color: color,
                            height: 1,
                          ),
                        )
                      : icon == null
                      ? null
                      : PxIcon(
                          icon,
                          size: 8,
                          color: t.done ? PixelPalette.ink : color,
                        ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: InteractiveKeywordText(
                    text: t.text,
                    session: widget.session,
                    baseStyle: AppType.bodyPrimary(
                      size: AppType.minBody,
                      height: 1.15,
                      decoration: t.done ? TextDecoration.lineThrough : null,
                      color: t.done
                          ? AppColors.textSecondary
                          : (t.status == TaskStatus.ok
                                ? AppColors.textSecondary
                                : AppColors.textPrimary),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    if (widget.fresh) {
      tile = tile
          .animate()
          .shimmer(color: AppColors.accentGreen, duration: 900.ms)
          .scaleXY(
            begin: 1.04,
            end: 1,
            duration: AppMotion.normal,
            curve: Curves.easeOutBack,
          );
    }
    return tile;
  }
}
