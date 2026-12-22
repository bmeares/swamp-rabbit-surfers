"""What she wears and flies: two patchwork paragliders, quad roller skates, a
tin jetpack and the two touring bikes as they look from afar.

    python3 assets-src/wildlife/gear.py OUT_FOLDER [wings] [skates] [jetpack] [bikes]

NumPy and Pillow, no other inputs, the same bytes every time. Metres in the
game's own axes: +X right, +Y up, -Z forward. The node names, places and turns
are what game/interact/glide.gd, game/player/player.gd, gear_visuals.gd and
jet_flame.gd hold on to, so change them there first. All paint is made here.
"""

import json
import struct
import sys
from io import BytesIO
from math import cos, pi, radians, sin, tau
from pathlib import Path

import numpy as np
from PIL import Image
from sunday_friends import Paint, atomic, mix, norm, rgb, soft

# ---------------------------------------------------------------- the maker

UPRIGHT = np.eye(3)


def lerp(a, b, t):
    return np.asarray(a, float) + (np.asarray(b, float) - np.asarray(a, float)) * t


def smooth(points, count):
    """Evenly spaced points on a soft curve (Catmull-Rom) through a few."""
    p = np.array(points, float)
    p = np.vstack([2 * p[0] - p[1], p, 2 * p[-1] - p[-2]])
    out = []
    for k in np.linspace(0, len(p) - 3, count * 8):
        i = min(int(k), len(p) - 4)
        t = k - i
        a, b, c, d = p[i : i + 4]
        out.append(
            0.5 * (2 * b + (c - a) * t + (2 * a - 5 * b + 4 * c - d) * t * t + (3 * b - a - 3 * c + d) * t**3)
        )
    out = np.array(out)
    far = np.r_[0, np.cumsum(np.linalg.norm(np.diff(out, axis=0), axis=1))]
    at = np.linspace(0, far[-1], count)
    return np.stack([np.interp(at, far, out[:, k]) for k in range(out.shape[1])], 1)


def turn(x=0, y=0, z=0):
    """Rotation matrix, degrees, applied x then y then z."""
    a, b, c = np.radians([x, y, z])
    rx = np.array([[1, 0, 0], [0, cos(a), -sin(a)], [0, sin(a), cos(a)]])
    ry = np.array([[cos(b), 0, sin(b)], [0, 1, 0], [-sin(b), 0, cos(b)]])
    rz = np.array([[cos(c), -sin(c), 0], [sin(c), cos(c), 0], [0, 0, 1]])
    return rz @ ry @ rx


def quat_matrix(q):
    x, y, z, w = q
    return np.array(
        [
            [1 - 2 * (y * y + z * z), 2 * (x * y - z * w), 2 * (x * z + y * w)],
            [2 * (x * y + z * w), 1 - 2 * (x * x + z * z), 2 * (y * z - x * w)],
            [2 * (x * z - y * w), 2 * (y * z + x * w), 1 - 2 * (x * x + y * y)],
        ]
    )


class Gear:
    """One mesh, one surface. Every sheet belongs to a smoothing group: points
    that touch inside a group share a normal, two groups meet in a crease."""

    def __init__(self, paint=None):
        self.paint = paint
        self.p, self.uv, self.w, self.c, self.f, self.g = [], [], [], [], [], []
        self.group = 0
        self.bone = None
        self.color = (1, 1, 1)

    def sheet(self, grid, tile, u=None, t=None, weight=None, flip=False, group=None):
        """Rows by columns of points. Seen with the rows running toward you and
        the columns to the right, its front looks up."""
        grid = np.asarray(grid, float)
        n, m = grid.shape[:2]
        u = np.linspace(0, 1, m) if u is None else np.asarray(u, float)
        t = np.linspace(0, 1, n) if t is None else np.asarray(t, float)
        u = np.broadcast_to(u if u.ndim == 2 else u[None], (n, m))
        t = np.broadcast_to(t if t.ndim == 2 else t[:, None], (n, m))
        base = len(self.p)
        if self.paint:
            origin, span = self.paint.uv[tile]
            uv = origin + span * np.stack([u, t], -1)
        else:
            uv = np.stack([u, t], -1)
        weight = weight or self.bone
        for j in range(n):
            for i in range(m):
                self.p.append(grid[j, i])
                self.uv.append(uv[j, i])
                self.w.append(weight(grid[j, i]) if callable(weight) else weight)
                self.c.append(self.color)
        if group is None:
            self.group += 1
            group = self.group
        for j in range(n - 1):
            for i in range(m - 1):
                a = base + j * m + i
                b, c, d = a + 1, a + m, a + m + 1
                for tri in ((a, c, b), (b, c, d)):
                    q = [self.p[k] for k in tri]
                    if np.linalg.norm(np.cross(q[1] - q[0], q[2] - q[0])) > 1e-9:
                        self.f.append(tri[::-1] if flip else tri)
                        self.g.append(group)

    def ring(self, sides):
        a = np.linspace(0, tau, sides + 1)
        return np.sin(a), np.cos(a), 1 - np.abs(np.linspace(-1, 1, sides + 1))

    def tube(self, path, radius, sides, tile, weight=None, caps=True, squash=1.0, up=None, reach=1.0):
        """A sweep along points. radius: a number or one per point. squash makes
        it a strap, up holds its flat side. reach stretches the paint along it."""
        path = np.array(path, float)
        r = np.broadcast_to(np.asarray(radius, float), len(path)).copy()
        if caps:
            head, tail = norm(path[0] - path[1]), norm(path[-1] - path[-2])
            path = np.vstack(
                [
                    path[0] + head * r[0] * 0.75,
                    path[0] + head * r[0] * 0.5,
                    path,
                    path[-1] + tail * r[-1] * 0.5,
                    path[-1] + tail * r[-1] * 0.75,
                ]
            )
            r = np.r_[0, r[0] * 0.72, r, r[-1] * 0.72, 0]
            if up is not None and np.ndim(up) == 2:
                up = np.vstack([up[:1], up[:1], up, up[-1:], up[-1:]])
        x, y, u = self.ring(sides)
        far = np.r_[0, np.cumsum(np.linalg.norm(np.diff(path, axis=0), axis=1))]
        rows = []
        b = None
        for k, c in enumerate(path):
            along = norm(path[min(k + 1, len(path) - 1)] - path[max(k - 1, 0)])
            guide = b if up is None else np.asarray(up if np.ndim(up) == 1 else up[k], float)
            if guide is None:
                guide = np.eye(3)[np.argmin(np.abs(along))]
            b = norm(guide - along * (guide @ along))
            a = np.cross(b, along)
            rows.append(c + (np.outer(x, a) + np.outer(y, b) * squash) * r[k])
        self.sheet(rows, tile, u, far / far[-1] * reach, weight)

    def ball(self, center, radii, sides, steps, tile, weight=None, basis=UPRIGHT, shape=None):
        x, y, u = self.ring(sides)
        radii = np.broadcast_to(np.asarray(radii, float), 3)
        rows = []
        for k in range(steps + 1):
            a = pi * k / steps
            s = 0 if k in (0, steps) else sin(a)
            q = np.stack([x * s, np.full_like(x, cos(a)), y * s], 1)
            if shape:
                q = shape(q)
            rows.append(np.asarray(center) + (q * radii) @ np.asarray(basis).T)
        self.sheet(rows, tile, u, None, weight)

    def lathe(self, profile, sides, tile, weight=None, center=(0, 0, 0), basis=UPRIGHT, t=None, group=None):
        """(radius, height) pairs from top to bottom around the local Y axis."""
        x, y, u = self.ring(sides)
        rows = [
            np.asarray(center) + np.stack([x * r, np.full_like(x, h), y * r], 1) @ np.asarray(basis).T
            for r, h in profile
        ]
        self.sheet(rows, tile, u, t, weight, group=group)

    def normals(self):
        """Angle-weighted, welded by place inside each smoothing group."""
        p = np.array(self.p)
        f = np.array(self.f)
        g = np.array(self.g)
        a, b, c = p[f].transpose(1, 0, 2)
        face = norm(np.cross(b - a, c - a))
        key = {}
        place = np.round(p * 20000).astype(np.int64)
        total = []
        corner = np.zeros(f.shape, int)
        for k in range(3):
            o, q, r = p[f[:, k]], p[f[:, (k + 1) % 3]], p[f[:, (k + 2) % 3]]
            ang = np.arccos(np.clip((norm(q - o) * norm(r - o)).sum(1), -1, 1))
            for i in range(len(f)):
                name = (g[i], *place[f[i, k]])
                at = key.setdefault(name, len(total))
                if at == len(total):
                    total.append(np.zeros(3))
                total[at] = total[at] + face[i] * ang[i]
                corner[i, k] = at
        out = np.zeros_like(p)
        total = np.array(total)
        out[f] = total[corner]
        return p, out

    def write(self, path, nodes, joints, image=None, rough=0.86, orm=None, sided=False, colored=False):
        """nodes: (name, parent, place, turn as xyzw or None, extras or None) in
        file order; the one named by the mesh carries it. Unused points go."""
        p, normal = self.normals()
        f = np.array(self.f)
        used = np.unique(f)
        remap = np.zeros(len(p), int)
        remap[used] = np.arange(len(used))
        f = remap[f]
        p, normal = p[used], norm(normal[used])
        assert np.isfinite(normal).all() and len(p) < 65536, (path, len(p))
        names = [n[0] for n in nodes]
        world = {}
        local = {}
        for name, _, place, rot, _ in nodes:
            local[name] = m = np.eye(4)
            m[:3, :3] = quat_matrix(rot) if rot else np.eye(3)
            m[:3, 3] = place
        for name in names:
            world[name], at = local[name], name
            while at := nodes[names.index(at)][1]:
                world[name] = local[at] @ world[name]
        links = np.zeros((len(p), 4), np.uint8)
        weights = np.zeros((len(p), 4), np.float32)
        for i, k in enumerate(used):
            w = self.w[k]
            w = {w: 1.0} if isinstance(w, str) else {n: v for n, v in w.items() if v > 0.001}
            for s, (bone, v) in enumerate(w.items()):
                links[i, s] = joints.index(bone)
                weights[i, s] = v / sum(w.values())
        data = bytearray()
        views, acc = [], []

        def add(values, kind, dtype="<f4", bounds=False):
            a = np.asarray(values, dtype)
            views.append({"buffer": 0, "byteOffset": len(data), "byteLength": a.nbytes})
            data.extend(a.tobytes())
            data.extend(bytes(-len(data) % 4))
            item = {
                "bufferView": len(views) - 1,
                "componentType": {"<f4": 5126, "<u2": 5123, "u1": 5121}[dtype],
                "count": len(a),
                "type": kind,
            }
            if bounds:
                item.update(min=a.min(axis=0).tolist(), max=a.max(axis=0).tolist())
            acc.append(item)
            return len(acc) - 1

        attributes = {
            "POSITION": add(p, "VEC3", bounds=True),
            "NORMAL": add(normal, "VEC3"),
            "TEXCOORD_0": add(np.array(self.uv)[used], "VEC2"),
            "JOINTS_0": add(links, "VEC4", "u1"),
            "WEIGHTS_0": add(weights, "VEC4"),
        }
        if colored:
            attributes["COLOR_0"] = add(np.array(self.c)[used], "VEC3")
        primitive = {
            "attributes": attributes,
            "indices": add(f.flatten(), "SCALAR", "<u2"),
            "material": 0,
        }
        binds = [np.linalg.inv(world[n]).T.flatten() for n in joints]
        inverse = add(binds, "MAT4")
        out = []
        for name, _, place, rot, extras in nodes:
            node = {"name": name, "translation": [round(float(v), 6) for v in place]}
            if rot:
                node["rotation"] = rot
            if extras == "mesh":
                node.update(mesh=0, skin=0)
            elif extras:
                node["extras"] = extras
            kids = [names.index(n[0]) for n in nodes if n[1] == name]
            if kids:
                node["children"] = kids
            out.append(node)
        shade = {"metallicFactor": 0, "roughnessFactor": rough}
        doc = {
            "asset": {"version": "2.0", "generator": "Swamp Rabbit gear"},
            "scene": 0,
            "scenes": [{"nodes": [i for i, n in enumerate(nodes) if not n[1]]}],
            "nodes": out,
            "meshes": [{"name": path.stem, "primitives": [primitive]}],
            "skins": [{"joints": [names.index(n) for n in joints], "inverseBindMatrices": inverse}],
            "materials": [{"name": path.stem, "doubleSided": sided, "pbrMetallicRoughness": shade}],
            "accessors": acc,
            "bufferViews": views,
            "buffers": [{"byteLength": len(data)}],
        }
        if image:
            doc["images"] = [{"uri": image}]
            doc["textures"] = [{"source": 0}]
            shade["baseColorTexture"] = {"index": 0}
            if orm:
                doc["images"].append({"uri": orm})
                doc["textures"].append({"source": 1})
                shade.update(metallicRoughnessTexture={"index": 1}, metallicFactor=1, roughnessFactor=1)
        header = json.dumps(doc, separators=(",", ":")).encode()
        header += b" " * (-len(header) % 4)
        body = (
            struct.pack("<I4s", len(header), b"JSON")
            + header
            + struct.pack("<I4s", len(data), b"BIN\0")
            + data
        )
        atomic(path, struct.pack("<4sII", b"glTF", 2, len(body) + 12) + body)
        low, high = p.min(0).round(3), p.max(0).round(3)
        print(f"{path.stem}: {len(f)} triangles, {len(p)} points, {low} to {high}")


# ---------------------------------------------------------------- the paint box
# Prints work in metres, so one flower is the same size on every patch.

CREAM, GOLD, CORAL, RUST = "ffedc8", "ffb339", "f0694a", "b8502f"
HONEY, PEACH, SAGE, MOSS = "f5cf7a", "ffc49a", "8fae62", "5f8447"
TEAL, MINT, COCOA, BARK = "2f8583", "a8d5bd", "6b3f2c", "4a2b22"


def shine(paint, tiles):
    """How rough (0 to 255) each material is, and how much of a metal."""
    for name, (rough, metal) in tiles.items():
        origin, span = paint.uv[name]
        x, y = np.round(origin * paint.size - paint.size / 64).astype(int)
        w, h = np.round(span * paint.size + paint.size / 32).astype(int)
        paint.orm[y : y + h, x : x + w, 1:] = rough, metal


def edge(d, w=0.007):
    """1 inside (d < 0), 0 outside, with a soft rim."""
    return soft(d, w, -w)


def ell(x, y, cx, cy, rx, ry, a=0):
    c, s = cos(radians(a)), sin(radians(a))
    u, v = (x - cx) * c + (y - cy) * s, -(x - cx) * s + (y - cy) * c
    return (np.sqrt((u / rx) ** 2 + (v / ry) ** 2) - 1) * min(rx, ry)


def limb(x, y, a, b, r, q):
    """Distance to a stroke from a to b that goes from radius r to q."""
    ax, ay, bx, by = *a, *b
    k = np.clip(((x - ax) * (bx - ax) + (y - ay) * (by - ay)) / ((bx - ax) ** 2 + (by - ay) ** 2), 0, 1)
    return np.hypot(x - ax - (bx - ax) * k, y - ay - (by - ay) * k) - (r + (q - r) * k)


def tacked(c, x, y, d, line, thread, far=0.058):
    """A felt shape sewn on: a pale rim, a soft shadow and even stitches."""
    c = mix(c, "b97a3c", edge(d - far - 0.027, 0.035) * 0.4)
    c = mix(c, line, edge(d - far, 0.008))
    gy, gx = np.gradient(d)
    run = np.where(np.abs(gy) > np.abs(gx), x, y)
    dash = edge(np.abs((run / 0.085) % 1 - 0.5) * 0.085 - 0.026, 0.006)
    return mix(c, thread, edge(np.abs(d - far * 0.53) - 0.0075, 0.005) * dash * 0.9)


def melt(k, *d):
    """Several distances as one body with soft joints."""
    out = d[0]
    for e in d[1:]:
        h = np.clip(0.5 + 0.5 * (e - out) / k, 0, 1)
        out = e + (out - e) * h - k * h * (1 - h)
    return out


def daisy(c, x, y, cx, cy, r, petal="fff6df", heart="ffb52e", petals=9, spin=0.2):
    dx, dy = x - cx, y - cy
    far, a = np.hypot(dx, dy), np.arctan2(dy, dx) + spin
    wave = np.abs(np.cos(a * petals / 2)) ** 0.6
    c = mix(c, mix(petal, "f3cf9a", soft(far / r, 0.62, 0.2)), edge(far - r * (0.62 + 0.38 * wave), r * 0.05))
    c = mix(
        c,
        "f0c791",
        edge(np.abs(wave - 0.32) - 0.12, 0.09) * edge(far - r * 0.8) * soft(far, r * 0.3, r * 0.5) * 0.55,
    )
    c = mix(c, "c9742a", edge(far - r * 0.33, r * 0.05))
    return mix(c, mix("ffd766", heart, soft(dy / r, 0.15, -0.25)), edge(far - r * 0.285, r * 0.05))


def leaf(c, x, y, cx, cy, size, a, color="6f9a4c", vein="c9dc94"):
    co, s = cos(radians(a)), sin(radians(a))
    u, v = (x - cx) * co + (y - cy) * s, -(x - cx) * s + (y - cy) * co
    u = u / size
    half = 0.34 * size * np.sqrt(np.clip(u * (1 - u) * 4, 0, 1)) * (1 - 0.35 * u)
    inside = edge(np.abs(v) - half, size * 0.03) * (u > 0) * (u < 1)
    c = mix(c, mix(color, rgb(color) * 0.82, soft(v / size, 0.0, -0.05)), inside)
    return mix(c, vein, edge(np.abs(v) - 0.022 * size, size * 0.014) * inside * soft(u, 0.95, 0.75) * 0.8)


def plain(a):
    return lambda x, y: mix(a, "fff3d8", 0.10 * soft(np.sin(3.1 * x + 1.7 * np.sin(2.3 * y)), -1, 1))


def dots(a, b, step=0.2, r=0.052):
    def fn(x, y):
        row = np.floor(y / step)
        u = (x / step + 0.5 * (row % 2)) % 1 - 0.5
        v = (y / step) % 1 - 0.5
        return mix(plain(a)(x, y), b, edge(np.hypot(u, v) * step - r))

    return fn


def stripes(a, b, step=0.2, part=0.5, slant=0.0):
    return lambda x, y: mix(a, b, edge(np.abs(((x + slant * y) / step) % 1 - 0.5) * step - part * step / 2))


def gingham(a, b, step=0.24):
    def fn(x, y):
        u = edge(np.abs((x / step) % 1 - 0.5) * step - step / 4)
        v = edge(np.abs((y / step) % 1 - 0.5) * step - step / 4)
        return mix(a, b, (u + v) * 0.5)

    return fn


def scatter(ground, draw, step=0.36):
    """draw(color, x, y, which) once in every cell of a brick grid."""

    def fn(x, y):
        c = plain(ground)(x, y)
        row = np.floor(y / step)
        shifted = x + 0.5 * step * (row % 2)
        col = np.floor(shifted / step)
        return draw(c, shifted - (col + 0.5) * step, y - (row + 0.5) * step, (col + 2 * row) % 3)

    return fn


def meadow(ground, petal="fff6df", green="6f9a4c"):
    def draw(c, x, y, which):
        c = leaf(c, x, y, -0.03, -0.05, 0.15, -140, green)
        c = leaf(c, x, y, 0.03, -0.05, 0.13, -30, green)
        return daisy(c, x, y, 0, 0.01, 0.105, petal, petals=8)

    return scatter(ground, draw)


def sprigs(ground, green, light):
    def draw(c, x, y, which):
        c = mix(c, green, edge(np.abs(x) - 0.007) * edge(np.abs(y) - 0.1))
        for k, h in enumerate((-0.06, 0.0, 0.05)):
            c = leaf(c, x, y, 0, h, 0.105 - 0.012 * k, 38, green, light)
            c = leaf(c, x, y, 0, h, 0.105 - 0.012 * k, 142, green, light)
        return leaf(c, x, y, 0, 0.075, 0.08, 90, green, light)

    return scatter(ground, draw, 0.33)


def carrots(ground):
    def draw(c, x, y, which):
        u, v = (x + y) * 0.7071, (y - x) * 0.7071
        for a in (55, 90, 125):
            c = leaf(c, u, v, 0, 0.05, 0.09, a, "6f9a4c")
        d = limb(u, v, (0, 0.035), (0, -0.115), 0.04, 0.008)
        c = mix(c, mix("f58a34", "e2672a", soft(u, 0.0, 0.03)), edge(d))
        for h in (0.02, -0.03, -0.07):
            c = mix(c, "ffc27a", edge(ell(u, v, -0.014, h, 0.016, 0.005)) * 0.9)
        return c

    return scatter(ground, draw, 0.32)


def shaded(c, t):
    """A warm shadow, as cloth throws on cloth."""
    return c * (1 - np.array([0.17, 0.31, 0.44]) * np.asarray(t)[..., None])


def sewn(fn, w, h, thread="fff3d8", inset=0.06):
    """A patch of cloth: the print, a soft shadow in the hem and chunky stitches."""

    def paint(u, t):
        x, y = (u - 0.5) * w, (0.5 - t) * h
        c = fn(x, y)
        rim = np.minimum(w / 2 - np.abs(x), h / 2 - np.abs(y))
        c = shaded(c, soft(rim, 0.15, 0.0))
        along = np.where(w / 2 - np.abs(x) < h / 2 - np.abs(y), y, x)
        dash = edge(np.abs((along / 0.15) % 1 - 0.5) * 0.15 - 0.045, 0.008)
        return mix(c, thread, edge(np.abs(rim - inset) - 0.0115, 0.006) * dash * 0.95)

    return paint


def rabbit(c, x, y, line=CREAM):
    """The swamp rabbit at full stretch, running right. About two metres long."""
    head = melt(0.05, ell(x, y, 0.56, 0.27, 0.250, 0.222, -10), ell(x, y, 0.735, 0.185, 0.115, 0.098, -12))
    thigh = ell(x, y, -0.34, -0.005, 0.245, 0.235, 25)
    trunk = melt(
        0.12,
        ell(x, y, -0.02, 0.055, 0.40, 0.205, 3),
        ell(x, y, -0.30, 0.04, 0.265, 0.255),
        ell(x, y, 0.32, 0.07, 0.20, 0.19),
    )
    ears = [ell(x, y, 0.19, 0.555, 0.29, 0.082, -24), ell(x, y, 0.33, 0.655, 0.275, 0.078, -46)]
    near = [
        melt(
            0.05,
            limb(x, y, (0.34, -0.02), (0.62, -0.215), 0.10, 0.060),
            limb(x, y, (0.62, -0.215), (0.77, -0.235), 0.062, 0.060),
        ),
        melt(
            0.07,
            thigh,
            limb(x, y, (-0.42, -0.08), (-0.64, -0.255), 0.13, 0.072),
            limb(x, y, (-0.64, -0.255), (-0.93, -0.305), 0.068, 0.062),
        ),
    ]
    far = [
        melt(
            0.05,
            limb(x, y, (0.38, 0.04), (0.74, -0.085), 0.09, 0.056),
            limb(x, y, (0.74, -0.085), (0.89, -0.085), 0.058, 0.054),
        ),
        melt(
            0.06,
            limb(x, y, (-0.36, -0.02), (-0.68, -0.115), 0.13, 0.068),
            limb(x, y, (-0.68, -0.115), (-0.97, -0.115), 0.064, 0.056),
        ),
    ]
    tail = melt(
        0.03,
        ell(x, y, -0.585, 0.20, 0.115, 0.10, 20),
        ell(x, y, -0.625, 0.265, 0.075, 0.07),
        ell(x, y, -0.66, 0.19, 0.07, 0.06),
    )
    every = np.minimum.reduce([head, trunk, *ears, *near, *far, tail])
    c = tacked(c, x, y, every, line, "e2794e")
    c = mix(c, mix("a4603a", "ffdcae", soft(x, 0.72, 0.82)), edge(far[0]))
    c = mix(c, mix("a4603a", "ffdcae", soft(-x, 0.76, 0.90)), edge(far[1]))
    c = mix(c, mix("fff6e4", "f0cfa0", soft(y - 0.3 * x, 0.42, 0.27)), edge(tail))
    c = mix(c, "a85a35", edge(ears[1]))
    c = mix(c, "e8937a", edge(ears[1] + 0.034, 0.022))
    c = mix(c, "c06d3e", edge(ears[0]))
    c = mix(c, "f4ae90", edge(ears[0] + 0.034, 0.022))
    fur = mix("dd9156", "a95a32", soft(y + 0.05 * x, 0.10, 0.31))
    fur = mix(fur, "ffe9c6", soft(y - 0.06 * x - 0.02 * np.sin(9 * x), -0.045, -0.125))
    c = mix(c, fur, edge(trunk))
    # Thigh and shoulder: a warm shadow just outside, the light on their backs.
    c = mix(c, "8a4a2c", soft(near[1], 0.075, 0.0) * edge(trunk) * soft(x, -0.42, -0.2) * 0.42)
    c = mix(
        c, mix(mix("ffedce", "d2834c", soft(y, -0.31, -0.13)), "b9683c", soft(y, 0.02, 0.24)), edge(near[1])
    )
    c = mix(c, "ffedce", edge(near[1]) * soft(-x, 0.72, 0.86))
    c = mix(c, "8a4a2c", soft(near[0], 0.06, 0.0) * edge(trunk) * 0.28)
    c = mix(c, mix("dd9156", "ffedce", soft(x, 0.60, 0.72)), edge(near[0]))
    c = mix(c, "c97a46", soft(y, -0.06, 0.09) * edge(near[0]) * 0.8)
    c = mix(c, "8a4a2c", soft(head, 0.06, 0.0) * edge(np.minimum(trunk, near[0])) * 0.35)
    c = mix(c, mix("e59a5e", "b3623a", soft(y - 0.1 * x, 0.24, 0.43)), edge(head))
    c = mix(
        c,
        "ffedce",
        edge(melt(0.05, ell(x, y, 0.70, 0.13, 0.17, 0.095, -6), ell(x, y, 0.55, 0.085, 0.13, 0.06)), 0.035)
        * edge(head),
    )
    c = mix(c, "f4917a", edge(ell(x, y, 0.535, 0.175, 0.062, 0.042), 0.03) * 0.8)
    c = mix(c, "3b1f22", edge(ell(x, y, 0.635, 0.30, 0.044, 0.056, -6)))
    c = mix(c, "fffae6", edge(ell(x, y, 0.650, 0.324, 0.0165, 0.0185)))
    c = mix(c, "fffae6", edge(ell(x, y, 0.622, 0.278, 0.008, 0.009)))
    c = mix(c, "ffe4a6", edge(ell(x, y, 0.60, 0.405, 0.042, 0.016, 24)) * 0.9)
    c = mix(c, "a94f49", edge(ell(x, y, 0.846, 0.205, 0.028, 0.024, -10)))
    return mix(
        c, "7a3a34", edge(np.abs(ell(x, y, 0.785, 0.168, 0.055, 0.045)) - 0.006) * (y < 0.152) * (x > 0.745)
    )


def intake(ground):
    """The cloth under the nose, with the mouth that fills the cell."""

    def fn(x, y):
        c = plain(ground)(x, y)
        d = ell(x, y, 0, 0.10, 0.30, 0.13)
        c = mix(c, "fff0cc", edge(d - 0.045))
        c = mix(c, mix("8a4530", "bb6a48", soft(y, 0.2, -0.02)), edge(d))
        return mix(
            c,
            ground,
            edge(np.abs(d - 0.022) - 0.006, 0.005) * (np.sin(np.arctan2((y - 0.1) * 2.3, x) * 15) > -0.2),
        )

    return fn


def badge(w, h, disc, ground, rim, picture, down=0.24):
    """The big middle panel: a round picture sewn on plain canvas. It sits
    toward the hem, where she sees it from behind, and a little tall, because
    she always sees it at a slant."""

    def fn(x, y):
        c = plain(ground)(x, y)
        x, y = x * 1.07, (y + down) / 1.05
        far, a = np.hypot(x, y), np.arctan2(y, x)
        c = mix(c, disc[1], edge(far - 1.17 - 0.035 * np.cos(a * 22), 0.01) * 0.9)
        c = mix(c, rim, edge(far - 1.09))
        c = mix(c, "fff3d8", edge(np.abs(far - 1.048) - 0.0105, 0.006) * (np.sin(a * 44) > -0.2))
        c = mix(c, mix(disc[0], disc[1], soft(y, 0.8, -0.6)), edge(far - 1.005))
        return picture(c, x, y, edge(far - 1.005))

    return sewn(fn, w, h)


# ---------------------------------------------------------------- the paragliders

REACH = 6.2  # radius of the wing's arch
CROWN = 6.42  # height of its middle
SEAMS = [1.25, 2.35, 3.45, 4.55, 5.62]  # half the wing, along the arch
NOSE_UP = 14.0
FIST = np.array([0.295, 2.035, -0.085])


def outline(count):
    """The wing cut lengthwise: nose, over the back, round the hem, belly."""
    top = [
        (0, 0),
        (0.012, 0.17),
        (0.06, 0.42),
        (0.16, 0.70),
        (0.32, 0.84),
        (0.52, 0.76),
        (0.74, 0.52),
        (0.92, 0.25),
        (1.0, 0.09),
    ]
    low = [
        (0, 0),
        (0.014, -0.10),
        (0.07, -0.205),
        (0.2, -0.27),
        (0.42, -0.25),
        (0.66, -0.17),
        (0.88, -0.085),
        (1.0, -0.035),
    ]
    return smooth(top, count), smooth(low, count)


class Wing:
    def __init__(self, rows, across, middle):
        self.top, self.low = outline(rows)
        self.across, self.middle = across, middle
        self.tilt = turn(x=NOSE_UP)

    def at(self, arc, curve, puff):
        """Points of the cut `curve` at a place along the arch. puff: 1 in the
        middle of a cell, 0 on a seam."""
        s = abs(arc) / SEAMS[-1]
        size = max(1 - s**3.4, 0) ** (1 / 2.3)
        chord = 2.72 * (0.16 + 0.84 * size) * (1 - 0.10 * s * s) if s < 1 else 0.36
        thick = 0.60 * size**0.8
        z = (curve[:, 0] - 0.46) * chord
        z = (
            z
            - 0.10 * puff * size * soft(curve[:, 0], 0.35, 0.0)
            + 0.17 * puff * size * soft(curve[:, 0], 0.55, 1.0)
        )
        y = curve[:, 1] * thick * (0.80 + 0.36 * puff)
        y = y + 0.05 * soft(s, 0.75, 1.0) * thick
        q = np.stack([np.zeros_like(y), y, z], 1) @ self.tilt.T
        a = arc / REACH
        r = REACH + q[:, 1]
        return np.stack([r * sin(a), CROWN - REACH + r * cos(a), q[:, 2]], 1)

    def cells(self):
        edges = [-s for s in SEAMS[::-1]] + SEAMS
        for k, a in enumerate(edges[:-1]):
            b = edges[k + 1]
            n = self.middle if k == 4 else self.across
            w = np.linspace(-1, 1, n + 1)
            if k == 0:
                w = -1 + 2 * (1 - np.cos(np.linspace(0, pi / 2, n + 1)))
            if k == 8:
                w = 1 - 2 * (1 - np.cos(np.linspace(0, pi / 2, n + 1)))[::-1]
            yield k, (a + b) / 2 + w * (b - a) / 2, 1 - w**2, (w + 1) / 2


def pull(p):
    """How much a point follows the brake on its side."""
    x = abs(p[0])
    side = soft(x, 1.25, 2.5) * soft(x, 4.75, 3.5)
    w = float(side * soft(p[2], 0.15, 0.95))
    if w < 0.002:
        return "wing_root"
    return {"wing_root": 1 - w, ("brake_L" if p[0] < 0 else "brake_R"): w}


def wing_nodes():
    return [
        ("front_reference", None, (0, 0, -1.3269), None, {"meaning": "Blender +Y / Godot -Z visual extent"}),
        ("paraglider_rig", None, (0, 0, 0), None, None),
        ("wing_root", "paraglider_rig", (0, 6, 0), None, None),
        ("brake_L", "wing_root", (-3, -0.4, 0.6), None, None),
        ("brake_R", "wing_root", (3, -0.4, 0.6), None, None),
        ("paraglider", "paraglider_rig", (0, 0, 0), None, "mesh"),
        ("seat", None, (0, 0.59, -0.02), None, None),
    ]


def wing_paint(art):
    p = Paint(1024)
    p.tile("panel", (0, 0, 128, 128), art["panel"])
    p.tile("belly", (128, 126, 84, 86), art["belly"])
    for k, (name, fn) in enumerate(art["cloth"].items()):
        spot = (
            (128 + 42 * (k % 3), 42 * (k // 3)) if k < 9 else (42 * ((k - 9) % 3), 128 + 42 * ((k - 9) // 3))
        )
        p.tile(name, (*spot, 42, 42), sewn(fn, 1.12, 0.95, art.get("thread", {}).get(name, "fff3d8")))

    def twist(a, b, part):
        return lambda u, t: mix(a, b, edge(np.abs((t * 26 + u) % 1 - 0.5) - part, 0.1))

    p.tile("cord", (0, 212, 16, 44), twist(*art["cord"], 0.2))
    p.tile("pull", (16, 212, 16, 44), twist(*art["pull"], 0.16))

    def wood(u, t):
        grain = np.sin(26 * u + 2.2 * np.sin(5 * t + 3 * u) + 1.3 * np.sin(11 * t))
        c = mix("d9935a", "eab278", soft(grain, -0.6, 1.0))
        return mix(
            c, "a8683a", soft(np.minimum(np.minimum(u, 1 - u) * 1.6, np.minimum(t, 1 - t)), 0.10, 0.0) * 0.7
        )

    p.tile("wood", (32, 212, 48, 44), wood)
    p.tile("bead", (80, 212, 16, 22), lambda u, t: mix("e8ab6c", "b06c3b", soft(t, 0.3, 1.0)))
    p.tile("petal", (80, 234, 16, 22), lambda u, t: mix("fff8e6", "f1cf9c", soft(t, 0.25, 0.9)))
    p.tile("heart", (96, 234, 16, 22), lambda u, t: mix("ffd25a", "e8932a", soft(t, 0.2, 0.9)))
    p.tile("leaf", (96, 212, 16, 22), lambda u, t: mix("84ab55", "56803e", soft(t, 0.1, 0.9)))

    def lobe(a, b):
        def fn(u, t):
            x, y = (u - 0.5) * 0.56, t * 0.34
            d = np.where(y < 0.09, np.abs(x) - 0.28, (np.hypot(x / 0.28, (y - 0.09) / 0.25) - 1) * 0.25)
            c = mix(a, b, edge(np.abs(d + 0.022) - 0.026, 0.006))
            stitch = np.sin(np.arctan2(y - 0.09, x) * 21) > -0.2
            c = mix(c, "b5562f", edge(np.abs(d + 0.075) - 0.008, 0.006) * stitch * 0.8)
            return shaded(c, 0.8 * soft(y, 0.07, 0.0))

        return fn

    p.tile("lobe_a", (112, 212, 36, 28), lobe(*art["lobes"][0]))
    p.tile("lobe_b", (148, 212, 36, 28), lobe(*art["lobes"][1]))

    def quilt(u, t):
        x, y = (u - 0.5) * 0.7, (0.5 - t) * 0.3
        a, b = (x + y) / 0.1, (x - y) / 0.1
        line = np.minimum(np.abs(a % 1 - 0.5), np.abs(b % 1 - 0.5))
        c = mix(art["quilt"], "fff3d8", 0.25 * soft(line, 0.0, 0.4))
        c = shaded(c, 0.7 * soft(line, 0.07, 0.0))
        rim = np.minimum(0.35 - np.abs(x), 0.15 - np.abs(y))
        return mix(c, "fff0cc", edge(rim - 0.022, 0.005))

    p.tile("quilt", (184, 212, 60, 28), quilt)
    p.tile("knot", (112, 240, 12, 16), art["cord"][1])
    return p


def flower(g, center, size, basis, short):
    """A cloth daisy with a face that looks along the basis' own +Z."""
    center, basis = np.asarray(center, float), np.asarray(basis, float)
    count = 6 if short else 8
    for k in range(count):
        a = tau * k / count
        spoke = turn(z=np.degrees(a))
        at = center + basis @ (spoke @ [0, size * 0.62, 0])
        g.ball(
            at,
            (size * 0.30, size * 0.42, size * 0.10),
            4 if short else 6,
            2 if short else 4,
            "petal",
            basis=basis @ spoke @ turn(x=8),
        )
    g.ball(
        center + basis @ [0, 0, size * 0.10],
        (size * 0.33, size * 0.33, size * 0.17),
        6 if short else 8,
        3 if short else 4,
        "heart",
        basis=basis @ turn(x=90),
    )


def along(rows):
    """0 to 1 from the first row to the last, measured in the middle of a cell."""
    middle = rows[:, rows.shape[1] // 2]
    far = np.r_[0, np.cumsum(np.linalg.norm(np.diff(middle, axis=0), axis=1))]
    return far / far[-1]


def paraglider(folder, name, art, short):
    paint = wing_paint(art)
    g = Gear(paint)
    g.bone = "wing_root"
    wing = Wing(9 if short else 16, 2 if short else 6, 4 if short else 10)
    n = len(wing.top) - 1
    cut = [0, 3, 5, n] if short else [0, 4, 9, n]
    hem = np.array([wing.top[-1], (1.018, 0.045), (1.018, -0.005), wing.low[-1]])
    for k, arc, puff, u in wing.cells():
        g.group += 1
        group = g.group
        over, under, back = (
            np.stack([wing.at(a, curve, puff[i]) for i, a in enumerate(arc)], 1)
            for curve in (wing.top, wing.low, hem)
        )
        names, below = ((), ()) if k == 4 else art["right"][k - 5] if k > 4 else art["left"][3 - k]
        for sheet, parts, flip in ((over, names, False), (under, below, True)):
            if k == 4:
                at = along(sheet)
                g.sheet(sheet, "belly" if flip else "panel", u, 1 - at if flip else at, pull, flip, group)
                continue
            for j, tile in enumerate(parts):
                rows = sheet[cut[j] : cut[j + 1] + 1]
                g.sheet(rows, tile, u, along(rows), pull, flip, group)
        g.sheet(back, names[-1] if k != 4 else "panel", u, np.linspace(0.985, 1.0, 4), pull, False, group)
        # The scalloped hem hangs from the belly's last row.
        lobes = 4 if k == 4 else 2
        for m in range(lobes):
            v = np.linspace(0, 1, 5 if short else 8)
            drop = 0.09 + 0.25 * np.sqrt(np.clip(1 - (2 * v - 1) ** 2, 0, 1))
            w = np.interp((m + v) / lobes, u, np.arange(len(u)))
            line = np.stack([np.interp(w, np.arange(len(u)), back[2, :, c]) for c in range(3)], 1)
            size = np.clip((SEAMS[-1] - np.abs(np.interp(w, np.arange(len(u)), arc))) / 0.8, 0, 1) ** 0.5
            a = np.interp(w, np.arange(len(u)), arc) / REACH
            down = np.stack([-np.sin(a), -np.cos(a), np.full_like(a, 0.10)], 1)
            rows = [line + down * (drop * f * size)[:, None] for f in ((0, 1) if short else (0, 0.5, 1))]
            depth = (
                [np.zeros_like(v), drop / 0.34]
                if short
                else [np.zeros_like(v), drop * 0.5 / 0.34, drop / 0.34]
            )
            tile = "lobe_a" if (m + k * 2) % 2 == 0 else "lobe_b"
            g.sheet(rows, tile, v, np.array(depth), pull, True)
    rig(g, wing, short)
    swing(g, short)
    g.write(
        folder / f"{name}.glb",
        wing_nodes(),
        ["wing_root", "brake_L", "brake_R"],
        art["image"],
        0.88,
        sided=True,
    )
    return paint


def underside(wing, arc, u):
    """A place on a seam's underside, u from nose to hem."""
    low = wing.at(arc, wing.low, 0.0)
    return np.array([np.interp(u, wing.low[:, 0], low[:, c]) for c in range(3)])


def hand_to_hem(p):
    """The brake cord: its top follows the hem, its fork stays with her hand."""
    return pull(p) if p[1] > 5.0 else "wing_root"


def rig(g, wing, short):
    thick, thin, sides = (0.026, 0.019, 3) if short else (0.024, 0.0165, 5)
    for side in (-1, 1):
        flip = np.array([side, 1, 1])
        ring = (FIST + [0.02, 0.44, 0.02]) * flip
        for seams in ((SEAMS[0], SEAMS[1]), (SEAMS[2], SEAMS[3])):
            ends = [underside(wing, side * s, u) for s in seams for u in (0.16, 0.70)]
            bead = lerp(ring, np.mean(ends, 0), 0.60)
            g.tube([ring, bead], thick, sides, "cord", caps=False)
            for e in ends:
                g.tube([bead, e + [0, 0.03, 0]], thin, sides, "cord", pull, caps=False)
            g.ball(bead, (0.062, 0.075, 0.062), 5 if short else 8, 3 if short else 5, "bead")
        # The coral brake cord runs from her hand to the hem.
        start = (FIST + [0.06, 0.02, 0.05]) * flip
        ends = [underside(wing, side * s, 0.97) for s in (SEAMS[1] + 0.15, SEAMS[2] + 0.15)]
        fork = lerp(start, np.mean(ends, 0), 0.72)
        g.tube([start, fork], thin, sides, "pull", caps=False)
        for e in ends:
            g.tube([fork, e], thin, sides, "pull", hand_to_hem, caps=False)


def swing(g, short):
    """A wooden swing seat on ropes, with a quilted band behind her back."""
    sides = 3 if short else 6
    board = 1.128
    half, front, rear = 0.335, -0.285, 0.115
    rows = []
    for s, w in [(-1.03, 0.0), (-1.03, 0.75), (-1, 1), (1, 1), (1.03, 0.75), (1.03, 0.0)]:
        cx = s * half
        loop = [
            (cx, board + dy * w, (front + rear) / 2 + dz * w)
            for dy, dz in [
                (0.024, -0.175),
                (0.024, 0.175),
                (0.010, 0.2),
                (-0.034, 0.185),
                (-0.034, -0.185),
                (0.010, -0.2),
                (0.024, -0.175),
            ]
        ]
        rows.append(loop)
    grid = np.array(rows).transpose(1, 0, 2)
    g.sheet(grid[:2], "wood", np.linspace(0, 1, 6), (0.02, 0.98), flip=True)
    g.sheet(grid[1:], "wood", np.linspace(0, 1, 6), np.array([0.9, 0.97, 0.99, 0.1, 0.05, 0.02]), flip=True)
    for side in (-1, 1):
        flip = np.array([side, 1, 1])
        ring = (FIST + [0.02, 0.44, 0.02]) * flip
        for z in (front + 0.055, rear - 0.055):
            hole = np.array([side * (half - 0.03), board, z])
            grip = FIST * flip + [0, -0.03, 0]
            g.tube(
                [hole - [0, 0.05, 0], hole + [0, 0.05, 0], grip],
                0.0165 if not short else 0.02,
                sides,
                "cord",
                caps=False,
            )
            g.ball(hole - [0, 0.045, 0], (0.034, 0.032, 0.034), sides, 2 if short else 4, "knot")
        g.tube([FIST * flip - [0, 0.03, 0], ring], 0.024, sides, "cord", caps=False)
        g.ball(ring, (0.05, 0.058, 0.05), 5 if short else 8, 3 if short else 5, "bead")
        # A little wooden grip in each hand.
        g.tube(
            [(FIST + [-0.075, 0, 0]) * flip, (FIST + [0.085, 0, 0]) * flip], 0.027, 4 if short else 8, "bead"
        )
    half = [(0.322, 1.60, -0.02), (0.297, 1.575, 0.060), (0.19, 1.555, 0.148), (0, 1.55, 0.182)]
    band = smooth([(-x, y, z) for x, y, z in half] + half[2::-1], 7 if short else 13)
    tall = 0.115 - 0.045 * (np.abs(band[:, 0]) / 0.322) ** 3
    bulge = np.stack([band[:, 0] * 0.35, np.zeros(len(band)), np.full(len(band), 0.3)], 1)
    rows = [
        band + np.outer(tall * f, [0, 1, 0]) + bulge * (0.05 * (1 - f * f))
        for f in ((1, 0, -1) if short else (1, 0.5, 0, -0.5, -1))
    ]
    g.sheet(rows, "quilt")
    flower(g, (0, 1.55, 0.212), 0.085, np.eye(3), short)


def clouds(c, x, y, inside, places):
    for cx, cy, s in places:
        for dx, dy, r in ((0, 0, 1), (1.05, -0.12, 0.72), (-1.0, -0.14, 0.66)):
            puff = ell(x, y, cx + dx * s, cy + dy * s, s * r * 1.15, s * r * 0.8)
            c = mix(c, "fff3d0", edge(puff, 0.02) * inside * 0.85)
    return c


def bloom(c, x, y, cx, cy, r, petals=13):
    """One big daisy, petal by petal."""
    for layer in (0, 1):
        for k in range(petals):
            a = tau * (k + 0.5 * layer) / petals + 0.1
            q = ell(x, y, cx + 0.60 * r * cos(a), cy + 0.60 * r * sin(a), 0.42 * r, 0.155 * r, np.degrees(a))
            c = mix(c, "c99a63", edge(q - 0.018 * r, 0.03 * r) * 0.5)
            out = ((x - cx) * cos(a) + (y - cy) * sin(a)) / r
            side = np.abs(-(x - cx) * sin(a) + (y - cy) * cos(a)) / r
            tone = mix("f3d3a2", "fffaec" if layer else "fbeccd", soft(out, 0.28, 0.72))
            c = mix(c, mix("eccb98", tone, soft(side, 0.0, 0.035)), edge(q, 0.006))
    far = np.hypot(x - cx, y - cy)
    c = mix(c, "b9692a", edge(far - 0.315 * r, 0.02))
    c = mix(c, mix("ffd55e", "f0982f", soft(y - cy, 0.16 * r, -0.3 * r)), edge(far - 0.295 * r))
    for k in range(60):
        q, a = 0.27 * r * np.sqrt((k + 0.5) / 60), k * 2.39996
        seed = np.hypot(x - cx - q * cos(a), y - cy - q * sin(a))
        c = mix(c, "ffe9a0" if k % 3 else "d9802a", edge(seed - 0.014 * r, 0.008) * 0.85)
    return c


def ladybug(c, x, y, cx, cy, r, a):
    u = (x - cx) * cos(a) + (y - cy) * sin(a)
    v = -(x - cx) * sin(a) + (y - cy) * cos(a)
    c = mix(c, "a06a3c", edge(np.hypot(u + 0.1 * r, v) - 1.12 * r, 0.03) * 0.4)
    c = mix(c, "4a2b22", edge(np.hypot(u - 0.75 * r, v) - 0.55 * r))
    c = mix(c, mix("f2694a", "d8452f", soft(np.hypot(u, v) / r, 0.3, 1.0)), edge(np.hypot(u, v) - r))
    c = mix(c, "4a2b22", edge(np.abs(v) - 0.06 * r) * edge(np.hypot(u, v) - r))
    for du, dv in ((0.35, 0.45), (-0.3, 0.5), (0.35, -0.45), (-0.3, -0.5)):
        c = mix(c, "4a2b22", edge(np.hypot(u - du * r, v - dv * r) - 0.17 * r))
    return c


def rabbit_art():
    def picture(c, x, y, inside):
        c = clouds(c, x, y, inside, [(-0.55, 0.52, 0.15), (0.72, 0.56, 0.085), (-0.12, 0.84, 0.08)])
        hill = y + 0.58 - 0.09 * np.cos(2.0 * x)
        c = mix(c, mix("a9c069", "6f9a4c", soft(hill, 0.0, -0.4)), edge(hill, 0.008) * inside)
        c = rabbit(c, x, y + 0.20)
        for cx, cy, r in [
            (-0.55, -0.73, 0.115),
            (-0.24, -0.83, 0.09),
            (0.10, -0.79, 0.075),
            (0.38, -0.78, 0.12),
            (0.65, -0.66, 0.085),
        ]:
            c = leaf(c, x, y, cx - 0.02, cy - 0.02, r * 1.6, 205, "547f3d")
            c = leaf(c, x, y, cx + 0.02, cy - 0.02, r * 1.6, -25, "547f3d")
            c = daisy(c, x, y, cx, cy, r)
        return c

    def chase(c, x, y, inside):
        """Two rabbits round and round, so that one always stands upright."""
        for s in (1, -1):
            c = leaf(c, x * s, y * s, 0.72, 0.03, 0.19, 150, "547f3d")
            c = leaf(c, x * s, y * s, 0.72, -0.03, 0.19, 210, "547f3d")
            c = daisy(c, x * s, y * s, 0.80, 0.0, 0.105)
            c = rabbit(c, x * s * 1.72 + 0.04, y * s * 1.72 + 1.03)
        return daisy(c, x, y, 0, 0, 0.165)

    return {
        "image": "paraglider_swamp_rabbit_albedo.png",
        "panel": badge(2.5, 2.8, ("ffe08c", "ffc04a"), CREAM, "e8623f", picture),
        "belly": badge(2.5, 2.8, ("ffe796", "ffd772"), "ffd59a", "f0694a", chase, 0.0),
        "cloth": {
            "gold": dots(GOLD, "fff0c4", 0.23, 0.06),
            "coral": plain(CORAL),
            "cream": meadow(CREAM),
            "rust": gingham("f7d9ae", "d8683f"),
            "sage": sprigs("a5be78", "5f8447", "d7e6a8"),
            "honey": stripes("ffd98a", "ffbc4c"),
            "teal": dots(TEAL, "ffe9bd", 0.23, 0.055),
            "carrot": carrots("ffe9bd"),
            "peach": stripes("ffcfa6", "ff9f76", 0.26),
            "clay": dots("cf5f35", "ffd9a0", 0.17, 0.034),
            "mouth_gold": intake("ffbf4f"),
            "mouth_coral": intake("f7805c"),
            "mouth_sage": intake("9cba70"),
            "mouth_rust": intake("dd7345"),
        },
        # From the middle out: three patches over the back, three below.
        "right": [
            (("coral", "cream", "coral"), ("mouth_coral", "peach", "coral")),
            (("gold", "honey", "gold"), ("mouth_gold", "honey", "gold")),
            (("sage", "carrot", "teal"), ("mouth_sage", "sage", "teal")),
            (("rust", "clay", "coral"), ("mouth_rust", "rust", "clay")),
        ],
        "left": [
            (("gold", "honey", "gold"), ("mouth_gold", "honey", "gold")),
            (("coral", "cream", "coral"), ("mouth_coral", "peach", "coral")),
            (("teal", "carrot", "sage"), ("mouth_sage", "teal", "sage")),
            (("clay", "rust", "coral"), ("mouth_rust", "rust", "clay")),
        ],
        "cord": ("ad6036", "dda066"),
        "pull": ("e5583c", "f58a66"),
        "lobes": (("ff9470", "fff0cc"), ("ffc04d", "fff0cc")),
        "quilt": "ef7a55",
    }


def daisy_art():
    def picture(c, x, y, inside):
        for k in range(9):
            a = 40 * k + 12
            q = radians(a)
            c = leaf(c, x, y, 0.42 * cos(q), 0.42 * sin(q), 0.52, a, "7fae58" if k % 2 else "5f9150")
        c = bloom(c, x, y, 0, 0, 0.72)
        for k, r in enumerate((0.115, 0.085, 0.10, 0.08, 0.11, 0.085, 0.095)):
            q = tau * k / 7 + 0.45
            c = daisy(c, x, y, 0.83 * cos(q), 0.83 * sin(q), r, spin=k)
        return ladybug(c, x, y, 0.40, 0.24, 0.062, 2.5)

    return {
        "image": "paraglider_albedo.png",
        "panel": badge(2.5, 2.8, ("5fb3a8", "3f978f"), "fff0cf", "ffc04a", picture),
        "belly": badge(2.5, 2.8, ("7cc7b8", "55aba0"), "ffe3a6", "ffc862", picture, 0.0),
        "cloth": {
            "butter": dots("ffd873", "fff6dc", 0.23, 0.06),
            "sky": plain("5fb0ac"),
            "cream": meadow("fff0cf"),
            "check": gingham("fdf0cd", "8dc0a0"),
            "sage": sprigs("a9c67c", "5d8c4a", "e0edb4"),
            "honey": stripes("ffe6a3", "ffcb62"),
            "teal": dots("2f8c86", "ffe9bd", 0.23, 0.055),
            "field": meadow("8fbf87", green="4f8246"),
            "blush": stripes("ffdcc0", "ffb596", 0.26),
            "moss": dots("6f9f58", "e9f0bd", 0.17, 0.034),
            "mouth_butter": intake("ffcf66"),
            "mouth_sky": intake("6cbab3"),
            "mouth_sage": intake("a3c176"),
            "mouth_blush": intake("ffb596"),
        },
        "right": [
            (("sky", "cream", "sky"), ("mouth_sky", "check", "sky")),
            (("butter", "honey", "butter"), ("mouth_butter", "honey", "butter")),
            (("sage", "field", "moss"), ("mouth_sage", "sage", "moss")),
            (("blush", "cream", "teal"), ("mouth_blush", "blush", "teal")),
        ],
        "left": [
            (("butter", "honey", "butter"), ("mouth_butter", "honey", "butter")),
            (("sky", "cream", "sky"), ("mouth_sky", "check", "sky")),
            (("moss", "field", "sage"), ("mouth_sage", "moss", "sage")),
            (("blush", "cream", "teal"), ("mouth_blush", "blush", "teal")),
        ],
        "cord": ("a0683c", "d9aa70"),
        "pull": ("2f8c86", "62b3a8"),
        "lobes": (("62bcb0", "fff3d4"), ("ffce5e", "fff3d4")),
        "quilt": "58ada3",
    }


def wings(folder):
    for name, art in (("paraglider_swamp_rabbit", rabbit_art()), ("paraglider", daisy_art())):
        save(paraglider(folder, name, art, False), folder, name, orm=False)  # all of it is cloth
        paraglider(folder, name + "_lod1", art, True)


# ---------------------------------------------------------------- the roller skates
# Drawn around her shoe as it sits in the skate: middle at x 0.1605, sole at
# y 0.07, toe at z -0.21, heel at 0.124, trouser cuff from y 0.21 up.

SHOE = 0.1605
# height, toe, heel, half width, squareness
BOOT = [
    (0.064, -0.222, 0.128, 0.081, 2.3),
    (0.080, -0.238, 0.142, 0.090, 2.3),
    (0.105, -0.243, 0.146, 0.0935, 2.35),
    (0.135, -0.240, 0.145, 0.0935, 2.35),
    (0.162, -0.229, 0.142, 0.0930, 2.3),
    (0.185, -0.208, 0.140, 0.0946, 2.3),
    (0.205, -0.178, 0.138, 0.0955, 2.3),
    (0.226, -0.143, 0.138, 0.0966, 2.3),
    (0.250, -0.110, 0.139, 0.0972, 2.3),
    (0.275, -0.088, 0.139, 0.0965, 2.3),
    (0.302, -0.078, 0.139, 0.0930, 2.3),
    (0.330, -0.076, 0.142, 0.0920, 2.3),
]
LACES = [(0.196, 0.030), (0.222, 0.034), (0.249, 0.036), (0.277, 0.036), (0.305, 0.036)]


def boot_rows(count):
    return smooth(BOOT, count)


def boot_at(rows, u, t):
    """Places on the leather: u 0 at the toe line to 1 at the heel line."""
    k = np.linspace(0, 1, len(rows))
    y, toe, heel, half, n = (np.interp(t, k, rows[:, c]) for c in range(5))
    a = pi * np.asarray(u)
    x = half * np.abs(np.sin(a)) ** (2 / n)
    z = (toe + heel) / 2 - (heel - toe) / 2 * np.sign(np.cos(a)) * np.abs(np.cos(a)) ** (2 / n)
    return x, y, z


def boot_paint():
    p = Paint(512)
    rows = boot_rows(60)

    def leather(u, t):
        x, y, z = boot_at(rows, u, t)
        c = mix("ffeecb", "f2cf9c", 0.55 * soft(y, 0.115, 0.066) + 0.18 * soft(np.sin(40 * z + 25 * y), 0, 1))
        # Three old-school stripes hang from the daisy patch down to the sole.
        # Straight ones: her shins lean, so they come out nicely bent.
        middle = 0.034 - 0.16 * np.clip(0.13 - y, 0, 1)
        for k, tone in enumerate(("ef6a48", "ffb93f", "3f9b93")):
            line = np.abs(z - middle + 0.0185 * (1 - k)) - 0.0070
            c = mix(c, tone, edge(line, 0.0018) * (y < 0.25))
        # Toe cap and heel in coral.
        cap = np.maximum(z + 0.166 - 0.012 * (x / 0.09) ** 2, y - 0.30)
        back = melt(-0.03, 0.098 - z, y - 0.205)
        for d, tone in (
            (cap, mix("f47a58", "dd5439", soft(y, 0.19, 0.08))),
            (back, mix("f47a58", "dd5439", soft(y, 0.2, 0.08))),
        ):
            c = mix(c, "b9683c", edge(d - 0.004, 0.004) * 0.5)
            c = mix(c, tone, edge(d, 0.0015))
            run = np.where(d is cap, x + y, y * 1.2 + x)
            dash = edge(np.abs((run / 0.017) % 1 - 0.5) * 0.017 - 0.0052, 0.0015)
            c = mix(c, "fff0cc", edge(np.abs(d + 0.0085) - 0.0017, 0.0012) * dash)
        # The lacing: tongue in the middle, a stay with brass eyelets beside it.
        high = soft(y, 0.182, 0.186) * (z < 0)
        c = mix(c, "e9bd86", edge(x - 0.0475, 0.0015) * high)
        c = mix(c, "ffe6b8", edge(x - 0.0455, 0.0015) * high)
        c = mix(c, mix("f8a07c", "ef7a55", soft(np.sin(y * 420), -0.3, 0.3)), edge(x - 0.0235, 0.0015) * high)
        for h, w in LACES:
            hole = np.hypot(x - w, y - h)
            c = mix(c, "c98a35", edge(hole - 0.0072, 0.0015) * high)
            c = mix(c, "ffd979", edge(np.hypot(x - w + 0.001, y - h - 0.0015) - 0.0052, 0.0015) * high)
            c = mix(c, "7a4527", edge(hole - 0.0028, 0.0012) * high)
        # A daisy patch at the ankle.
        patch = np.hypot(z - 0.050, y - 0.261)
        c = mix(c, "c98f55", edge(patch - 0.0385, 0.003) * 0.6)
        c = mix(c, "fff0cc", edge(patch - 0.0365, 0.0015))
        c = mix(c, mix("4aa79d", "2f8583", soft(y, 0.285, 0.24)), edge(patch - 0.0325, 0.0015))
        c = daisy(c, z, y, 0.050, 0.261, 0.0275, petals=8)
        c = mix(c, mix("f58a66", "e4603f", soft(y, 0.331, 0.316)), edge(0.313 - y, 0.0015))
        return mix(
            c,
            "fff0cc",
            edge(np.abs(y - 0.3065) - 0.0015, 0.0012)
            * edge(np.abs((z / 0.017) % 1 - 0.5) * 0.017 - 0.0052, 0.0015),
        )

    p.tile("boot", (0, 0, 144, 160), leather)
    p.tile("collar", (144, 0, 56, 40), lambda u, t: mix("f79470", "e9704c", soft(np.sin(u * 60), -0.6, 0.8)))
    p.tile("fleece", (200, 0, 56, 40), lambda u, t: mix("ffe9c4", "f0b98a", soft(t, 0.05, 1.0)))
    p.tile(
        "sole",
        (144, 40, 112, 40),
        lambda u, t: mix(
            mix("8a4c2f", "6b3824", soft(t, 0.55, 1)), "f3c37e", edge(np.abs(t - 0.22) - 0.13, 0.03)
        ),
    )
    p.tile(
        "lace",
        (144, 80, 28, 40),
        lambda u, t: mix("fff4d8", "efcb95", soft(np.abs((t * 9 + u) % 1 - 0.5), 0.36, 0.5)),
    )
    p.tile(
        "brass",
        (172, 80, 28, 40),
        lambda u, t: mix("ffd57c", "c98c3c", soft(u + 0.3 * np.sin(6 * t), 0.2, 1.1)),
    )
    p.tile("stop", (200, 80, 28, 40), lambda u, t: mix("fa8a62", "d9502f", soft(t, 0.3, 0.9)))
    p.tile("tongue", (228, 80, 28, 40), lambda u, t: mix("ffe9c4", "f2cd98", soft(t, 0.2, 0.9)))

    def wheel(u, t):
        # From the hub out to the tread.
        c = mix("fff0cc", "f3c98e", soft(t, 0.18, 0.42))
        c = mix(c, "d1953e", edge(t - 0.17, 0.02))
        c = mix(c, "ffe08a", edge(t - 0.12, 0.02))
        return mix(c, mix("f47a58", "dc5236", soft(t, 0.62, 1.0)), edge(0.43 - t, 0.02))

    p.tile("wheel", (144, 120, 56, 40), wheel)
    return p


def skate_nodes():
    flat = [-0.5, -0.5, -0.5, 0.5]
    foot = [-0.8081, 0.0, 0.0, 0.5891]
    size = (foot[0] ** 2 + foot[3] ** 2) ** 0.5
    foot = [v / size for v in foot]
    return [
        ("front_reference", None, (0, 0, -0.235), None, {"meaning": "Blender +Y / Godot -Z visual extent"}),
        ("skates_rig", None, (0, 0, 0), None, None),
        ("root", "skates_rig", (0, 0, 0), None, None),
        ("crank", "root", (0, 0, 0), flat, None),
        ("foot.L", "root", (0.145, 0.12, 0), foot, None),
        ("foot.R", "root", (-0.145, 0.12, 0), foot, None),
        ("handlebar", "root", (0, 0, 0), None, None),
        ("wheel_front", "root", (0, 0, 0), flat, None),
        ("wheel_rear", "root", (0, 0, 0), flat, None),
        # The soft ankle: player.gd lets these follow her shins.
        ("cuff.L", "root", (0.1605, 0.177, 0.037), None, None),
        ("cuff.R", "root", (-0.1605, 0.177, 0.037), None, None),
        ("skates", "skates_rig", (0, 0, 0), None, "mesh"),
    ]


def skate(g, rows, side):
    k = np.linspace(0, 1, len(rows))
    half = np.linspace(0, 1, 12)
    turnto = np.r_[half, half[-2::-1]]
    name = "L" if side > 0 else "R"
    foot = "foot." + name

    def ankle(p):
        # The instep stays with the shoe, the shaft goes with the shin. The
        # outer front holds on longest: in a long push her shin leans far inward
        # and would bare the shoe there.
        out = (side * p[0] - SHOE) / 0.09
        low = 0.158 + max(0.0, -0.03 - p[2]) + 0.08 * soft(out, 0.0, 0.6) * soft(-p[2], -0.01, 0.03)
        w = float(soft(p[1], low, low + 0.07))
        return foot if w < 0.002 else {foot: 1 - w, "cuff." + name: w}

    def place(q):
        q = np.array(q, float)
        q[..., 0] = side * (SHOE + q[..., 0])
        return q

    def leather(u, t, out=0.0):
        """A point on the boot, pushed out by some millimetres."""
        x, y, z = (float(v) for v in boot_at(rows, abs(u), t))
        x2, y2, z2 = (float(v) for v in boot_at(rows, abs(u) + 0.01, t))
        x3, y3, z3 = (float(v) for v in boot_at(rows, abs(u), min(t + 0.01, 1)))
        n = norm(np.cross([x3 - x, y3 - y, z3 - z], [x2 - x, y2 - y, z2 - z]))
        s = -1 if u < 0 else 1
        return np.array([s * (x + n[0] * out), y + n[1] * out, z + n[2] * out])

    # Leather, from the sole to the collar.
    grid = []
    for t in k[::-1]:
        x, y, z = boot_at(rows, turnto, np.full(len(turnto), t))
        sign = np.r_[np.ones(len(half)), -np.ones(len(half) - 1)]
        grid.append(np.stack([x * sign, y, z], 1))
    shell = g.group + 1
    g.group = shell
    g.sheet(place(grid), "boot", turnto, k[::-1], ankle, flip=side > 0, group=shell)
    # A round padded collar that turns into the fleece inside.
    top = np.array(grid[0])
    mid = top.mean(0) * [0, 1, 1]
    roll = [(1.0, 0.0), (1.05, 0.010), (1.04, 0.021), (0.97, 0.026), (0.88, 0.021), (0.83, 0.008)]
    g.sheet(
        place([mid + (top - mid) * [f, 1, f] + [0, h, 0] for f, h in roll][::-1]),
        "collar",
        turnto,
        None,
        ankle,
        flip=side > 0,
    )
    inside = [(0.84, 0.010), (0.78, -0.012), (0.5, -0.026), (0.0, -0.030)]
    g.sheet(
        place([mid + (top - mid) * [f, 1, f] + [0, h, 0] for f, h in inside][::-1]),
        "fleece",
        turnto,
        [1, 0.6, 0.2, 0],
        ankle,
        flip=side > 0,
    )
    # Sole and heel.
    x, y, z = boot_at(rows, turnto, np.zeros(len(turnto)))
    base = np.stack([x * sign, y, z], 1)
    c = base.mean(0) * [0, 1, 1]
    rings = [(0.98, 0.004), (1.065, 0.002), (1.075, -0.008), (1.03, -0.016), (0.0, -0.016)]
    g.sheet(
        place([c + (base - c) * [f, 1, f] + [0, h, 0] for f, h in rings]),
        "sole",
        turnto,
        [0, 0.12, 0.4, 0.75, 1],
        foot,
        flip=side > 0,
    )
    # Brass plate, two axles, four wheels, a rubber stop.
    g.tube(place([(0, 0.044, -0.175), (0, 0.044, 0.095)]), 0.030, 6, "brass", foot, squash=0.3, up=(0, 1, 0))
    for z in (-0.142, 0.066):
        g.tube(place([(-0.066, 0.037, z), (0.066, 0.037, z)]), 0.0115, 6, "brass", foot, caps=False)
        for s in (-1, 1):
            spin = turn(z=-90 * s * side)
            rim = [
                (0.0, 0.023),
                (0.018, 0.0185),
                (0.029, 0.0195),
                (0.037, 0.011),
                (0.037, -0.011),
                (0.029, -0.018),
                (0.0, -0.018),
            ]
            g.lathe(
                rim,
                16,
                "wheel",
                foot,
                place([s * 0.066, 0.037, z]),
                spin,
                [0, 0.40, 0.62, 0.8, 1, 0.8, 0.5],
            )
    g.tube(place([(0, 0.052, -0.200), (0, 0.040, -0.226)]), [0.017, 0.025], 8, "stop", foot)
    # Tongue, laces and a bow.
    lean = turn(x=6)
    g.ball(place([0, 0.334, -0.090]), (0.045, 0.041, 0.0130), 12, 6, "tongue", "cuff." + name, lean)
    at = [float(np.interp(h, rows[:, 0], k)) for h, _ in LACES]

    def eyelet(i, s):
        # The angle whose place on the leather is the eyelet's.
        u = np.linspace(0, 0.5, 200)
        x = boot_at(rows, u, np.full(200, at[i]))[0]
        return s * float(np.interp(LACES[i][1], x, u))

    for i in range(len(LACES)):
        for s in (-1, 1):
            if i + 1 < len(LACES):
                a, b = eyelet(i, s), eyelet(i + 1, -s)
                path = [
                    leather(lerp(a, b, v), float(lerp(at[i], at[i + 1], v)), 0.0045 + 0.004 * sin(pi * v))
                    for v in np.linspace(0, 1, 6)
                ]
                g.tube(place(path), 0.0052, 4, "lace", ankle, caps=False)
    path = [leather(eyelet(0, s), at[0], 0.0045) for s in np.linspace(-1, 1, 5)]
    g.tube(place(path), 0.0052, 4, "lace", ankle, caps=False)
    knot = leather(0.0, at[-1] + 0.03, 0.013)
    g.ball(place(knot), (0.011, 0.0095, 0.009), 6, 4, "lace", "cuff." + name)
    for s in (-1, 1):
        loop = smooth(
            [
                (0, 0, 0),
                (0.022 * s, 0.017, -0.010),
                (0.047 * s, 0.013, -0.012),
                (0.050 * s, -0.006, -0.010),
                (0.026 * s, -0.007, -0.006),
                (0, 0, 0),
            ],
            11,
        )
        g.tube(place(knot + loop), 0.0052, 4, "lace", "cuff." + name, caps=False)
        tail = smooth([(0, 0, 0), (0.014 * s, -0.017, -0.010), (0.026 * s, -0.040, -0.016)], 5)
        g.tube(place(knot + tail), 0.0052, 4, "lace", "cuff." + name)


def skates(folder):
    paint = boot_paint()
    g = Gear(paint)
    rows = boot_rows(17)
    for side in (-1, 1):
        skate(g, rows, side)
    shine(
        paint,
        {
            "boot": (150, 0),
            "sole": (160, 0),
            "stop": (150, 0),
            "wheel": (95, 0),
            "brass": (80, 90),
            **dict.fromkeys(("collar", "fleece", "lace", "tongue"), (228, 0)),
        },
    )
    save(paint, folder, "skates")
    joints = [
        "root",
        "crank",
        "foot.L",
        "foot.R",
        "handlebar",
        "wheel_front",
        "wheel_rear",
        "cuff.L",
        "cuff.R",
    ]
    g.write(folder / "skates.glb", skate_nodes(), joints, "skates_albedo.png", orm="skates_orm.png")


# ---------------------------------------------------------------- the jetpack
# Two painted tin tanks on a canvas pack. The flames of jet_flame.gd start at
# x 0.19, y 0.01, z 0.09. Her back is at z -0.10, her hair begins at y 0.42.

TANK = np.array([0.19, 0.0, 0.09])
TIN = [
    (0.046, 0.082),
    (0.074, 0.096),
    (0.094, 0.122),
    (0.104, 0.158),
    (0.107, 0.210),
    (0.107, 0.280),
    (0.106, 0.345),
    (0.100, 0.395),
    (0.086, 0.435),
    (0.062, 0.462),
    (0.040, 0.474),
]


def bunny(c, x, y, r):
    """The rabbit of her backpack, face on, about 2 r tall."""
    x, y = np.abs(x) / r, y / r
    ears = ell(x, y, 0.30, 0.62, 0.155, 0.42, -13)
    face = ell(x, y, 0, -0.18, 0.62, 0.50)
    both = np.minimum(ears, face)
    c = mix(c, "b97a3c", edge(both - 0.10, 0.07) * 0.5)
    c = mix(c, mix("fffaf0", "f3dcb8", soft(y, -0.35, -0.75)), edge(both, 0.03))
    c = mix(c, "f4a795", edge(ell(x, y, 0.30, 0.60, 0.075, 0.29, -13), 0.04))
    c = mix(c, mix("fffaf0", "f3dcb8", soft(y, -0.35, -0.75)), edge(face, 0.03))
    c = mix(c, "f59c86", edge(ell(x, y, 0.40, -0.30, 0.13, 0.085), 0.06) * 0.8)
    c = mix(c, "3b1f22", edge(ell(x, y, 0.255, -0.12, 0.078, 0.105), 0.025))
    c = mix(c, "fffae6", edge(ell(x, y, 0.235, -0.075, 0.03, 0.035), 0.02))
    c = mix(c, "c9655c", edge(ell(x, y, 0, -0.25, 0.062, 0.045), 0.025))
    return mix(c, "8a4a42", edge(np.abs(ell(x, y, 0.075, -0.32, 0.085, 0.07)) - 0.014, 0.018) * (y < -0.32))


def tin_paint():
    p = Paint(512)
    rows = smooth(TIN, 60)

    def tin(u, t):
        k = np.linspace(0, 1, len(rows))
        y = np.interp(1 - t, k, rows[:, 1])
        x = pi * u * 0.107
        c = mix("f2694a", "c9432c", soft(y, 0.24, 0.09))
        c = mix(c, "ff9a72", 0.85 * edge(ell(u, y, 0.20, 0.36, 0.045, 0.085), 0.02))
        band = np.abs(y - 0.245) - 0.055
        c = mix(c, "ffd06a", edge(band - 0.010, 0.0015))
        c = mix(c, mix("fff0cc", "f3d09a", soft(y, 0.26, 0.19)), edge(band, 0.0015))
        for at, size in ((0, 0.041), (pi * 0.107 * 0.5, 0.030), (pi * 0.107, 0.041)):
            c = leaf(c, x, y, at + 0.012, 0.240, size * 1.45, -22, "6f9a4c")
            c = leaf(c, x, y, at - 0.012, 0.240, size * 1.45, 202, "6f9a4c")
            c = daisy(c, x, y, at, 0.246, size, petals=9)
        for h in (0.118, 0.418):
            c = mix(c, "a8391f", edge(np.abs(y - h) - 0.0018, 0.0015) * 0.7)
            dot = np.hypot((u * 11) % 1 - 0.5, (y - h + 0.011) / 0.030)
            c = mix(c, "ffcf72", edge(dot - 0.17, 0.05))
        return c

    p.tile("tin", (0, 0, 128, 128), tin)

    def hide(u, t):
        c = mix("a5542f", "7f3d24", soft(t, 0.1, 1.0))
        c = mix(c, "c1693c", 0.5 * soft(np.sin(17 * u + 3 * np.sin(9 * t)), 0.2, 1))
        rim = np.minimum(np.abs(t - 0.5) * 2, 1)
        return mix(
            c, "ffdca6", edge(np.abs(rim - 0.62) - 0.035, 0.03) * edge(np.abs((u * 9) % 1 - 0.5) - 0.3, 0.05)
        )

    p.tile("hide", (128, 0, 64, 64), hide)

    def canvas(u, t):
        c = mix("eabf83", "d99c5c", soft(t, 0.0, 1.0))
        c = mix(c, "f5d6a4", 0.35 * soft(np.sin(u * 90) * np.sin(t * 90), 0, 1))
        return c

    p.tile("canvas", (192, 0, 64, 64), canvas)

    def strap(u, t):
        c = mix("e9a860", "d58c48", soft(np.sin(t * 160), -1, 1) * 0.4)
        side = np.sin(pi * u)  # 0 in the middle of the strap, 1 at its edges
        c = mix(c, "a9582f", edge(0.80 - side, 0.03))
        return mix(
            c, "fff0cc", edge(np.abs(side - 0.62) - 0.05, 0.03) * edge(np.abs((t * 22) % 1 - 0.5) - 0.3, 0.06)
        )

    p.tile("strap", (128, 64, 40, 64), strap)
    p.tile(
        "belt",
        (168, 64, 48, 24),
        lambda u, t: mix(
            mix("9a4d2c", "7a3a22", soft(t, 0.4, 1)),
            "ffdca6",
            edge(np.abs(np.abs(t - 0.5) - 0.24) - 0.05, 0.03) * edge(np.abs((u * 12) % 1 - 0.5) - 0.3, 0.05),
        ),
    )

    def brass(u, t):
        c = mix("eeb04a", "a9682c", soft(u + 0.10 * np.sin(5 * t), 0.2, 1.0))
        c = mix(c, "ffe9a6", edge(ell(u, t, 0.22, 0.5, 0.055, 0.46), 0.045) * 0.9)
        return mix(c, "c98a3a", edge(ell(u, t, 0.42, 0.5, 0.05, 0.5), 0.05) * 0.5)

    p.tile("brass", (168, 88, 48, 40), brass)
    p.tile("throat", (216, 64, 40, 32), lambda u, t: mix("b8662f", "43201a", soft(t, 0.0, 0.7)))
    p.tile("fin", (216, 96, 40, 32), lambda u, t: mix("45a197", "2b7a78", soft(t, 0.1, 0.95)))

    def badge_face(u, t):
        x, y = (u - 0.5) * 0.2, (0.5 - t) * 0.2
        far, a = np.hypot(x, y), np.arctan2(y, x)
        c = np.broadcast_to(rgb("f0694a").astype(float), (*x.shape, 3))
        c = mix(c, "fff0cc", edge(np.abs(far - 0.0885) - 0.0016, 0.0014) * (np.sin(a * 26) > -0.2))
        c = mix(c, mix("5cb3a8", "35918a", soft(y, 0.06, -0.07)), edge(far - 0.0795, 0.0015))
        return bunny(c, x, y + 0.004, 0.066)

    p.tile("badge", (0, 128, 80, 80), badge_face)

    def dial(u, t):
        x, y = (u - 0.5) * 0.1, (0.5 - t) * 0.1
        far, a = np.hypot(x, y), np.degrees(np.arctan2(x, y))
        c = mix("fff4d8", "f5dcb0", soft(far, 0.01, 0.04))
        c = mix(
            c,
            "6b3f2c",
            edge(np.abs(far - 0.031) - 0.0035, 0.001)
            * edge(np.abs((a + 180) % 30 - 15) - 3.0, 1.0)
            * (np.abs(a) < 120),
        )
        c = mix(c, "f0a03c", edge(np.abs(far - 0.0375) - 0.002, 0.001) * (a > 20) * (a < 118))
        c = mix(c, "e0512f", edge(limb(x, y, (-0.004, -0.004), (0.019, 0.017), 0.0032, 0.0010), 0.001))
        return mix(c, "8a4a2c", edge(far - 0.0055, 0.001))

    p.tile("dial", (80, 128, 48, 48), dial)
    return p


def disc(g, center, r, tile, weight, thick, sides=20, reach=0.5):
    """A flat round picture that looks backward (+Z), with a rounded rim."""
    a = np.linspace(0, tau, sides + 1)
    grid, u, t = [], [], []
    for f, z in ((0.0, 1.0), (0.55, 0.98), (0.92, 0.75), (1.0, 0.0)):
        grid.append(np.stack([np.sin(a) * r * f, np.cos(a) * r * f, np.full_like(a, z * thick)], 1) + center)
        u.append(0.5 + np.sin(a) * f * reach)
        t.append(0.5 - np.cos(a) * f * reach)
    g.sheet(grid, tile, np.array(u), np.array(t), weight, flip=True)


def cushion(q, e=0.5):
    return np.sign(q) * np.abs(q) ** e


def jetpack(folder):
    paint = tin_paint()
    g = Gear(paint)
    g.bone = "mount"
    rows = smooth(TIN, 15)[::-1]
    for side in (-1, 1):
        at = TANK * [side, 1, 1]
        g.lathe(rows, 18, "tin", None, at)
        cap = [
            (0.0, 0.543),
            (0.012, 0.541),
            (0.018, 0.531),
            (0.013, 0.519),
            (0.016, 0.511),
            (0.046, 0.501),
            (0.068, 0.480),
            (0.074, 0.458),
            (0.068, 0.449),
        ]
        g.lathe(cap, 14, "brass", None, at)
        bell = [
            (0.045, 0.090),
            (0.050, 0.074),
            (0.060, 0.048),
            (0.077, 0.020),
            (0.087, 0.008),
            (0.0865, 0.001),
            (0.080, 0.001),
        ]
        g.lathe(bell, 16, "brass", None, at)
        g.lathe([(0.080, 0.001), (0.062, 0.028), (0.044, 0.050), (0.0, 0.054)], 16, "throat", None, at)
        for h in (0.150, 0.352):
            r = float(np.interp(h, rows[::-1, 1], rows[::-1, 0]))
            g.lathe(
                [
                    (r - 0.002, h + 0.018),
                    (r + 0.006, h + 0.013),
                    (r + 0.006, h - 0.013),
                    (r - 0.002, h - 0.018),
                ],
                18,
                "belt",
                None,
                at,
            )
            g.ball(at + [0, h, r + 0.005], (0.021, 0.0185, 0.008), 10, 4, "brass", None, np.eye(3), cushion)
        # Little rounded fins, as on a tin rocket.
        fin = smooth([(0.076, 0.188, 0), (0.114, 0.164, 0), (0.144, 0.120, 0), (0.158, 0.064, 0)], 11)
        g.tube(
            at + fin * [side, 1, 1],
            np.interp(
                np.linspace(0, 1, 11), [0, 0.15, 0.4, 0.7, 0.9, 1], [0.034, 0.043, 0.047, 0.037, 0.024, 0.015]
            ),
            8,
            "fin",
            None,
            True,
            0.26,
            (0, 0, 1),
        )
        # Over the shoulder, down her chest and back under the arm, a finger's width off the shirt.
        web = smooth(
            [
                (0.105, 0.285, -0.082),
                (0.152, 0.337, -0.140),
                (0.170, 0.372, -0.215),
                (0.167, 0.376, -0.318),
                (0.158, 0.250, -0.424),
                (0.152, 0.080, -0.408),
                (0.182, 0.026, -0.383),
                (0.224, 0.002, -0.342),
                (0.242, -0.012, -0.285),
                (0.242, -0.012, -0.232),
                (0.224, 0.003, -0.176),
                (0.176, 0.028, -0.130),
                (0.105, 0.055, -0.090),
            ],
            40,
        )
        over = np.stack([np.zeros(len(web)), web[:, 1] - 0.17, web[:, 2] + 0.26], 1)
        around = np.stack([web[:, 0] / 0.048, np.zeros(len(web)), (web[:, 2] + 0.26) / 0.026], 1)
        low = soft(web[:, 1], 0.20, 0.06)[:, None]
        away = norm(over) * (1 - low) + norm(around) * low
        g.tube(web * [side, 1, 1], 0.029, 8, "strap", None, True, 0.28, away * [side, 1, 1])
    # The pack between the tanks: leather toward her back, canvas behind.
    g.ball(
        (0, 0.190, -0.064), (0.118, 0.165, 0.062), 16, 10, "hide", None, turn(), lambda q: cushion(q, 0.55)
    )
    g.ball(
        (0, 0.210, 0.035), (0.098, 0.190, 0.060), 16, 10, "canvas", None, turn(), lambda q: cushion(q, 0.5)
    )
    disc(g, np.array([0, 0.285, 0.088]), 0.086, "badge", None, 0.016, 22, 0.5)
    ringed = [(0.046, 0.0), (0.050, 0.010), (0.043, 0.018), (0.036, 0.013)]
    g.lathe(ringed, 16, "brass", None, (0, 0.118, 0.088), turn(x=90))
    disc(g, np.array([0, 0.118, 0.090]), 0.040, "dial", None, 0.010, 16, 0.46)
    # A carrying handle: brass from tank to tank with a leather grip.
    bar = smooth(
        [
            (-0.125, 0.405, 0.090),
            (-0.070, 0.440, 0.100),
            (0, 0.450, 0.104),
            (0.070, 0.440, 0.100),
            (0.125, 0.405, 0.090),
        ],
        9,
    )
    g.tube(bar, 0.0125, 6, "brass", caps=False)
    g.tube(smooth(bar[2:7], 5), 0.019, 8, "belt")
    shine(
        paint,
        {
            "tin": (92, 0),
            "fin": (92, 0),
            "brass": (78, 110),
            "dial": (70, 0),
            "hide": (150, 0),
            "belt": (140, 0),
            "throat": (190, 0),
            **dict.fromkeys(("canvas", "strap", "badge"), (228, 0)),
        },
    )
    save(paint, folder, "jetpack")
    nodes = [
        ("front_reference", None, (0, 0, -0.2227), None, {"meaning": "Blender +Y / Godot -Z visual extent"}),
        ("jetpack_rig", None, (0, 0, 0), None, None),
        ("mount", "jetpack_rig", (0, 0, 0), None, None),
        ("thruster.L", "mount", (0.16, 0.1, 0), None, None),
        ("thruster.R", "mount", (-0.16, 0.1, 0), None, None),
        ("jetpack", "jetpack_rig", (0, 0, 0), None, "mesh"),
    ]
    g.write(
        folder / "jetpack.glb",
        nodes,
        ["mount", "thruster.L", "thruster.R"],
        "jetpack_albedo.png",
        orm="jetpack_orm.png",
    )


# ---------------------------------------------------------------- the touring bikes from afar
# The bike of tools/sunday_rider.gd in a sixth of its triangles, for 40 m and
# more. No picture: the colors sit in the points, and the frame, fork and
# fenders carry the kit's accent channel, so touring.gd can give them any paint.

INK, PAINT, WICKER, STRAW, HIDE, TAN, RED = (
    "29354a",
    "ffb339",
    "d78036",
    "f5b956",
    "903e28",
    "cb6834",
    "e54632",
)
ACCENT = (0.5, 1.0)


class Dyed(Gear):
    """Colors in the points instead of a picture. UV is the kit's: tint channel, shade."""

    def dye(self, color, channel=(0.01, 1.0)):
        c = rgb(color) / 255
        self.color = np.where(c <= 0.04045, c / 12.92, ((c + 0.055) / 1.055) ** 2.4)
        self.channel = np.array(channel, float)
        return self

    def sheet(self, grid, tile, u=None, t=None, weight=None, flip=False, group=None):
        start = len(self.p)
        super().sheet(grid, tile, u, t, weight, flip, group)
        self.uv[start:] = [self.channel] * (len(self.p) - start)


def wheel_far(g, center, bone):
    """Tread, cream wall and pale rim, each as wide as the near wheel shows it from the side."""
    g.bone = bone
    spin = turn(z=90)
    tread = [(0.305, 0.030), (0.337, 0.014), (0.337, -0.014), (0.305, -0.030)]
    g.dye(INK).lathe(tread, 16, None, None, center, spin)
    for color, inner, outer in (
        (CREAM, (0.276, 0.021), (0.305, 0.030)),
        ("9cb6b8", (0.254, 0.004), (0.276, 0.021)),
    ):
        g.dye(color).lathe([inner, outer], 16, None, None, center, spin)
        g.lathe([(r, -h) for r, h in (outer, inner)], 16, None, None, center, spin)
    g.dye("aec6c4")
    for k in range(8):
        a = tau * k / 8
        flange = center + [0.03 * (-1) ** k, 0, 0]
        g.tube([flange, center + [0, 0.268 * cos(a), 0.268 * sin(a)]], 0.0105, 3, None, caps=False)
    g.dye(PAINT).tube([center - [0.093, 0, 0], center + [0.093, 0, 0]], 0.042, 6, None)


def fender_far(g, center, middle, bone):
    g.bone = bone
    path = [center + 0.374 * np.array([0, cos(a), sin(a)]) for a in np.linspace(-1.12, 1.12, 10) + middle]
    away = np.array(path) - center
    g.dye(PAINT, ACCENT).tube(path, 0.046, 6, None, None, True, 0.34, away)


def bikes(folder):
    x, up = np.eye(3)[0], np.eye(3)[1]
    low, seat, head = np.array([0, 0.36, -0.02]), np.array([0, 0.854, 0.16]), np.array([0, 0.858, -0.44])
    rear, front = np.array([0, 0.34, 0.68]), np.array([0, 0.34, -0.67])
    for name in ("bike", "ebike"):
        g = Dyed()
        for hub, bone in ((front, "wheel_front"), (rear, "wheel_rear")):
            wheel_far(g, hub, bone)
        fender_far(g, rear, 0.36, "frame")
        fender_far(g, front, -0.38, "handlebar")
        g.bone = "frame"
        g.dye(PAINT, ACCENT)
        for a, b, r in (
            (seat, low, 0.039),
            (head - up * 0.108, low, 0.043),
            (seat - up * 0.127, head - up * 0.034, 0.033),
            (head - up * 0.14, head + up * 0.09, 0.045),
        ):
            g.tube([a, b], r, 6, None, caps=False)
        for s in (-1, 1):
            g.tube([rear + x * 0.066 * s, seat + x * 0.045 * s], 0.023, 4, None, caps=False)
            g.tube([rear + x * 0.066 * s, low + x * 0.046 * s], 0.024, 4, None, caps=False)
        g.dye(INK).tube([seat, seat + up * 0.05], 0.026, 5, None, caps=False)
        g.dye(HIDE).ball(seat + up * 0.065, (0.125, 0.055, 0.19), 8, 4, None)
        g.dye(TAN).ball(
            (0, 0.806, 0.66), (0.115, 0.022, 0.225), 4, 4, None, None, np.eye(3), lambda q: cushion(q, 0.35)
        )
        for s in (-1, 1):
            g.dye("ffedc8").tube([rear + x * 0.089 * s, (0.105 * s, 0.794, 0.80)], 0.013, 3, None, caps=False)
            g.tube([rear + x * 0.089 * s, (0.105 * s, 0.794, 0.49)], 0.013, 3, None, caps=False)
        g.dye(RED).ball((0, 0.728, 0.876), (0.066, 0.05, 0.036), 6, 3, None)
        g.dye(PAINT).lathe(
            [(0, 0.012), (0.09, 0.010), (0.09, -0.010), (0, -0.012)],
            9,
            None,
            None,
            low - x * 0.091,
            turn(z=90),
        )
        if name == "ebike":
            g.dye(INK).tube(
                [low + up * 0.05, (0, 0.471, -0.077), (0, 0.687, -0.289), (0, 0.72, -0.318)],
                [0.04, 0.078, 0.078, 0.045],
                5,
                None,
            )
            for k in range(2):
                at = np.array([0, 0.59 + 0.045 * k, -0.193 - 0.045 * k])
                g.dye("7fdac1").tube([at - x * 0.078, at + x * 0.078], 0.017, 3, None)
        g.bone = "handlebar"
        g.dye(PAINT, ACCENT)
        for s in (-1, 1):
            g.tube(
                [front + x * 0.066 * s, front + [0.065 * s, 0.09, 0.06], head + [0.045 * s, -0.117, 0.018]],
                0.024,
                4,
                None,
                caps=False,
            )
        g.dye("ffedc8").tube([head + up * 0.06, (0, 1.075, -0.453)], 0.027, 5, None, caps=False)
        for s in (-1, 1):
            g.dye("ffedc8").tube(
                [(0, 1.069, -0.453), (0.169 * s, 1.092, -0.514), (0.255 * s, 1.118, -0.50)],
                0.021,
                4,
                None,
                caps=False,
            )
            g.dye(HIDE).tube([(0.262 * s, 1.12, -0.515), (0.265 * s, 1.12, -0.395)], 0.031, 5, None)
        g.dye(INK).tube([(0, 0.915, -0.463), (0, 0.899, -0.707)], 0.035, 4, None)
        # Basket, posy and lamp have a bone of their own, so touring.gd can leave them out.
        g.bone = "basket"
        middle = np.array([0, 0, -0.68])
        wide = np.diag([1, 1, 0.73])
        g.dye(WICKER).lathe([(0.230, 1.012), (0.190, 0.795), (0, 0.79)], 10, None, None, middle, wide)
        g.dye(STRAW).lathe([(0.214, 1.004), (0.236, 1.022), (0.238, 0.985)], 10, None, None, middle, wide)
        g.dye("6d9949").lathe([(0, 1.05), (0.216, 1.0)], 8, None, None, middle, wide)
        for k in range(6):  # blossoms where the near posy has them
            a = 2.4 * k
            at = (0.155 * cos(a), 1.066 + 0.066 * sin(1.8 * k), -0.68 + 0.088 * sin(a))
            g.dye((CREAM, "ff7957", "ffca3f")[k % 3]).ball(at, (0.078, 0.070, 0.045), 5, 3, None)
        g.dye(HIDE).tube([(0, 0.9, -0.80), (0, 0.9, -0.878)], 0.066, 7, None, caps=False)
        g.dye("fff6d8").ball((0, 0.9, -0.882), (0.066, 0.066, 0.026), 7, 3, None)
        g.bone = "crank"
        for s in (-1, 1):
            foot = low + [0.145 * s, 0.165 * s, 0]
            g.dye(PAINT).tube([low + x * 0.105 * s, foot - x * 0.04 * s], 0.02, 4, None)
            g.dye(INK).ball(foot, (0.055, 0.02, 0.05), 4, 2, None)
        flat = [-0.5, -0.5, -0.5, 0.5]
        nodes = [
            ("crank", "frame", (-0.06, 0.36, -0.02), flat, None),
            ("wheel_front", "handlebar", (-0.03, -0.64, -0.25), flat, None),
            ("handlebar", "frame", (0, 0.98, -0.42), None, None),
            ("basket", "handlebar", (0, -0.081, -0.26), None, None),
            ("wheel_rear", "frame", (-0.03, 0.34, 0.68), flat, None),
            ("frame", name + "_rig", (0, 0, 0), None, None),
            (name, name + "_rig", (0, 0, 0), None, "mesh"),
            (name + "_rig", None, (0, 0, 0), None, None),
            (
                "front_reference",
                None,
                (0, 0, -1.0105),
                None,
                {"meaning": "Blender +Y / Godot -Z visual extent"},
            ),
        ]
        joints = ["frame", "crank", "handlebar", "wheel_front", "wheel_rear", "basket"]
        g.write(folder / f"{name}_lod1.glb", nodes, joints, None, 0.82, colored=True)


def save(paint, folder, name, orm=True):
    for suffix, pixels in (("albedo", paint.color), ("orm", paint.orm))[: 2 if orm else 1]:
        out = BytesIO()
        Image.fromarray(pixels).save(out, format="PNG", optimize=True)
        atomic(folder / f"{name}_{suffix}.png", out.getvalue())


if __name__ == "__main__":
    out = Path(sys.argv[1])
    out.mkdir(parents=True, exist_ok=True)
    makers = {"wings": wings, "skates": skates, "jetpack": jetpack, "bikes": bikes}
    for want in sys.argv[2:] or list(makers):
        makers[want](out)
