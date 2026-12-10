"""Coach and opponent portraits: painted blueprints -> 48px pixel sprites.

Blueprints live in tool/portraits/<name>.jpg (large pixel-art paintings).
Each one is cropped inside its frame, box-downsampled to the sprite grid,
snapped to a small per-portrait palette (no dithering, so pixels stay hard),
and framed with a 1px outline. Output: assets/coaches/coach_*.png and
assets/opponents/opp_*.png.

    python3 tool/gen_portraits.py
"""

from pathlib import Path

from PIL import Image

ROOT = Path(__file__).resolve().parent.parent
SRC = ROOT / "tool" / "portraits"
OUT = ROOT / "assets" / "coaches"
OPP_OUT = ROOT / "assets" / "opponents"

GRID = 48
COLORS = 28
# Fraction of the blueprint trimmed per side to drop its painted frame.
TRIM = 0.022
OUTLINE = (26, 28, 44)


def convert(path: Path) -> Image.Image:
    img = Image.open(path).convert("RGB")
    w, h = img.size
    t = int(min(w, h) * TRIM)
    img = img.crop((t, t, w - t, h - t))
    small = img.resize((GRID, GRID), Image.Resampling.BOX)
    small = small.quantize(
        colors=COLORS,
        method=Image.Quantize.MEDIANCUT,
        dither=Image.Dither.NONE,
    ).convert("RGB")
    px = small.load()
    for i in range(GRID):
        for x, y in ((i, 0), (i, GRID - 1), (0, i), (GRID - 1, i)):
            px[x, y] = OUTLINE
    return small


def main() -> None:
    for prefix, out in (("coach_", OUT), ("opp_", OPP_OUT)):
        out.mkdir(parents=True, exist_ok=True)
        for path in sorted(SRC.glob(f"{prefix}*.jpg")):
            convert(path).save(out / f"{path.stem}.png")
            print("wrote", path.stem)


if __name__ == "__main__":
    main()
