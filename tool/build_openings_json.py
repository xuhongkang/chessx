#!/usr/bin/env python3
"""Build assets/openings/eco.json from Lichess chess-openings TSV.

Source: https://github.com/lichess-org/chess-openings (a.tsv … e.tsv)
Requires: pip install chess
"""

from __future__ import annotations

import argparse
import csv
import json
import re
import urllib.request
from pathlib import Path

import chess

REPO = 'https://raw.githubusercontent.com/lichess-org/chess-openings/master'
NUM_RE = re.compile(r'^\d+\.+$')


def pgn_to_sans(pgn: str) -> list[str]:
  return [t for t in pgn.split() if not NUM_RE.match(t)]


def fetch_tsv(letter: str, dest: Path) -> None:
  url = f'{REPO}/{letter}.tsv'
  print(f'downloading {url}')
  with urllib.request.urlopen(url) as resp:
    dest.write_bytes(resp.read())


def convert(tsv_dir: Path) -> list[dict]:
  entries: list[dict] = [
    {'eco': 'A00', 'name': 'Starting Position', 'moves': [], 'uci': []},
  ]
  seen: set[tuple] = set()
  errors = 0

  for letter in 'abcde':
    path = tsv_dir / f'{letter}.tsv'
    with path.open(newline='', encoding='utf-8') as f:
      for row in csv.DictReader(f, delimiter='\t'):
        eco = row['eco'].strip()
        name = row['name'].strip()
        sans = pgn_to_sans(row['pgn'].strip())
        board = chess.Board()
        uci: list[str] = []
        moves_out: list[str] = []
        try:
          for san in sans:
            move = board.parse_san(san)
            uci.append(move.uci())
            moves_out.append(san)
            board.push(move)
        except Exception as exc:  # noqa: BLE001 — report and skip bad rows
          errors += 1
          if errors <= 5:
            print('FAIL', eco, name, exc)
          continue
        key = (eco, name, tuple(uci))
        if key in seen:
          continue
        seen.add(key)
        entries.append({'eco': eco, 'name': name, 'moves': moves_out, 'uci': uci})

  entries.sort(key=lambda e: (len(e['uci']), e['name'], e['eco']))
  print(f'converted {len(entries)} openings ({errors} errors)')
  return entries


def main() -> None:
  root = Path(__file__).resolve().parents[1]
  parser = argparse.ArgumentParser(description=__doc__)
  parser.add_argument(
    '--tsv-dir',
    type=Path,
    default=root / 'third_party' / 'chess-openings',
    help='Directory containing a.tsv … e.tsv',
  )
  parser.add_argument(
    '--download',
    action='store_true',
    help='Download TSV files from lichess-org/chess-openings',
  )
  parser.add_argument(
    '--out',
    type=Path,
    default=root / 'assets' / 'openings' / 'eco.json',
  )
  args = parser.parse_args()

  args.tsv_dir.mkdir(parents=True, exist_ok=True)
  if args.download:
    for letter in 'abcde':
      fetch_tsv(letter, args.tsv_dir / f'{letter}.tsv')

  missing = [letter for letter in 'abcde' if not (args.tsv_dir / f'{letter}.tsv').exists()]
  if missing:
    raise SystemExit(
      f'Missing TSV files for {missing}. Re-run with --download or place files in {args.tsv_dir}'
    )

  entries = convert(args.tsv_dir)
  args.out.parent.mkdir(parents=True, exist_ok=True)
  args.out.write_text(
    json.dumps(entries, ensure_ascii=False, separators=(',', ':')) + '\n',
    encoding='utf-8',
  )
  print(f'wrote {args.out} ({args.out.stat().st_size} bytes)')


if __name__ == '__main__':
  main()
