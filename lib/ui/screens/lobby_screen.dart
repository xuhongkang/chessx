import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import 'package:chessx/ui/widgets/settings_dialog.dart';
import 'package:chessx/coach/agnes_key_store.dart';
import 'package:chessx/coach/coach_cast.dart';
import 'package:chessx/ui/arcade/px_icons.dart';
import 'package:chessx/ui/arcade/px_pressable.dart';
import 'package:chessx/ui/settings/app_settings.dart';
import 'package:chessx/ui/widgets/agnes_key_dialog.dart';
import 'package:chessx/ui/widgets/coach_panel.dart';
import 'package:chessx/automation/adapters/platform_adapter.dart';
import 'package:chessx/automation/selectors/selector_pack.dart';
import 'package:chessx/practice/practice_opponents.dart';
import 'package:chessx/practice/practice_progress.dart';
import 'package:chessx/ui/arcade/px_sprite.dart';
import 'package:chessx/ui/widgets/opponent_widgets.dart';
import 'package:chessx/game/app_controller.dart';
import 'package:chessx/game/game_session.dart';
import 'package:chessx/ui/arcade/px_button.dart';
import 'package:chessx/ui/arcade/px_panel.dart';
import 'package:chessx/ui/arcade/px_scaffold.dart';
import 'package:chessx/ui/arcade/px_tokens.dart';
import 'package:chessx/ui/theme/app_colors.dart';
import 'package:chessx/ui/theme/app_type.dart';
import 'package:chessx/ui/widgets/searching_overlay.dart';
import 'package:chessx/ui/widgets/stockfish_install_dialog.dart';

/// "Player select": player card, mode tiles, big START.
class LobbyScreen extends ConsumerStatefulWidget {
  const LobbyScreen({super.key});

  @override
  ConsumerState<LobbyScreen> createState() => _LobbyScreenState();
}

class _LobbyScreenState extends ConsumerState<LobbyScreen> {
  GameSession? _bound;
  VoidCallback? _listener;
  final _sections = _Sections();

  @override
  void dispose() {
    if (_bound != null && _listener != null) {
      _bound!.removeListener(_listener!);
    }
    super.dispose();
  }

  void _bind(GameSession session) {
    if (_bound == session) return;
    if (_bound != null && _listener != null) {
      _bound!.removeListener(_listener!);
    }
    _bound = session;
    _listener = () {
      if (!mounted) return;
      if (session.phase == SessionPhase.playing) {
        context.go('/game');
      }
    };
    session.addListener(_listener!);
  }

  Future<void> _start(GameSession session, bool practice) async {
    if (practice) {
      final ready = await ensureStockfishInstalled(context);
      if (!ready) return;
    }
    await session.play();
    if (mounted && session.phase == SessionPhase.playing) {
      context.go('/game');
    }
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
        final searching = session.phase == SessionPhase.searching;
        final selected = session.selectedTimeControl;

        final player = _PlayerCard(session: session, practice: practice);
        final options = _ModeSelect(
          session: session,
          practice: practice,
          sections: _sections,
        );
        final start = PxButton(
          title: practice ? 'Play ${session.practiceOpponent.title}' : 'Play',
          subtitle: selected?.label ?? 'Pick a time control',
          primary: true,
          enabled: selected != null,
          onPressed: () => _start(session, practice),
        );
        final error = session.errorMessage == null
            ? null
            : PxBox(
                edge: AppColors.accentHot,
                padding: const EdgeInsets.all(10),
                child: Text(
                  session.errorMessage!,
                  style: AppType.bodyPrimary(
                    size: AppType.minBody,
                    color: AppColors.accentHot,
                  ),
                ),
              );

        return PxScaffold(
          top: PxTopBar(
            title: controller.platform?.displayName ?? 'Lobby',
            onBack: () => context.go('/'),
            actions: const [SettingsButton()],
          ),
          child: Stack(
            children: [
              LayoutBuilder(
                builder: (context, constraints) {
                  final wide = constraints.maxWidth >= 820;
                  final body = wide
                      ? Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            SizedBox(
                              width: 300,
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  player,
                                  const SizedBox(height: 16),
                                  Flexible(
                                    child: SingleChildScrollView(
                                      child: _Loadout(
                                        session: session,
                                        practice: practice,
                                        sections: _sections,
                                      ),
                                    ),
                                  ),
                                  if (error != null) ...[
                                    const SizedBox(height: 16),
                                    error,
                                  ],
                                ],
                              ),
                            ),
                            const SizedBox(width: 24),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  Expanded(
                                    child: SingleChildScrollView(
                                      child: options,
                                    ),
                                  ),
                                  const SizedBox(height: 16),
                                  start,
                                ],
                              ),
                            ),
                          ],
                        )
                      : Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Expanded(
                              child: SingleChildScrollView(
                                child: Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  children: [
                                    player,
                                    if (error != null) ...[
                                      const SizedBox(height: 12),
                                      error,
                                    ],
                                    const SizedBox(height: 20),
                                    options,
                                  ],
                                ),
                              ),
                            ),
                            const SizedBox(height: 12),
                            _Loadout(
                              session: session,
                              practice: practice,
                              sections: _sections,
                              compact: true,
                            ),
                            const SizedBox(height: 8),
                            start,
                          ],
                        );
                  return Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 1040),
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(24, 24, 24, 72),
                        child: FocusTraversalGroup(child: body),
                      ),
                    ),
                  );
                },
              ),
              if (searching)
                Positioned.fill(
                  child: SearchingOverlay(
                    timeLabel: practice
                        ? '${session.practiceOpponent.title} · ${selected?.label ?? ''}'
                        : selected?.label,
                    onCancel: session.cancelSearch,
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}

/// Anchors for the lobby sections, so the selection panel can jump to them.
class _Sections {
  final opponent = GlobalKey(debugLabel: 'opponent');
  final time = GlobalKey(debugLabel: 'time');
  final coach = GlobalKey(debugLabel: 'coach');

  void reveal(GlobalKey key) {
    final ctx = key.currentContext;
    if (ctx == null) return;
    Scrollable.ensureVisible(
      ctx,
      duration: const Duration(milliseconds: 280),
      curve: Curves.easeOutCubic,
    );
  }
}

class _ModeSelect extends StatelessWidget {
  const _ModeSelect({
    required this.session,
    required this.practice,
    required this.sections,
  });

  final GameSession session;
  final bool practice;
  final _Sections sections;

  @override
  Widget build(BuildContext context) {
    final timeControls = session.adapter.timeControls();
    final selected = session.selectedTimeControl;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (practice) ...[
          _OpponentSelect(key: sections.opponent, session: session),
          const SizedBox(height: 28),
        ],
        PxHeader('Time control', key: sections.time),
        const SizedBox(height: 12),
        Wrap(
          spacing: 12,
          runSpacing: 12,
          children: [
            for (final tc in timeControls)
              PxChip(
                label: tc.label,
                numeric: tc.label.contains(RegExp(r'\d')),
                width: 128,
                focusOnHover: true,
                selected: selected?.id == tc.id,
                onPressed: () => session.selectTimeControl(tc),
              ),
          ],
        ),
        const SizedBox(height: 28),
        _CoachSelect(
          key: sections.coach,
          rating: _playerRating(session, practice),
        ),
      ],
    );
  }
}

/// What is picked right now: opponent, time and coach. Stays in view while
/// the long lists scroll; tapping a row jumps to its section.
class _Loadout extends StatelessWidget {
  const _Loadout({
    required this.session,
    required this.practice,
    required this.sections,
    this.compact = false,
  });

  final GameSession session;
  final bool practice;
  final _Sections sections;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([
        AppSettings.instance,
        PracticeProgress.instance,
      ]),
      builder: (context, _) {
        final o = session.practiceOpponent;
        final tc = session.selectedTimeControl;
        final coach = CoachId.lookup(AppSettings.instance.coach);
        final rows = <Widget>[
          if (practice)
            _LoadoutRow(
              key: const ValueKey('loadout-opponent'),
              kind: compact ? 'VS' : 'Opponent',
              title: o.title,
              detail: compact ? null : '${o.tier.label.toUpperCase()} TIER',
              extra: compact ? null : 'ELO ${o.eloGuessLabel}',
              accent: o.tier.accent,
              leading: OpponentPortrait(opponent: o, size: compact ? 28 : 40),
              trailing: compact ? null : PxSprite(o.tier.emblem, size: 28),
              compact: compact,
              onTap: () => sections.reveal(sections.opponent),
            ),
          _LoadoutRow(
            key: const ValueKey('loadout-time'),
            kind: 'Time',
            title: tc?.label ?? 'Not picked',
            detail: compact
                ? null
                : (tc == null ? 'Pick one below' : _tcBlurb(tc)),
            accent: AppColors.accent,
            leading: _LoadoutIcon(icon: PxIcons.clock, size: compact ? 28 : 40),
            compact: compact,
            onTap: () => sections.reveal(sections.time),
          ),
          _LoadoutRow(
            key: const ValueKey('loadout-coach'),
            kind: 'Coach',
            title: coach?.title ?? 'No coach',
            detail: compact ? null : (coach?.role ?? 'A quiet game'),
            accent: coach?.accent ?? AppColors.textSecondary,
            leading: coach == null
                ? _LoadoutIcon(icon: PxIcons.close, size: compact ? 28 : 40)
                : CoachPortrait(coach: coach, size: compact ? 28 : 40),
            compact: compact,
            onTap: () => sections.reveal(sections.coach),
          ),
        ];
        if (compact) {
          return Row(
            key: const ValueKey('loadout'),
            children: [
              for (final (i, r) in rows.indexed) ...[
                if (i > 0) const SizedBox(width: 6),
                Expanded(child: r),
              ],
            ],
          );
        }
        return PxPanel(
          key: const ValueKey('loadout'),
          title: 'Selected',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final (i, r) in rows.indexed) ...[
                if (i > 0) const SizedBox(height: 8),
                r,
              ],
            ],
          ),
        );
      },
    );
  }

  static String _tcBlurb(TimeControlOption tc) {
    if (tc.id == 'unlimited') return 'No clock';
    final inc = tc.increment > 0 ? ' + ${tc.increment}s a move' : '';
    return '${tc.minutes} min each$inc';
  }
}

class _LoadoutIcon extends StatelessWidget {
  const _LoadoutIcon({required this.icon, required this.size});

  final PxIcons icon;
  final double size;

  @override
  Widget build(BuildContext context) {
    return PxBox(
      fill: PixelPalette.ink,
      edge: AppColors.border,
      padding: EdgeInsets.zero,
      child: SizedBox.square(
        dimension: size,
        child: Center(
          child: PxIcon(icon, size: size * 0.4, color: AppColors.textSecondary),
        ),
      ),
    );
  }
}

class _LoadoutRow extends StatelessWidget {
  const _LoadoutRow({
    super.key,
    required this.kind,
    required this.title,
    required this.accent,
    required this.leading,
    required this.compact,
    required this.onTap,
    this.detail,
    this.extra,
    this.trailing,
  });

  final String kind;
  final String title;
  final String? detail;
  final String? extra;
  final Color accent;
  final Widget leading;
  final Widget? trailing;
  final bool compact;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return PxPressable(
      onPressed: onTap,
      focusOnHover: true,
      builder: (context, s) => PxBox(
        fill: AppColors.surface,
        edge: s.active ? accent : AppColors.border,
        pressed: s.pressed,
        padding: EdgeInsets.all(compact ? 4 : 6),
        child: Row(
          children: [
            leading,
            SizedBox(width: compact ? 6 : 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(kind.toUpperCase(), style: AppType.label(color: accent)),
                  Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppType.bodyPrimary(
                      size: AppType.minBody,
                      weight: FontWeight.w700,
                    ),
                  ),
                  for (final line in [detail, extra])
                    if (line != null)
                      Text(
                        line,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppType.label(),
                      ),
                ],
              ),
            ),
            if (trailing != null) ...[const SizedBox(width: 6), trailing!],
          ],
        ),
      ),
    );
  }
}

/// Practice opponents in skill tiers. Each tier mixes all kinds of people;
/// beating two of them opens the next tier.
class _OpponentSelect extends StatelessWidget {
  const _OpponentSelect({super.key, required this.session});

  final GameSession session;

  @override
  Widget build(BuildContext context) {
    final progress = PracticeProgress.instance;
    return ListenableBuilder(
      listenable: Listenable.merge([progress, AppSettings.instance]),
      builder: (context, _) {
        final picked = session.practiceOpponent;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const PxHeader('Opponent', accent: AppColors.accentBlue),
            const SizedBox(height: 8),
            Text(
              'Climb the tiers: beat ${PracticeTier.winsToAdvance} players '
              'in a tier to unlock the next. Good and bad players are '
              'everywhere, from your cousin to the park.',
              style: AppType.bodySecondary(size: AppType.minBody),
            ),
            const SizedBox(height: 12),
            _OpponentProfile(
              opponent: picked,
              beaten: progress.hasBeaten(picked),
            ),
            for (final t in PracticeTier.values) ...[
              const SizedBox(height: 16),
              _TierHeader(tier: t, progress: progress),
              const SizedBox(height: 8),
              LayoutBuilder(
                builder: (context, box) {
                  const gap = 12.0;
                  final fit = ((box.maxWidth + gap) / (150 + gap)).floor();
                  final cols = fit >= 4 ? 4 : 2;
                  final width = (box.maxWidth - gap * (cols - 1)) / cols;
                  final open = progress.unlocked(t);
                  return Wrap(
                    spacing: gap,
                    runSpacing: gap,
                    children: [
                      for (final o in PracticeOpponent.inTier(t))
                        _OpponentTile(
                          opponent: o,
                          width: width,
                          selected: o == picked,
                          locked: !open,
                          beaten: progress.hasBeaten(o),
                          onPressed: () => session.selectPracticeOpponent(o),
                        ),
                    ],
                  );
                },
              ),
            ],
          ],
        );
      },
    );
  }
}

class _TierHeader extends StatelessWidget {
  const _TierHeader({required this.tier, required this.progress});

  final PracticeTier tier;
  final PracticeProgress progress;

  @override
  Widget build(BuildContext context) {
    final open = progress.unlocked(tier);
    final wins = progress.winsIn(tier);
    final prev = tier.previous;
    final status = !open
        ? 'Beat ${PracticeTier.winsToAdvance} in ${prev!.label} to unlock'
        : tier == PracticeTier.values.last
        ? '$wins beaten'
        : wins >= PracticeTier.winsToAdvance
        ? 'Cleared'
        : '$wins/${PracticeTier.winsToAdvance} wins to advance';
    final done = open && wins >= PracticeTier.winsToAdvance;
    return Row(
      key: ValueKey('tier-${tier.name}'),
      children: [
        Opacity(
          opacity: open ? 1 : 0.35,
          child: PxSprite(tier.emblem, size: 40),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Wrap(
                spacing: 8,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text(
                    '${tier.label.toUpperCase()} TIER',
                    style: AppType.label(
                      color: open ? tier.accent : AppColors.textSecondary,
                    ),
                  ),
                  if (!open)
                    const PxIcon(
                      PxIcons.lock,
                      size: 10,
                      color: AppColors.textSecondary,
                    ),
                  Text(
                    status.toUpperCase(),
                    style: AppType.label(
                      color: done
                          ? AppColors.accentGreen
                          : AppColors.textSecondary,
                    ),
                  ),
                ],
              ),
              Text(
                tier.blurb,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppType.bodySecondary(size: AppType.minBody),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// The picked opponent up close: who they are, how they learned, a fun
/// fact, and a rough guess at their strength.
class _OpponentProfile extends StatelessWidget {
  const _OpponentProfile({required this.opponent, required this.beaten});

  final PracticeOpponent opponent;
  final bool beaten;

  @override
  Widget build(BuildContext context) {
    final o = opponent;
    final body = AppType.bodyPrimary(size: AppType.minBody, height: 1.3);
    final dim = AppType.bodySecondary(size: AppType.minBody, height: 1.3);
    return PxBox(
      key: const ValueKey('opponent-profile'),
      fill: AppColors.surfaceElevated,
      edge: o.accent,
      padding: const EdgeInsets.all(10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          OpponentPortrait(opponent: o, size: 72),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        o.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppType.bodyPrimary(
                          size: AppType.title,
                          weight: FontWeight.w700,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text('AGE ${o.age}', style: AppType.label()),
                    if (beaten) ...[
                      const SizedBox(width: 8),
                      const PxIcon(
                        PxIcons.check,
                        size: 12,
                        color: AppColors.accentGreen,
                      ),
                    ],
                  ],
                ),
                Text(o.role, style: dim),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 4,
                  runSpacing: 4,
                  children: [
                    for (final (i, t) in o.tags.indexed)
                      _Tag(label: t, accent: i == 0 ? o.tier.accent : null),
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  'EXPECTED ELO ${o.eloGuessLabel}',
                  key: const ValueKey('opponent-elo'),
                  style: AppType.label(color: o.tier.accent),
                ),
                const SizedBox(height: 6),
                Text(o.blurb, style: body),
                const SizedBox(height: 4),
                Text(o.background, style: dim),
                const SizedBox(height: 4),
                Text.rich(
                  TextSpan(
                    children: [
                      TextSpan(
                        text: 'Fun fact: ',
                        style: body.copyWith(fontWeight: FontWeight.w700),
                      ),
                      TextSpan(text: o.funFact, style: dim),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _Tag extends StatelessWidget {
  const _Tag({required this.label, this.accent});

  final String label;
  final Color? accent;

  @override
  Widget build(BuildContext context) {
    final c = accent ?? AppColors.textSecondary;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
      decoration: BoxDecoration(
        color: c.withValues(alpha: 0.14),
        border: Border.all(color: c, width: 1),
      ),
      child: Text(label.toUpperCase(), style: AppType.label(color: c)),
    );
  }
}

class _OpponentTile extends StatelessWidget {
  const _OpponentTile({
    required this.opponent,
    required this.width,
    required this.selected,
    required this.locked,
    required this.beaten,
    required this.onPressed,
  });

  final PracticeOpponent opponent;
  final double width;
  final bool selected;
  final bool locked;
  final bool beaten;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final o = opponent;
    final narrow = width < 190;
    final tile = PxPressable(
      key: ValueKey('opponent-${o.name}'),
      onPressed: locked ? null : onPressed,
      focusOnHover: !locked,
      builder: (context, s) => SizedBox(
        width: width,
        child: PxBox(
          fill: selected ? AppColors.surfaceElevated : AppColors.surface,
          edge: selected || s.active ? o.accent : AppColors.border,
          edgeWidth: selected ? Px.borderThick : Px.border,
          pressed: s.pressed,
          padding: const EdgeInsets.all(8),
          child: Row(
            children: [
              Opacity(
                opacity: locked ? 0.3 : 1,
                child: OpponentPortrait(opponent: o, size: narrow ? 34 : 44),
              ),
              SizedBox(width: narrow ? 6 : 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            o.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppType.bodyPrimary(
                              size: AppType.minBody,
                              weight: FontWeight.w700,
                              color: locked ? AppColors.textSecondary : null,
                            ),
                          ),
                        ),
                        if (beaten) ...[
                          const SizedBox(width: 4),
                          const PxIcon(
                            PxIcons.check,
                            size: 10,
                            color: AppColors.accentGreen,
                          ),
                        ],
                      ],
                    ),
                    Text(
                      '${o.tags.first.toUpperCase()} · ${o.age}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppType.label(
                        color: locked ? null : o.tier.accent,
                      ),
                    ),
                    Text(
                      locked
                          ? 'LOCKED'
                          : narrow
                          ? o.eloGuessLabel
                          : 'ELO ${o.eloGuessLabel}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppType.label(),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
    return Tooltip(
      message: locked
          ? 'Unlock the ${o.tier.label} tier first.'
          : '${o.role}. ${o.blurb}',
      child: locked
          ? MouseRegion(cursor: SystemMouseCursors.forbidden, child: tile)
          : tile,
    );
  }
}

/// Best guess at the player's strength, for coach suggestions only.
int? _playerRating(GameSession session, bool practice) {
  final p = session.profile;
  final r = p?.ratings['rapid'] ?? p?.ratings['blitz'] ?? p?.rating;
  if (r != null) return r;
  return practice ? session.practiceDifficulty.elo : null;
}

class _CoachSelect extends StatelessWidget {
  const _CoachSelect({super.key, required this.rating});

  final int? rating;

  @override
  Widget build(BuildContext context) {
    final settings = AppSettings.instance;
    final keys = AgnesKeyStore.instance;
    return ListenableBuilder(
      listenable: Listenable.merge([settings, keys]),
      builder: (context, _) {
        maybeOfferAgnesKey(context);
        final picked = CoachId.lookup(settings.coach);
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                const Expanded(
                  child: PxHeader('Coach', accent: AppColors.accentGreen),
                ),
                PxChip(
                  key: const ValueKey('coach-ai'),
                  label: keys.hasKey ? 'AI DIALOGUE ON' : 'ADD AI KEY',
                  selected: keys.hasKey,
                  accent: AppColors.accentGreen,
                  onPressed: () => showAgnesKeyDialog(context),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              'A backseat character who chats about your game and brings '
              'two challenges. Pick anyone — FOR YOU is just a hint.',
              style: AppType.bodySecondary(size: AppType.minBody),
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 12,
              runSpacing: 12,
              children: [
                for (final c in CoachId.values)
                  _CoachTile(
                    coach: c,
                    selected: picked == c,
                    suggested: rating != null && c.suits(rating!),
                    onPressed: () => settings.update(coach: c.name),
                  ),
                _CoachTile(
                  coach: null,
                  selected: picked == null,
                  suggested: false,
                  onPressed: () => settings.update(coach: 'none'),
                ),
              ],
            ),
          ],
        );
      },
    );
  }
}

class _CoachTile extends StatelessWidget {
  const _CoachTile({
    required this.coach,
    required this.selected,
    required this.suggested,
    required this.onPressed,
  });

  final CoachId? coach;
  final bool selected;
  final bool suggested;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final c = coach;
    final accent = c?.accent ?? AppColors.textSecondary;
    final tip = c == null
        ? 'Play without a coach'
        : '${c.role}. ${c.blurb}\nChallenges: '
              '${c.challenges.map((x) => x.label).join(' · ')}';
    return Tooltip(
      message: tip,
      child: PxPressable(
        key: ValueKey('coach-${c?.name ?? 'none'}'),
        onPressed: onPressed,
        focusOnHover: true,
        builder: (context, s) => SizedBox(
          width: 176,
          child: PxBox(
            fill: selected ? AppColors.surfaceElevated : AppColors.surface,
            edge: selected || s.active ? accent : AppColors.border,
            edgeWidth: selected ? Px.borderThick : Px.border,
            pressed: s.pressed,
            padding: const EdgeInsets.all(8),
            child: Row(
              children: [
                if (c != null)
                  CoachPortrait(coach: c, size: 48)
                else
                  SizedBox.square(
                    dimension: 50,
                    child: Center(
                      child: PxIcon(PxIcons.close, size: 14, color: accent),
                    ),
                  ),
                const SizedBox(width: 8),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        c?.title ?? 'No coach',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppType.bodyPrimary(
                          size: AppType.minBody,
                          weight: FontWeight.w700,
                        ),
                      ),
                      Text(
                        suggested
                            ? 'FOR YOU'
                            : c == null
                            ? 'QUIET GAME'
                            : c.eloLabel,
                        style: AppType.label(
                          color: suggested
                              ? AppColors.accentGreen
                              : AppColors.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _PlayerCard extends StatelessWidget {
  const _PlayerCard({required this.session, required this.practice});

  final GameSession session;
  final bool practice;

  @override
  Widget build(BuildContext context) {
    final name = session.profile?.username ?? 'Player';
    final lines = practice
        ? [
            'PRACTICE',
            'HIGHEST TIER: ${PracticeProgress.instance.highest.label.toUpperCase()}',
          ]
        : _ratingLines(session.profile);

    return PxPanel(
      title: 'Player 1',
      child: Row(
        children: [
          PxBox(
            fill: PixelPalette.ink,
            edge: AppColors.accent,
            padding: EdgeInsets.zero,
            child: SizedBox.square(
              dimension: 56,
              child: Center(
                child: Text(
                  name.isNotEmpty ? name[0].toUpperCase() : '?',
                  style: AppType.display(size: 24, color: AppColors.accent),
                ),
              ),
            ),
          ),
          const SizedBox(width: Px.unit * 4),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppType.bodyPrimary(
                    size: AppType.title,
                    weight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 4),
                for (final l in lines) Text(l, style: AppType.label()),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

List<String> _ratingLines(PlayerProfile? profile) {
  if (profile == null) return const ['RATING UNAVAILABLE'];
  final r = profile.ratings;
  final out = <String>[
    for (final k in const ['bullet', 'blitz', 'rapid'])
      if (r[k] != null) '${k.toUpperCase()} ${r[k]}',
  ];
  if (out.isNotEmpty) return out;
  if (profile.rating != null) return ['RATING ${profile.rating}'];
  return const ['RATING UNAVAILABLE'];
}
