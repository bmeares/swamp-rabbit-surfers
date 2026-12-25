"""python3 assets-src/december24/landmarks/calm_paving.py : quieter brick on the Travelers Rest depot's platform.

The depot keeps its model and its painted sheet. Only the two brick squares change: pale joints on dark bricks
broke into streaks when seen from a bike. Always starts from the sheets as they were before this round."""
from pathlib import Path

import numpy as np
from PIL import Image

ROOT = Path(__file__).resolve().parents[3]
OLD, GAME = ROOT / "build/round-2026-12-24/landmarks/old", ROOT / "game/assets/v2/landmarks"
FIELD = {"brick": ((1280, 0), (156, 95, 76), .30), "brick_edge": ((1536, 0), (134, 78, 63), .22)}

for kind in ("albedo", "normal"):
    name = f"travelers_rest_depot_{kind}.png"
    if not (OLD / name).exists():
        (OLD / name).write_bytes((GAME / name).read_bytes())
    im = np.asarray(Image.open(OLD / name).convert("RGB"), np.float32).copy()
    for (x, y), colour, keep in FIELD.values():
        part = im[y:y + 256, x:x + 256]
        if kind == "albedo":
            part[:] = np.array(colour) + (part - part.mean((0, 1))) * keep
        else:
            part[:] = np.array((128., 128., 255.)) + (part - np.array((128., 128., 255.))) * .35
    Image.fromarray(im.clip(0, 255).round().astype(np.uint8)).save(GAME / name, optimize=True)
    print(name)
