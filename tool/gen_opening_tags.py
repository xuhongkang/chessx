#!/usr/bin/env python3
"""Tags every book position with a plan per side + structure.

Reads assets/openings/eco.json, writes assets/openings/opening_plans.json:
  { "<uci path>": [whitePlan, blackPlan, structure, why, tags...] }

Plans (from that side's point of view):
  aggro     gave material / has the initiative: develop fast, attack
  defend    facing an attack or holding extra material: consolidate
  counter   hits back (counter-gambits, Sicilian-style imbalance)
  center    classical: occupy and fight for the center
  maneuver  closed / slow: improve pieces, prepare pawn breaks

Run: python3 tool/gen_opening_tags.py   (needs python-chess)
"""
import json
import re
from pathlib import Path

import chess

ROOT = Path(__file__).resolve().parent.parent
SRC = ROOT / "assets/openings/eco.json"
OUT = ROOT / "assets/openings/opening_plans.json"

VALUES = {chess.PAWN: 1, chess.KNIGHT: 3, chess.BISHOP: 3, chess.ROOK: 5, chess.QUEEN: 9}


def material(board, color):
    return sum(VALUES.get(p.piece_type, 0) for p in board.piece_map().values() if p.color == color)


def structure(board):
    files_open = 0
    for f in range(8):
        pawns = [board.piece_at(chess.square(f, r)) for r in range(8)]
        if not any(p and p.piece_type == chess.PAWN for p in pawns):
            files_open += 1

    def pawn(sq, color):
        p = board.piece_at(chess.parse_square(sq))
        return p is not None and p.piece_type == chess.PAWN and p.color == color

    locked = (pawn("d4", True) and pawn("d5", False)) \
        or (pawn("e5", True) and (pawn("d5", False) or pawn("e6", False))) \
        or (pawn("d5", True) and (pawn("e5", False) or pawn("c5", False)))
    if locked and files_open <= 1:
        return "closed"
    if files_open >= 2:
        return "open"
    return "semi"


def family_default(uci):
    """Plans from the first moves when no name keyword applies."""
    m = uci
    def starts(*p):
        return m[: len(p)] == list(p)

    if starts("e2e4", "c7c5"):
        if "d2d4" in m[:6] and "c5d4" in m[:7]:
            return "aggro", "counter", "family_open_sicilian"
        if "b1c3" in m[:3] and "d2d4" not in m[:6]:
            return "maneuver", "counter", "family_closed_sicilian"
        return "center", "counter", "family_sicilian"
    if starts("e2e4", "e7e6"):
        if starts("e2e4", "e7e6", "d2d4", "d7d5", "e4e5"):
            return "maneuver", "counter", "family_french_advance"
        return "center", "maneuver", "family_french"
    if starts("e2e4", "c7c6"):
        return "center", "maneuver", "family_caro"
    if starts("e2e4", "e7e5"):
        return "center", "center", "family_open_game"
    if starts("e2e4"):
        return "center", "counter", "family_hypermodern"
    if starts("d2d4", "f7f5"):
        return "maneuver", "counter", "family_dutch"
    if starts("d2d4", "g8f6"):
        rest = m[2:8]
        if "c7c5" in rest:
            return "maneuver", "counter", "family_benoni"
        if "g7g6" in rest:
            return "center", "counter", "family_kings_indian"
        return "maneuver", "maneuver", "family_indian"
    if starts("d2d4", "d7d5"):
        return "maneuver", "maneuver", "family_queens_pawn"
    if starts("d2d4"):
        return "center", "counter", "family_queens_pawn"
    return "maneuver", "maneuver", "family_flank"


def owner_of(component, uci, by_path):
    """Side (True=white) that made the move first named by [component]."""
    needle = component.lower()
    for n in range(1, len(uci) + 1):
        line = by_path.get(" ".join(uci[:n]))
        if line and needle in line["name"].lower():
            return n % 2 == 1
    return len(uci) % 2 == 1


def plans_for(line, by_path):
    uci = line["uci"]
    board = chess.Board()
    for mv in uci:
        board.push_uci(mv)
    w, b, why = family_default(uci)
    tags = set()

    name = line["name"]
    family, _, rest = name.partition(":")
    parts = [family.strip()] + [p.strip() for p in rest.split(",") if p.strip()]
    delta_white = material(board, True) - material(board, False)

    for comp in parts:
        low = comp.lower()
        if "trap" in low:
            tags.add("trappy")
        if low.startswith("queen's gambit"):
            continue  # not a real gambit: classical d-pawn play
        # "X Gambit Accepted" belongs to whoever offered X, not the acceptor.
        base = re.sub(r"\s+(accepted|declined)\b.*", "", comp, flags=re.I)
        side = owner_of(base, uci, by_path)
        me, other = ("w", "b") if side else ("b", "w")
        plans = {"w": w, "b": b}
        if "countergambit" in low:
            plans[me], plans[other] = "counter", "defend"
            why = "countergambit_" + me
            tags.add("counter_gambit")
        elif "gambit" in low:
            tags.add("gambit")
            down = (delta_white < 0) if side else (delta_white > 0)
            if "declined" in low:
                plans[me], plans[other] = "center", "center"
                why = "gambit_declined_" + me
            elif down or "accepted" in low:
                plans[me], plans[other] = "aggro", "defend"
                why = "gambit_accepted_" + me
            else:
                plans[me] = "aggro"
                why = "gambit_offered_" + me
        elif re.search(r"\battack\b", low):
            plans[me] = "aggro"
            if plans[other] not in ("counter",):
                plans[other] = "defend"
            why = "attack_" + me
        w, b = plans["w"], plans["b"]

    if "aggro" in (w, b):
        tags.add("king_safety_critical")
    return [w, b, structure(board), why, *sorted(tags)]


def main():
    lines = json.loads(SRC.read_text())
    by_path = {" ".join(l["uci"]): l for l in lines}
    out = {}
    for line in lines:
        if not line["uci"]:
            continue
        out[" ".join(line["uci"])] = plans_for(line, by_path)
    OUT.write_text(json.dumps(out, separators=(",", ":")))
    counts = {}
    for v in out.values():
        counts[(v[0], v[1])] = counts.get((v[0], v[1]), 0) + 1
    print(f"wrote {len(out)} positions -> {OUT.relative_to(ROOT)}")
    for k, n in sorted(counts.items(), key=lambda kv: -kv[1])[:12]:
        print(f"  {k[0]:>8} / {k[1]:<8} {n}")
    for probe in ["e2e4 e7e5 f2f4", "e2e4 e7e5 f2f4 e5f4", "e2e4 e7e5 f2f4 d7d5",
                  "e2e4 e7e5 f2f4 d7d5 e4d5", "d2d4 d7d5 c2c4", "d2d4 d7d5 c2c4 d5c4",
                  "e2e4 c7c5 g1f3 d7d6 d2d4 c5d4 f3d4", "d2d4 g8f6 c2c4 c7c5 d4d5 b7b5"]:
        print(probe, "->", out.get(probe), by_path.get(probe, {}).get("name"))


if __name__ == "__main__":
    main()
