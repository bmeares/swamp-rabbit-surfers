"""Small tileable textures for the Falls district (numpy/PIL only, no Blender).

concrete_riverplace.png : light broom-finished concrete, one expansion joint on the +U/+V edges
                          (tile = one 3 m slab), warm brick-red paver band NOT included (kept plain).
falls_stone_course.png  : coursed granite ashlar for podium / retaining walls (tile = ~1.6 m x 1.6 m).
Run:  python3 assets-src/landmarks/v3_falls_textures.py
"""
from pathlib import Path
import numpy as np
from PIL import Image

OUT = Path(__file__).resolve().parents[2] / "game/assets/v3"
rng = np.random.default_rng(20260928)

def tile_noise(n, octaves=(4, 8, 16, 32)):
    acc = np.zeros((n, n))
    for i, o in enumerate(octaves):
        g = rng.random((o, o))
        big = np.kron(g, np.ones((n // o, n // o)))
        # cheap blur by wrap-around averaging keeps it tileable
        for _ in range(2):
            big = (big + np.roll(big, 1, 0) + np.roll(big, -1, 0) + np.roll(big, 1, 1) + np.roll(big, -1, 1)) / 5
        acc += big / (i + 1)
    acc -= acc.min(); acc /= acc.max()
    return acc

def concrete(n=128):
    base = np.array([0.74, 0.72, 0.69])
    nz = tile_noise(n)
    fine = rng.random((n, n))
    img = base[None, None, :] * (0.93 + 0.10 * nz[..., None] + 0.04 * (fine[..., None] - 0.5))
    # broom streaks along V (walking direction)
    streak = rng.random((1, n))
    img *= (0.985 + 0.03 * streak)[..., None]
    # expansion joint: 2 px dark line at u=0 and v=0 (wraps, so the tile edge is the joint)
    for k in (0, 1):
        img[k, :, :] *= 0.62
        img[:, k, :] *= 0.62
    # faint lighter lip beside joint
    img[2, :, :] *= 1.04; img[:, 2, :] *= 1.04
    return Image.fromarray((np.clip(img, 0, 1) * 255).astype(np.uint8))

def stone_course(n=128):
    courses = 4
    ch = n // courses
    img = np.zeros((n, n, 3))
    nz = tile_noise(n)
    for c in range(courses):
        bw = int(n * [0.5, 0.34, 0.5, 0.25][c % 4])
        off = (c * 37) % bw
        tone = 0.5 + 0.06 * rng.random()
        for x0 in range(-off, n, bw):
            t = tone + 0.07 * (rng.random() - 0.5)
            col = np.array([0.60, 0.58, 0.54]) * (t / 0.52)
            for y in range(c * ch, (c + 1) * ch):
                for x in range(x0, min(x0 + bw, n)):
                    if x >= 0:
                        img[y, x] = col
            # vertical mortar joint
            for y in range(c * ch, (c + 1) * ch):
                img[y, x0 % n] = col * 0.55
        img[c * ch:c * ch + 2, :, :] *= 0.55  # bed joint
    img *= (0.92 + 0.16 * nz[..., None])
    return Image.fromarray((np.clip(img, 0, 1) * 255).astype(np.uint8))

if __name__ == "__main__":
    OUT.mkdir(parents=True, exist_ok=True)
    concrete().save(OUT / "concrete_riverplace.png", optimize=True)
    stone_course().save(OUT / "falls_stone_course.png", optimize=True)
    print("wrote textures")
