"""Build the birds and small ones of the trail: cardinal, blue jay, mockingbird,
Carolina wren, great blue heron, two sliders on a log, monarch and swallowtail.

    python3 assets-src/wildlife/birds.py OUT_FOLDER [cardinal wren heron ...]

Needs NumPy and Pillow and the December kit beside it (sunday_friends.py), no
Blender and no other input: the same call writes the same bytes. Build into a
scratch folder, look, then move the files to game/assets/v2/wildlife and import.

Everything is measured in millimetres, +Y is the beak, +Z is up; the writer turns
that into metres with the front on Godot's -Z. Two ideas carry the whole file:

* A `Skin` is one smooth swept surface given by a few key rings. The near model,
  its _lod1 and the paint all sample that same surface, so they always agree.
* Paint is a function of the place on the surface in millimetres ("everything
  within 9 mm of the beak is black"), never a stripe of geometry.

The perching birds are up to a third bigger than life. Wings exist twice: a pad
that lies on the flank (bones fold.*) and a spread one (bones wing.*, wingtip.*).
A clip shows one pair and shrinks the other to nothing inside the shoulder.
"""

import argparse
import json
import struct
from io import BytesIO
from math import atan2, cos, degrees, pi, radians, sin, tau
from pathlib import Path

import numpy as np
from PIL import Image
from sunday_friends import Paint, atomic, common, mix, norm, rgb, soft

NOTHING = 0.001  # the scale of a wing that is put away
SIDES = ((1, "L"), (-1, "R"))


# --- small helpers ---------------------------------------------------------------------------------------


def vec(*v):
    return np.array(v, float)


def ease(t):
    t = np.clip(t, 0, 1)
    return t * t * (3 - 2 * t)


def curve(knots, values, at):
    """A smooth line through the values that never swings past them."""
    knots, values, at = (np.asarray(a, float) for a in (knots, values, at))
    step = np.diff(knots)
    slope = np.diff(values) / step
    m = np.zeros_like(values)
    m[0], m[-1] = slope[0], slope[-1]
    for i in range(1, len(values) - 1):
        if slope[i - 1] * slope[i] > 0:
            a, b = 2 * step[i] + step[i - 1], step[i] + 2 * step[i - 1]
            m[i] = (a + b) / (a / slope[i - 1] + b / slope[i])
    i = np.clip(np.searchsorted(knots, at) - 1, 0, len(step) - 1)
    t = np.clip((at - knots[i]) / step[i], 0, 1)
    h = step[i]
    return (
        values[i] * (1 + 2 * t) * (1 - t) ** 2
        + m[i] * h * t * (1 - t) ** 2
        + values[i + 1] * t * t * (3 - 2 * t)
        + m[i + 1] * h * t * t * (t - 1)
    )


def turned(x=0.0, y=0.0, z=0.0):
    """Quaternion for pitch (nose up), roll (towards the right wing) and yaw (to the left), in degrees."""
    q = np.array([0, 0, 0, 1.0])
    for axis, angle in ((2, z), (0, x), (1, y)):
        h = radians(angle) / 2
        r = np.zeros(4)
        r[axis], r[3] = sin(h), cos(h)
        q = times(q, r)
    return q


def times(a, b):
    ax, ay, az, aw = a
    bx, by, bz, bw = b
    return np.array(
        [
            aw * bx + ax * bw + ay * bz - az * by,
            aw * by - ax * bz + ay * bw + az * bx,
            aw * bz + ax * by - ay * bx + az * bw,
            aw * bw - ax * bx - ay * by - az * bz,
        ]
    )


def godot(p):
    return np.asarray(p, float)[..., [0, 2, 1]] * [1, 1, -1]


# --- surfaces --------------------------------------------------------------------------------------------


class Spot:
    """Points on a skin: place p, outward direction n, u (0 front or belly .. 1 back) and v (0 start .. 1 end)."""

    def __init__(self, p, n, u, v, turn):
        self.p, self.n, self.u, self.v, self.turn = p, n, u, v, turn
        self.x, self.y, self.z = p[..., 0], p[..., 1], p[..., 2]


class Skin:
    """A tube through key rings (x, y, z, half width, half depth in front[, half depth behind]).

    `across` is the direction of the half width. A ring of radius 0 closes an end; ends are round.
    `shape(p, x, y, v)` may push the points about (x, y: sine and cosine of the way round).
    `pace` gives stretches between the rings more or less of v, and so of the texture.
    """

    calm = 0.03

    def __init__(self, keys, across=(1, 0, 0), shape=None, pace=None):
        keys = np.array([list(k) + [k[4]] * (6 - len(k)) for k in keys], float)
        self.across, self.shape = vec(*across), shape
        d = np.diff(keys, axis=0)
        way = np.sqrt((d[:, :3] ** 2).sum(1) + 0.5 * (d[:, 3:5] ** 2).sum(1)) + 1e-6
        way = way * (1.0 if pace is None else np.array(pace, float))
        self.knots = np.concatenate([[0], np.cumsum(way)]) / way.sum()
        self.keys = keys

    def _line(self, v):
        c = np.stack([curve(self.knots, self.keys[:, i], v) for i in range(3)], -1)
        r = [np.sqrt(np.maximum(curve(self.knots, self.keys[:, i] ** 2, v), 0)) for i in (3, 4, 5)]
        return c, r

    def place(self, u, v):
        """Points at `turn` u (0..2, once round) and v."""
        u, v = np.broadcast_arrays(np.asarray(u, float), np.asarray(v, float))
        c, (w, front, behind) = self._line(v)
        e = self.calm  # the rings turn with the drift of the middle line, not with every wiggle of it
        t = norm(self._line(np.clip(v + e, 0, 1))[0] - self._line(np.clip(v - e, 0, 1))[0])
        a = norm(self.across - t * (t @ self.across)[..., None])
        b = np.cross(t, a)
        x, y = np.sin(pi * u), np.cos(pi * u)
        p = c + a * (x * w)[..., None] + b * (y * np.where(y > 0, front, behind))[..., None]
        return self.shape(p, x, y, v) if self.shape else p

    def at(self, u, v):
        u, v = np.broadcast_arrays(np.asarray(u, float), np.asarray(v, float))
        e = 3e-3
        w = np.clip(v, 2.5 * e, 1 - 2.5 * e)  # a closed end has no direction of its own: look a little inside
        du = self.place(u + e, w) - self.place(u - e, w)
        dv = self.place(u, w + e) - self.place(u, w - e)
        n = np.cross(du, dv)
        n = n / np.maximum(np.linalg.norm(n, axis=-1, keepdims=True), 1e-12)
        middle = self.place(np.stack([u, u + 0.5, u + 1, u + 1.5]), w).mean(0)
        n = n * np.where(((self.place(u, w) - middle) * n).sum(-1) < 0, -1, 1)[..., None]
        turn = u % 2
        return Spot(self.place(u, v), n, np.where(turn > 1, 2 - turn, turn), v, turn)

    def rows(self, count):
        """The `count` rings that follow the outline best, both ends included."""
        fine = np.unique(np.concatenate([np.linspace(0, 1, 241), self.knots]))
        c, r = self._line(fine)
        line = np.concatenate([c, np.stack(r, -1)], -1)
        chosen = [0, len(fine) - 1]
        while len(chosen) < count:
            chosen.sort()
            guess = np.stack([np.interp(fine, fine[chosen], line[chosen, i]) for i in range(6)], -1)
            gap = np.linalg.norm(line - guess, axis=1)
            chosen.append(int(gap.argmax()))
        return fine[sorted(chosen)]


# --- one animal ------------------------------------------------------------------------------------------


class Frame:
    """Where a part stands that was drawn round its own origin: turned by q, scaled by `size`, moved to `at`."""

    def __init__(self, at, q, size=1.0):
        self.at, self.q, self.size = vec(*at), q, size
        x, y, z, w = q
        self.turn = np.array(
            [
                [1 - 2 * (y * y + z * z), 2 * (x * y - z * w), 2 * (x * z + y * w)],
                [2 * (x * y + z * w), 1 - 2 * (x * x + z * z), 2 * (y * z - x * w)],
                [2 * (x * z - y * w), 2 * (y * z + x * w), 1 - 2 * (x * x + y * y)],
            ]
        )

    def __call__(self, p):
        return np.asarray(p, float) @ self.turn.T * self.size + self.at


class Pose:
    frame = None  # the directions in turn() and move() are those of this frame

    def __init__(self):
        self.r, self.t, self.s = {}, {}, {}

    def turn(self, bone, x=0.0, y=0.0, z=0.0):
        q = turned(x, y, z)
        if self.frame:
            q = times(times(self.frame.q, q), self.frame.q * [-1, -1, -1, 1])
        self.r[bone] = times(self.r.get(bone, np.array([0, 0, 0, 1.0])), q)

    def move(self, bone, x=0.0, y=0.0, z=0.0):
        v = vec(x, y, z)
        if self.frame:
            v = self.frame.turn @ v * self.frame.size
        self.t[bone] = self.t.get(bone, 0) + v

    def size(self, bone, *s):
        self.s[bone] = self.s.get(bone, 1) * (vec(*s) if len(s) == 3 else vec(1, 1, 1) * s[0])


class Animal:
    """Collects one mesh with one material, its bones and its clips."""

    grow = 1.0  # last scale of everything, for a family of birds drawn on one body plan
    frame = None  # where the part that is being built stands

    def __init__(self, name, lod=False, size=512):
        self.name, self.lod = name, lod
        self.paint = Paint(size)
        common(self.paint)
        self.painted = np.zeros((size, size), bool)
        for origin, span in self.paint.uv.values():
            (x, y), (w, h) = np.round(origin * size).astype(int), np.round(span * size).astype(int)
            self.painted[y : y + h, x : x + w] = True
        self.points, self.normals, self.uv, self.links, self.faces = [], [], [], [], []
        self.bones = {"root": (vec(0, 0, 0), None)}
        self.rest = {}  # bone -> scale while no clip plays
        self.clips = {}
        self.extras = []  # nodes beside the rig
        self.count = 0

    def bone(self, name, at, parent="root"):
        self.bones[name] = (self.frame(vec(*at)) if self.frame else vec(*at), parent)
        return name

    def tile(self, key, rect, fn, rough=220, skin=None):
        """Paint a rectangle of the atlas (pixels, at 512). With a skin, fn gets its Spot instead of (u, v)."""
        x, y, w, h = rect
        k = self.paint.size / 512
        gut = 3
        self.paint.uv[key] = (vec(x + gut, y + gut) / 512, vec(w - 2 * gut, h - 2 * gut) / 512)
        i, j, m, n = (int(round(a * k)) for a in rect)
        v, u = np.mgrid[:n, :m]
        u = np.clip(((u + 0.5) / k - gut) / (w - 2 * gut), 0, 1)
        v = np.clip(((v + 0.5) / k - gut) / (h - 2 * gut), 0, 1)
        color = rgb(fn) if isinstance(fn, str) else fn(skin.at(u, v)) if skin else fn(u, v)
        self.paint.color[j : j + n, i : i + m] = np.clip(np.round(color), 0, 255)
        self.paint.orm[j : j + n, i : i + m, 1] = rough
        self.painted[j : j + n, i : i + m] = True

    def add(self, skin, rows, sides, tile, bone, side=1):
        """Mesh a skin. `rows` (a number, or the places themselves) and `sides` may be (near, far).
        bone: a name or fn(Spot) -> {name: weight}."""
        rows, sides = (a[self.lod] if isinstance(a, tuple) else a for a in (rows, sides))
        origin, span = self.paint.uv[tile]
        points, normals, faces, count, previous = [], [], [], 0, None
        for v in skin.rows(rows) if isinstance(rows, int) else rows:
            closed = v in (0.0, 1.0) and skin.keys[0 if v == 0 else -1, 3] == 0
            u = np.array([0.0]) if closed else np.arange(sides) * 2 / sides
            s = skin.at(u, np.full_like(u, v))
            n, across = s.n, s.u
            if closed:  # a pole looks along the middle line
                n = norm(s.p - skin.at(np.arange(8) / 4, np.full(8, 0.02 if v == 0 else 0.98)).p.mean(0))
                across = np.array([0.5])
            ring = np.arange(len(u)) + count
            count += len(u)
            points.append(s.p)
            normals.append(n)
            self.uv.append(origin + span * np.stack([across, np.full_like(across, v)], -1))
            self.links.append((bone if isinstance(bone, str) else bone(s), len(u)))
            for i in range(sides if previous is not None else 0):
                p, q = previous[i % len(previous)], previous[(i + 1) % len(previous)]
                r, t = ring[i % len(ring)], ring[(i + 1) % len(ring)]
                if p != q:
                    faces.append((p, r, q))
                if r != t:
                    faces.append((q, r, t))
            previous = ring
        points, normals, faces = np.concatenate(points), np.concatenate(normals), np.array(faces)
        a, b, c = points[faces].transpose(1, 0, 2)
        outward = (np.cross(b - a, c - a) * normals[faces].sum(1)).sum() > 0
        if outward != (side == 1):
            faces = faces[:, ::-1]
        points, normals = points * [side, 1, 1], normals * [side, 1, 1]
        if self.frame:
            points, normals = self.frame(points), normals @ self.frame.turn.T
        self.points.append(points)
        self.normals.append(normals)
        self.faces.extend(map(tuple, faces + self.count))
        self.count += count

    def ball(self, center, radius, rows, sides, tile, bone, side=1, frame=None):
        """An egg with radii along the three directions of `frame` (right, forward, up)."""
        right, front, up = np.eye(3) if frame is None else frame
        w, d, h = radius
        c = vec(*center)
        k = [-1, -0.86, -0.5, 0, 0.5, 0.86, 1]
        keys = [(*(c + up * h * z), w * sqrt1(z), d * sqrt1(z)) for z in k]
        self.add(Skin(keys, across=right), rows, sides, tile, bone, side)

    def eye(self, spot, radius, bone, side=1, tall=1.15, tile="eye", look=(0.0, 0.0), rows=(7, 5), sides=(12, 8)):
        """The December eye: a dark dome let into the cheek, a big light above and a small one below."""
        n = norm(spot.n.reshape(3) + vec(0, look[0], look[1]))
        up = norm(vec(0, 0, 1) - n * n[2])
        right = np.cross(n, up)
        frame = (right, n, up)
        c = spot.p.reshape(3)
        self.ball(c, (radius, radius * 0.55, radius * tall), rows, sides, tile, bone, side, frame)
        lights = ((-0.26, 0.475, 0.4, 0.245), (0.35, 0.45, -0.24, 0.102))
        # the lights stand towards the front on both sides of the face
        ahead = 1 if right[1] > 0 else -1
        for x, y, z, r in lights[: 1 if self.lod else 2]:
            at = c + radius * (-x * ahead * right + y * n + z * up)
            self.ball(at, [radius * r] * 3, (5, 4), (6, 5), "shine", bone, side, frame)

    # --- clips -------------------------------------------------------------------------------------------

    def clip(self, name, seconds, fn, loop=True, fps=30):
        times_ = np.arange(int(round(seconds * fps)) + 1) / fps
        poses = []
        for t in times_:
            p = Pose()
            fn(p, float(t))
            poses.append(p)
        self.clips[name] = (times_, poses, loop)

    # --- the file ----------------------------------------------------------------------------------------

    def save(self, folder):
        path = folder / f"{self.name}{'_lod1' if self.lod else ''}.glb"
        data, views, accessors = bytearray(), [], []

        def add(values, kind, dtype="<f4", bounds=False):
            a = np.asarray(values, dtype)
            assert np.isfinite(a).all()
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
                item["min"] = np.atleast_1d(a.min(axis=0)).tolist()
                item["max"] = np.atleast_1d(a.max(axis=0)).tolist()
            accessors.append(item)
            return len(accessors) - 1

        mm = self.grow / 1000
        names = list(self.bones)
        nodes, binds = [], []
        for name, (origin, parent) in self.bones.items():
            here = godot(origin) * mm
            node = {"name": name, "translation": (here - godot(self.bones[parent][0]) * mm if parent else here).tolist()}
            if name in self.rest:
                node["scale"] = [self.rest[name]] * 3
            if parent:
                nodes[names.index(parent)].setdefault("children", []).append(len(nodes))
            nodes.append(node)
            bind = np.eye(4)
            bind[3, :3] = -here
            binds.append(bind)

        share = np.zeros((self.count, len(names)))
        i = 0
        for link, n in self.links:
            for bone, w in ({link: 1.0} if isinstance(link, str) else link).items():
                share[i : i + n, names.index(bone)] += w
            i += n
        assert np.allclose(share.sum(axis=1), 1) and share.min() >= 0
        joints = np.argsort(-share, axis=1, kind="stable")[:, :4]  # the four strongest bones of each point
        weights = np.take_along_axis(share, joints, 1)
        weights /= weights.sum(axis=1, keepdims=True)

        faces = np.array(self.faces)
        mesh = {
            "attributes": {
                "POSITION": add(godot(np.concatenate(self.points)) * mm, "VEC3", bounds=True),
                "NORMAL": add(norm(godot(np.concatenate(self.normals))), "VEC3"),
                "TEXCOORD_0": add(np.concatenate(self.uv), "VEC2"),
                "JOINTS_0": add(joints, "VEC4", "u1"),
                "WEIGHTS_0": add(weights, "VEC4"),
            },
            "indices": add(faces.flatten(), "SCALAR", "<u2"),
            "material": 0,
        }
        nodes.append({"name": self.name, "mesh": 0, "skin": 0})
        front = float(np.concatenate(self.points)[:, 1].max()) * mm
        nodes.append({"name": "front_reference", "translation": [0, 0, -front]})
        meshes = [{"name": self.name, "primitives": [mesh]}]
        for extra in self.extras:
            node = {"name": extra["name"]}
            if "at" in extra:
                node["translation"] = (godot(extra["at"]) * mm).tolist()
            if "points" in extra:
                node["mesh"] = len(meshes)
                solid = {
                    "attributes": {"POSITION": add(godot(extra["points"]) * mm, "VEC3", bounds=True)},
                    "indices": add(np.array(extra["faces"]).flatten(), "SCALAR", "<u2"),
                }
                meshes.append({"name": extra["name"], "primitives": [solid]})
            nodes.append(node)
        animations = [self._animation(add, names, n, *c) for n, c in self.clips.items()]

        doc = {
            "asset": {"version": "2.0", "generator": "Swamp Rabbit Surfers birds.py"},
            "scene": 0,
            "scenes": [{"nodes": [0, *range(len(names), len(nodes))]}],
            "nodes": nodes,
            "meshes": meshes,
            "skins": [{"joints": list(range(len(names))), "inverseBindMatrices": add(binds, "MAT4")}],
            "animations": animations,
            "materials": [
                {
                    "name": self.name,
                    "pbrMetallicRoughness": {
                        "baseColorTexture": {"index": 0},
                        "metallicRoughnessTexture": {"index": 1},
                    },
                }
            ],
            "images": [{"uri": f"{self.name}_albedo.png"}, {"uri": f"{self.name}_orm.png"}],
            "samplers": [{"magFilter": 9729, "minFilter": 9987}],
            "textures": [{"sampler": 0, "source": 0}, {"sampler": 0, "source": 1}],
            "accessors": accessors,
            "bufferViews": views,
            "buffers": [{"byteLength": len(data)}],
        }
        header = json.dumps(doc, separators=(",", ":")).encode()
        header += b" " * (-len(header) % 4)
        body = struct.pack("<I4s", len(header), b"JSON") + header + struct.pack("<I4s", len(data), b"BIN\0") + data
        atomic(path, struct.pack("<4sII", b"glTF", 2, len(body) + 12) + body)
        if not self.lod:
            filled = fill_gaps(self.paint.color, self.painted)
            for suffix, pixels in (("albedo", filled), ("orm", self.paint.orm)):
                out = BytesIO()
                Image.fromarray(pixels).save(out, format="PNG", optimize=True)
                atomic(folder / f"{self.name}_{suffix}.png", out.getvalue())
        clips = ", ".join(f"{n} {c[0][-1]:.2f} s" for n, c in self.clips.items())
        print(f"{path.name}: {self.count} vertices, {len(faces)} triangles, {len(names)} bones; {clips}")

    def _animation(self, add, names, clip, moments, poses, loop):
        """Every bone that any clip moves gets a key in every clip, so a new clip never inherits a pose."""
        time = add(moments, "SCALAR", bounds=True)
        channels, samplers = [], []
        used = {
            kind: [b for b in names if any(b in getattr(p, kind) for c in self.clips.values() for p in c[1])]
            for kind in "rts"
        }
        for kind, path in (("r", "rotation"), ("t", "translation"), ("s", "scale")):
            for bone in used[kind]:
                at, parent = self.bones[bone]
                home = godot(at - (self.bones[parent][0] if parent else 0)) * self.grow / 1000
                keys = []
                for p in poses:
                    if kind == "r":
                        x, y, z, w = p.r.get(bone, (0, 0, 0, 1.0))
                        q = np.array([x, z, -y, w])
                        if keys and keys[-1] @ q < 0:
                            q = -q
                        keys.append(q / np.linalg.norm(q))
                    elif kind == "t":
                        keys.append(home + godot(p.t.get(bone, vec(0, 0, 0))) * self.grow / 1000)
                    else:
                        sx, sy, sz = p.s.get(bone, vec(1, 1, 1))
                        keys.append(np.array([sx, sz, sy]))
                keys = np.array(keys)
                if loop:
                    assert np.abs(keys[0] - keys[-1]).max() < 1e-3, (self.name, clip, bone, path)
                    keys[-1] = keys[0]
                # Godot's importer drops a track that only repeats the rest pose; then the pose of the
                # clip before would stay. A hair's breadth keeps the track.
                still = np.array([0, 0, 0, 1.0]) if kind == "r" else home if kind == "t" else np.ones(3) * self.rest.get(bone, 1)
                if np.abs(keys - still).max() < 4e-5:
                    keys = keys + (np.array([3e-4, 0, 0, 0]) if kind == "r" else 6e-5 if kind == "t" else 3e-4)
                    if kind == "r":
                        keys /= np.linalg.norm(keys, axis=1, keepdims=True)
                channels.append({"sampler": len(samplers), "target": {"node": names.index(bone), "path": path}})
                samplers.append({"input": time, "output": add(keys, "VEC4" if kind == "r" else "VEC3")})
        return {"name": clip, "samplers": samplers, "channels": channels}


def fill_gaps(color, painted):
    """Unused parts of the atlas take the colors of their neighbors, so that no gray creeps into a small, far picture."""
    levels = [(color.astype(float) * painted[..., None], painted.astype(float))]
    while len(levels[-1][1]) > 1:
        c, w = levels[-1]
        n = len(w) // 2
        c, w = (a.reshape(n, 2, n, 2, *a.shape[2:]).sum((1, 3)) for a in (c, w))
        many = np.maximum(w, 1)
        levels.append((c / many[..., None], w / many))
    out = levels[-1][0] / np.maximum(levels[-1][1], 1e-9)[..., None]
    for c, w in reversed(levels[:-1]):
        out = c + np.repeat(np.repeat(out, 2, 0), 2, 1) * (1 - w[..., None])
    return np.clip(np.round(out), 0, 255).astype("u1")


def sqrt1(z):
    return max(1 - z * z, 0) ** 0.5


# --- brushes: colors come from the place on the skin -----------------------------------------------------


def dab(s, at, size, fade=0.35):
    """1 inside an egg-shaped spot round a point (both sides of the body), soft towards its edge."""
    d = (np.stack([np.abs(s.x) - at[0], s.y - at[1], s.z - at[2]], -1) / vec(*size)) ** 2
    return soft(d.sum(-1), 1, fade)


def stroke(s, points, width, fade=1.6):
    """1 along a line of points (x, y, z[, width factor]) in millimetres, painted on both sides."""
    q = np.stack([np.abs(s.x), s.y, s.z], -1)
    best = np.full(s.x.shape, 1e9)
    points = [np.array(list(p) + [1.0] * (4 - len(p)), float) for p in points]
    for a, b in zip(points, points[1:]):
        ab = b[:3] - a[:3]
        t = np.clip(((q - a[:3]) @ ab) / (ab @ ab), 0, 1)
        d = np.linalg.norm(q - a[:3] - t[..., None] * ab, axis=-1)
        best = np.minimum(best, d - width * (a[3] + (b[3] - a[3]) * t))
    return soft(best, fade, -fade)


def feathers(c, across, along, tips, wide, edge, ink=None, bow=0.45, rim=2.2, strength=1.0):
    """Rows of round feather tips, the front rows lying over the back ones. All lengths in millimetres.

    `tips` says where the rows end, counted along the wing, `wide` how wide one feather of each row is,
    `edge` is the color of the rims and `ink` the shade inside them. `bow` is how round a tip is.
    """
    out = c
    for k in range(len(tips) - 1, -1, -1):
        size = wide[k] if isinstance(wide, (list, tuple)) else wide
        a = across / size + 0.5 * (k % 2)
        x = (a - np.floor(a)) * 2 - 1
        inside = tips[k] - bow * size * x * x - along  # how far before its own tip
        length = tips[k] - (tips[k - 1] if k else 0.0)
        feather = c
        if ink is not None:
            feather = mix(feather, ink, soft(inside, length * 0.95, rim) * 0.75 * strength)
        feather = mix(feather, edge, soft(inside, rim, rim * 0.35) * strength)
        out = out + (feather - out) * soft(inside, -0.8, 0.5)[..., None]
    return out


def quills(c, across, wide, line, width=1.0, strength=0.8):
    """Fine lines between long feathers that lie side by side, each `wide` across."""
    a = across / wide
    d = np.abs(a - np.round(a)) * wide
    return mix(c, line, soft(d, width, width * 0.3) * strength)


def bars(c, along, every, width, ink, strength=1.0, fade=0.9):
    """Cross bars, one every so many millimetres."""
    d = np.abs(along - np.round(along / every) * every)
    return mix(c, ink, soft(d, width / 2 + fade / 2, width / 2 - fade / 2) * strength)


def between(x, low, high, fade):
    return soft(x, low - fade / 2, low + fade / 2) * soft(x, high + fade / 2, high - fade / 2)


# --- the perching birds ----------------------------------------------------------------------------------


def side_map(body, step=2.0):
    """The half width of a body over its side view, as a grid: (first y, first z, step, table)."""
    c, (w, front, behind) = body._line(np.linspace(0, 1, 301))
    t = norm(np.gradient(c, axis=0))
    belly = np.stack([t[:, 2], -t[:, 1]], -1)
    low = c[:, 1:].min(0) - 60
    size = np.ceil((c[:, 1:].max(0) + 60 - low) / step).astype(int)
    q = low + np.stack(np.mgrid[: size[0], : size[1]], -1) * step
    d = q[:, :, None] - c[None, None, :, 1:]
    along = np.abs((d * t[:, 1:]).sum(-1))
    across = (d * belly).sum(-1)
    depth = np.maximum(np.where(across > 0, front, behind), 1e-3)
    r = across / depth
    x = w * np.sqrt(np.maximum(1 - r * r, 0))
    x = np.where(along < 6, x * (1 - (along / 6) ** 2), 0).max(-1)
    for _ in range(3):  # smooth over the grid
        x[1:-1, 1:-1] = (4 * x[1:-1, 1:-1] + x[2:, 1:-1] + x[:-2, 1:-1] + x[1:-1, 2:] + x[1:-1, :-2]) / 8
    return low[0], low[1], step, x


class Pad(Skin):
    """A folded wing: a flat cushion that follows the flank. Keys: (y, z, half width, height, gap to the body).

    u runs 0 at the lower edge .. 1 at the upper edge on the outside and back on the inside, v shoulder .. tip.
    Behind the rump there is no flank to follow; from `free` on the pad finds its own way, `x_free` from the middle.
    """

    def __init__(self, body, keys, free, x_free):
        super().__init__([(0, y, z, w, h, g) for y, z, w, h, g in keys])
        self.free, self.x_free = free, x_free
        if not hasattr(body, "side_map"):
            body.side_map = side_map(body)
        self.map = body.side_map

    def _line(self, v):  # the gap may be negative: it is not a radius
        c = np.stack([curve(self.knots, self.keys[:, i], v) for i in range(3)], -1)
        w, h = (np.sqrt(np.maximum(curve(self.knots, self.keys[:, i] ** 2, v), 0)) for i in (3, 4))
        return c, [w, h, curve(self.knots, self.keys[:, 5], v)]

    def flank(self, y, z):
        """Half width of the body at a place in its side view."""
        y0, z0, step, x = self.map
        a = np.clip((y - y0) / step, 0, x.shape[0] - 1.001)
        b = np.clip((z - z0) / step, 0, x.shape[1] - 1.001)
        i, j = a.astype(int), b.astype(int)
        a, b = a - i, b - j
        near = x[i, j] * (1 - b) + x[i, j + 1] * b
        return near * (1 - a) + (x[i + 1, j] * (1 - b) + x[i + 1, j + 1] * b) * a

    def place(self, u, v):
        u, v = np.broadcast_arrays(np.asarray(u, float), np.asarray(v, float))
        c, (w, h, gap) = self._line(v)
        e = 2e-3
        t = norm(self._line(np.clip(v + e, 0, 1))[0] - self._line(np.clip(v - e, 0, 1))[0])
        up = np.stack([t[..., 0] * 0, -t[..., 2], t[..., 1]], -1)  # across the wing, towards the back
        up = up * np.where(up[..., 2:] < 0, -1, 1)
        q = c - up * (np.cos(pi * u) * w)[..., None]
        y, z = q[..., 1], q[..., 2]
        x = self.flank(y, z)
        d = 1.5
        slope_y = (self.flank(y + d, z) - self.flank(y - d, z)) / (2 * d)
        slope_z = (self.flank(y, z + d) - self.flank(y, z - d)) / (2 * d)
        n = norm(np.stack([np.ones_like(x), np.clip(-slope_y, -1.6, 1.6), np.clip(-slope_z, -1.6, 1.6)], -1))
        loose = ease((v - self.free[0]) / (self.free[1] - self.free[0]))
        x = x + (self.x_free - x) * loose
        n = norm(n + (vec(1, 0, 0.35) - n) * loose[..., None])
        rise = np.sin(pi * u)
        return np.stack([x, y, z], -1) + n * (gap + np.where(rise > 0, rise, rise * 0.45) * h)[..., None]

    def at(self, u, v):
        """The spots of a wing also know `run` (from the shoulder) and `reach` (from its middle line, up), in mm."""
        s = super().at(u, v)
        length = np.linalg.norm(np.diff(self.keys[:, :3], axis=0), axis=1)
        s.run = np.interp(s.v, self.knots, np.concatenate([[0], np.cumsum(length)]))
        s.reach = -np.cos(pi * s.u) * self._line(s.v)[1][0]
        return s


def hold(t, keys, rise=0.12, period=None):
    """A value that jumps from pose to pose like a bird does: (moment, value) pairs with quick soft steps."""
    out = keys[-1][1] if period else keys[0][1]
    for at, value in keys:
        out = out + (value - out) * ease((t - at) / rise)
    return out


def glide(t, keys):
    """Slow travel from pose to pose: (moment, seconds, values). The last pose is also the first."""
    out = vec(*keys[-1][2])
    for at, secs, values in keys:
        out = out + (vec(*values) - out) * ease((t - at) / secs)
    return out


def bump(t, at, secs):
    """0 .. 1 .. 0 once, from `at` on."""
    u = (t - at) / secs
    return sin(pi * u) if 0 < u < 1 else 0.0


class Bird(Animal):
    """What all birds here share: folded pads, spread wings and a tail.

    pad: y, z, half width, height of the cushion, gap to the flank; behind the part `free` of its length the pad lies
    `x_free` from the middle. air: x, y of the middle, z, half thickness, half chord of the spread wing, with the
    joint at key `wrist` and `fingers` feather tips, `finger` long, from the part `first` of the span on.
    tail_line: y, z, half width, half thickness; `notch` > 0 forks the tail, < 0 rounds it.
    """

    wrist = 3
    first = 0.34
    notch = 0
    sizes = dict(pad=((12, 8), (10, 8)), air=(None, 7), tail=((8, 5), (10, 8)))

    def finger_at(self, k):
        """How long the feather at place k (0 .. fingers) is, against `finger`."""
        return 1.0

    def wings(self, side, label):
        pad = Pad(self.body, self.pad, self.free, self.x_free)
        at = vec(pad.flank(*(np.array([q]) for q in self.pad[2][:2]))[0] * 0.62, self.pad[2][0], self.pad[2][1])
        fold = self.bone("fold." + label, at * [side, 1, 1], "body")
        # The spread wing lies level round its own shoulder; the clips turn it with the body.
        air = np.array(self.air, float)
        shoulder = vec(self.air[1][0], self.air[1][1] + 8, self.air[1][2])
        joint = self.air[self.wrist]
        wrist = vec(joint[0], joint[1] + 0.32 * joint[4], joint[2])
        wing = self.bone("wing." + label, shoulder * [side, 1, 1], "body")
        tip = self.bone("wingtip." + label, wrist * [side, 1, 1], wing)
        self.rest[wing] = NOTHING
        first = self.first

        def edge(p, x, y, v):
            p = p.copy()
            back = np.maximum(y, 0)
            p[..., 2] = air[1, 2] + (p[..., 2] - air[1, 2]) * (1 - 0.72 * back)  # thin where the feathers end
            k = (v - first) / (1 - first) * self.fingers
            tip = np.minimum(1.6 * np.abs(np.sin(pi * np.maximum(k, 0))), 1) ** 0.6
            p[..., 1] -= back**2 * self.finger * self.finger_at(k) * (tip - 0.6) * (k > 0) * np.minimum((1 - v) * 9, 1)
            return p

        skin = Skin([(x, y, z, h, w, w * 0.92) for x, y, z, h, w in self.air], across=(0, 0, 1), shape=edge)
        skin.calm = 0.12
        if self.lod:
            rows = self.sizes["air"][1]
        else:
            k = (np.arange(self.fingers)[:, None] + [0, 0.24, 0.76]).flatten()
            rows = [0.0, 0.03, 0.14, *(first + (1 - first) * k / self.fingers), 1.0]
        if side == 1:
            self.tile("pad", self.atlas["pad"], self.folded, 225, pad)
            self.tile("air", self.atlas["air"], lambda s: self.spread(s, 0.5 + 0.5 * np.cos(pi * s.u)), 225, skin)
        self.add(pad, *self.sizes["pad"], "pad", fold, side)
        blend = 0.17 * wrist[0] + 6

        def bend(s):
            outer = soft(s.x, wrist[0] - blend, wrist[0] + blend)
            return {wing: 1 - outer, tip: outer}

        self.add(skin, rows, (6, 6), "air", bend, side)

    def tail_feathers(self):
        half = max(k[2] for k in self.tail_line)

        def forked(p, x, y, v):
            p = p.copy()
            p[..., 1] += self.notch * (1 - np.abs(p[..., 0]) / half) * ease((v - 0.8) / 0.2)
            return p

        skin = Skin([(0, *k) for k in self.tail_line], shape=forked)
        at = self.tail_line[2]
        self.bone("tail", (0, at[0] + 14, at[1] + 4), "body")
        self.tile("tail", self.atlas["tail"], self.train, 225, skin)
        self.add(skin, *self.sizes["tail"], "tail", "tail")


class Songbird(Bird):
    # Side view of body and head from the rump to the crown: y, z, half width, depth in front, depth behind.
    line = [
        (-64, 50, 0, 0, 0),
        (-57, 52, 22, 17, 17),
        (-43, 59, 38, 33, 30),
        (-24, 71, 48, 44, 41),
        (-6, 85, 51.5, 48, 45),
        (6, 100, 48.5, 45, 42),
        (12, 113, 44, 41, 39),
        (15, 126, 44, 41, 40),
        (15.5, 139, 46, 43, 42),
        (13, 153, 44.5, 41, 41),
        (6.5, 167, 37, 34, 33),
        (-3, 179, 25, 22, 20),
        (-14, 191, 13.5, 11, 10),
        (-25, 203, 7, 5.6, 5),
        (-34, 213, 0, 0, 0),
    ]
    neck = (4, 7)  # the head takes over between these rings
    crest = (9, 13)  # the crest bends between these (None: no crest)
    eye_at = (0.285, 8.15)  # way round from the front, ring
    eye_size = 10.0
    rows, sides = (26, 13), (26, 15)
    # Beak: root (y, z), length, half width, height up, height down, droop of the tip
    beak = dict(root=(50, 134), long=32, wide=14.5, up=13.5, down=10.5, droop=6)
    hips = (15, -8, 42)
    # Folded wing: y, z, half width, height of the cushion, gap to the flank
    pad = [
        (33, 106, 0, 0, -3),
        (30, 104, 11, 3.6, -2.2),
        (20, 98, 22, 6.6, -1.6),
        (-3, 87, 28, 7.8, -1.0),
        (-28, 72, 27, 7.4, -0.6),
        (-52, 57, 20, 5.8, 0.4),
        (-76, 44, 12, 4.0, 1.2),
        (-94, 35, 5.5, 2.6, 1.4),
        (-104, 30, 0, 0, 1.4),
    ]
    free = (0.55, 0.78)
    x_free = 12.0
    # Spread wing: x, y of the middle, z, half thickness, half chord; number of feathers at its edge
    air = [
        (24, 0, 101, 0, 0),
        (32, 0, 101, 5.5, 27),
        (60, 3, 102, 6, 35),
        (96, 6, 103, 4.8, 38),
        (132, 3, 102, 3.6, 36),
        (164, -6, 100, 2.8, 29),
        (187, -17, 98, 2, 18),
        (198, -23, 97, 0, 0),
    ]
    fingers, finger = 7, 7.0
    tail_line = [  # y, z, half width, half thickness
        (-34, 63, 0, 0),
        (-44, 60, 13, 6),
        (-66, 51, 15, 5.4),
        (-96, 38, 17.5, 4.4),
        (-128, 25, 20, 3.6),
        (-150, 17, 19, 2.8),
        (-158, 14, 0, 0),
    ]
    notch = 6
    leg = "b0705c"
    iris = None  # the color under the pupil where the eye is not all dark
    atlas = {
        "coat": (0, 0, 256, 344),
        "pad": (256, 0, 124, 208),
        "air": (380, 0, 132, 208),
        "tail": (256, 208, 100, 140),
        "bill": (356, 208, 72, 80),
        "chin": (356, 288, 72, 60),
        "claw": (428, 208, 40, 80),
    }

    def __init__(self, lod=False):
        super().__init__(self.key, lod)
        self.body = Skin([(0, *k) for k in self.line])
        k = self.body.knots
        self.head_from = k[self.neck[0]], k[self.neck[1]]
        self.bone("body", (0, *self.line[4][:2]))
        self.bone("head", (0, *self.line[5][:2]), "body")
        v = np.interp(self.eye_at[1], range(len(k)), k)
        self.eye_spot = self.body.at(self.eye_at[0], v)
        self.eye_place = self.eye_spot.p.reshape(3)
        self.build()
        self.move()

    def build(self):
        self.tile("coat", self.atlas["coat"], self.coat, 225, self.body)
        self.add(self.body, self.rows, self.sides, "coat", self.body_links)
        self.face()
        for side, label in SIDES:
            self.wings(side, label)
            self.leg_of(side, label)
        self.tail_feathers()

    def on(self, u, ring, out=0.0):
        """The place on the body at a way round (0 front .. 1 back) and a ring."""
        s = self.body.at(u, np.interp(ring, range(len(self.line)), self.body.knots))
        return s.p.reshape(3) + s.n.reshape(3) * out

    def ring(self, s):
        return np.interp(s.v, self.body.knots, range(len(self.line)))

    def body_links(self, s):
        head = soft(s.v, *self.head_from)
        if not self.crest:
            return {"body": 1 - head, "head": head}
        k = self.body.knots
        tip = soft(s.v, k[self.crest[0]], k[self.crest[1]])
        at = self.line[self.crest[0]]
        self.bones.setdefault("crest", (vec(0, at[0] - 6, at[1]), "head"))
        return {"body": 1 - head, "head": head * (1 - tip), "crest": head * tip}

    # --- face ----------------------------------------------------------------------------------------------

    def face(self):
        if self.iris:  # a crescent of color under a big pupil
            def ring(s):
                r = np.hypot(s.x, s.z / 1.15)
                c = mix("1d1418", self.iris, soft(np.hypot(s.x, s.z / 1.15 - 0.16), 0.68, 0.84) * soft(s.z, 0.3, -0.4))
                return mix(c, "1d1418", soft(r, 0.86, 0.96))

            k = [-1, -0.86, -0.5, 0, 0.5, 0.86, 1]
            self.tile("eye", (0, 448, 96, 64), ring, 130, Skin([(0, 0, 1.15 * z, sqrt1(z), 0.55 * sqrt1(z)) for z in k]))
        for side, label in SIDES:
            lid = self.bone("blink." + label, self.eye_place * [side, 1, 1], "head")
            self.eye(self.eye_spot, self.eye_size, lid, side)
        b = self.beak
        y, z = b["root"]
        long, wide = b["long"], b["wide"]
        up, down = [], []
        for f, w, h in ((-0.42, 0.92, 0.9), (0, 1, 1), (0.3, 0.86, 0.9), (0.62, 0.55, 0.62), (0.88, 0.24, 0.3), (1, 0, 0)):
            line = z - b["droop"] * max(f, 0) ** 1.7 + 2.6 * max(0.3 - f, 0)  # the corners of the mouth turn up
            up.append((0, y + long * f, line, wide * w, 1.2 * (w > 0), b["up"] * h))
            f *= 0.9
            down.append((0, y + long * f, line - 0.6, wide * w * 0.9, b["down"] * h, 1.0 * (w > 0)))
        for part in (up, down):
            part.insert(0, (0, part[0][1] - 2, part[0][2], 0, 0, 0))
        self.bone("beak", (0, y - 8, z), "head")
        top, low = Skin(up), Skin(down)
        self.tile("bill", self.atlas["bill"], self.bill, 170, top)
        self.tile("chin", self.atlas["chin"], self.bill_below, 170, low)
        self.add(top, (7, 5), (10, 8), "bill", "head")
        self.add(low, (6, 4), (8, 7), "chin", "beak")

    # --- legs --------------------------------------------------------------------------------------------------

    def leg_of(self, side, label):
        x, y, z = self.hips
        leg = self.bone("leg." + label, (x * side, y, z), "root")
        if side == 1:
            self.tile("claw", self.atlas["claw"], lambda u, t: mix(self.leg, "3d2a28", 0.35 * u + 0.25 * t), 215)
        shin = [(x, y, z + 8, 0, 0), (x, y, z + 4, 7, 7), (x, y + 1, z - 12, 4.0, 4.2), (x, y + 3, 11, 3.3, 3.5), (x, y + 5, 4, 4, 4), (x, y + 5.5, 1, 0, 0)]
        self.add(Skin(shin), (5, 4), (7, 5), "claw", leg, side)
        for turn, long in ((-24, 22), (0, 26), (24, 22), (180, 18)):
            a = radians(turn)
            d, o = vec(sin(a), cos(a)), vec(x, y + 5)
            keys = [(*(o + d * f * long), h, w, w) for f, h, w in ((-0.12, 3.6, 0), (0, 3.8, 3.2), (0.55, 4.2, 3.5), (0.88, 3.2, 3.0), (1, 2.2, 0))]
            self.add(Skin(keys, across=(d[1], -d[0], 0)), (4, 3), (5, 4), "claw", leg, side)

    # --- clips ---------------------------------------------------------------------------------------------

    # One look round lasts eight seconds: (moment, yaw, pitch, tilt) of the head, hops with the new heading,
    # flicks of the tail, blinks, and one bow (moment, seconds, degrees).
    looks = [(0.5, 34, 2, 0), (1.5, -30, 6, 10), (3.3, 12, -4, -8), (4.5, 44, 8, 6), (6.3, -14, 0, -13), (7.3, 0, 0, 0)]
    hops = [(2.5, 34), (5.6, 0)]
    flicks = [0.9, 2.78, 5.88, 7.0]
    blinks = [0.6, 1.95, 3.4, 4.6, 6.4, 6.62]
    bow = (3.9, 0.5, 14)
    fluff = 6.75
    hop = 15.0
    squat = 5.0
    stance = 0.0  # pitch of the body while it sits
    cock = 0.0  # lift of the tail while it sits
    beat = dict(hz=7.5, flaps=5, rest=0.3, up=50, down=36, pitch=-32)

    # The call (game/audio: bird_<name>_1..3): seconds, its notes (moment, length), lift of the head, dip of the body
    # with each note, swing of the tail.
    song = dict(secs=1.7, notes=[(0.08, 0.2), (0.28, 0.2), (0.5, 0.2), (0.7, 0.14), (0.84, 0.14), (0.98, 0.14), (1.12, 0.16)], up=24, dip=3, tail=7)

    def move(self):
        self.clip("perch", 8.0, self.perch)
        self.clip("sing", self.song["secs"], self.sing, loop=False, fps=60)
        b = self.beat
        self.clip("fly", round((b["flaps"] / b["hz"] + b["rest"]) * 60) / 60, self.fly, fps=60)

    def perch(self, p, t):
        yaw, pitch, tilt = (hold(t, [(k[0], k[i]) for k in self.looks], 0.13, 8) for i in (1, 2, 3))
        breath = sin(tau * t * 6 / 8)
        crouch, up, heading = 0.0, 0.0, hold(t, [(at + 0.06, z) for at, z in self.hops], 0.16, 8)
        for at, _ in self.hops:
            up += bump(t, at, 0.26) ** 0.8 * self.hop
            crouch += 5 * bump(t, at - 0.16, 0.2) + 6 * bump(t, at + 0.23, 0.22)
        nod = bump(t, *self.bow[:2]) ** 0.7 * self.bow[2]
        ruffle = bump(t, self.fluff, 0.55)
        p.move("root", z=up)
        p.turn("root", z=heading)
        p.move("body", z=-self.squat - crouch - 0.12 * nod)
        p.turn("body", x=self.stance - nod - 0.6 * crouch + 0.7 * breath)
        p.size("body", 1 + 0.008 * breath + 0.055 * ruffle, 1 + 0.004 * breath + 0.03 * ruffle, 1 + 0.004 * breath)
        shake = 9 * ruffle * sin(tau * t * 7.5)
        p.turn("head", x=pitch - self.stance + 0.25 * nod, z=yaw + shake)
        p.turn("head", y=tilt)
        flick = sum(bump(t, at, 0.2) for at in self.flicks)
        p.turn("tail", x=-self.cock - 15 * flick + 0.8 * nod - 1.2 * breath, y=shake * 0.7)
        if self.crest:
            p.turn("crest", x=-7 * sin(tau * t / 8) - 9 * ruffle + 8 * nod / 14)
        shut = max(bump(t, at, 0.15) for at in self.blinks)
        p.turn("beak", x=0)
        for side, label in SIDES:
            p.size("blink." + label, 1, 1, 1 - 0.93 * min(shut * 1.4, 1))
            p.size("wing." + label, NOTHING)
            p.turn("wing." + label)
            p.turn("wingtip." + label)
            p.turn("fold." + label, y=side * (-5 * ruffle - 2 * up / self.hop))
            p.move("leg." + label)
            p.size("leg." + label, 1)

    def sing(self, p, t):
        """Gets up for it with the breast out, opens the bill at every note, and settles into the first pose of `perch`."""
        s = self.song
        on = ease(t / 0.16) * (1 - ease((t - s["secs"] + 0.24) / 0.22))
        note = max(bump(t, *n) for n in s["notes"]) ** 0.7
        p.move("root")
        p.turn("root")
        p.move("body", z=-self.squat + 4 * on - s["dip"] * note)
        p.turn("body", x=self.stance + 9 * on - 1.3 * s["dip"] * note)
        p.size("body", 1 + 0.03 * on + 0.02 * note, 1 + 0.03 * on + 0.03 * note, 1 + 0.01 * on)
        p.turn("head", x=-self.stance + s["up"] * on + 5 * note)
        p.turn("tail", x=-self.cock + 6 * on + s["tail"] * note)
        p.turn("beak", x=-30 * note)
        if self.crest:
            p.turn("crest", x=-9 * on - 4 * note)
        for side, label in SIDES:
            p.size("blink." + label, 1, 1, 1 - 0.3 * on)
            p.size("wing." + label, NOTHING)
            p.turn("wing." + label)
            p.turn("wingtip." + label)
            p.turn("fold." + label, y=side * (-5 * on - 4 * note))
            p.move("leg." + label)
            p.size("leg." + label, 1)

    def fly(self, p, t):
        """A few quick beats, then a moment with the wings drawn in, as small birds do."""
        b = self.beat
        beating = b["flaps"] / b["hz"]
        whole = beating + b["rest"]
        a = tau * b["hz"] * t if t < beating else 0.0
        drawn = bump(t, beating, b["rest"]) ** 0.75 if b["rest"] else 0.0
        middle, swing = (b["up"] - b["down"]) / 2, (b["up"] + b["down"]) / 2
        lift = middle + swing * cos(a)
        rising = max(0.0, -sin(a))
        pitch = b["pitch"]
        p.turn("body", x=pitch + 2.5 * sin(a) + 5 * drawn)
        p.move("body", z=-7 * cos(a) + 7 - 12 * sin(tau * t / whole) * (b["rest"] > 0))
        p.turn("head", x=-pitch - 2.5 * sin(a) - 4 * drawn)
        p.move("head", y=5, z=3)
        p.turn("tail", x=-pitch * 0.45 + 3 * sin(a))
        p.turn("beak", x=0)
        if self.crest:
            p.turn("crest", x=16)
        for side, label in SIDES:
            p.size("fold." + label, NOTHING)
            p.size("blink." + label, 1, 1, 1)
            p.turn("wing." + label, x=-pitch)
            p.turn("wing." + label, y=-side * (lift * (1 - drawn) - 12 * drawn), z=-side * (14 * rising + 78 * drawn))
            p.turn("wingtip." + label, y=-side * 17 * sin(a), z=-side * (34 * rising + 30 * drawn))
            p.move("leg." + label, y=-10, z=26)  # drawn up into the belly feathers
            p.size("leg." + label, NOTHING)


class Cardinal(Songbird):
    key = "cardinal"
    grow = 1.2  # 29 cm from bill to tail; a live one has 22

    def coat(self, s):
        c = mix("cc3228", "df3f2e", soft(s.z, 50, 140))
        c = mix(c, "9a2a2c", soft(s.u, 0.52, 0.98) * 0.8)
        # a warmer breast and cheeks
        c = mix(c, "ec5539", dab(s, (0, 46, 92), (44, 30, 34), 0.0) * 0.6)
        ex, ey, ez = self.eye_place
        c = mix(c, "f77d5c", dab(s, (ex - 1, ey + 2, ez - 18), (12, 14, 8), 0.1) * 0.8)
        # the black mask round the beak runs to the eyes and over the chin
        mask = np.maximum(dab(s, (0, 58, 131), (21, 22, 20), 0.6), stroke(s, [(8, 52, 132, 1), (ex - 13, ey + 11, ez - 4, 0.3)], 13, 3))
        c = mix(c, "2c1a20", mask)
        for x, z in ((0, 88), (13, 94), (25, 87), (12, 76), (0, 70), (24, 71)):  # soft feather tips on the breast
            c = mix(c, "f4735a", (dab(s, (x, 45, z), (5.2, 30, 5.4), 0.4) - dab(s, (x, 45, z + 2.6), (5.2, 30, 5.4), 0.4)).clip(0) * 0.5)
        return c

    def folded(self, s):
        c = mix("bb302a", "7a292b", soft(s.v, 0.25, 0.95))
        c = quills(c, s.reach - 2, 6.4, "d9513c", 1.1, 0.8)
        c = feathers(c, s.reach, s.run, [30, 46, 66], [11, 12, 13], "e35a43", "96282a")
        c = mix(c, "cf3b2f", soft(s.run, 26, 14))
        return mix(c, "5c2329", soft(s.v, 0.8, 0.98) * 0.7)

    def spread(self, s, back):
        c = mix("bb302a", "742a2d", soft(back, 0.35, 1.0))
        c = quills(c, s.x, 12, "d9513c", 1.1, 0.7)
        c = feathers(c, s.x, back * 70, [20, 34], [13, 14], "e35a43", "96282a")
        return mix(c, "5c2329", soft(s.v, 0.75, 1) * soft(back, 0.3, 0.7) * 0.7)

    def train(self, s):
        c = mix("bb3129", "8a282a", soft(s.v, 0.3, 1))
        return quills(c, s.x, 6.6, "d9513c", 0.9, 0.7)

    def bill(self, s):
        return mix("f27a3c", "cf4a2a", soft(s.u, 0.35, 0.05))

    def bill_below(self, s):
        return mix("dc5c32", "9c3526", soft(s.u, 0.6, 1.0))


class BlueJay(Songbird):
    key = "blue_jay"
    grow = 1.33
    line = [
        (-66, 50, 0, 0, 0),
        (-59, 52, 21, 16, 17),
        (-44, 59, 36, 31, 30),
        (-24, 71, 46, 42, 40),
        (-5, 85, 49, 46, 44),
        (7, 100, 45.5, 42, 40),
        (13, 113, 42, 39.5, 37),
        (16, 126, 44.5, 42, 39.5),
        (16.5, 139, 48, 45, 42),
        (13.5, 152, 46.5, 42.5, 42.5),
        (5, 165, 39, 34, 36.5),
        (-8, 176, 27, 21.5, 24),
        (-23, 186, 15, 11.5, 12),
        (-38, 195, 7.5, 5.6, 5.6),
        (-50, 202, 0, 0, 0),
    ]
    eye_at = (0.25, 8.1)
    eye_size = 10.4
    beak = dict(root=(53, 134), long=34, wide=11.5, up=11.5, down=8, droop=5)
    tail_line = [
        (-34, 63, 0, 0),
        (-44, 60, 14, 6),
        (-68, 52, 17, 5.4),
        (-100, 41, 20, 4.4),
        (-136, 29, 23.5, 3.6),
        (-162, 20, 22, 2.8),
        (-172, 17, 0, 0),
    ]
    notch = -7  # a rounded tail
    leg = "4a3f42"
    looks = [(0.4, -38, 4, 0), (1.1, -12, -6, 0), (1.8, 40, 4, -12), (3.0, 22, 8, 10), (4.4, -42, 0, 0), (5.9, 16, 6, 14), (7.2, 0, 0, 0)]
    hops = [(2.35, -30), (3.75, 22), (6.45, 0)]
    flicks = [0.45, 2.62, 4.02, 6.72]
    blinks = [0.8, 2.0, 3.2, 5.1, 6.1]
    bow = (5.0, 0.55, 20)
    fluff = 7.25
    beat = dict(hz=6.0, flaps=6, rest=0.0, up=46, down=38, pitch=-30)
    song = dict(secs=1.3, notes=[(0.1, 0.26), (0.52, 0.28)], up=14, dip=9, tail=12)  # "jay, jay", bobbing up and down

    # where the white of the face ends, below (the black necklace) and above (the blue cap), ring by way round
    collar = ([0, 0.16, 0.36, 0.55, 0.72, 0.84, 1.0], [5.35, 5.5, 6.15, 7.15, 8.2, 8.7, 8.85])
    cap = ([0, 0.1, 0.24, 0.4, 0.6, 0.84, 1.0], [9.35, 9.3, 9.15, 9.3, 9.1, 8.7, 8.85])

    def coat(self, s):
        ring = self.ring(s)
        blue = mix("4d83d2", "3a69bb", soft(ring, 6, 3))
        blue = mix(blue, "6fa2e4", between(ring, 9.6, 12.2, 1.6) * soft(s.u, 0.75, 0.2) * 0.6)
        white = mix("ddd6d6", "c3bbbe", soft(s.z, 66, 40) * 0.8 + soft(s.u, 0.2, 0.5) * 0.35)
        c = mix(white, blue, soft(s.u, 0.5, 0.58))
        low, high = np.interp(s.u, *self.collar), np.interp(s.u, *self.cap)
        above = soft(ring, low - 0.1, low + 0.1)
        c = mix(c, "fbf4ea", above)
        ex, ey, ez = self.eye_place
        c = mix(c, "f3a58c", dab(s, (ex - 1, ey + 3, ez - 19), (12, 14, 8), 0.1) * 0.5)
        c = mix(c, blue, soft(ring, high - 0.1, high + 0.1) * above)
        ink = "241f2b"
        necklace = [(*self.on(u, r), k) for u, r, k in zip(*self.collar, [1.5, 1.3, 1.0, 0.9, 0.8, 0.7, 0.65])]
        c = mix(c, ink, stroke(s, necklace, 4.4))
        brow = [(*self.on(u, np.interp(u, *self.cap)), k) for u, k in ((0.0, 1.6), (0.1, 1.3), (0.2, 0.8), (0.4, 0.5), (0.6, 0.5), (0.84, 0.7))]
        c = mix(c, ink, stroke(s, brow, 2.2))
        # the bridle: from the bill to the eye, joined over the bill
        lore = [(5, 57, 140, 1.5), (13, 55, 140, 1.1), (ex - 6, ey + 5, ez + 1, 0.55)]
        return mix(c, ink, stroke(s, lore, 3.6))

    def folded(self, s):
        c = mix("3f7bd6", "3566bd", soft(s.reach, 8, -20))
        c = quills(c, s.reach - 2, 7.0, "234a96", 0.9, 0.5)
        c = mix(bars(c, s.run, 7.4, 2.7, "231f2e", 0.92), c, soft(s.run, 48, 44))
        c = mix(c, "fdf6ec", between(s.run, 95, 106, 3) * soft(s.reach, -13, -8))  # white tips
        c = mix(c, "2c3550", soft(s.run, 107, 112))
        c = feathers(c, s.reach, s.run, [30, 48], [12, 13], "7fb0ee", "2f63bb", rim=2)
        c = mix(c, "fdf6ec", between(s.run + 0.022 * s.reach**2, 49.5, 56, 1.8))
        return mix(c, "5c92e0", soft(s.run, 24, 12))

    def spread(self, s, back):
        c = mix("3f7bd6", "3363b9", back)
        c = quills(c, s.x, 12, "234a96", 1.1, 0.7)
        c = mix(c, "39456a", soft(s.v, 0.72, 0.95) * soft(back, 0.3, 0.7) * 0.8)
        c = mix(c, bars(c, back * 72, 7.6, 2.6, "231f2e", 0.9), soft(back, 0.42, 0.46))
        c = mix(c, "fdf6ec", soft(back, 0.93, 0.96) * soft(s.v, 0.66, 0.56))
        c = feathers(c, s.x, back * 70, [18, 30], [13, 14], "7fb0ee", "2f63bb", rim=2)
        return mix(c, "fdf6ec", between(back * 70, 30.5, 34.5, 1.5) * soft(s.v, 0.75, 0.6))

    def train(self, s):
        c = mix("4a86de", "3566bd", soft(s.v, 0.2, 0.9))
        run = -s.y
        c = mix(c, bars(c, run, 10.5, 2.6, "231f2e", 0.9), soft(run, 78, 82))
        c = quills(c, s.x, 7.6, "234a96", 0.9, 0.6)
        corner = soft(run + 0.75 * np.abs(s.x), 163, 167) * soft(np.abs(s.x), 6, 9)
        c = mix(c, "fdf6ec", corner)
        return mix(c, "d9d3d2", soft(s.u, 0.6, 0.72) * 0.75)

    def bill(self, s):
        return mix("4a4247", "2a232b", soft(s.u, 0.8, 0.1))

    def bill_below(self, s):
        return mix("3a3238", "1f1920", soft(s.u, 0.6, 1.0))


class Mockingbird(Songbird):
    key = "mockingbird"
    grow = 1.18
    line = [
        (-66, 53, 0, 0, 0),
        (-59, 55, 19, 15, 16),
        (-44, 62, 33, 29, 28),
        (-24, 74, 43, 39, 37),
        (-5, 88, 46, 43, 41),
        (7, 103, 42, 39, 38),
        (13, 116, 40, 37, 38),
        (16, 128, 43, 40, 40),
        (16.5, 140, 46, 43, 41.5),
        (14, 153, 44.5, 41, 41),
        (8.5, 166, 36.5, 33, 34.5),
        (2.5, 176, 24, 21, 24),
        (-1, 181.5, 10, 9, 10),
        (-2, 183.5, 0, 0, 0),
    ]
    crest = None
    eye_at = (0.25, 8.1)
    eye_size = 10.4
    iris = "c4812f"
    beak = dict(root=(52, 135), long=31, wide=9.5, up=9, down=7, droop=7)
    hips = (14, -8, 45)
    pad = [
        (31, 108, 0, 0, -3),
        (28, 106, 10, 3.4, -2.2),
        (18, 100, 20, 6.2, -1.6),
        (-5, 89, 25, 7.4, -1.0),
        (-30, 74, 24, 7.0, -0.6),
        (-54, 60, 18, 5.4, 0.4),
        (-78, 49, 11, 3.8, 1.2),
        (-94, 42, 5, 2.4, 1.4),
        (-103, 38, 0, 0, 1.4),
    ]
    x_free = 13.0
    tail_line = [
        (-34, 66, 0, 0),
        (-44, 64, 12, 5.6),
        (-68, 58, 14, 5),
        (-104, 52, 17, 4.2),
        (-146, 47, 20.5, 3.4),
        (-178, 45, 19, 2.8),
        (-188, 45, 0, 0),
    ]
    notch = -6
    leg = "4d4444"
    stance = 4.0
    looks = [(0.6, 28, 6, 0), (1.7, -36, 0, 0), (2.9, -8, 12, 12), (4.2, 38, 4, -8), (5.5, 6, -6, 0), (6.6, -26, 4, 10), (7.4, 0, 0, 0)]
    hops = [(3.6, 28), (6.1, 0)]
    flicks = [1.75, 1.98, 3.88, 5.6, 5.83, 7.0]
    blinks = [0.75, 2.3, 4.0, 5.2, 7.1]
    bow = (4.8, 0.5, 12)
    fluff = 2.55
    beat = dict(hz=5.4, flaps=4, rest=0.24, up=52, down=36, pitch=-32)
    song = dict(secs=2.9, notes=[(at, 0.2) for at in (0.1, 0.36, 0.62, 1.1, 1.4, 1.8, 2.05, 2.3)], up=22, dip=3, tail=6)  # everything two or three times
    fingers = 6

    def coat(self, s):
        ring = self.ring(s)
        grey = mix("a2978f", "897d77", soft(ring, 6, 2))
        pale = mix("f8f0e3", "dccfc2", soft(s.u, 0.1, 0.5) * 0.7 + soft(s.z, 70, 44) * 0.35)
        edge = np.interp(ring, [0, 4, 6, 7.2, 7.9, 8.3, 8.6], [0.5, 0.5, 0.46, 0.5, 0.33, 0.1, -0.2])
        c = mix(pale, grey, soft(s.u, edge - 0.05, edge + 0.07))
        ex, ey, ez = self.eye_place
        c = mix(c, "e9ded2", dab(s, (ex + 3, ey - 6, ez - 14), (17, 20, 13), 0.0) * 0.8)  # soft cheek
        c = mix(c, "f0a88c", dab(s, (ex - 1, ey + 2, ez - 18), (11.5, 14, 7.5), 0.1) * 0.55)
        lore = [(6, 51, 140, 1), (ex - 3, ey + 5, ez + 1, 0.9), (*self.on(0.42, 8.2), 0.55), (*self.on(0.5, 8.0), 0.2)]
        c = mix(c, "4b423f", stroke(s, lore, 2.5, 2.2) * 0.85)
        for x, z in ((0, 86), (13, 91), (25, 84), (12, 74), (0, 68), (24, 69)):
            c = mix(c, "c9bbae", (dab(s, (x, 45, z), (5.2, 30, 5.4), 0.4) - dab(s, (x, 45, z + 2.6), (5.2, 30, 5.4), 0.4)).clip(0) * 0.7)
        brow = [(10, 48, 149, 0.6), (*self.on(0.24, 9.0), 1.0), (*self.on(0.4, 9.0), 0.4)]
        return mix(c, "efe6da", stroke(s, brow, 2.4, 2.4) * 0.7)

    def folded(self, s):
        c = mix("625855", "443b3b", soft(s.v, 0.45, 0.95))
        c = quills(c, s.reach - 2, 7.2, "a3988e", 0.9, 0.6)
        c = mix(c, "fffaf0", soft(np.hypot((s.run + 0.5 * s.reach - 67) / 10.5, (s.reach + 10) / 9.5), 1.08, 0.9))  # the patch in the hand feathers
        c = feathers(c, s.reach, s.run, [50], [13], "fffaf0", "544b49", rim=4.4, bow=0.3)  # two white wing bars
        c = feathers(c, s.reach, s.run, [31], [12], "fffaf0", "6d625e", rim=3.8, bow=0.3)
        return mix(c, "948880", soft(s.run, 27, 15))

    def spread(self, s, back):
        c = mix("6d6461", "443c3c", soft(back, 0.3, 0.9))
        c = quills(c, s.x, 12, "a79d93", 1.1, 0.7)
        c = mix(c, "fffaf0", between(s.x, 98, 152, 7) * between(back, 0.36, 0.83, 0.06))
        return feathers(c, s.x, back * 66, [15, 26], [12, 13], "fdf6ea", "5f5653", rim=2.6)

    def train(self, s):
        c = mix("4b4341", "342e30", soft(s.v, 0.3, 1))
        c = quills(c, s.x, 7, "7a706a", 0.8, 0.6)
        return mix(c, "fffaf0", soft(np.abs(s.x), 9.5, 12) * soft(-s.y, 60, 80))

    def bill(self, s):
        return mix("514746", "2c2527", soft(s.u, 0.8, 0.1))

    def bill_below(self, s):
        return mix("6a5b52", "231d20", soft(s.u, 0.3, 1.0))


class CarolinaWren(Songbird):
    key = "carolina_wren"
    grow = 0.9
    line = [
        (-60, 48, 0, 0, 0),
        (-54, 50, 24, 19, 19),
        (-41, 57, 40, 35, 33),
        (-23, 69, 50, 46, 43),
        (-6, 83, 53, 49, 46),
        (6, 98, 49, 45, 42),
        (13, 111, 45, 42, 39.5),
        (17, 123, 47, 44, 41.5),
        (18.5, 135, 50, 46.5, 44),
        (17, 148, 48.5, 44.5, 44.5),
        (12, 160, 40.5, 36, 38),
        (6, 170, 26.5, 23, 25.5),
        (2, 175.5, 11, 10, 11),
        (1, 177.5, 0, 0, 0),
    ]
    crest = None
    eye_at = (0.255, 8.0)
    eye_size = 11.2
    beak = dict(root=(56, 129), long=42, wide=9.5, up=8.5, down=7, droop=11)
    hips = (15, -8, 40)
    pad = [
        (31, 104, 0, 0, -3),
        (28, 102, 11, 3.6, -2.2),
        (18, 96, 22, 6.6, -1.6),
        (-4, 85, 27.5, 7.6, -1.2),
        (-24, 73, 26, 7.0, -1.0),
        (-41, 62, 19, 5.4, -0.6),
        (-56, 52, 11.5, 3.8, 0.2),
        (-67, 45, 5.5, 2.6, 0.6),
        (-73, 41, 0, 0, 0.6),
    ]
    free = (0.68, 0.95)
    x_free = 17.0
    tail_line = [
        (-28, 60, 0, 0),
        (-39, 62, 18, 14),
        (-52, 74, 17, 10.5),
        (-68, 97, 18, 6),
        (-82, 122, 20.5, 4.2),
        (-91, 143, 19, 3.2),
        (-95, 153, 0, 0),
    ]
    notch = 0
    leg = "c98f74"
    air = [
        (24, 0, 101, 0, 0),
        (32, 0, 101, 5.5, 27),
        (58, 3, 102, 6, 36),
        (90, 5, 103, 4.8, 39),
        (120, 1, 102, 3.6, 36),
        (146, -7, 100, 2.8, 28),
        (164, -16, 98, 2, 17),
        (173, -21, 97, 0, 0),
    ]
    fingers = 6
    hop = 20.0
    looks = [(0.3, 30, 0, 0), (0.95, -8, -10, 0), (1.6, -40, 2, 12), (2.9, 14, 4, 0), (4.1, 40, -6, -14), (5.0, 8, 6, 0), (6.2, -30, 0, 0), (7.3, 0, 0, 0)]
    hops = [(1.25, -24), (2.55, 30), (5.7, 0)]
    flicks = [0.35, 1.52, 2.82, 4.15, 5.97, 6.9]
    blinks = [0.7, 2.1, 3.3, 4.8, 6.4]
    bow = (3.5, 0.45, 22)
    fluff = 6.6
    beat = dict(hz=10.0, flaps=7, rest=0.2, up=48, down=36, pitch=-30)
    song = dict(secs=1.6, notes=[(0.06 + 0.1 * k, 0.1) for k in range(14)], up=28, dip=2, tail=5)  # tea-kettle, tea-kettle, tea-kettle

    def coat(self, s):
        ring = self.ring(s)
        rust = mix("b2622f", "93491f", soft(ring, 7, 2))
        buff = mix("e9ae6b", "d18f4e", soft(s.u, 0.05, 0.5))
        buff = mix(buff, "f6d3a0", dab(s, (0, 45, 88), (34, 32, 26), 0.0) * 0.6)
        edge = np.interp(ring, [0, 3, 5.5, 7, 7.9, 8.4, 8.75], [0.42, 0.5, 0.47, 0.5, 0.34, 0.1, -0.2])
        c = mix(buff, rust, soft(s.u, edge - 0.04, edge + 0.05))
        ex, ey, ez = self.eye_place
        c = mix(c, "fbeed6", soft(s.u, 0.34, 0.24) * between(ring, 6.0, 8.4, 0.9))  # white throat
        c = mix(c, "f29a72", dab(s, (ex, ey + 3, ez - 19), (12.5, 14, 8), 0.1) * 0.6)
        brow = [(*self.on(0.1, 8.95), 0.55), (*self.on(0.17, 9.08), 0.95), (*self.on(0.28, 9.16), 1.15), (*self.on(0.42, 8.98), 1.15), (*self.on(0.58, 8.5), 1.0), (*self.on(0.72, 7.95), 0.5)]
        c = mix(c, "5e2f1c", stroke(s, brow, 6.6, 1.8) * 0.85)
        c = mix(c, "fff6e2", stroke(s, brow, 4.6, 1.4))
        behind = [(6, 54, 135, 0.6), (ex - 4, ey + 6, ez, 1.0), (*self.on(0.4, 8.0), 1.2), (*self.on(0.58, 7.6), 0.6)]
        c = mix(c, "7a3f20", stroke(s, behind, 3.4, 2.0) * 0.9)
        for x, z in ((0, 84), (14, 90), (27, 84), (13, 72), (0, 65), (26, 68)):
            c = mix(c, "fbe0b4", (dab(s, (x, 45, z), (5.4, 32, 5.6), 0.4) - dab(s, (x, 45, z + 2.7), (5.4, 32, 5.6), 0.4)).clip(0) * 0.6)
        return c

    def folded(self, s):
        c = mix("a85a2b", "8c4822", soft(s.v, 0.3, 0.95))
        c = mix(c, bars(c, s.run + 1.3 * np.cos(tau * (s.reach - 2) / 7.4), 7.0, 2.2, "5a2f1b", 0.7), soft(s.run, 38, 44))
        c = quills(c, s.reach - 2, 7.4, "6b371d", 0.7, 0.4)
        c = feathers(c, s.reach, s.run, [30, 45], [12, 13], "dc9558", "8a4520", rim=2.0)
        for y in (-13, 0, 13):  # pale beads on the coverts
            c = mix(c, "fbe6c4", soft(np.hypot(s.reach - y, s.run - 41.5), 2.6, 1.6) * 0.9)
        return mix(c, "b2622f", soft(s.run, 26, 14))

    def spread(self, s, back):
        c = mix("a85a2b", "8c4822", back)
        c = mix(c, bars(c, back * 70, 6.8, 2.4, "5a2f1b", 0.75), soft(back, 0.4, 0.46))
        c = quills(c, s.x, 12, "c77a45", 1.1, 0.5)
        return feathers(c, s.x, back * 70, [18, 30], [13, 14], "dc9558", "8a4520", rim=2)

    def train(self, s):
        c = mix("b0622f", "91491f", soft(s.v, 0.2, 1))
        run = s.z + 0.05 * s.x**2
        c = mix(c, bars(c, run, 8.2, 2.6, "54291a", 0.85), soft(s.z, 74, 80))
        return quills(c, s.x, 8.2, "cc8049", 0.8, 0.4)

    def bill(self, s):
        return mix("7d6357", "4a3835", soft(s.u, 0.2, 0.9))

    def bill_below(self, s):
        return mix("e2b070", "94683f", soft(s.u, 0.5, 1.0))

    def fly(self, p, t):
        super().fly(p, t)
        p.turn("tail", x=48)  # the cocked tail comes down


# --- the heron --------------------------------------------------------------------------------------------


class Heron(Bird):
    key = "great_blue_heron"
    grow = 1.1
    # Rump, belly, breast and the S of the neck: y, z, half width, depth in front (below), depth behind (above).
    line = [
        (-232, 478, 0, 0, 0),
        (-212, 485, 36, 27, 28),
        (-160, 505, 70, 57, 54),
        (-85, 534, 94, 84, 74),
        (-5, 566, 97, 93, 76),
        (62, 604, 79, 81, 64),
        (108, 654, 55, 57, 50),
        (131, 712, 39, 40, 38),
        (129, 772, 32, 32, 32),
        (110, 831, 29.5, 29, 29),
        (91, 887, 28.5, 28, 28),
        (86, 940, 29, 28.5, 28.5),
        (96, 986, 31, 30, 31),
        (108, 1018, 0, 0, 0),
    ]
    pace = [1, 1, 1, 1, 1, 1.1, 1.3, 1.3, 1.3, 1.3, 1.3, 1.2, 0.7]
    skull = [  # back of the head to the root of the bill
        (14, 1026, 0, 0, 0),
        (26, 1027, 32, 30, 30),
        (62, 1031, 55, 51, 50),
        (108, 1032, 63.5, 58, 57),
        (153, 1025, 56, 50, 47),
        (190, 1014, 39, 33, 30),
        (217, 1006, 23, 19, 19),
        (232, 1004, 0, 0, 0),
    ]
    joints = dict(neck1=6.0, neck2=7.4, neck3=8.95, neck4=10.4, head=11.9)  # name -> ring of `line`
    eye_at = (0.57, 4.1)
    eye_size = 20.5
    pad = [
        (98, 622, 0, 0, -4),
        (90, 618, 27, 8, -3),
        (60, 603, 56, 15, -2.5),
        (0, 576, 74, 18, -2),
        (-70, 545, 69, 17, -1),
        (-140, 516, 51, 13, 1),
        (-205, 491, 31, 9, 2),
        (-258, 473, 14, 6, 2),
        (-284, 464, 0, 0, 2),
    ]
    free = (0.6, 0.85)
    x_free = 26.0
    tail_line = [
        (-170, 498, 0, 0),
        (-200, 489, 35, 14),
        (-250, 473, 40, 10),
        (-300, 457, 42, 7),
        (-324, 450, 38, 5),
        (-333, 447, 0, 0),
    ]
    notch = -12
    air = [
        (40, 46, 612, 0, 0),
        (62, 46, 612, 14, 124),
        (200, 62, 616, 15, 152),
        (390, 74, 620, 12, 162),
        (580, 44, 616, 9, 150),
        (740, -8, 610, 6.5, 114),
        (850, -66, 605, 4.5, 68),
        (900, -96, 603, 0, 0),
    ]
    wrist, fingers, finger, first = 3, 7, 36.0, 0.22
    sizes = dict(pad=((10, 7), (8, 6)), air=(None, 7), tail=((6, 4), (8, 6)))
    hip, ankle, sole = (42, -15, 500), (42, -22, 262), (42, 6, 15)
    atlas = {
        "coat": (0, 0, 150, 448),
        "skull": (150, 0, 150, 116),
        "bill": (150, 116, 90, 54),
        "chin": (240, 116, 60, 54),
        "pad": (150, 170, 150, 278),
        "air": (300, 0, 212, 330),
        "tail": (300, 330, 90, 118),
        "leg": (390, 330, 60, 118),
        "plume": (450, 330, 62, 60),
        "fish": (450, 390, 62, 58),
    }

    def finger_at(self, k):
        return 0.35 + 1.25 * np.clip(k / self.fingers, 0, 1) ** 1.6

    def __init__(self, lod=False):
        super().__init__(self.key, lod)
        self.body = Skin([(0, *k) for k in self.line], pace=self.pace)
        self.face_skin = Skin([(0, *k) for k in self.skull])
        self.bone("body", (0, -20, 545))
        above = "body"
        for name, ring in self.joints.items():
            self.bone(name, self.body._line(self.spot_v(ring))[0], above)
            above = name
        places = [self.bones[n][0] for n in self.joints]
        self.way = {n: degrees(atan2(b[2] - a[2], b[1] - a[1])) for n, a, b in zip(self.joints, places, places[1:])}
        self.way["head"] = 0.0
        self.tile("coat", self.atlas["coat"], self.coat, 225, self.body)
        self.add(self.body, (34, 19), (12, 8), "coat", self.neck_links)
        self.face()
        self.plumes()
        for side, label in SIDES:
            self.wings(side, label)
            self.leg_of(side, label)
        self.tail_feathers()
        self.clip("stand", 9.0, self.stand)
        self.clip("fish", 10.0, self.fish)
        self.clip("takeoff", 1.6, self.takeoff, loop=False)
        self.clip("fly", 0.9, self.fly)

    def spot_v(self, ring):
        return np.interp(ring, range(len(self.line)), self.body.knots)

    def ring(self, s):
        return np.interp(s.v, self.body.knots, range(len(self.line)))

    def neck_links(self, s):
        ring, out, rest = self.ring(s), {}, 1.0
        above = "body"
        for name, at in self.joints.items():
            w = soft(ring, at - 0.7, at + 0.7)
            out[above], rest, above = rest * (1 - w), rest * w, name
        out[above] = rest
        return out

    # --- shape ---------------------------------------------------------------------------------------------

    def face(self):
        self.tile("skull", self.atlas["skull"], self.face_paint, 225, self.face_skin)
        self.add(self.face_skin, (11, 7), (14, 9), "skull", "head")
        spot = self.face_skin.at(self.eye_at[0], np.interp(self.eye_at[1], range(len(self.skull)), self.face_skin.knots))

        def gold(s):  # a golden crescent under a big pupil
            c = mix("1d1418", "e2b13c", soft(np.hypot(s.x, s.z / 1.15 - 0.2), 0.74, 0.9) * soft(s.z, 0.1, -0.5))
            return mix(c, "1d1418", soft(np.hypot(s.x, s.z / 1.15), 0.88, 0.97))

        k = [-1, -0.86, -0.5, 0, 0.5, 0.86, 1]
        self.tile("eye", (0, 448, 96, 64), gold, 130, Skin([(0, 0, 1.15 * z, sqrt1(z), 0.55 * sqrt1(z)) for z in k]))
        for side, label in SIDES:
            lid = self.bone("blink." + label, spot.p.reshape(3) * [side, 1, 1], "head")
            self.eye(spot, self.eye_size, lid, side, look=(0.25, 0.05))
        up, down = [(0, 201, 1008, 0, 0, 0)], [(0, 201, 1006, 0, 0, 0)]
        for f, w, h in ((0, 1, 1), (0.25, 0.8, 0.84), (0.6, 0.5, 0.55), (0.9, 0.2, 0.24), (1, 0, 0)):
            y, z = 204 + 160 * f, 1008 - 8 * f
            up.append((0, y, z, 20 * w, 1.2 * (w > 0), 18 * h))
            down.append((0, y - 4 * f, z - 0.8, 18 * w, 14 * h, 1.0 * (w > 0)))
        self.bone("beak", (0, 197, 1007), "head")
        top, low = Skin(up), Skin(down)
        self.tile("bill", self.atlas["bill"], lambda s: mix("eda63a", "8a6a45", soft(s.u, 0.6, 0.95) * soft(s.y, 360, 240)), 170, top)
        self.tile("chin", self.atlas["chin"], lambda s: mix("f2b84e", "d18a33", soft(s.u, 0.5, 0.0)), 170, low)
        self.add(top, (6, 5), (8, 6), "bill", "head")
        self.add(low, (6, 5), (8, 6), "chin", "beak")
        # the catch: a little shiner across the bill, only there after a strike
        at = vec(0, 332, 1000)
        self.bone("catch", at, "beak")
        self.rest["catch"] = NOTHING
        body = [(-70, 0, 0), (-62, 11, 7), (-30, 20, 11), (6, 17.5, 9.5), (36, 8, 5), (49, 5.5, 3), (70, 18, 2.2), (76, 0, 0)]
        fish = Skin([(at[0] + x, at[1], at[2] - 3, w, d) for x, w, d in body], across=(0, 0, 1))

        def silver(s):
            c = mix("f4f2ea", "6f8ea6", soft(s.z - at[2] + 3, -1, 8))
            c = mix(c, "2a2530", soft(np.hypot(s.x - at[0] + 51, s.z - at[2] - 0.5), 5.4, 4.0))
            return mix(c, "e89a5c", soft(s.x - at[0], 50, 63) * 0.8)

        self.tile("fish", self.atlas["fish"], silver, 90, fish)
        self.add(fish, (7, 5), (6, 5), "fish", "catch")

    def plumes(self):
        self.tile("plume", self.atlas["plume"], lambda u, t: mix(mix("2b2a38", "46465c", t), mix("e9e6e6", "b9bdc8", t), soft(u, 0.45, 0.55)), 225)
        dark = self.paint.uv["plume"]
        half = vec(0.5, 1)
        self.paint.uv["dark"], self.paint.uv["pale"] = (dark[0], dark[1] * half * [0.8, 1]), (dark[0] + dark[1] * [0.6, 0], dark[1] * [0.4, 1])
        self.bone("crest", (0, 50, 1056), "head")
        self.bone("plumes", (0, 130, 700), "body")
        for side, _ in SIDES:
            crest = [(27, 70, 1056, 0, 0), (27, 54, 1061, 10, 8), (26, 18, 1066, 11, 8), (26, -22, 1062, 9.5, 7), (27, -62, 1046, 7.5, 5.5), (28, -98, 1020, 5, 4), (28, -126, 988, 0, 0)]
            self.add(Skin(crest), (7, 5), (6, 4), "dark", "crest", side)
        for x, y, long in ((-19, -9, 130), (19, -9, 122), (0, 0, 156))[2 if self.lod else 0 :]:
            top = 716 - abs(x) * 0.5
            hang = [(x, 128 + y, top, 0, 0), (x, 147 + y, top - 16, 13, 8), (x * 1.1, 158 + y, top - 0.42 * long, 12, 7.5), (x * 1.15, 154 + y, top - 0.8 * long, 7, 5), (x * 1.15, 146 + y, top - long, 0, 0)]
            self.add(Skin(hang), (5, 4), (5, 4), "pale", "plumes")

    def leg_of(self, side, label):
        x = self.hip[0]
        leg = self.bone("leg." + label, vec(*self.hip) * [side, 1, 1], "root")
        shin = self.bone("shin." + label, vec(*self.ankle) * [side, 1, 1], leg)
        foot = self.bone("foot." + label, vec(*self.sole) * [side, 1, 1], shin)
        keys = [(-14, 556, 0, 0), (-14, 541, 34, 38), (-15, 488, 38, 44), (-17, 426, 28, 32), (-19, 376, 17, 18), (-20, 344, 12, 12.5), (-22, 284, 13.5, 14.5), (-22.5, 262, 16.5, 18), (-20.5, 238, 12.5, 13.5), (-8, 145, 10.8, 11.5), (2, 60, 10.8, 11.5), (6, 23, 13.5, 14), (6.5, 3, 0, 0)]
        skin = Skin([(x, *k) for k in keys])

        def paint(s):
            c = mix("6a5b4d", "8a7862", soft(np.abs(s.z - 262), 40, 12) + soft(s.z, 60, 20) * 0.5)
            rust = mix("a06a50", "bf8a69", soft(s.u, 0.7, 0.2))
            rust = quills(rust, s.z * 0.12 + s.u * 60, 10, "855040", 1.6, 0.35)
            return mix(c, rust, soft(s.z + 5 * np.cos(tau * s.u * 4), 362, 378))

        if side == 1:
            self.tile("leg", self.atlas["leg"], paint, 215, skin)

        def links(s):
            low, sole = soft(s.z, 262 + 26, 262 - 26), soft(s.z, 28, 14)
            return {leg: 1 - low, shin: low * (1 - sole), foot: low * sole}

        self.add(skin, (13, 9), (7, 5), "leg", links, side)
        o, span = self.paint.uv["leg"]
        self.paint.uv["toe"] = (o + span * [0, 0.86], span * [1, 0.12])
        for turn, long in ((-32, 84), (3, 96), (36, 82), (184, 58)):
            a = radians(turn)
            d = vec(sin(a), cos(a))
            keys = [(x + d[0] * f * long, 6 + d[1] * f * long, h, w, w) for f, h, w in ((-0.05, 9, 0), (0.03, 9, 9), (0.6, 8, 7), (0.92, 5.5, 5), (1, 3, 0))]
            self.add(Skin(keys, across=(d[1], -d[0], 0)), (4, 3), (5, 4), "toe", foot, side)

    # --- paint -----------------------------------------------------------------------------------------------

    def coat(self, s):
        ring = self.ring(s)
        slate = mix("8c9db4", "7187a4", soft(s.u, 0.55, 0.95))
        slate = quills(slate, s.u * 150 + 6 * np.sin(s.y / 40), 13, "b4c0cf", 1.6, 0.5 * soft(s.u, 0.55, 0.75))
        pale = mix("ece7e2", "c9ccd3", soft(s.u, 0.05, 0.45))
        c = mix(pale, slate, soft(s.u, 0.36, 0.5))
        c = mix(c, "454354", between(s.u, 0.16, 0.3, 0.05) * between(ring, 1.5, 4.7, 0.8) * 0.75)  # dark streak along the belly
        neck = mix("c5b2ab", "a5989d", soft(s.u, 0.35, 0.95))
        c = mix(c, neck, soft(ring, 5.3, 6.6))
        # the front of the neck: white with two broken lines of dark dashes
        run = np.interp(s.v, self.body.knots, np.concatenate([[0], np.cumsum(np.linalg.norm(np.diff(self.body.keys[:, :3], axis=0), axis=1))]))
        side = np.abs(s.x)
        front = (s.u < 0.5) * soft(ring, 5.6, 6.6) * soft(ring, 12.6, 11.9)
        c = mix(c, "faf3e8", front * soft(side, 19, 12))
        # brushed, not ruled: the strokes differ in length and distance and are pointed at both ends
        beat = run / 27 + 0.35 * np.sin(run / 31) + 0.2 * np.sin(run / 13 + 1)
        near = np.abs(beat % 1 - 0.5) * 2
        c = mix(c, "4a3f4a", front * soft(side - 6.5 - 3.2 * (1 - near**2) * soft(near, 0.95, 0.6), 0.5, -1.2) * soft(side - 6.5 + 3.4 * (1 - near**2), -0.6, 0.8) * soft(near, 0.9, 0.7))
        near = np.abs((beat + 0.5) % 1 - 0.5) * 2
        c = mix(c, "bb8060", front * soft(side - 2.6 * (1 - near**2), 0.6, -0.8) * soft(near, 0.85, 0.6) * 0.8)
        c = mix(c, "f3ece4", soft(ring, 11.4, 12.4))
        return mix(c, "2f2d3b", dab(s, (74, 78, 598), (44, 28, 38), 0.6))  # black shoulders

    def on_skull(self, u, ring):
        return self.face_skin.at(u, np.interp(ring, range(len(self.skull)), self.face_skin.knots)).p.reshape(3)

    def face_paint(self, s):
        c = mix("fcf6ea", "e6dcd2", soft(s.z, 1018, 982))
        band = [(*self.on_skull(u, r), k) for u, r, k in ((0.77, 3.75, 0.25), (0.76, 3.25, 0.75), (0.74, 2.6, 1.05), (0.72, 1.8, 1.1), (0.7, 1.0, 1.0))]
        c = mix(c, "33313f", stroke(s, band, 11.5, 2.4))
        ex, ey, ez = self.on_skull(*self.eye_at)
        c = mix(c, "e6cf8d", stroke(s, [(ex - 5, ey + 14, ez - 3, 1), (*self.on_skull(0.5, 5.8), 0.8)], 7, 5) * 0.7)
        return mix(c, "f0ac8e", dab(s, (ex + 1, ey - 5, ez - 30), (20, 22, 12.5), 0.1) * 0.6)

    def folded(self, s):
        c = mix("6f84a2", "566783", soft(s.run, 180, 300))
        c = quills(c, s.reach - 4, 15, "93a5bc", 1.8, 0.7)
        c = mix(c, "3f4860", soft(s.run, 285, 345) * 0.85)
        c = feathers(c, s.reach, s.run, [62, 100, 142, 188], [25, 28, 31, 34], "a9b8ca", "667b99", rim=3.6)
        c = mix(c, "8397b2", soft(s.run, 50, 26))
        # the bend of the wing: a black patch with a rusty and white rim
        edge = np.hypot((s.run - 2 - 0.35 * s.reach) / 26, (s.reach + 16) / 44)
        c = mix(c, "b4745a", soft(edge, 1.5, 1.2) * 0.8)
        c = mix(c, "38364a", soft(edge, 1.2, 0.9))
        for low, high in ((38, 4), (20, -12), (50, 24)):  # long pale plumes laid over the wing
            t = np.clip((s.run - 40) / 170, 0, 1)
            wide = 6.5 * np.sin(pi * np.clip(t * 0.96 + 0.04, 0, 1)) ** 0.7
            c = mix(c, "c2ccd9", soft(np.abs(s.reach - low - (high - low) * t**1.4) - wide, 1.5, -1.5) * 0.65 * (s.run > 40))
        return c

    def spread(self, s, back):
        c = mix("8295b0", "6f84a2", soft(back, 0.0, 0.4))
        flight = quills(mix("465069", "363c52", back), s.x, 41, "6d7c97", 2.6, 0.75)
        far = soft(s.x, 380, 560)  # out at the hand the dark feathers reach further up
        c = mix(c, flight, soft(back, 0.5 - 0.22 * far, 0.54 - 0.22 * far))
        c = feathers(c, s.x, back * 290, [70 - 0, 112, 152], [34, 38, 41], "a9b8ca", "667b99", rim=4, strength=0.9) * (1 - far)[..., None] + c * far[..., None]
        return mix(c, "f3ece2", soft(np.abs(s.x - 400) / 60 + np.abs(back - 0.06) / 0.07, 1.1, 0.8) * 0.8)

    def train(self, s):
        c = mix("7489a7", "5b6c88", soft(-s.y, 220, 330))
        return quills(c, s.x, 13, "93a5bc", 1.6, 0.6)

    # --- clips ---------------------------------------------------------------------------------------------

    calm_neck = (70, 107, 109, 80, -2)
    tucked = (4, 70, 160, 148, -2)

    def neck(self, p, lean, angles):
        """Directions of the neck bones in the side view: 0 forward, 90 up, whatever the body does (it leans by `lean`)."""
        p.turn("body", x=lean)
        before = lean
        for name, to in zip(self.joints, angles):
            turn = to - self.way[name]
            p.turn(name, x=turn - before)
            before = turn

    def leg(self, p, label, hip=(0, 0), sole=(0, 0), toes=0.0):
        """Two bones between a hip and a sole (y, z: how far they have moved); the joint always bends backwards."""
        h0, a0, s0 = (vec(*q[1:]) for q in (self.hip, self.ankle, self.sole))
        h, f = h0 + vec(*hip), s0 + vec(*sole)
        l1, l2 = np.linalg.norm(a0 - h0), np.linalg.norm(s0 - a0)
        d = f - h
        far = min(np.linalg.norm(d), (l1 + l2) * 0.9995)
        d = d / np.linalg.norm(d)
        bend = np.arccos(np.clip((l1**2 + far**2 - l2**2) / (2 * l1 * far), -1, 1))
        a = atan2(d[1], d[0]) - bend
        knee = h + l1 * vec(cos(a), sin(a))
        end = h + d * far - knee
        turn = degrees(a - atan2(*(a0 - h0)[::-1]))
        second = degrees(atan2(end[1], end[0]) - atan2(*(s0 - a0)[::-1]))
        turn, second = ((q + 180) % 360 - 180 for q in (turn, second))
        p.move("leg." + label, y=hip[0], z=hip[1])
        p.turn("leg." + label, x=turn)
        p.turn("shin." + label, x=second - turn)
        p.turn("foot." + label, x=toes - second)

    def common_parts(self, p, wings=False, catch=NOTHING, shut=0.0, gape=0.0):
        p.size("catch", catch)
        p.turn("beak", x=-gape)
        for _, label in SIDES:
            p.size("blink." + label, 1, 1, 1 - 0.93 * min(shut * 1.4, 1))
            p.size("wing." + label, 1 if wings else NOTHING)
            p.size("fold." + label, NOTHING if wings else 1)
            if not wings:
                p.turn("wing." + label)
                p.turn("wingtip." + label)

    def stand(self, p, t):
        """At ease on one leg, slowly looking about; at the end the foot comes down and the feathers are shaken."""
        up = ease((t - 0.7) / 0.9) * (1 - ease((t - 6.3) / 0.9))
        yaw, tilt = (hold(t, [(k[0], k[i]) for k in ((0.9, 24, 0), (2.5, -34, 5), (4.3, 12, -9), (5.6, 30, 0), (7.0, 0, 0))], 0.45, 9) for i in (1, 2))
        breath = sin(tau * t * 3 / 9)
        shake = bump(t, 7.5, 0.8)
        wag = 9 * shake * sin(tau * t * 6)
        sway = 2.5 * sin(tau * t / 9)
        neck = vec(*self.calm_neck) + vec(-2, 3, 3, -4, 0) * (breath * 0.5 + 0.5) + vec(4, -5, -5, 4, 0) * up
        self.neck(p, 1.2 * breath + 2 * up, neck)
        p.move("body", x=16 * up, z=-6 * up - 3 + 2 * breath)
        p.turn("body", y=-2.5 * up + 0.25 * wag)
        p.size("body", 1 + 0.01 * breath + 0.05 * shake, 1, 1 + 0.008 * breath)
        for name, part in (("neck2", 0.12), ("neck3", 0.16), ("neck4", 0.2), ("head", 0.52)):
            p.turn(name, z=part * yaw + (0.35 * wag if name != "head" else 0.9 * wag))
        p.turn("head", y=tilt)
        p.turn("crest", x=2 * breath - 8 * shake, z=-0.12 * yaw + wag)
        p.turn("plumes", x=2 * sway, y=sway + wag)
        p.turn("tail", x=-3 * shake, y=0.7 * wag)
        self.common_parts(p, shut=max(bump(t, at, 0.18) for at in (1.0, 2.7, 4.9, 5.7, 7.9)))
        for side, label in SIDES:
            p.turn("fold." + label, y=side * (-3 * shake))
        self.leg(p, "L")
        self.leg(p, "R", sole=(146 * up, 312 * up), toes=-46 * up)

    def fish(self, p, t):
        """The slow lean, the stillness, the strike; then the shiner goes down and he stands as before."""
        rest = (0, 0, 0, *self.calm_neck)
        poses = [  # lean, body forward, body up, five directions
            (0.3, 1.9, (-13, 14, -14, 46, 84, 72, 30, -26)),
            (2.5, 1.5, (-21, 24, -34, 66, 128, 134, 44, -44)),
            (4.3, 0.10, (-40, 52, -48, -14, -42, -58, -68, -72)),
            (4.68, 0.42, (-12, 14, -26, 58, 92, 92, 78, -14)),
            (5.3, 0.4, (2, 0, -4, 76, 101, 100, 104, 40)),
            (6.35, 0.8, rest),
        ]
        lean, y, z, *neck = glide(t, poses)
        breath = sin(tau * t * 3 / 10)
        still = 1 - ease((t - 1.6) / 0.6) * (1 - ease((t - 6.4) / 0.8))
        gulp = sum(bump(t, at, 0.26) for at in (5.72, 6.02))
        neck = vec(*neck) + vec(-3, 4, 0, -4, 5) * gulp + vec(-2, 3, 3, -4, 0) * ((breath * 0.5 + 0.5) * still)
        shake = bump(t, 6.75, 0.5)
        wag = 12 * shake * sin(tau * t * 6)
        self.neck(p, lean + breath * still, neck)
        p.move("body", y=y, z=z)
        tilt = hold(t, [(2.9, 9), (3.7, -5), (4.25, 0), (7.9, -8), (9.0, 0)], 0.3, 10)
        yaw = hold(t, [(0.5, 7), (3.0, 0), (7.6, -26), (9.1, 0)], 0.5, 10)
        p.turn("head", y=tilt, z=yaw + wag)
        for name in ("neck3", "neck4"):
            p.turn(name, z=0.2 * yaw)
        p.turn("crest", x=-10 * bump(t, 4.3, 0.4) + 2 * breath + 0.3 * neck[4], z=wag)
        p.turn("plumes", x=-lean * 0.9 + 2 * breath, y=0.6 * wag)
        p.turn("tail", x=0.25 * lean)
        has = ease((t - 4.42) / 0.06) * (1 - ease((t - 5.62) / 0.14))
        p.move("catch", y=-120 * ease((t - 5.42) / 0.3) * (t < 7), z=6 * bump(t, 5.42, 0.3))
        p.turn("catch", x=14 * has * sin(tau * t * 5), z=8 * has * sin(tau * t * 7))
        gape = 13 * bump(t, 4.3, 0.24) + 5 * has + 13 * bump(t, 5.36, 0.4)
        blink = max(bump(t, at, 0.18) for at in (0.9, 5.7, 6.4, 8.2))
        self.common_parts(p, catch=max(NOTHING, has), shut=blink, gape=gape)
        for side, label in SIDES:
            p.turn("fold." + label, y=side * -4 * bump(t, 4.25, 0.5))
            self.leg(p, label, hip=(0.55 * y, 0.75 * z))

    def flap(self, p, a, drawn=0.0, strength=1.0):
        """One moment of a wingbeat: a runs 0 (wings high) .. pi (low) .. 2 pi; drawn 1: folded back along the body."""
        lift = 6 + 38 * strength * cos(a)
        rising = max(0.0, -sin(a)) * strength
        for side, label in SIDES:
            p.turn("wing." + label, y=-side * lift * (1 - 0.7 * drawn), z=-side * (9 * rising + 78 * drawn))
            p.turn("wing." + label, x=-7 * sin(a) * strength)
            p.turn("wingtip." + label, y=-side * (15 * sin(a) * strength - 8 * rising), z=-side * (24 * rising + 60 * drawn))

    def fly(self, p, t):
        a = tau * 2 * t / 0.9
        self.airborne(p, a, 1.0)

    def airborne(self, p, a, there):
        """The flying pose; `there` 0 .. 1 leads into it from the leap."""
        lean = 34 + (5 - 34) * there + 2 * sin(a) * there
        reach = vec(38, 58, 60, 40, 6)
        self.neck(p, lean, reach + (vec(*self.tucked) - reach) * there + vec(0, 2, 3, 2, 0) * sin(a) * there)
        p.move("body", z=-20 * cos(a) * there)
        p.turn("tail", x=-6 + 3 * sin(a))
        p.turn("crest", x=16)
        p.turn("plumes", x=-50 * there - 20)
        self.common_parts(p, wings=True)
        self.flap(p, a)
        for _, label in SIDES:
            hip = (0, -20 * cos(a) * there)
            back = vec(-560, 500 - 16 * cos(a - 0.6))
            down = vec(-190, 30)
            self.leg(p, label, hip=hip, sole=down + (back - down) * there, toes=-40 - 128 * there)

    def takeoff(self, p, t):
        """Crouch, open the wings, leap; two big beats later he flies. Ends in the first pose of `fly`."""
        if t < 0.44:
            down = ease(t / 0.26) * (1 - ease((t - 0.3) / 0.14))
            open_ = ease((t - 0.12) / 0.26)
            leap = ease((t - 0.3) / 0.14)
            calm, low, reach = (vec(*v) for v in (self.calm_neck, (44, 96, 100, 40, -6), (38, 58, 60, 40, 6)))
            neck = calm + (low - calm) * ease(t / 0.26)
            neck = neck + (reach - neck) * leap
            self.neck(p, -12 * down + 34 * leap, neck)
            p.move("body", y=-20 * down, z=-118 * down + 20 * leap)
            p.turn("tail", x=-6 * leap)
            p.turn("crest", x=16 * leap)
            p.turn("plumes", x=10 * down - 20 * leap)
            self.common_parts(p, wings=t > 0.12)
            if t > 0.12:
                self.flap(p, tau * (0.94 + 0.06 * leap), drawn=1 - open_, strength=1.3)
                for _, label in SIDES:
                    p.size("wing." + label, 0.35 + 0.65 * open_)
            for _, label in SIDES:
                sole = vec(-190, 30) * leap
                self.leg(p, label, hip=(-20 * down, -118 * down + 20 * leap), sole=sole, toes=-40 * leap)
            return
        there = ease((t - 0.5) / 0.9)
        beats = 2.0  # from here to the end
        a = tau * beats * (t - 0.44) / (1.6 - 0.44)
        self.airborne(p, a, there)
        p.move("body", z=20 * (1 - there) * cos(a))
        for _, label in SIDES:
            p.move("leg." + label, z=20 * (1 - there) * cos(a))


# --- two sliders on a log ------------------------------------------------------------------------------


def grain(x, seed=0.0):
    """A calm wobble between -1 and 1 for bark, moss and the edges of patches."""
    return (np.sin(x + seed) + np.sin(2.3 * x + 1.7 * seed + 1) * 0.6 + np.sin(5.1 * x + 2.9 * seed + 2) * 0.35) / 1.95


class Turtles(Animal):
    """The big one basks along the log, the small one has climbed half onto its shell. Front (+Y) is towards the bank."""

    key = "turtle_on_log"
    shell = [  # belly to top: z, half width, half length in front and behind
        (4, 0, 0, 0),
        (4.6, 64, 88, 92),
        (10, 88, 113, 119),
        (22, 98, 124, 132),
        (34, 109, 136, 149),
        (44, 107, 133, 144),
        (72, 92, 113, 119),
        (98, 62, 77, 80),
        (112, 30, 38, 39),
        (116, 0, 0, 0),
    ]
    neck = [  # y, z, half width, depth below, depth above
        (84, 33, 0, 0, 0),
        (92, 34, 26, 20, 20),
        (118, 46, 24, 20, 20),
        (138, 70, 22, 19, 19),
        (150, 93, 25, 22, 21),
        (165, 111, 35, 30, 28),
        (188, 119, 41.5, 35, 34),
        (213, 117, 39, 32, 30),
        (236, 110, 28, 23, 20),
        (249, 105, 14, 12, 10),
        (254, 103, 0, 0, 0),
    ]

    def __init__(self, lod=False):
        super().__init__(self.key, lod)
        self.top = Skin([(0, -0.045 * z, z, *w) for z, *w in self.shell], pace=[0.5, 0.6, 1, 1.6, 1.6, 1.2, 1, 1, 1])
        self.top.calm = 0.2
        self.head = Skin([(0, *k) for k in self.neck], pace=[1, 1, 1, 1, 1.2, 1.3, 1.4, 1.4, 1.4, 1.2])
        self.places = {
            "a": Frame((112, 2, 180), turned(z=-66)),
            "b": Frame((-118, -10, 214), times(turned(z=-79), turned(x=20)), 0.76),
        }
        self.wood()
        self.tile("claw", (470, 180, 42, 30), "cbb98a", 180)
        self.tile("shell", (150, 0, 200, 240), self.scutes, 205, self.top)
        self.tile("head", (150, 240, 140, 208), self.face, 215, self.head)
        for who in self.places:
            self.turtle(who)
        self.clip("bask", 12.0, self.bask)
        self.clip("slide", 1.8, self.slide, loop=False)
        box = [(x, y, z) for x in (-420, 420) for y in (-90, 90) for z in (5, 185)]
        sides = [(0, 1, 3), (0, 3, 2), (4, 6, 7), (4, 7, 5), (0, 4, 5), (0, 5, 1), (2, 3, 7), (2, 7, 6), (0, 2, 6), (0, 6, 4), (1, 5, 7), (1, 7, 3)]
        self.extras = [{"name": "log-colonly", "points": box, "faces": sides}, {"name": "perch", "at": (0, 0, 320)}]

    # --- the log --------------------------------------------------------------------------------------------

    def wood(self):
        keys = [(-436, 6, 92, 0), (-435.5, 6, 92, 42), (-434.5, 6, 92, 72), (-429, 6, 92, 80), (-400, 5, 92, 84), (-250, 2, 93, 89), (-60, -3, 95, 92), (140, 0, 95, 91), (300, 4, 94, 87), (404, 6, 93, 85), (430, 7, 93, 81), (435.5, 7, 93, 72), (436.5, 7, 93, 42), (437, 7, 93, 0)]

        def bumpy(p, x, y, v):
            p = p.copy()
            swell = 1 + 0.028 * grain(p[..., 0] / 47 + 1.3 * y, 2.0) * (np.abs(p[..., 0]) < 425)
            p[..., 1:] = (p[..., 1:] - [0, 94]) * swell[..., None] + [0, 94]
            return p

        log = Skin([(x, y, z, r, r, r * 0.97) for x, y, z, r in keys], across=(0, 1, 0), shape=bumpy)
        log.calm = 0.1

        def bark(s):
            r = np.hypot(s.y - 6, s.z - 92)
            round_ = s.u * 280  # mm from the top down either side
            c = mix("937a62", "6f5946", soft(s.z, 120, 50))
            lines = np.abs(((round_ + 9 * grain(s.x / 60, 1) + 3 * grain(s.x / 19, 3)) / 21) % 1 - 0.5) * 2
            c = mix(c, "4d3c33", soft(lines, 0.3, 0.05) * soft(grain(s.x / 38, 4) + 0.5 * grain(round_ / 13, 2), -0.6, 0.1) * 0.85)
            c = mix(c, "b59c80", soft(lines, 0.62, 0.95) * 0.4)
            c = mix(c, "4a3a33", soft(s.z + 4 * grain(s.x / 50, 5), 52, 30) * 0.75)  # wet from the river
            edge = 62 + 20 * grain(s.x / 52, 6) + 8 * grain(s.x / 15, 7)
            moss = mix("93a84c", "6c8a40", soft(grain(s.x / 23, 8) + grain(round_ / 17, 9), -0.6, 0.8))
            c = mix(c, moss, soft(round_, edge + 6, edge - 6) * soft(np.abs(s.x + 40), 408, 372) * 0.92)
            cut = mix("dcbd8d", "b48a5c", 0.5 + 0.5 * np.sin((r + 3 * grain(np.arctan2(s.y - 6, s.z - 92) * 2, 1)) / 1.75))
            cut = mix(cut, "c39d6c", soft(r, 16, 4))
            cut = mix(cut, "6f5946", soft(r, 68, 74))
            return mix(c, cut, soft(np.abs(s.x), 431, 433.5) * soft(r, 82, 76))

        self.tile("bark", (0, 0, 150, 448), bark, 235, log)
        self.add(log, (18, 9), (18, 10), "bark", "root")
        # the stump of a branch and two cushions of moss
        stub = Skin([(-262, -8, 150, 0, 0), (-262, -10, 158, 30, 30), (-268, -30, 188, 23, 23), (-277, -50, 214, 20, 20), (-279, -54, 219, 17, 17), (-279.5, -55, 220, 0, 0)])

        def branch(s):
            c = mix("937a62", "6f5946", 0.5 + 0.5 * grain(s.u * 9, 3))
            return mix(mix(c, "8aa04a", soft(s.v, 0.4, 0.15)), "dcbd8d", soft(s.v, 0.86, 0.9))

        self.tile("stub", (350, 120, 60, 90), branch, 235, stub)
        self.add(stub, (6, 5), (8, 6), "stub", "root")
        self.tile("moss", (410, 120, 60, 60), lambda u, t: mix("6c8a40", "a5b65a", soft(t + 0.12 * grain(u * 14, 2), 0.35, 0.85)), 240)
        for x, y, z, r, h in ((352, 12, 166, 40, 30), (318, -26, 162, 27, 24), (-362, 16, 164, 33, 27)):
            self.ball((x, y, z), (r, r * 0.8, h), (5, 4), (9, 6), "moss", "root")

    # --- one turtle ------------------------------------------------------------------------------------------

    def turtle(self, who):
        self.frame = self.places[who]
        body = self.bone("turtle_" + who, (0, 0, 30))
        neck = self.bone("neck_" + who, (0, 100, 38), body)
        head = self.bone("head_" + who, (0, 150, 94), neck)
        self.add(self.top, (13, 7), (20, 12), "shell", body)

        def reach(s):
            up, on = soft(s.v, 0.1, 0.3), soft(s.v, 0.34, 0.52)
            return {body: 1 - up, neck: up * (1 - on), head: up * on}

        self.add(self.head, (13, 8), (12, 8), "head", reach)
        for side, label in SIDES:
            lid = self.bone(f"blink_{who}.{label}", self.eye_spot.p.reshape(3) * [side, 1, 1], head)
            self.eye(self.eye_spot, 13.5, lid, side, look=(0.35, 0.1), rows=(6, 4), sides=(10, 7))
        front = [(52, 74, 29, 0, 0), (62, 82, 28, 29, 20), (90, 102, 14, 26, 18), (108, 114, -6, 20, 14), (117, 121, -23, 27, 11), (122, 125, -37, 31, 8), (124, 127, -44, 22, 5), (124.5, 127.5, -46, 0, 0)]
        hind = [(50, -84, 30, 0, 0), (62, -97, 30, 31, 22), (86, -126, 27, 27, 19), (101, -148, 29, 20, 14), (110, -167, 34, 28, 11), (116, -184, 39, 33, 8), (119, -193, 42, 24, 5), (119.5, -195, 42.5, 0, 0)]
        for name, keys, across in (("front", front, (0.5, -0.86, 0)), ("hind", hind, (0.55, 0.2, 0.8))):
            limb = Skin(keys, across=across)
            limb.calm = 0.12
            if name not in self.paint.uv:
                self.tile(name, dict(front=(350, 0, 80, 120), hind=(430, 0, 80, 120))[name], self.limb, 215, limb)
            for side, label in SIDES:
                bone = self.bone(f"{name}_{who}.{label}", vec(*keys[1][:3]) * [side, 1, 1], body)
                self.add(limb, (8, 6), (10, 7), name, bone, side)
                # five small claws at the edge of the web
                end, before = vec(*keys[-2][:3]), vec(*keys[-4][:3])
                along, over = norm(end - before), norm(vec(*across))
                for k in (-2, -1, 0, 1, 2):
                    root = end + over * k * 9.5 - along * (4 + 1.7 * k * k)
                    claw = [(*root, 5, 4), (*(root + (along + over * 0.06 * k) * 12 - vec(0, 0, 1.5)), 0, 0)]
                    self.add(Skin(claw, across=across), [0.0, 1.0], 4, "claw", bone, side)
        tail = Skin([(0, -128, 26, 0, 0), (0, -138, 25, 11, 9), (0, -160, 20, 6.5, 6), (0, -182, 13, 0, 0)])
        if "tail" not in self.paint.uv:
            self.tile("tail", (470, 120, 42, 60), lambda u, t: mix("5d6238", "ecd069", soft(np.abs(u - 0.5), 0.12, 0.05) * 0.8), 215)
        self.add(tail, (5, 4), (6, 5), "tail", self.bone("tail_" + who, (0, -134, 26), body))
        self.frame = None

    @property
    def eye_spot(self):
        return self.head.at(0.585, np.interp(6.85, range(len(self.neck)), self.head.knots))

    def scutes(self, s):
        """The shell as on a slider: five plates down the middle, four each side with an upright yellow bar, a marked rim."""
        x, y, z = np.abs(s.x), s.y, s.z
        way = np.arctan2(x / 108, y / 140)  # 0 front .. pi back
        c = mix("5f5733", "403c29", soft(z, 104, 44))
        ridge = 33 + 6 * np.cos(tau * (y - 2) / 52)
        middle = x < ridge
        rows_middle = np.min([np.abs(y - q) for q in (80, 28, -24, -76)], axis=0)
        slant = y + 0.12 * (x - 33) * np.sign(y)
        rows_side = np.min([np.abs(slant - q) for q in (54, 2, -50)], axis=0)
        rim = 47.0
        plate = np.where(z > rim, np.minimum(np.where(middle, rows_middle, rows_side), np.minimum(np.abs(x - ridge), (z - rim) * 1.2)), 99.0)
        step = pi / 12
        off = np.abs((way / step) % 1 - 0.5) * step * 125  # mm from the middle of a rim plate
        plate = np.where(z <= rim, np.minimum((step * 62.5 - off), (rim - z) * 1.1), plate)
        c = mix(c, "7a7044", soft(plate, 6, 15) * 0.55)
        # the yellow bars, each a little bent and unlike its neighbor
        gold = "e9c254"
        bars_ = np.min([np.abs(slant - q - 2.5 * np.sin(x / 9 + q)) - w for q, w in ((82, 3.4), (28, 4.4), (-24, 4.2), (-78, 3.6))], axis=0)
        c = mix(c, gold, soft(bars_, 1.2, -1.2) * (~middle) * soft(z, rim, rim + 5) * soft(x, ridge + 3, ridge + 11) * 0.95)
        c = mix(c, gold, soft(np.abs(x - 15 - 3 * np.sin(y / 11)) - 1.3, 1, -1) * middle * soft(rows_middle, 5, 10) * 0.55)
        c = mix(c, gold, soft(off, 5.2, 3.2) * between(z, 25, rim - 3, 3) * 0.95)
        c = mix(c, "2b281f", soft(plate, 2.6, 0.8) * soft(z, 21, 25) * 0.9)
        # below the rim: the yellow belly with a dark smudge on each plate
        belly = mix("f1cf62", "e0ab4a", soft(z, 12, 3) * 0.5)
        belly = mix(belly, "57502f", soft(np.hypot((off - 0) / 9, (z - 18) / 5.5), 1.0, 0.6) * 0.8)
        return mix(belly, c, soft(z, 22, 26))

    def face(self, s):
        ex, ey, ez = self.eye_spot.p.reshape(3)
        c = mix("66703f", "4b5432", soft(s.u, 0.5, 0.95))
        c = mix(c, "f0d678", soft(s.u, 0.34, 0.22))  # chin and throat
        gold = "f2ce52"
        for u, wide in ((0.36, 0.028), (0.53, 0.03), (0.7, 0.026)):  # stripes along the neck
            line = u + 0.02 * np.sin(s.v * 20 + 9 * u)
            c = mix(c, gold, soft(np.abs(s.u - line) - wide, 0.012, -0.012) * soft(s.v, 0.5, 0.42) * 0.9)
        # the mark a slider is known by: a yellow patch behind the eye, down to the throat
        patch = [(ex - 5, ey - 17, ez + 13, 0.7), (ex + 0, ey - 25, ez + 1, 1.25), (ex - 3, ey - 26, ez - 17, 1.15), (ex - 13, ey - 20, ez - 33, 0.9)]
        c = mix(c, gold, stroke(s, patch, 6.6, 1.6))
        c = mix(c, gold, stroke(s, [(4, 250, 110, 0.6), (14, 240, 122, 0.8), (17, 222, 141, 0.9), (15, 196, 151, 0.5)], 2.2, 1.4) * 0.8)
        c = mix(c, "ef9e72", dab(s, (ex + 2, ey + 3, ez - 21), (15, 13, 8), 0.1) * 0.55)
        smile = [(0, 253, 100, 1), (13, 246, 98.5, 1), (27, 232, 98, 1), (36, 215, 102, 0.9), (39, 207, 107, 0.4)]
        c = mix(c, "4a3326", stroke(s, smile, 1.5, 1.2) * 0.9)
        return mix(c, "3b3a28", dab(s, (5, 253, 110), (2.4, 5, 2.2), 0.3) * 0.9)

    def limb(self, s):
        c = mix("66703f", "4b5432", soft(s.v, 0.2, 0.9))
        line = np.abs(s.u - 0.5 - 0.06 * np.sin(s.v * 9)) - 0.045
        c = mix(c, "f2ce52", soft(line, 0.02, -0.02) * soft(s.v, 0.66, 0.6))
        c = mix(c, "f2ce52", soft(np.abs(s.u - 0.16) - 0.04, 0.02, -0.02) * soft(s.v, 0.6, 0.5) * 0.8)
        # the web: darker between five toes
        toes = np.abs((np.sin(pi * s.turn) * 2.6 + 0.5) % 1 - 0.5)
        return mix(c, "394029", soft(toes, 0.3, 0.46) * soft(s.v, 0.66, 0.78) * 0.75)

    # --- clips -----------------------------------------------------------------------------------------------

    def set(self, p, who, yaw=0.0, nod=0.0, tilt=0.0, reach=0.0, shut=0.0, legs=(0, 0, 0, 0), wag=0.0):
        """Head and legs of one turtle. reach > 0 stretches the neck, < 0 draws it in."""
        p.frame = self.places[who]
        p.turn("neck_" + who, x=14 * reach, z=0.35 * yaw)
        p.move("neck_" + who, y=(8 if reach > 0 else 34) * reach, z=(5 if reach > 0 else 6) * reach)
        p.turn("head_" + who, x=nod - 8 * reach, z=0.65 * yaw)
        p.turn("head_" + who, y=tilt)
        for (name, label), kick in zip((("front", "L"), ("front", "R"), ("hind", "L"), ("hind", "R")), legs):
            side = 1 if label == "L" else -1
            if name == "front":
                p.turn(f"front_{who}.{label}", x=-0.7 * kick, z=side * -kick)
            else:
                p.turn(f"hind_{who}.{label}", x=-0.5 * kick, z=side * kick)
        p.turn("tail_" + who, z=wag)
        for _, label in SIDES:
            p.size(f"blink_{who}.{label}", 1, 1, 1 - 0.93 * min(shut, 1))
        p.frame = None

    def bask(self, p, t):
        """Sun on the shell: necks stretch, a hind foot kicks, and once the big one looks up at who is sitting on it."""
        def stretch(a, b):
            return ease((t - a) / 1.0) * (1 - ease((t - b) / 1.0))

        breath = sin(tau * t * 4 / 12)
        sun = stretch(1.2, 4.0)
        kicks = sum(bump(t, at, 0.42) for at in (2.1, 2.55, 9.2))
        yaw, nod, tilt = (hold(t, [(k[0], k[i]) for k in ((5.0, 26, 0, 0), (6.5, -52, 13, -10), (8.6, 12, -4, 0), (10.8, 0, 0, 0))], 0.4, 12) for i in (1, 2, 3))
        blink = max(bump(t, at, 0.16) for at in (0.7, 5.2, 6.8, 8.9, 11.1))
        p.size("turtle_a", 1 + 0.006 * breath, 1, 1 + 0.008 * breath)
        self.set(p, "a", yaw, nod + 13 * sun, tilt, sun, max(0.62 * sun, blink), (0, 0, 0, 34 * kicks), 16 * kicks * sin(tau * t * 3))
        breath = sin(tau * t * 5 / 12 + 1)
        sun = stretch(9.2, 10.6)
        pats = bump(t, 7.05, 0.3) + bump(t, 7.4, 0.3)
        yaw, nod, tilt = (hold(t, [(k[0], k[i]) for k in ((0.9, -28, 4, 0), (3.1, 24, 0, 9), (6.7, 10, -26, 6), (8.4, 0, 0, 0))], 0.32, 12) for i in (1, 2, 3))
        blink = max(bump(t, at, 0.16) for at in (1.6, 3.3, 6.0, 8.1))
        p.size("turtle_b", 1 + 0.007 * breath, 1, 1 + 0.009 * breath)
        kick = bump(t, 4.6, 0.4) + bump(t, 5.0, 0.4)
        self.set(p, "b", yaw, nod + 12 * sun, tilt, 0.25 + 0.75 * sun, max(0.62 * sun, blink), (22 * pats, 0, 30 * kick, 0), 12 * kick)

    def slide(self, p, t):
        """At a footstep the small one slips off behind the log, the big one follows over the front. Then the log is empty."""
        def path(points, u):
            u = np.clip(u, 0, 1) * (len(points) - 1)
            i = min(int(u), len(points) - 2)
            before, a, b, after = (vec(*points[int(np.clip(k, 0, len(points) - 1))]) for k in (i - 1, i, i + 1, i + 2))
            f = u - i
            return 0.5 * (2 * a + (b - before) * f + (2 * before - 5 * a + 4 * b - after) * f**2 + (3 * a - before - 3 * b + after) * f**3)

        for who, start, points in (  # x, y, z, nose up, roll
            ("b", 0.22, [(0, 0, 0, 0, 0), (-14, -46, 6, 2, 16), (-26, -112, -40, -8, 40), (-32, -150, -190, -26, 62), (-34, -165, -420, -30, 70)]),
            ("a", 0.62, [(0, 0, 0, 0, 0), (34, 52, 6, -4, 0), (60, 132, -26, -30, -10), (74, 192, -190, -58, -14), (80, 212, -440, -66, -14)]),
        ):
            u = np.clip((t - start) / 0.95, 0, 1) ** 1.35
            x, y, z, up, roll = path(points, u)
            p.move("turtle_" + who, x, y, z)
            p.frame = self.places[who]
            p.turn("turtle_" + who, x=up, y=roll)
            p.frame = None
            p.size("turtle_" + who, NOTHING if u >= 1 else 1)
            alarm = ease(t / 0.14) * (1 - 0.6 * ease((t - start - 0.2) / 0.3))
            row = 30 * sin(tau * (t - start) * 3.2) * (0 < u < 1)
            self.set(p, who, reach=-0.8 * alarm + (0.25 * (1 - ease(t / 0.14)) if who == "b" else 0), nod=6 * alarm, legs=(row, -row, -row, row))


# --- butterflies -----------------------------------------------------------------------------------------


class Butterfly(Animal):
    """A round little body and four wings with a belly to them. The outlines are those of a right wing, x outwards, y to the
    front; everything on the wings is painted. Clips: flutter (a few beats, a short glide) and rest (sitting, wings slowly)."""

    fore, hind = [], []  # outlines
    margin = {}  # wing -> (first, last) point of its outer edge
    hinge = 4.5
    beats, hz, glide = 6, 6.0, 0.5
    trunk = [  # tail to nose: y, z, half width, depth below, depth above
        (-39, 7.5, 0, 0, 0),
        (-35, 7.8, 4.2, 3.8, 3.8),
        (-22, 8.6, 6.6, 5.8, 6),
        (-9, 9.4, 5.6, 5, 5.4),
        (0, 10.4, 8.2, 7.4, 8.4),
        (9, 10.8, 8.6, 7.8, 8.8),
        (16, 10.4, 6.6, 6, 6.6),
        (23, 10.2, 9.2, 8.2, 8.6),
        (30, 9.6, 7.4, 6.4, 6.6),
        (35, 9, 0, 0, 0),
    ]

    def __init__(self, lod=False):
        super().__init__(self.key, lod)
        self.bone("body", (0, 0, 10))
        self.bone("head", (0, 16, 10.4), "body")
        trunk = Skin([(0, *k) for k in self.trunk])
        self.tile("body", (0, 0, 90, 150), self.fur, 235, trunk)

        def links(s):
            on = soft(s.y, 14, 19)
            return {"body": 1 - on, "head": on}

        self.add(trunk, 11, 9, "body", links)
        spot = trunk.at(0.46, np.interp(7.35, range(len(self.trunk)), trunk.knots))
        self.tile("feeler", (90, 0, 30, 60), lambda u, t: mix("2c2226", self.club, soft(t, 0.84, 0.92)), 215)
        for side, label in SIDES:
            self.eye(spot, 5.6, "head", side, tall=1.1, look=(0.5, 0.35), rows=(5, 5), sides=(8, 8))
            feeler = [(3, 29, 14, 0, 0), (3.2, 30, 15, 0.9, 0.9), (8, 41, 24, 0.75, 0.75), (14, 51, 29, 0.8, 0.8), (17, 55, 30, 1.9, 1.7), (19, 58, 30, 0, 0)]
            self.add(Skin(feeler), 6, 4, "feeler", "head", side)
        half = max(x for x, _ in self.fore + self.hind) + 2
        ys = [y for _, y in self.fore + self.hind]
        self.window = (0.0, max(ys) + 2, half, max(ys) - min(ys) + 4)  # left, top, width, height in mm
        k = min(196 / half, 440 / self.window[3])
        size = int(half * k), int(self.window[3] * k)
        for i, face in enumerate(("top", "below")):
            self.wing_tile(face, (120 + i * 196, 0, *size), face == "below")
        for side, label in SIDES:
            wing = self.bone("wing." + label, (self.hinge * side, 3, 13), "body")
            back = self.bone("hind." + label, (self.hinge * side, -2, 12), wing)
            self.sheet(self.fore, wing, side, 13.0)
            self.sheet(self.hind, back, side, 11.6)
        rest = self.beats / self.hz + self.glide
        self.clip("flutter", round(rest * 60) / 60, self.flutter, fps=60)
        self.clip("rest", 6.0, self.rest_clip)

    def wing_tile(self, key, rect, below):
        """Paint a wing window: fn gets places in millimetres on the wing."""
        left, top, wide, high = self.window

        def paint(u, t):
            x, y = left + u * wide, top - t * high
            flat = Spot(np.stack([x, y, x * 0], -1), None, u, t, u)
            return self.pattern(flat, below)

        self.tile(key, rect, paint, 225)

    def sheet(self, outline, bone, side, z):
        """One wing: an upper and a lower sheet that meet at the edge and swell a little in between."""
        ring = np.array(outline, float)
        n = len(ring)
        middle = ring.mean(0) * 0.55 + ring[0] * 0.45
        left, top, wide, high = self.window
        out = norm(ring - middle)
        for face, up in (("top", 1), ("below", -1)):
            origin, span = self.paint.uv[face]
            xy = np.concatenate([[middle], ring])
            p = np.column_stack([xy[:, 0] * side, xy[:, 1], np.full(n + 1, z)])
            p[0, 2] += 1.7 * up
            normal = np.column_stack([np.concatenate([[[0, 0]], out * 0.45]) * [side, 1], np.full(n + 1, float(up))])
            uv = origin + span * np.column_stack([(xy[:, 0] - left) / wide, (top - xy[:, 1]) / high])
            faces = np.array([(0, 1 + i, 1 + (i + 1) % n) for i in range(n)])
            a, b, c = p[faces].transpose(1, 0, 2)
            if (np.cross(b - a, c - a)[:, 2].sum() > 0) != (up == 1):
                faces = faces[:, ::-1]
            self.points.append(p)
            self.normals.append(norm(normal))
            self.uv.append(uv)
            self.links.append((bone, n + 1))
            self.faces.extend(map(tuple, faces + self.count))
            self.count += n + 1

    # --- brushes on a wing -----------------------------------------------------------------------------------

    def edge(self, s, points):
        """Distance in mm from a line of points."""
        best = np.full(s.x.shape, 1e9)
        q = np.stack([s.x, s.y], -1)
        for a, b in zip(points, points[1:]):
            a, b = vec(*a), vec(*b)
            t = np.clip((q - a) @ (b - a) / ((b - a) @ (b - a)), 0, 1)
            best = np.minimum(best, np.linalg.norm(q - a - t[..., None] * (b - a), axis=-1))
        return best

    def beads(self, s, points, inside, every, radius, first=0.5, squash=1.0):
        """Dots in a row, `inside` mm from a line of points."""
        points = np.array(points, float)
        d = np.linalg.norm(np.diff(points, axis=0), axis=1)
        run = np.concatenate([[0], np.cumsum(d)])
        out = np.full(s.x.shape, 0.0)
        middle = points.mean(0) * 0.3
        for at in np.arange(first * every, run[-1], every):
            c = np.array([np.interp(at, run, points[:, i]) for i in (0, 1)])
            t = norm(np.array([np.interp(min(at + 1, run[-1]), run, points[:, i]) - np.interp(max(at - 1, 0), run, points[:, i]) for i in (0, 1)]))
            n = np.array([-t[1], t[0]])
            n = n if n @ (middle - c) > 0 else -n
            c = c + n * inside
            x, y = s.x - c[0], s.y - c[1]
            r = np.hypot((x * t[0] + y * t[1]) / squash, x * n[0] + y * n[1])
            out = np.maximum(out, soft(r, radius + 0.35, radius - 0.35))
        return out

    # --- clips -----------------------------------------------------------------------------------------------

    def wings(self, p, lift, lag, sweep=0.0):
        for side, label in SIDES:
            p.turn("wing." + label, y=-side * lift, z=side * sweep)
            p.turn("hind." + label, y=-side * (lag - lift), z=-side * sweep * 0.6)

    def flutter(self, p, t):
        whole = round((self.beats / self.hz + self.glide) * 60) / 60
        beating = self.beats / self.hz

        def lift(t):
            t = t % whole
            on = 1 - ease((t - beating) / 0.09) * (1 - ease((t - whole + 0.09) / 0.09))
            soar = 30 - 16 * np.clip((t - beating) / self.glide, 0, 1)
            return soar + (20 + 54 * cos(tau * self.hz * min(t, beating)) - soar) * on

        now, late = lift(t), lift(t - 0.008)
        a = tau * self.hz * t if t < beating else 0.0
        p.move("body", z=8 - 0.11 * now, y=1.5 * sin(tau * t / whole))
        p.turn("body", x=10 - 0.13 * now, y=7 * sin(tau * t / whole), z=5 * sin(tau * t / whole + 1))
        p.turn("head", x=-6 + 0.08 * now)
        self.wings(p, now, late, sweep=4 * sin(a))

    def rest_clip(self, p, t):
        """On a flower: the wings close and open like a slow breath, twice with a little shiver."""
        slow = 0.5 + 0.5 * cos(tau * t * 2 / 6)
        lift = 12 + 66 * ease(slow) + 5 * sin(tau * t * 9) * bump(t, 1.1, 0.7) + 4 * sin(tau * t * 9) * bump(t, 4.4, 0.6)
        p.move("body", y=0, z=0.5 * slow)
        p.turn("body", x=6 + 2 * slow, z=3 * sin(tau * t / 6))
        p.turn("head", x=-4 * slow, z=10 * sin(tau * t / 6) * bump(t, 2.0, 2.6))
        self.wings(p, lift, lift * 0.97 + 1)


class Monarch(Butterfly):
    key = "butterfly_monarch"
    club = "e99a4a"
    fore = [(4, 2), (4, 10), (13, 19), (26, 28.5), (40, 36), (53, 41.5), (61, 42), (66, 38), (67, 31.5), (64, 22), (59.5, 11), (57, 1), (54, -7), (48, -9.5), (36, -7), (20, -3)]
    hind = [(4, 4), (18, 3.5), (34, -1), (47, -6), (53, -15), (53.5, -26), (49, -37), (40, -46), (29, -50), (18, -47), (10, -38), (5, -24), (3.5, -9)]
    ways = [  # veins: fore wing, then hind wing
        [(5, 8), (20, 18.5), (34, 24)], [(6, 4), (20, 7), (32, 11)], [(34, 24), (36.5, 17.5), (32, 11)],
        [(34, 24), (57, 39)], [(35.5, 21), (64, 31)], [(36.5, 17.5), (62, 20)], [(35, 14), (58, 9)], [(32, 11), (55, -2)], [(20, 7), (48, -8)],
        [(6, 0), (18, -5), (29, -10)], [(6, -5), (14, -15), (22, -23)], [(29, -10), (28, -18), (22, -23)],
        [(29, -10), (49, -9)], [(29, -14), (53, -21)], [(28, -18), (50, -34)], [(25, -21), (41, -44)], [(22, -23), (29, -49)], [(14, -15), (17, -45)],
    ]

    def fur(self, s):
        c = mix("2b2228", "3d3138", soft(s.u, 0.4, 0.9))
        for y in (-29, -21, -13):  # pale spots down the sides
            c = mix(c, "f6e7cd", soft(np.hypot(s.y - y, (s.u - 0.5) * 16), 2.0, 1.2) * 0.75)
        for x, y in ((3, 12), (5.5, 5), (3.2, -2), (4.4, 24), (6.5, 19)):
            c = mix(c, "fbf0da", soft(np.hypot(np.abs(s.x) - x, s.y - y), 1.7, 1.0) * soft(s.u, 0.35, 0.5))
        return c

    def pattern(self, s, below):
        root = np.hypot(s.x, s.y + 2)
        if below:
            c = mix("eaa458", "f3bd77", soft(root, 14, 60))
        else:
            c = mix("dd6d22", "f0932f", soft(root, 12, 58))
        ink = "2a1f24"
        fore, hind = self.fore, self.hind
        veins = np.min([self.edge(s, w) for w in self.ways], axis=0)
        c = mix(c, ink, soft(veins, 1.15, 0.45))
        outer = np.minimum(self.edge(s, fore[6:14]) - 0.6, self.edge(s, hind[3:11]) - 0.4)
        lead = self.edge(s, fore[1:8]) + 1.2
        c = mix(c, ink, soft(np.minimum(outer - 3.4, lead), 3.4, 2.4))
        # the dark tip with its orange windows
        tip = soft(s.x + 0.9 * (s.y - 30), 47, 50) * (s.y > 12) * soft(s.x, 40, 43)
        c = mix(c, ink, tip)
        for x, y, r in ((47, 33.5, 2.2), (52, 29, 2.0), (55.5, 34.5, 1.7), (56, 24, 1.7)):
            c = mix(c, "f3a24a" if not below else "f6cf9d", soft(np.hypot((s.x - x) / 1.5, (s.y - y) * 1.1 - 0.35 * (s.x - x)), r, r - 0.8))
        white = "fff4e0"
        for line in (fore[6:14], hind[3:11]):
            c = mix(c, white, self.beads(s, line, 2.0, 4.6, 0.95))
            c = mix(c, white, self.beads(s, line, 4.7, 4.6, 1.15, first=1.0))
        return c


class Swallowtail(Butterfly):
    key = "butterfly_swallowtail"
    club = "3a2c30"
    beats, hz, glide = 5, 4.6, 0.85
    fore = [(4, 2), (4, 10), (14, 21), (28, 33), (44, 44), (60, 52), (72, 54.5), (78.5, 51), (79.5, 44), (76, 32), (71, 18), (67, 4), (63, -7), (56, -10), (40, -7), (20, -2)]
    hind = [(4, 4), (20, 3), (40, -3), (55, -9), (61, -19), (62, -30), (58.5, -40), (54, -48), (54, -58), (55, -68), (51.5, -74), (46.5, -71), (45, -60), (40, -57), (30, -58), (18, -50), (10, -36), (5, -18)]

    def fur(self, s):
        c = mix("f6d863", "e7b941", soft(s.u, 0.1, 0.5))
        c = mix(c, "2c2328", soft(np.abs(s.x) - 3.4, 0.6, -0.6) * soft(s.u, 0.5, 0.6))  # the dark line down the back
        return mix(c, "2c2328", soft(np.abs(s.u - 0.36) - 0.05, 0.03, -0.03) * soft(s.y, -4, -9) * 0.85)

    def pattern(self, s, below):
        root = np.hypot(s.x, s.y + 2)
        c = mix("fae38a", "f6cb3c", soft(root, 8, 55))
        if below:
            c = mix(c, "fbeaa8", 0.55)
        ink = "2a2027"
        fore, hind = self.fore, self.hind
        # four tiger stripes; the first runs on over the hind wing to the tail
        stripes = [
            ([(13, 22), (13, 8), (15, -8), (22, -26), (35, -46)], 2.4), ([(28, 34), (27, 20), (29, 9)], 2.3),
            ([(43, 45), (42, 31), (43, 20)], 2.3), ([(56, 51), (55, 41), (55, 33)], 2.1),
        ]
        for line, wide in stripes:
            c = mix(c, ink, soft(self.edge(s, line) - wide, 0.7, -0.5))
        veins = [[(29, 9), (63, 2)], [(43, 20), (70, 14)], [(43, 27), (74, 26)], [(55, 37), (77, 40)], [(28, -9), (58, -16)], [(30, -16), (60, -30)], [(32, -24), (55, -44)]]
        c = mix(c, ink, soft(np.min([self.edge(s, w) for w in veins], axis=0), 0.95, 0.35) * 0.8)
        lead = self.edge(s, fore[1:8]) + 0.4
        out_fore, out_hind = self.edge(s, fore[7:14]), self.edge(s, hind[3:16])
        front = s.y > -8.5 - 0.02 * s.x
        c = mix(c, ink, soft(np.minimum(np.where(front | (s.x > 62.5), out_fore, 99) - 5.0, lead), 2.6, 1.6))
        c = mix(c, ink, soft(np.where(front, 99, out_hind) - 8.2, 1.2, -0.6))
        c = mix(c, ink, soft(self.edge(s, hind[8:12]) - 7, 1, -1) * (s.y < -52))
        c = mix(c, ink, soft(self.edge(s, [(4, -2), (6, -18), (11, -36), (18, -48)]) - 1.6, 0.6, -0.6))
        gold = "fbdc62"
        c = mix(c, gold, self.beads(s, fore[7:14], 3.4, 7.4, 1.6, squash=1.5) * front)
        moons = self.beads(s, hind[3:8], 2.6, 8.0, 1.7, squash=1.6)
        c = mix(c, gold, moons * ~front)
        blue = self.beads(s, hind[3:8], 7.2, 8.0, 2.0, squash=1.5) + self.beads(s, hind[12:16], 5.6, 8.0, 2.1, squash=1.4)
        c = mix(c, "6f9fd8", np.minimum(blue, 1) * ~front * 0.95)
        for x, y in ((25, -52), (54, -12.5)):  # the two orange spots
            c = mix(c, "ec8a3c", soft(np.hypot((s.x - x) / 1.25, s.y - y), 3.2, 2.0) * ~front)
        return c


ANIMALS = {c.key: c for c in (Cardinal, BlueJay, Mockingbird, CarolinaWren, Heron, Turtles, Monarch, Swallowtail)}


def build(folder, names):
    folder.mkdir(parents=True, exist_ok=True)
    for name in names or ANIMALS:
        for lod in (False, True) if issubclass(ANIMALS[name], Bird) else (False,):
            ANIMALS[name](lod).save(folder)


if __name__ == "__main__":
    cli = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    cli.add_argument("folder", type=Path)
    cli.add_argument("names", nargs="*", choices=[[], *ANIMALS])
    args = cli.parse_args()
    build(args.folder, args.names)
