# Keyword system

## Problem

Chess instructions are jargon-heavy. Separate tutorial pages break flow.
Hearthstone-style **inline keywords** teach in place: bold term → hover →
short gloss, with optional board theatre.

## Solution

1. **Registry** (`keyword_registry.dart`) — one vocabulary shared by quests,
   phase blurbs, objectives, and any future copy.
2. **Inline rendering** (`InteractiveKeywordText`) — pure `TextSpan` hover
   (`onEnter`/`onExit`) so keywords share the same baseline as body copy.
3. **Smart gloss card** (`KeywordOverlay`) — root Overlay + absolute
   `Positioned`, sized tightly via `TextPainter` (prefer below → above → side).
4. **Board effects** — on keyword hover, either:
   - **highlight** squares/pieces on the live position, or
   - **demo** a temporary teaching FEN (may wipe the live board briefly).
   Objective-*row* hover is highlight-only (no wipe). Effects stack so
   leaving a nested keyword restores the row highlight.

```
Hover keyword
   │
   ├─ FeedbackSystem.emit(keywordHover)
   ├─ show gloss card (smart placement)
   └─ GameSession.setKeywordEffect(def.board(chess))
         ├─ highlight squares  OR
         └─ demo FEN overlay on ChessBoardView
Leave
   └─ clear effect + FeedbackSystem.emit(keywordBoardClear)
```

## Adding a keyword

1. Add a `KeywordDefinition` to `KeywordRegistry.all`.
2. Optionally set `board:` to highlight or demo.
3. Use the word naturally in UI copy — no markup required.

## Non-goals

- LLM narration (later can sit *on top* of this registry)
- Changing chess rules or forced moves from keywords
