#!/usr/bin/env python3
"""Where a bird can sit: places on the limbs of the canopy trees, read from the shipped meshes.

    python3 assets-src/wildlife/perches.py            writes game/world/perches.gd
    python3 assets-src/wildlife/perches.py --check    says whether that file fits the trees
    python3 assets-src/wildlife/perches.py --draw=DIR  also draws every tree with its places

A place is a spot on top of a limb that is nearly level, about as thick as a finger or a wrist, hardly moved by the wind,
and has room for a bird: nothing in front of the breast, nothing over the head. For each tree up to twenty are kept, low
ones first, spread around the trunk, each with the sides from which somebody below can see the bird past trunk and limbs.
The game (world/wildlife.gd) turns and scales them with the tree. Same trees, same table.
"""
import json, struct, sys
from pathlib import Path
import numpy as np

ROOT = Path(__file__).resolve().parents[2]
TREES = ROOT / 'game/assets/v2/foliage/canopy'
TABLE = ROOT / 'game/world/perches.gd'
# Near the player every age of a tree wears its species' medium mesh; the limbed-up street trees have meshes of their own.
MESHES = ['willow_oak_medium', 'red_maple_medium', 'dogwood_medium', 'river_birch_medium',
          'willow_oak_limbed_young', 'red_maple_limbed_young', 'red_maple_limbed_medium',
          'dogwood_limbed_young', 'dogwood_limbed_medium']
KEEP = 20            # places kept for one tree
APART = 0.55         # m between two of them
STEEP = (0.34, 0.62)  # rise over run along the limb: the level ones first, then the others while there is room
THICK = (0.022, 0.17)  # m across the limb
SWAY = 0.27          # wind weight of the bark (0 trunk .. 0.5 twig)
ROOM = [(0.0, 0.17, 0.115), (0.13, 0.20, 0.09), (-0.13, 0.13, 0.08), (0.0, 0.34, 0.10)]  # ahead, up, radius: breast, bill, tail, head

SEEN_AT = (4.0, 9.0)  # m between bird and rider when we ask whether the wood hides it; the rider's eye is this far
EYE = 1.9             # m over the ground

KIND = {5121: np.uint8, 5123: np.uint16, 5125: np.uint32, 5126: np.float32}
WIDE = {'SCALAR': 1, 'VEC2': 2, 'VEC3': 3, 'VEC4': 4}


def bark(name):
    """Triangles of the wood (n, 3, 3), and the wind weight of their corners."""
    raw = (TREES / f'{name}.glb').read_bytes()
    size = struct.unpack('<I', raw[12:16])[0]
    doc, data = json.loads(raw[20:20 + size]), raw[28 + size:]

    def read(i):
        a = doc['accessors'][i]
        v = doc['bufferViews'][a['bufferView']]
        kind, wide = KIND[a['componentType']], WIDE[a['type']]
        assert v.get('byteStride', 0) in (0, wide * kind().itemsize), name
        at = v.get('byteOffset', 0) + a.get('byteOffset', 0)
        x = np.frombuffer(data, kind, a['count'] * wide, at).reshape(-1, wide)
        return x / np.iinfo(kind).max if a.get('normalized') else x

    part = doc['meshes'][0]['primitives'][0]
    place, color = read(part['attributes']['POSITION']).astype(float), read(part['attributes']['COLOR_0'])
    index = read(part['indices']).reshape(-1, 3).astype(int)
    index = index[color[index][:, :, 2].mean(1) < 0.5]
    return place[index], color[index][:, :, 0]


class Wood:
    def __init__(self, name):
        self.tri, self.wind = bark(name)
        a, b, c = self.tri[:, 0], self.tri[:, 1], self.tri[:, 2]
        self.normal = np.cross(b - a, c - a)
        self.normal /= np.linalg.norm(self.normal, axis=1)[:, None] + 1e-12
        self.lo, self.hi = self.tri.min(1), self.tri.max(1)
        # the wood as a cloud of points, for the question whether something is in the way
        u, v = np.meshgrid(np.linspace(0, 1, 9), np.linspace(0, 1, 9))
        keep = u + v <= 1.0
        u, v = u[keep], v[keep]
        self.cloud = (a[:, None] + (b - a)[:, None] * u[None, :, None] + (c - a)[:, None] * v[None, :, None]).reshape(-1, 3)

    def under(self, x, z):
        """What a plumb line at x, z meets: (height, triangle), from the top down."""
        near = np.flatnonzero((self.lo[:, 0] <= x) & (self.hi[:, 0] >= x) & (self.lo[:, 2] <= z) & (self.hi[:, 2] >= z))
        a, b, c = self.tri[near, 0], self.tri[near, 1], self.tri[near, 2]
        d = (b[:, 2] - c[:, 2]) * (a[:, 0] - c[:, 0]) + (c[:, 0] - b[:, 0]) * (a[:, 2] - c[:, 2])
        with np.errstate(divide='ignore', invalid='ignore'):
            p = ((b[:, 2] - c[:, 2]) * (x - c[:, 0]) + (c[:, 0] - b[:, 0]) * (z - c[:, 2])) / d
            q = ((c[:, 2] - a[:, 2]) * (x - c[:, 0]) + (a[:, 0] - c[:, 0]) * (z - c[:, 2])) / d
        ok = (np.abs(d) > 1e-12) & (p >= -1e-9) & (q >= -1e-9) & (p + q <= 1 + 1e-9)
        y = p * a[:, 1] + q * b[:, 1] + (1 - p - q) * c[:, 1]
        hits = sorted(((float(y[k]), int(near[k])) for k in np.flatnonzero(ok)), reverse=True)
        return hits

    def hidden(self, start, end):
        """Is there wood on the straight line between the two points?"""
        way = end - start
        a, e1, e2 = self.tri[:, 0], self.tri[:, 1] - self.tri[:, 0], self.tri[:, 2] - self.tri[:, 0]
        h = np.cross(way, e2)
        det = (e1 * h).sum(1)
        with np.errstate(divide='ignore', invalid='ignore'):
            f = 1.0 / det
            s = start - a
            u = f * (s * h).sum(1)
            q = np.cross(s, e1)
            v = f * (q @ way)
            t = f * (e2 * q).sum(1)
        return bool(((np.abs(det) > 1e-12) & (u >= 0) & (v >= 0) & (u + v <= 1) & (t > 0.01) & (t < 1)).any())

    def seen_from(self, spot):
        """Bit k is set when a rider who stands that way (rotation.y = k eighths of a turn) sees most of the bird."""
        sides = 0
        for k in range(8):
            way = np.array([-np.sin(k * np.pi / 4), 0, -np.cos(k * np.pi / 4)])
            right = np.array([way[2], 0, -way[0]])
            clear = tries = 0
            for far in SEEN_AT:
                eye = spot * [1, 0, 1] + way * far + [0, EYE, 0]
                for over, beside in ((0.06, 0), (0.13, 0), (0.20, 0), (0.12, 0.06), (0.12, -0.06)):
                    tries += 1
                    clear += not self.hidden(spot + [0, over, 0] + right * beside, eye)
            sides |= (clear >= 0.7 * tries) << k
        return sides

    def crest(self, at, across):
        """The top of the limb on a line across it: (point, width, height above its under side, triangle) or None."""
        line = []
        for s in np.arange(-0.13, 0.1301, 0.004):
            x, z = at[0] + across[0] * s, at[2] + across[1] * s
            for y, t in self.under(x, z):
                if abs(y - at[1]) < 0.12 and self.normal[t, 1] > 0.05:
                    line.append((s, y, t))
                    break
        if not line:
            return None
        s0 = min(line, key=lambda e: abs(e[0]))[0]
        run = [e for e in line if e[0] >= s0]
        end = 0
        while end + 1 < len(run) and run[end + 1][0] - run[end][0] < 0.0061:
            end += 1
        back = [e for e in line if e[0] <= s0][::-1]
        start = 0
        while start + 1 < len(back) and back[start][0] - back[start + 1][0] < 0.0061:
            start += 1
        part = back[:start + 1][::-1] + run[1:end + 1]
        width = part[-1][0] - part[0][0] + 0.004
        s, y, t = max(part, key=lambda e: e[1])
        return np.array([at[0] + across[0] * s, y, at[2] + across[1] * s]), width, t


def places(name):
    wood = Wood(name)
    a, b, c = wood.tri[:, 0], wood.tri[:, 1], wood.tri[:, 2]
    edges = np.stack([b - a, c - b, a - c], 1)
    longest = edges[np.arange(len(edges)), np.linalg.norm(edges, axis=2).argmax(1)]
    seen = {}
    for t in np.flatnonzero(wood.normal[:, 1] > 0.35):
        way = longest[t]
        flat = np.hypot(way[0], way[2])
        long = np.linalg.norm(way)
        if long < 0.16 or flat < 1e-6 or abs(way[1]) / flat > STEEP[1] or wood.wind[t].mean() > SWAY:
            continue
        along = np.array([way[0], way[2]]) / flat
        across = np.array([-along[1], along[0]])
        mid = wood.tri[t].mean(0)
        for s in np.arange(-long / 2, long / 2, 0.12):
            at = mid + way / long * s
            top = wood.crest(at, across)
            if top is None:
                continue
            spot, width, on = top
            if not THICK[0] <= width <= THICK[1] or np.hypot(spot[0], spot[2]) < 0.45 or spot[1] < 1.0:
                continue
            # the limb goes on under both feet, and as level as it promised
            ends = [wood.crest(spot + np.array([along[0], way[1] / flat, along[1]]) * d, across) for d in (-0.09, 0.09)]
            if None in ends:
                continue
            rise = (ends[1][0][1] - ends[0][0][1]) / 0.18
            if abs(rise) > STEEP[1]:
                continue
            key = tuple(np.round(spot / 0.06).astype(int))
            seen.setdefault(key, (spot, np.arctan2(-across[0], -across[1]), rise, width))
    good = []
    for spot, yaw, rise, width in seen.values():
        near = wood.cloud[np.abs(wood.cloud - spot).max(1) < 0.6] - spot
        for turned in (yaw, yaw + np.pi):  # the two ways a bird can look, across the limb
            ahead = np.array([-np.sin(turned), -np.cos(turned)])
            free = True
            for forward, up, radius in ROOM:
                ball = np.array([ahead[0] * forward, up + 0.0, ahead[1] * forward])
                if (np.linalg.norm(near - ball, axis=1) < radius).any():
                    free = False
                    break
            if free:
                good.append((spot, turned, rise, width))
    # Low ones first and then upward, never two close together, and all around the trunk.
    kept, sides = [], []
    order = sorted(good, key=lambda g: (round(g[0][1], 4), round(g[0][0], 4), round(g[0][2], 4), round(g[1], 4)))
    for steep, limit in ((STEEP[0], 3), (STEEP[1], 3), (STEEP[0], 5)):
        for g in order:
            if abs(g[2]) > steep:
                continue
            side = int((np.arctan2(g[0][2], g[0][0]) + np.pi) / (np.pi / 3)) % 6
            if len(kept) >= KEEP or sides.count(side) >= limit:
                continue
            if any(np.linalg.norm(g[0] - k[0]) < APART for k in kept):
                continue
            kept.append(g)
            sides.append(side)
    both = {tuple(np.round(g[0], 4)): 0 for g in kept}
    for g in good:
        key = tuple(np.round(g[0], 4))
        if key in both:
            both[key] += 1
    return [(g[0], g[1], both[tuple(np.round(g[0], 4))] > 1, wood.seen_from(g[0])) for g in sorted(kept, key=lambda k: round(k[0][1], 4))]


HEAD = '''extends RefCounted
# Where a bird can sit in a tree: written by assets-src/wildlife/perches.py from the limbs of the canopy meshes, do not edit.
# Mesh -> places from low to high, each [x, y, z on top of the limb, the way a bird looks that sits across it (rotation.y),
# 1 when it can sit the other way round as well, the sides from which it is seen: bit k for rotation.y = k eighths of a turn].
# In the tree's own metres before its turn and size (world/wildlife.gd).
const PLACES := {
'''


def table(found):
    text = HEAD
    for name, spots in found.items():
        text += f'\t"{name}": [\n'
        for i in range(0, len(spots), 4):
            text += '\t\t' + ', '.join('[%.3f, %.3f, %.3f, %.2f, %d, %d]' % (*s[0], (s[1] + np.pi) % (2 * np.pi) - np.pi, s[2], s[3]) for s in spots[i:i + 4]) + ',\n'
        text += '\t],\n'
    return text + '}\n'


def draw(name, spots, folder):
    from PIL import Image, ImageDraw
    tri, _ = bark(name)
    s = 60
    im = Image.new('RGB', (1560, 1000), 'white')
    pen = ImageDraw.Draw(im)
    for part, (h, sign) in enumerate(((0, 1), (2, 1))):
        off = 390 + 780 * part
        for t in tri[np.argsort(tri[:, :, 2 - h].mean(1))]:
            pen.polygon([(off + v[h] * s, 980 - v[1] * s) for v in t], fill=(150, 128, 112))
        for k, (p, yaw, two, sides) in enumerate(spots):
            x, y = off + p[h] * s, 980 - p[1] * s
            pen.ellipse((x - 4, y - 8, x + 4, y), fill=(210, 40, 40) if two else (230, 140, 30))
            pen.text((x + 5, y - 12), str(k), fill=(20, 20, 160))
    im.save(Path(folder) / f'{name}.png')


def main():
    found = {}
    for name in MESHES:
        found[name] = places(name)
        print(f'{name:26} {len(found[name]):3} places, height {found[name][0][0][1]:.2f} to {found[name][-1][0][1]:.2f} m, '
              f'{sum(s[2] for s in found[name])} both ways, seen from {sum(bin(s[3]).count("1") for s in found[name]) / len(found[name]):.1f} of 8 sides' if found[name] else f'{name}: none')
        for arg in sys.argv[1:]:
            if arg.startswith('--draw='):
                draw(name, found[name], arg[7:])
    text = table({k: v for k, v in found.items() if v})
    if '--check' in sys.argv:
        same = TABLE.exists() and TABLE.read_text() == text
        print('perches.gd fits the trees' if same else 'perches.gd is out of date: run assets-src/wildlife/perches.py')
        sys.exit(0 if same else 1)
    TABLE.write_text(text)
    print(TABLE.relative_to(ROOT), len(text), 'bytes')


if __name__ == '__main__':
    main()
