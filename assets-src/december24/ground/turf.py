#!/usr/bin/env python3
"""The two grass layers of game/data/terrain_tex.bin (lawn, meadow), painted blade by blade.

The old layers (tools/osm/osm_to_world.py terrain_textures) were soft oval dabs, 5 to 25 cm long, stretched over 25 m: from the
bike they read as blurry blotches with pale specks. These are tufts of short tapered blades (dark at the root, light at the tip)
over a dark base, on a tile of 4 m (lawn) and 5 m (meadow). The .json holds Terrain3D's uv_scale, which its control map halves
(scale bits 0 = .5): 2 / metres. The old numbers did not know that, so the lawn lay stretched over 25 m, 5 cm to the pixel. Average colour of every layer = the old one, so tints, the aerial
colour, the far field and everything that copies the lawn stay as they were. The other four layers are copied unchanged.

    python3 assets-src/december24/ground/turf.py --write        (without --write: pictures in build/round-2026-12-24/ground only)
Afterwards re-run the bakes that hash terrain_tex.bin (static detail, launch caches, party tiles).
"""
import json, sys, zlib
from pathlib import Path
import numpy as np
from PIL import Image, ImageDraw

ROOT = Path(__file__).resolve().parents[3]
TEX = ROOT / 'game/data/terrain_tex'
OUT = ROOT / 'build/round-2026-12-24/ground'
N, SS = 512, 4
S = N * SS


def rgb(h):
    return np.array([int(h[i:i + 2], 16) for i in (1, 3, 5)], float)


def noise(cells, seed):
    """tileable smooth noise 0..1"""
    from scipy.ndimage import zoom
    g = np.random.default_rng(seed).random((cells, cells))
    b = zoom(np.tile(g, (3, 3)), S / cells, order=3)[S:2 * S, S:2 * S]
    return (b - b.min()) / (b.max() - b.min())


def turf(seed, metres, tufts, blade, length, width, lean, base, tones, tips, flowers=()):
    """tufts of `blade` blades; length / width in metres; tones = [(root, tip)] colour pairs"""
    rng = np.random.default_rng(seed)
    px = S / metres
    im = Image.new('RGB', (S, S), tuple(int(v) for v in rgb(base)))
    hi = Image.new('L', (S, S), 40)
    d, dh = ImageDraw.Draw(im), ImageDraw.Draw(hi)
    clump = noise(13, seed + 1) * .5 + noise(29, seed + 2) * .5      # soft clumps of a hand's width (nothing bigger: the tile repeats)
    side = int(tufts ** .5)
    spots = [((i + rng.uniform(0, 1)) / side, (j + rng.uniform(0, 1)) / side) for i in range(side) for j in range(side)]
    rng.shuffle(spots)
    for u, v in spots:
        cx, cy = u * S, v * S
        k = clump[int(cy) % S, int(cx) % S]
        root, tip = tones[min(int(np.clip(k + rng.normal(0, .16), 0, .999) * len(tones)), len(tones) - 1)]
        turn = rng.uniform(0, 6.283)
        for b in range(blade):
            a = turn + (b - (blade - 1) / 2) * lean + rng.normal(0, .18)
            L = rng.uniform(*length) * px
            w = rng.uniform(*width) * px * .5
            bend = rng.normal(0, .35)
            p = [np.array([cx, cy]) + rng.normal(0, .012 * px, 2)]
            for s in range(3):
                p.append(p[-1] + np.array([np.cos(a + bend * s * .5), np.sin(a + bend * s * .5)]) * L / 3)
            shade = rng.uniform(.93, 1.07)
            for s in range(3):
                q, r = p[s], p[s + 1]
                n = np.array([-(r - q)[1], (r - q)[0]]) / max(np.linalg.norm(r - q), 1e-6)
                w0, w1 = w * (1, .92, .66)[s], w * (.92, .66, .05)[s]
                c = tuple(int(x) for x in np.clip((root + (tip - root) * (s + .4) / 2.4) * shade * (1 + tips * (s == 2)), 0, 255))
                quad = [q + n * w0, r + n * w1, r - n * w1, q - n * w0]
                xs, ys = [t[0] for t in quad], [t[1] for t in quad]
                for ox in (-S, 0, S):
                    for oy in (-S, 0, S):
                        if max(xs) + ox < 0 or min(xs) + ox > S or max(ys) + oy < 0 or min(ys) + oy > S: continue
                        poly = [(t[0] + ox, t[1] + oy) for t in quad]
                        d.polygon(poly, fill=c)
                        dh.polygon(poly, fill=(95, 150, 205)[s])
    a = np.asarray(im, float) * (0.97 + 0.06 * clump[..., None])
    small = a.reshape(N, SS, N, SS, 3).mean((1, 3)) / 255
    h = np.asarray(hi, float).reshape(N, SS, N, SS).mean((1, 3)) / 255
    return small, h


def chain(a):
    out = [a]
    while out[-1].shape[0] > 1:
        b = out[-1]
        out.append(.25 * (b[0::2, 0::2] + b[1::2, 0::2] + b[0::2, 1::2] + b[1::2, 1::2]))
    return out


def layer(img, h, mean_lin, rough, relief):
    lin = np.clip(img, 0, 1) ** 2.2
    lin *= mean_lin / lin.mean((0, 1))
    h = .5 + (h - h.mean()) * .45                                   # the height only decides who wins where two layers meet
    dx = (np.roll(h, -1, 1) - np.roll(h, 1, 1)) * relief
    dy = (np.roll(h, -1, 0) - np.roll(h, 1, 0)) * relief
    n = np.dstack([-dx, dy, np.ones_like(h)])
    n /= np.linalg.norm(n, axis=2, keepdims=True)
    blob = bytearray()
    for l in chain(np.dstack([lin, h])):
        blob += (np.dstack([np.clip(l[..., :3], 0, 1) ** (1 / 2.2), l[..., 3:]]) * 255 + .5).clip(0, 255).astype(np.uint8).tobytes()
    for l in chain(np.dstack([n * .5 + .5, np.full(h.shape, rough)])):
        v = l[..., :3] * 2 - 1
        v /= np.maximum(np.linalg.norm(v, axis=2, keepdims=True), 1e-6)
        blob += (np.dstack([v * .5 + .5, l[..., 3:]]) * 255 + .5).clip(0, 255).astype(np.uint8).tobytes()
    return bytes(blob), lin ** (1 / 2.2)


def main():
    info = json.loads(TEX.with_suffix('.json').read_text())
    raw = bytearray(zlib.decompress(TEX.with_suffix('.bin').read_bytes()))
    per = sum((N >> i) ** 2 * 4 for i in range(10))
    OUT.mkdir(parents=True, exist_ok=True)
    jobs = {
        'lawn': dict(metres=4.0, args=dict(seed=241, tufts=3300, blade=5, length=(.10, .175), width=(.019, .030), lean=.44, base='#4c6c34', tips=.05,
                     tones=[(rgb('#4d6e35'), rgb('#668a42')), (rgb('#527439'), rgb('#6f9347')), (rgb('#587a3b'), rgb('#7a9b4c')), (rgb('#5f7f3e'), rgb('#86a352'))]), rough=.92, relief=.9),
        'meadow': dict(metres=5.0, args=dict(seed=242, tufts=3300, blade=5, length=(.16, .28), width=(.021, .032), lean=.36, base='#7d8142', tips=.05,
                       tones=[(rgb('#7c8541'), rgb('#9ba552')), (rgb('#8b8d48'), rgb('#aaa95a')), (rgb('#96924d'), rgb('#b7ad62')), (rgb('#9d944f'), rgb('#c2b36a'))]), rough=.93, relief=.9)}
    for name, j in jobs.items():
        k = info['layers'].index(name)
        last = per * (2 * k + 1) - 4
        mean = (np.frombuffer(bytes(raw[last:last + 3]), np.uint8) / 255.) ** 2.2
        img, h = turf(metres=j['metres'], **j['args'])
        blob, shown = layer(img, h, mean, j['rough'], j['relief'])
        assert len(blob) == per * 2
        raw[per * 2 * k:per * 2 * (k + 1)] = blob
        info['uv_scale'][name] = 2 / j['metres']
        Image.fromarray((np.tile(shown, (2, 2, 1)) * 255).clip(0, 255).astype(np.uint8)).save(OUT / f'{name}.png')
        print(name, 'mean', (mean ** (1 / 2.2) * 255).round(1), 'contrast', (shown.std((0, 1)) * 255).round(1))
    info['uv_scale'].update(forest_floor=.08, dirt=.25, gravel=.34)   # same pictures, no longer stretched over 17 to 40 m
    if '--write' in sys.argv:
        TEX.with_suffix('.bin').write_bytes(zlib.compress(bytes(raw), 9))
        TEX.with_suffix('.json').write_text(json.dumps(info, indent=1))
        print('written', TEX.with_suffix('.bin').stat().st_size)


main()
