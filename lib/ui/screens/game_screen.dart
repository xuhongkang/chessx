import 'dart:async';

import 'package:chess/chess.dart' as ch;
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import 'package:chessx/automation/adapters/platform_adapter.dart';
import 'package:chessx/board/chess_board.dart';
import 'package:chessx/game/app_controller.dart';
import 'package:chessx/game/game_session.dart';
import 'package:chessx/keywords/keyword_definition.dart';
import 'package:chessx/ui/arcade/px_button.dart';
import 'package:chessx/ui/arcade/px_controls.dart';
import 'package:chessx/ui/arcade/px_icons.dart';
import 'package:chessx/ui/arcade/px_panel.dart';
import 'package:chessx/ui/arcade/px_pressable.dart';
import 'package:chessx/ui/arcade/px_scaffold.dart';
import 'package:chessx/ui/arcade/px_tokens.dart';
import 'package:chessx/ui/feedback/feedback_system.dart';
import 'package:chessx/ui/feedback/game_feedback_watcher.dart';
import 'package:chessx/ui/settings/app_settings.dart';
import 'package:chessx/ui/theme/app_colors.dart';
import 'package:chessx/ui/theme/app_type.dart';
import 'package:chessx/ui/widgets/coach_panel.dart';
import 'package:chessx/ui/widgets/chess_clock.dart';
import 'package:chessx/ui/widgets/material_strip.dart';
import 'package:chessx/ui/widgets/move_ticker.dart';
import 'package:chessx/ui/widgets/opponent_widgets.dart';
import 'package:chessx/ui/widgets/opening_cards_panel.dart';
import 'package:chessx/ui/widgets/post_game_overlay.dart';
import 'package:chessx/ui/widgets/quest_popup.dart';
import 'package:chessx/ui/widgets/relics.dart';
import 'package:chessx/ui/widgets/searching_overlay.dart';
import 'package:chessx/ui/widgets/settings_dialog.dart';

/// In-game HUD: board stage plus a sidebar (wide) or tab deck (narrow).
///
/// Keys: Esc deselect / clear marks · 1–9 play book move · M mute.
class GameScreen extends ConsumerStatefulWidget {
  const GameScreen({super.key});

  @override
  ConsumerState<GameScreen> createState() => _GameScreenState();
}

enum _Confirm { draw, resign }

class _GameScreenState extends ConsumerState<GameScreen> {
  GameSession? _bound;
  GameFeedbackWatcher? _watcher;
  _Confirm? _armed;
  Timer? _disarm;
  int _tab = 0;

  /// Post-game overlay hidden to look at the final position.
  bool _reviewing = false;
  final _keys = FocusNode(debugLabel: 'game-keys');

  @override
  void initState() {
    super.initState();
    AppSettings.instance.addListener(_syncSettings);
  }

  void _syncSettings() {
    _bound?.objectives.autoOpen = AppSettings.instance.autoOpenDecisions;
  }

  @override
  void dispose() {
    AppSettings.instance.removeListener(_syncSettings);
    _watcher?.dispose();
    _disarm?.cancel();
    _keys.dispose();
    super.dispose();
  }

  void _bind(GameSession session) {
    if (_bound == session) return;
    _watcher?.dispose();
    _bound = session;
    _watcher = GameFeedbackWatcher(session);
    _syncSettings();
  }

  void _openSettings(GameSession session) {
    showSettings(
      context,
      store: ref.read(objectivesStoreProvider),
      objectives: session.objectives,
      inGame: true,
    );
  }

  /// Two-step confirm for irreversible actions (unless turned off).
  void _confirm(_Confirm what, Future<void> Function() action) {
    if (_armed == what || !AppSettings.instance.confirmActions) {
      _disarm?.cancel();
      setState(() => _armed = null);
      unawaited(action());
      return;
    }
    _disarm?.cancel();
    setState(() => _armed = what);
    _disarm = Timer(const Duration(seconds: 3), () {
      if (mounted) setState(() => _armed = null);
    });
  }

  KeyEventResult _onKey(GameSession session, KeyEvent e) {
    if (e is! KeyDownEvent) return KeyEventResult.ignored;
    final key = e.logicalKey;
    if (key == LogicalKeyboardKey.escape) {
      final sel = session.selectedSquare;
      if (sel != null) {
        session.onSquareTap(sel);
      } else {
        session.clearAnnotations();
      }
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.keyM) {
      FeedbackSystem.instance.settings.toggleMute();
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.keyN) {
      FeedbackSystem.instance.settings.toggleMusic();
      return KeyEventResult.handled;
    }
    final digit = int.tryParse(e.character ?? '');
    if (digit != null && digit >= 1 && digit <= 9) {
      final cards = session.openingCards;
      if (digit <= cards.length && session.isPlayerToMove) {
        unawaited(session.playOpeningCard(cards[digit - 1]));
      }
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  @override
  Widget build(BuildContext context) {
    final controller = ref.watch(appControllerProvider);
    final session = controller.session;
    if (session == null) {
      WidgetsBinding.instance.addPostFrameCallback((_) => context.go('/'));
      return const SizedBox.shrink();
    }
    _bind(session);
    final practice = controller.platform?.isPractice == true;

    return ListenableBuilder(
      listenable: session,
      builder: (context, _) {
        final over = session.gameResult != null;
        if (!over) _reviewing = false;
        if (session.phase == SessionPhase.searching) {
          return PxScaffold(
            child: SearchingOverlay(
              timeLabel: session.selectedTimeControl?.label,
              onCancel: () async {
                await session.cancelSearch();
                if (context.mounted) context.go('/lobby');
              },
            ),
          );
        }

        return Focus(
          focusNode: _keys,
          autofocus: true,
          onKeyEvent: (_, e) => _onKey(session, e),
          child: PxScaffold(
            showMute: false,
            top: _Hud(
              session: session,
              practice: practice,
              armed: _armed,
              onDraw: () => _confirm(_Confirm.draw, session.adapter.offerDraw),
              onResign: () => _confirm(_Confirm.resign, session.adapter.resign),
              onLobby: () => context.go('/lobby'),
              onSettings: () => _openSettings(session),
              onResults: _reviewing
                  ? () => setState(() => _reviewing = false)
                  : null,
            ),
            child: Stack(
              children: [
                LayoutBuilder(
                  builder: (context, c) {
                    final wide = c.maxWidth >= 980 && c.maxHeight >= 560;
                    return wide
                        ? _WideLayout(session: session, practice: practice)
                        : _NarrowLayout(
                            session: session,
                            practice: practice,
                            tab: _tab,
                            onTab: (i) => setState(() => _tab = i),
                          );
                  },
                ),
                if (!over) QuestPopupHost(session: session),
                if (over && !_reviewing)
                  Positioned.fill(
                    child: PostGameOverlay(
                      session: session,
                      onPlayAgain: () => unawaited(session.play()),
                      onReview: () => setState(() => _reviewing = true),
                      onLobby: () => context.go('/lobby'),
                    ),
                  ),
              ],
            ),
          ),
        );
      },
    );
  }
}

/// One-row HUD: status readout + action keys.
class _Hud extends StatelessWidget {
  const _Hud({
    required this.session,
    required this.practice,
    required this.armed,
    required this.onDraw,
    required this.onResign,
    required this.onLobby,
    required this.onSettings,
    this.onResults,
  });

  final GameSession session;
  final bool practice;
  final _Confirm? armed;
  final VoidCallback onDraw;
  final VoidCallback onResign;
  final VoidCallback onLobby;
  final VoidCallback onSettings;

  /// Set while reviewing the final board: reopens the results screen.
  final VoidCallback? onResults;

  @override
  Widget build(BuildContext context) {
    final result = session.gameResult;
    final error = session.errorMessage;
    final (status, color) = result != null
        ? (result, AppColors.accent)
        : error != null
        ? (error, AppColors.danger)
        : session.isPlayerToMove
        ? ('YOUR MOVE', AppColors.accentGreen)
        : (practice && session.opponentThinking
              ? ('THINKING...', AppColors.textSecondary)
              : ('OPPONENT', AppColors.textSecondary));
    final opp = session.opponentVoice.opponent;
    final mode = practice
        ? (opp == null
              ? 'PRACTICE · ${session.practiceDifficulty.label.toUpperCase()}'
              : 'PRACTICE · ${opp.tier.label.toUpperCase()} TIER')
        : 'LIVE';
    final over = result != null;

    return Container(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
      decoration: const BoxDecoration(
        color: PixelPalette.ink,
        border: Border(
          bottom: BorderSide(
            color: AppColors.surfaceElevated,
            width: Px.border,
          ),
        ),
      ),
      child: Row(
        children: [
          PxIconButton(
            icon: PxIcons.home,
            tooltip: 'Lobby',
            onPressed: onLobby,
            active: over,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  mode,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppType.label(),
                ),
                const SizedBox(height: 4),
                PxBlink(
                  enabled: over,
                  child: Text(
                    status.toUpperCase(),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppType.display(size: 16, color: color, height: 1),
                  ),
                ),
              ],
            ),
          ),
          if (onResults != null) ...[
            PxIconButton(
              icon: PxIcons.star,
              tooltip: 'Results',
              label: 'RESULTS',
              active: true,
              onPressed: onResults!,
            ),
            const SizedBox(width: 8),
          ],
          PxIconButton(
            icon: PxIcons.handshake,
            tooltip: 'Offer draw',
            label: armed == _Confirm.draw ? 'SURE?' : null,
            active: armed == _Confirm.draw,
            accent: AppColors.accentBlue,
            enabled: !over,
            onPressed: onDraw,
          ),
          const SizedBox(width: 8),
          PxIconButton(
            icon: PxIcons.flag,
            tooltip: 'Resign',
            label: armed == _Confirm.resign ? 'SURE?' : null,
            active: armed == _Confirm.resign,
            accent: AppColors.danger,
            enabled: !over,
            onPressed: onResign,
          ),
          const SizedBox(width: 8),
          const PxUpdateButton(),
          const SizedBox(width: 8),
          const PxMusicButton(),
          const SizedBox(width: 8),
          const PxMuteButton(),
          const SizedBox(width: 8),
          PxIconButton(
            icon: PxIcons.gear,
            tooltip: 'Settings',
            onPressed: onSettings,
          ),
        ],
      ),
    );
  }
}

/// Clock specs that follow board orientation (opponent on top).
({String label, String clock, bool active}) _clockFor(
  GameSession s,
  bool practice, {
  required bool top,
}) {
  final playerWhite = s.orientationWhite;
  final white = top ? !playerWhite : playerWhite;
  final color = white ? ch.Color.WHITE : ch.Color.BLACK;
  final turn = s.chess.turn == color;
  if (top) {
    final who = s.opponentVoice.opponent?.title ?? 'Stockfish';
    final name = practice
        ? (s.opponentThinking ? '$who...' : who)
        : (white ? 'White' : 'Black');
    return (
      label: name,
      clock: white ? s.whiteClock : s.blackClock,
      active: turn || s.opponentThinking,
    );
  }
  return (
    label: s.profile?.username ?? 'You',
    clock: white ? s.whiteClock : s.blackClock,
    active: turn && !s.opponentThinking,
  );
}

Widget _clock(
  GameSession s,
  bool practice, {
  required bool top,
  bool compact = false,
}) {
  final c = _clockFor(s, practice, top: top);
  return ChessClockBar(
    label: c.label,
    clock: c.clock,
    active: c.active,
    compact: compact,
    accent: top ? AppColors.accentHot : AppColors.accent,
  );
}

/// Square board in a thick pixel frame; right-click empty margin clears marks.
class _BoardStage extends StatelessWidget {
  const _BoardStage({required this.session});
  final GameSession session;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onSecondaryTap: session.clearAnnotations,
      child: LayoutBuilder(
        builder: (context, c) {
          const frame = Px.borderThick + Px.unit;
          final side = c.biggest.shortestSide - frame * 2 - Px.drop;
          // Snap to a multiple of 8 so every square is an integer size.
          final board = (side / 8).floorToDouble() * 8;
          if (board <= 0) return const SizedBox.shrink();
          return Center(
            child: PxBox(
              fill: PixelPalette.ink,
              edge: AppColors.surfaceElevated,
              edgeWidth: Px.borderThick,
              padding: const EdgeInsets.all(Px.unit),
              child: SizedBox.square(
                dimension: board,
                child: ChessBoardView(session: session),
              ),
            ),
          );
        },
      ),
    );
  }
}

class _WideLayout extends StatelessWidget {
  const _WideLayout({required this.session, required this.practice});
  final GameSession session;
  final bool practice;

  static const double _column = 340;
  static const double _twoColumn = 300;

  Widget _ticker() => PxBox(
    fill: PixelPalette.ink,
    child: MoveTicker(
      moves: session.sanMoves,
      insights: AppSettings.instance.moveGrades ? session.insights : const {},
    ),
  );

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(16),
      child: LayoutBuilder(
        builder: (context, c) {
          // The board is height-bound; when spare width (or a slightly
          // smaller board) buys a second column, objectives and book moves
          // both get full height.
          const gap = 12.0;
          final twoWide = c.maxWidth - 16 - (_twoColumn * 2 + gap);
          final twoColumns = twoWide >= c.maxHeight * 0.9;
          final board = twoColumns
              ? (twoWide < c.maxHeight ? twoWide : c.maxHeight)
              : c.maxHeight;
          final columnWidth = twoColumns
              ? ((c.maxWidth - board - 16 - gap) / 2).clamp(_twoColumn, 360.0)
              : _column;
          final status = [
            _clock(session, practice, top: true),
            _OpponentSlot(session: session),
            const SizedBox(height: 8),
            MaterialStrip(session: session),
            const SizedBox(height: 8),
            PxBox(
              padding: const EdgeInsets.all(10),
              child: RelicShelf(session: session),
            ),
            const SizedBox(height: 8),
          ];
          return Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(child: _BoardStage(session: session)),
              const SizedBox(width: 16),
              if (twoColumns) ...[
                SizedBox(
                  width: columnWidth,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      ...status,
                      Expanded(child: _ObjectivesBox(session: session)),
                      _CoachSlot(session: session),
                      const SizedBox(height: 8),
                      _clock(session, practice, top: false),
                    ],
                  ),
                ),
                const SizedBox(width: gap),
                SizedBox(
                  width: columnWidth,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Expanded(flex: 3, child: _BookBox(session: session)),
                      const SizedBox(height: 8),
                      Expanded(flex: 2, child: _ticker()),
                    ],
                  ),
                ),
              ] else
                SizedBox(
                  width: _column,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      ...status,
                      Expanded(
                        flex: 3,
                        child: _ObjectivesBox(session: session),
                      ),
                      _CoachSlot(session: session),
                      const SizedBox(height: 8),
                      Expanded(flex: 2, child: _BookBox(session: session)),
                      const SizedBox(height: 8),
                      SizedBox(height: 96, child: _ticker()),
                      const SizedBox(height: 8),
                      _clock(session, practice, top: false),
                    ],
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}

class _ObjectivesBox extends StatelessWidget {
  const _ObjectivesBox({required this.session});
  final GameSession session;

  @override
  Widget build(BuildContext context) => PxBox(
    edge: AppColors.accentGreen,
    child: GoalsPanel(session: session),
  );
}

class _CoachSlot extends StatelessWidget {
  const _CoachSlot({required this.session, this.compact = false});
  final GameSession session;
  final bool compact;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: session.coach,
    builder: (context, _) => session.coach.active
        ? Padding(
            padding: const EdgeInsets.only(top: 8),
            child: CoachPanel(
              coach: session.coach,
              compact: compact,
              onShowSquares: (squares) => squares == null
                  ? session.clearKeywordEffect(owner: 'coach')
                  : session.setKeywordEffect(
                      KeywordBoardEffect(
                        mode: KeywordBoardMode.highlight,
                        highlightSquares: squares,
                      ),
                      owner: 'coach',
                    ),
            ),
          )
        : const SizedBox.shrink(),
  );
}

/// The practice opponent across the board: portrait plus their latest line.
class _OpponentSlot extends StatelessWidget {
  const _OpponentSlot({required this.session, this.compact = false});
  final GameSession session;
  final bool compact;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: session.opponentVoice,
    builder: (context, _) {
      final voice = session.opponentVoice;
      final o = voice.opponent;
      if (o == null) return const SizedBox.shrink();
      final line = voice.current;
      return Padding(
        padding: const EdgeInsets.only(top: 6),
        child: Row(
          key: const ValueKey('opponent-slot'),
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Tooltip(
              message: '${o.title} · ${o.role}\n${o.blurb}',
              child: OpponentPortrait(opponent: o, size: compact ? 28 : 40),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 200),
                child: line == null
                    ? Text(
                        '${o.title.toUpperCase()} · ${o.role}',
                        key: const ValueKey('opponent-idle'),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppType.label(color: o.accent),
                      )
                    : OpponentSpeech(
                        key: ValueKey('opponent-line-${voice.history.length}'),
                        opponent: o,
                        text: line.text,
                      ),
              ),
            ),
          ],
        ),
      );
    },
  );
}

class _BookBox extends StatelessWidget {
  const _BookBox({required this.session});
  final GameSession session;

  @override
  Widget build(BuildContext context) => PxBox(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Padding(
          padding: EdgeInsets.fromLTRB(12, 10, 12, 0),
          child: PxHeader('Book moves', accent: AppColors.accent),
        ),
        Expanded(child: BookPanel(session: session)),
      ],
    ),
  );
}

class _NarrowLayout extends StatelessWidget {
  const _NarrowLayout({
    required this.session,
    required this.practice,
    required this.tab,
    required this.onTab,
  });

  final GameSession session;
  final bool practice;
  final int tab;
  final ValueChanged<int> onTab;

  @override
  Widget build(BuildContext context) {
    final waiting = session.objectives.revisitQuests.length;
    return Padding(
      padding: const EdgeInsets.fromLTRB(10, 8, 10, 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _clock(session, practice, top: true, compact: true),
          _OpponentSlot(session: session, compact: true),
          const SizedBox(height: 6),
          Expanded(flex: 6, child: _BoardStage(session: session)),
          const SizedBox(height: 6),
          _clock(session, practice, top: false, compact: true),
          const SizedBox(height: 8),
          MaterialStrip(session: session),
          _CoachSlot(session: session, compact: true),
          const SizedBox(height: 8),
          PxTabs(
            labels: const ['GOALS', 'BOOK', 'MOVES'],
            index: tab,
            badges: {0: waiting},
            onChanged: onTab,
          ),
          Expanded(
            flex: 3,
            child: PxBox(
              child: switch (tab) {
                1 => BookPanel(session: session),
                2 => MoveTicker(
                  moves: session.sanMoves,
                  insights: AppSettings.instance.moveGrades
                      ? session.insights
                      : const {},
                ),
                _ => GoalsPanel(
                  session: session,
                  compact: true,
                  showRelics: true,
                ),
              },
            ),
          ),
        ],
      ),
    );
  }
}
