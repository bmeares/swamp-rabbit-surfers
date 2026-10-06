"""Stylised people (A Short Hike / Sable direction) rebuilt on the EXISTING rigs and clips.

blender -b -P assets-src/npc/build_npc_stylised.py -- [target ...]     (no targets = all)

Targets: the ten NPC variant libraries (<body>_<sex>, child, elder) and their _lod1, the four legacy
bodies (slim/average/athletic/sturdy) and the five rider outfits (+_lod1). For each target the current
glb is imported (armature, bone rests and every action kept exactly), every mesh is deleted and new
meshes are generated from the rest bone positions, then the glb is re-exported under the same name.

Style rules (docs/CHECKPOINT-npc.md): heads ~1:6.5 of height, rounded simple forms, face = two dark
oval eyes with a small highlight, small brows, a simple smile, blush; no nose/teeth/eye whites. Skin and
hair are flat colours with one soft shade step (down-facing loops sample the shade half of a swatch).
Clothes are clean colour blocks with crisp trim bands. Skin and cloth share analytic bone-chain weights
(same function of position), so garments follow the body and nothing pokes through.

NPC libraries keep the content.gd contract: `body` + face_* / hair_* / outfit_* alternatives, material
npc_atlas, COLOR_0 masks R outfit tint, G skin tint, B hair tint (palettes in the sidecar json).
Legacy bodies are one `body` mesh with authored skin/hair (content.gd leaves skin/hair tints white for
them) and an R mask on the main garment. Riders are one mesh `rider_<outfit>`, authored colours, no masks.
"""
import bpy, bmesh, sys, os, json, math, hashlib, random
from mathutils import Vector, Matrix
from mathutils.bvhtree import BVHTree

REPO = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
NPC_DIR = os.path.join(REPO, "game/assets/v2/npc")
RIDER_DIR = os.path.join(REPO, "game/assets/v2/rider")
SRC_NPC = os.path.join(REPO, "assets-src/npc")
SRC_RIDER = os.path.join(REPO, "assets-src/rider")
ORIG = os.path.join(SRC_NPC, "codex_original")  # Codex's delivered glbs: the rig, rests and clips are read from here

BODIES = ["slim", "average", "athletic", "sturdy"]
LIB_TARGETS = ["%s_%s" % (b, s) for b in BODIES for s in ["male", "female"]] + ["child", "elder"]
LEGACY = BODIES[:]
RIDERS = ["casual", "cycling", "furman", "jogger", "skater"]

OUTFITS = ["casual", "cycling", "hoodie", "business", "sundress", "uniform",
           "furman", "barista", "gardener", "trolley", "biketaxi", "runner"]
HAIRS = ["crop", "curls", "ponytail", "bob", "long", "bald", "cap", "bun", "afro"]

SKIN_PALETTE = ["#F7D9C4", "#EDC3A2", "#D9A377", "#BC7F55", "#94603D", "#6E4128", "#4C2B1A"]
HAIR_PALETTE = ["#1F1712", "#3F2A1D", "#6E4527", "#9C4E2B", "#D9B66E", "#BAB6B0"]  # last = senior grey

# ----------------------------------------------------------------------------------------------
# palette atlas: 16 x 16 swatches of 64 px; left half light, right half the soft shade step
GRID = 16
ATLAS = 1024


def hex3(h):
    h = h.lstrip("#")
    return [int(h[i:i + 2], 16) / 255.0 for i in (0, 2, 4)]


class Palette:
    def __init__(self):
        self.keys = []

    def sw(self, hexc, kind="cloth"):
        k = (hexc.upper(), kind)
        if k not in self.keys:
            self.keys.append(k)
            assert len(self.keys) <= GRID * GRID, "palette full"
        return self.keys.index(k)

    def uv(self, idx, shade):
        cx, cy = idx % GRID, idx // GRID
        u = (cx + (0.75 if shade else 0.25)) / GRID
        v = 1.0 - (cy + 0.5) / GRID
        return (u, v)

    def image(self, path):
        import numpy as np
        px = np.zeros((ATLAS, ATLAS, 4), dtype=np.float32)
        px[..., 3] = 1.0
        cell = ATLAS // GRID
        for i, (hexc, kind) in enumerate(self.keys):
            c = hex3(hexc)
            if kind == "skin":
                s = [c[0] * 0.93, c[1] * 0.84, c[2] * 0.83]
            elif kind == "hair":
                s = [c[0] * 0.80, c[1] * 0.78, c[2] * 0.84]
            elif kind == "flat":
                s = c
            else:
                s = [c[0] * 0.84, c[1] * 0.83, c[2] * 0.90]
            cx, cy = i % GRID, i // GRID
            y0 = ATLAS - (cy + 1) * cell  # numpy rows bottom-up in blender images
            px[y0:y0 + cell, cx * cell:cx * cell + cell // 2, :3] = c
            px[y0:y0 + cell, cx * cell + cell // 2:(cx + 1) * cell, :3] = s
        img = bpy.data.images.new(os.path.basename(path), ATLAS, ATLAS, alpha=False)
        img.colorspace_settings.name = "sRGB"
        img.pixels.foreach_set(px.ravel())
        img.filepath_raw = path
        img.file_format = "PNG"
        img.save()
        return img


def orm_image(path):
    img = bpy.data.images.new(os.path.basename(path), 64, 64, alpha=False)
    img.colorspace_settings.name = "Non-Color"
    img.pixels.foreach_set([1.0, 0.86, 0.0, 1.0] * 64 * 64)  # AO 1, roughness 0.86, metallic 0
    img.filepath_raw = path
    img.file_format = "PNG"
    img.save()
    return img


# ----------------------------------------------------------------------------------------------
# geometry accumulation
def smooth(a, b, x):
    if b == a:
        return 1.0 if x >= b else 0.0
    t = max(0.0, min(1.0, (x - a) / (b - a)))
    return t * t * (3 - 2 * t)


class Part:
    """verts + faces with per-vertex weights / mask and per-face swatch index."""

    def __init__(self):
        self.v, self.w, self.m, self.f, self.fs = [], [], [], [], []

    def add_v(self, p, w, m):
        self.v.append(Vector(p))
        self.w.append(w)
        self.m.append(m)
        return len(self.v) - 1

    def add_f(self, idx, sw):
        self.f.append(tuple(idx))
        self.fs.append(sw)

    def extend(self, o):
        base = len(self.v)
        self.v += o.v
        self.w += o.w
        self.m += o.m
        self.f += [tuple(i + base for i in f) for f in o.f]
        self.fs += o.fs

    def tris(self):
        return sum(len(f) - 2 for f in self.f)


def grid_surface(part, pts, wfn, mask, swfn, closed=True, pole0=None, pole1=None):
    """pts[row][col] rings; faces between rows; optional poles (point) before row 0 / after last row.
    swfn(row, col) -> swatch for the quad from row to row+1 (row -1 = pole0 fan, row R-1 = pole1 fan)."""
    R, C = len(pts), len(pts[0])
    ids = [[part.add_v(p, wfn(p), mask) for p in row] for row in pts]
    cc = C if closed else C - 1
    for r in range(R - 1):
        for c in range(cc):
            c2 = (c + 1) % C
            part.add_f((ids[r][c], ids[r][c2], ids[r + 1][c2], ids[r + 1][c]), swfn(r, c))
    if pole0 is not None:
        p0 = part.add_v(pole0, wfn(pole0), mask)
        for c in range(cc):
            part.add_f((p0, ids[0][(c + 1) % C], ids[0][c]), swfn(-1, c))
    if pole1 is not None:
        p1 = part.add_v(pole1, wfn(pole1), mask)
        for c in range(cc):
            part.add_f((ids[-1][c], ids[-1][(c + 1) % C], p1), swfn(R - 1, c))
    return ids


def se(c, e):  # superellipse signed power
    return math.copysign(abs(c) ** (2.0 / e), c)


def ellipsoid(part, c, rx, ry, rz, nu, nv, wfn, mask, sw, frame=None, e=2.0, deform=None, swfn=None):
    frame = frame or Matrix.Identity(3)
    rows = []
    for j in range(1, nv):
        el = -math.pi / 2 + math.pi * j / nv
        row = []
        for i in range(nu):
            az = 2 * math.pi * i / nu
            x, y, z = se(math.sin(az), e) * math.cos(el) ** (2 / e), se(math.cos(az), e) * math.cos(el) ** (2 / e), math.sin(el)
            q = Vector((x * rx, y * ry, z * rz))
            if deform:
                q = deform(q)
            row.append(c + frame @ q)
        rows.append(row)
    p0 = c + frame @ (deform(Vector((0, 0, -rz))) if deform else Vector((0, 0, -rz)))
    p1 = c + frame @ (deform(Vector((0, 0, rz))) if deform else Vector((0, 0, rz)))
    grid_surface(part, rows, wfn, mask, swfn or (lambda r, cc: sw), pole0=p0, pole1=p1)


def frame_from(d, hint=Vector((1, 0, 0))):
    """3x3 with columns (ax, ay, d): ax ~ hint orthogonalised, ay = d x ax."""
    d = d.normalized()
    ax = (hint - d * hint.dot(d))
    if ax.length < 1e-4:
        ax = Vector((0, 1, 0)) - d * d.y
    ax.normalize()
    ay = d.cross(ax).normalized()
    return Matrix((ax, ay, d)).transposed()


def tube(part, path, radii, n, wfn, mask, sw, caps=(True, True), hint=Vector((1, 0, 0)), squash=1.0):
    """Tube along a polyline with per-point radius; rounded pole caps."""
    rows = []
    for k, p in enumerate(path):
        d = (path[min(k + 1, len(path) - 1)] - path[max(k - 1, 0)])
        F = frame_from(d, hint)
        r = radii[k]
        rows.append([p + F @ Vector((math.cos(2 * math.pi * i / n) * r, math.sin(2 * math.pi * i / n) * r * squash, 0)) for i in range(n)])
    d0 = (path[0] - path[1]).normalized()
    d1 = (path[-1] - path[-2]).normalized()
    swf = sw if callable(sw) else (lambda r, c: sw)
    grid_surface(part, rows, wfn, mask, swf, pole0=(path[0] + d0 * radii[0] * 0.6) if caps[0] else None,
                 pole1=(path[-1] + d1 * radii[-1] * 0.6) if caps[1] else None)


# ----------------------------------------------------------------------------------------------
# the body model: bone geometry, profiles and weight functions
class Rig:
    def __init__(self, arm, kind, body, sex):
        self.b = {bn.name: (Vector(bn.head_local), Vector(bn.tail_local)) for bn in arm.data.bones}
        self.kind, self.body, self.sex = kind, body, sex
        H = self.b["hips"][0].z
        N = self.b["neck"][0].z
        self.H, self.N = H, N
        self.s = (N - H) / 0.5  # 1.0 adult male rig, 0.94 female, 0.61 child
        self.child = kind == "child"
        self.elder = kind == "elder"
        W = {"slim": 0.84, "average": 1.0, "athletic": 1.08, "sturdy": 1.3}[body]
        D = {"slim": 0.88, "average": 1.0, "athletic": 1.02, "sturdy": 1.36}[body]
        self.W, self.D = W, D
        self.limb = {"slim": 0.9, "average": 1.0, "athletic": 1.1, "sturdy": 1.26}[body] * (0.93 if sex == "female" else 1.0)
        # head: big and round (about 1:6.5 of height for adults, 1:5 child)
        hs = self.s ** 0.28 if self.child else self.s ** 0.6
        self.hs = hs
        hb = self.b["head"][0]
        self.head_c = hb + Vector((0, 0.012 * hs, 0.072 * hs))
        self.head_r = Vector((0.106, 0.108, 0.124)) * hs
        if self.child:
            self.head_c = hb + Vector((0, 0.01, 0.092 * hs))
        self.hunch = 0.05 if self.elder else 0.0

    # ---- torso: keyframes of (f, half width, front depth, back depth, y centre) with f = (z-H)/(N-H)
    def torso_keys(self):
        W, D = self.W, self.D
        fem = self.sex == "female"
        belly = {"sturdy": 0.05, "average": 0.008, "athletic": -0.006, "slim": -0.004}[self.body]
        chest = 0.02 if fem else 0.0
        sh = {"slim": 0.0, "average": 0.0, "athletic": 0.03, "sturdy": 0.0}[self.body] - (0.024 if fem else 0.0)
        hip = 0.026 if fem else 0.0
        waist = -0.014 if fem else 0.0
        k = [
            (-0.24, 0.07, 0.05, 0.05),
            (-0.20, 0.135 + hip, 0.085, 0.09),
            (-0.10, 0.180 + hip, 0.105, 0.115),
            (0.02, 0.188 + hip, 0.112, 0.118),
            (0.18, 0.176 + hip * 0.4, 0.112 + belly, 0.103),
            (0.36, 0.170 + waist, 0.113 + belly * 1.1 + waist * 0.3, 0.100),
            (0.55, 0.178 + sh * 0.5, 0.114 + belly * 0.5 + chest, 0.102),
            (0.72, 0.188 + sh, 0.114 + chest, 0.104),
            (0.86, 0.212 + sh, 0.102, 0.098),
            (0.95, 0.192 + sh * 0.7, 0.086, 0.084),
            (1.00, 0.118, 0.064, 0.066),
            (1.06, 0.062, 0.054, 0.056),
        ]
        s = self.s
        out = []
        for f, hw, df, db in k:
            sc = s if not self.child else s * 1.08
            out.append((f, hw * W * sc, df * D * sc, db * D * sc))
        return out

    def torso_ring(self, f):
        keys = self.torso_keys()
        f = max(keys[0][0], min(keys[-1][0], f))
        for i in range(len(keys) - 1):
            if keys[i][0] <= f <= keys[i + 1][0]:
                break
        a, b = keys[i], keys[i + 1]
        t = (f - a[0]) / (b[0] - a[0])
        # Catmull-Rom on each value for smooth silhouettes
        p0 = keys[max(i - 1, 0)]
        p3 = keys[min(i + 2, len(keys) - 1)]
        vals = []
        for j in (1, 2, 3):
            y0, y1, y2, y3 = p0[j], a[j], b[j], p3[j]
            vals.append(0.5 * ((2 * y1) + (-y0 + y2) * t + (2 * y0 - 5 * y1 + 4 * y2 - y3) * t * t + (-y0 + 3 * y1 - 3 * y2 + y3) * t ** 3))
        z = self.H + f * (self.N - self.H)
        yc = self.hunch * smooth(0.5, 1.0, f) * self.s
        return z, yc, vals[0], vals[1], vals[2]

    def torso_point(self, f, th, off=0.0, e=2.3):
        z, yc, hw, df, db = self.torso_ring(f)
        s, c = math.sin(th), math.cos(th)  # th=0 front (+Y)
        x = se(s, e) * (hw + off)
        y = se(c, e) * ((df if c > 0 else db) + off)
        return Vector((x, y + yc, z))

    def torso_w(self, p):
        f = (p.z - self.H) / (self.N - self.H)
        wn = smooth(0.94, 1.04, f)
        ws = smooth(0.10, 0.34, f) * (1 - wn)
        return {"hips": 1 - ws - wn, "spine": ws, "neck": wn}

    # ---- limbs as bone chains
    def chain(self, side, arm):
        L = "." + side
        return [self.b[n + L] for n in (["upper_arm", "forearm", "hand"] if arm else ["thigh", "shin", "foot"])]

    def chain_names(self, side, arm):
        L = "." + side
        return [n + L for n in (["upper_arm", "forearm", "hand"] if arm else ["thigh", "shin", "foot"])]

    def chain_point(self, side, arm, s):
        """point on the chain at arc length s (s<0 extends backwards along the first bone)"""
        segs = self.chain(side, arm)[:2]
        (a0, a1), (b0, b1) = segs
        l1 = (a1 - a0).length
        if s <= l1:
            d = (a1 - a0).normalized()
            return a0 + d * s, d
        d = (b1 - b0).normalized()
        return b0 + d * (s - l1), d

    def chain_len(self, side, arm):
        (a0, a1), (b0, b1) = self.chain(side, arm)[:2]
        return (a1 - a0).length, (a1 - a0).length + (b1 - b0).length

    def limb_w(self, side, arm):
        names = self.chain_names(side, arm)
        (a0, a1), (b0, b1), (c0, c1) = self.chain(side, arm)
        l1 = (a1 - a0).length
        l2 = l1 + (b1 - b0).length
        bl = 0.045 * self.s

        def w(p):
            # arc-length parameter by projecting on the nearer segment
            def proj(q0, q1):
                d = q1 - q0
                t = max(-0.5, min(1.2, (p - q0).dot(d) / d.length_squared))
                return t, (q0 + d * t - p).length
            t1, d1 = proj(a0, a1)
            t2, d2 = proj(b0, b1)
            s = t1 * l1 if d1 <= d2 else l1 + t2 * (l2 - l1)
            if arm:
                wb = smooth(l1 - bl, l1 + bl, s)
                wc = smooth(l2 - bl * 0.6, l2 + bl * 0.4, s)
                return {names[0]: 1 - wb, names[1]: wb - wc, names[2]: wc}
            wb = smooth(l1 - bl * 1.1, l1 + bl * 1.1, s)
            return {names[0]: 1 - wb, names[1]: wb}
        return w

    def limb_radius(self, side, arm, s):
        l1, l2 = self.chain_len(side, arm)
        k = self.limb * (self.s if not self.child else self.s * 1.1)
        if arm:
            pts = [(-0.06, 0.044), (0.0, 0.045), (l1 * 0.5, 0.042), (l1, 0.037), (l1 + (l2 - l1) * 0.35, 0.038), (l2, 0.031)]
        else:
            pts = [(-0.10, 0.08), (0.0, 0.09), (l1 * 0.45, 0.08), (l1, 0.064), (l1 + (l2 - l1) * 0.3, 0.066), (l2 - 0.03, 0.05), (l2, 0.048)]
        for i in range(len(pts) - 1):
            if pts[i][0] <= s <= pts[i + 1][0]:
                t = (s - pts[i][0]) / (pts[i + 1][0] - pts[i][0])
                t = t * t * (3 - 2 * t)
                return (pts[i][1] + (pts[i + 1][1] - pts[i][1]) * t) * k
        return pts[-1][1] * k if s > 0 else pts[0][1] * k

    def limb_axis(self, side, arm, s):
        """centre and frame: legs pull their top inward so the pelvis covers them"""
        p, d = self.chain_point(side, arm, s)
        if not arm:
            l1, _ = self.chain_len(side, arm)
            inward = 0.034 * self.W * self.s * (1 - smooth(0, l1 * 0.6, s))
            p = p + Vector((-math.copysign(inward, p.x), 0, 0))
        F = frame_from(d, Vector((1, 0, 0)))
        return p, F

    def cap_base(self, arm):
        """arm domes sit a little below the shoulder joint so sleeves do not puff above the shoulder line"""
        return 0.055 * self.s if arm else 0.0

    def limb_point(self, side, arm, s, th, off=0.0, rscale=1.0):
        l1, l2 = self.chain_len(side, arm)
        base = self.cap_base(arm)
        p, F = self.limb_axis(side, arm, max(base, min(l2, s)))
        r = self.limb_radius(side, arm, max(s, base)) * rscale
        if s < base:  # rounded cap beyond the first joint (shoulder / hip ball)
            r0 = self.limb_radius(side, arm, base) * rscale
            k = max(0.0, 1 - ((s - base) / (-r0)) ** 2) if r0 > 0 else 0
            r = r0 * math.sqrt(k)
            p = p + (p - self.chain_point(side, arm, base + 0.02)[0]).normalized() * (base - s)
        r += off
        sq = 0.92 if arm else 0.96
        return p + F @ Vector((math.cos(th) * r, math.sin(th) * r * sq, 0))

    # ---- head
    def head_point(self, az, el, extra=0.0, shape=None):
        shape = shape or {}
        e = shape.get("e", 2.0)
        rx, ry, rz = self.head_r
        rx *= shape.get("wx", 1.0)
        rz *= shape.get("wz", 1.0)
        x = se(math.sin(az), e) * math.cos(el) ** (2 / e) if e != 2 else math.sin(az) * math.cos(el)
        y = se(math.cos(az), e) * math.cos(el) ** (2 / e) if e != 2 else math.cos(az) * math.cos(el)
        z = math.sin(el)
        # cheeks: lower half a touch fuller, chin rounded
        cheek = shape.get("cheek", 0.06)
        if z < 0:
            k = 1 + cheek * math.sin(-el * 1.6 if -el < 1.0 else 1.6)
            x *= k
        jaw = shape.get("jaw", 0.0)
        if z < -0.3:
            x *= 1 + jaw * (-z - 0.3)
        return self.head_c + Vector((x * (rx + extra), y * (ry + extra), z * (rz + extra)))

    def head_w(self, p):
        return {"head": 1.0}

    def hair_w(self, p):
        """hair below the skull base follows the neck, so tilting the head back does not push it into the collar"""
        hb = self.b["head"][0].z
        t = smooth(hb + 0.06 * self.hs, hb - 0.03 * self.hs, p.z) * 0.85
        return {"head": 1 - t, "neck": t}

    def neck_w(self, p):
        z0 = self.b["neck"][0].z
        z1 = self.b["head"][0].z
        t = smooth(z0 + (z1 - z0) * 0.3, z1 + 0.01, p.z)
        return {"neck": 1 - t, "head": t}

    def foot_w(self, side):
        f0, f1 = self.b["foot." + side]
        t1 = self.b["toe." + side][0]

        def w(p):
            t = smooth(t1.y - 0.025 * self.s, t1.y + 0.02 * self.s, p.y)
            return {"foot." + side: 1 - t, "toe." + side: t}
        return w


# ----------------------------------------------------------------------------------------------
# builders
class Builder:
    def __init__(self, rig, pal, q, masks=True):
        self.r, self.pal, self.q, self.masks = rig, pal, q, masks
        self.nt = max(10, int(24 * q))       # torso segments around
        self.nl = max(8, int(16 * q))        # limb segments around
        self.skin_hex = "#FFFFFF"
        self.hair_hex = "#FFFFFF"
        self.authored = None  # legacy / rider: {"skin": hex, "hair": hex}
        self.tint_override = None  # wardrobe: garments that NPCs tint get this authored colour and no R mask

    # masks: (R outfit, G skin, B hair)
    def M(self, kind, r=1.0):
        if not self.masks:
            return (0.0, 0.0, 0.0)
        if self.authored and kind in ("skin", "hair", "brow", "blush"):
            return (0.0, 0.0, 0.0)
        if kind == "tint" and self.tint_override:
            return (0.0, 0.0, 0.0)
        return {"tint": (r, 0.0, 0.0), "skin": (0.0, 1.0, 0.0), "blush": (0.0, 1.0, 0.0), "hair": (0.0, 0.0, 1.0),
                "brow": (0.0, 0.0, 1.0), "fixed": (0.0, 0.0, 0.0)}[kind]

    def SW(self, kind, hexc=None):
        a = self.authored
        if kind == "skin":
            return self.pal.sw(a["skin"] if a else "#FFFFFF", "skin")
        if kind == "blush":
            if a:
                c = hex3(a["skin"])
                return self.pal.sw("#%02X%02X%02X" % tuple(int(min(255, v * 255 * m)) for v, m in zip(c, (1.0, 0.8, 0.78))), "skin")
            return self.pal.sw("#FFC2B4", "skin")
        if kind == "hair":
            return self.pal.sw(a["hair"] if a else "#FFFFFF", "hair")
        if kind == "brow":
            if a:
                c = hex3(a["hair"])
                return self.pal.sw("#%02X%02X%02X" % tuple(int(v * 255 * 0.6) for v in c), "hair")
            return self.pal.sw("#8C8C8C", "hair")
        if kind == "tint":
            return self.pal.sw(self.tint_override or "#F2F1EE", "cloth")
        return self.pal.sw(hexc, kind)

    # ---------------- body (skin)
    def body(self):
        r = self.r
        P = Part()
        sk, skm = self.SW("skin"), self.M("skin")
        # torso skin (hidden under clothes mostly; closes the silhouette at necklines/armholes)
        self.torso_shell(P, -0.24, 1.06, 0.0, skm, lambda f, th: sk, pole_bottom=True, open_top=False, inset_top=False)
        # neck
        n0 = r.b["neck"][0] + Vector((0, r.hunch * r.s * 0.8, -0.03 * r.s))
        n1 = r.head_c + Vector((0, -0.01, -0.03 * r.hs))
        rad = 0.047 * r.hs * (1.08 if r.body == "sturdy" else 1.0)
        tube(P, [n0, n0.lerp(n1, 0.5), n1], [rad, rad * 0.97, rad * 0.95], self.nl, r.neck_w, skm, sk, caps=(False, False))
        for side in ("L", "R"):
            self.limb_shell(P, side, True, -0.04, None, 0.0, skm, lambda s, th: sk, cap0=True, cap1=False)
            self.limb_shell(P, side, False, -0.11, None, 0.0, skm, lambda s, th: sk, cap0=True, cap1=True)
            self.hand(P, side, sk, skm)
        return P

    def hand(self, P, side, sw, mask, scale=1.0):
        r = self.r
        h0, h1 = r.b["hand." + side]
        d = (h1 - h0).normalized()
        k = r.s * (1.12 if r.child else 1.0) * scale * 1.3 * (1.06 if r.body == "sturdy" else 1.0)
        c = h0 + d * 0.045 * k
        F = frame_from(d, Vector((0, 1, 0)))  # width across the palm = forward
        wh = {"hand." + side: 1.0}
        ellipsoid(P, c, 0.034 * k, 0.019 * k, 0.05 * k, max(8, int(12 * self.q)), max(6, int(8 * self.q)), lambda p: wh, mask, sw, frame=F)
        # thumb
        tc = h0 + d * 0.03 * k + F @ Vector((0.028 * k, 0, 0)) + Vector((0, 0, 0))
        tc = h0 + d * 0.03 * k + F.col[0] * 0.03 * k
        Ft = frame_from((d + F.col[0] * 0.8).normalized(), Vector((0, 1, 0)))
        ellipsoid(P, tc, 0.012 * k, 0.012 * k, 0.024 * k, 8, 5, lambda p: wh, mask, sw, frame=Ft)

    # generic torso shell: f from f0 to f1 (f1 may be a function of th for necklines)
    def torso_shell(self, P, f0, f1, off, mask, swfn, pole_bottom=False, open_top=True, inset_top=True, inset_bot=True,
                    e=2.3, trims=(), rows=None, wfn=None, arc=None, closed=True, flare=0.0):
        r = self.r
        if flare:
            tp0 = r.torso_point
            f0c = f0 if not callable(f0) else f0(0.0)

            class _R:
                pass
            rr = _R()
            rr.__dict__.update({k: getattr(r, k) for k in ("H", "N", "torso_ring", "torso_w")})
            rr.torso_point = lambda f, th, o=0.0, e=2.3: tp0(f, th, o + flare * (1 - smooth(f0c, f0c + 0.2, f)), e)
            r = rr
        n = self.nt
        f1f = f1 if callable(f1) else (lambda th: f1)
        f0f = f0 if callable(f0) else (lambda th: f0)
        df = 1.3 / max(8, int(30 * self.q))  # ONE global row grid in f, shared by skin and every garment
        lo = max(f0f(th) for th in (0.0, math.pi / 2, math.pi, -math.pi / 2))
        tw = max([w for end, w, _ in trims if end == "top"] or [0.0])
        hi = min(f1f(th) for th in [2 * math.pi * i / 64 for i in range(64)]) - tw
        grid = [k * df for k in range(int(-0.3 / df) - 1, int(1.2 / df) + 2) if lo + 1e-4 < k * df < hi - 0.02]
        spec = [("u", 0.0)] + [("f", g) for g in grid]
        top0 = grid[-1] if grid else None
        nt = 3 if callable(f1) else 1
        # rows from the last grid row up to (neckline - top trim) at EVERY angle, then the neckline itself: the
        # trim row can never land above a filler row at the shoulders of a V / scoop neck (no folded faces)
        if top0 is not None:
            spec += [("t", i / nt) for i in range(1, nt + 1)] + [("u", 1.0)] if tw > 0 else [("t", i / nt) for i in range(1, nt + 1)]
        else:
            spec += [("u", 1.0)]
        # bottom trims measured in f from the hem
        for end, w, _ in trims:
            if end == "bot" or top0 is None:
                spec.append((end, w))

        def fval(sp, th):
            a, b = f0f(th), f1f(th)
            if sp[0] == "f":
                return sp[1]
            if sp[0] == "t":  # from the last grid row up to the neckline minus its trim band
                return top0 + (b - tw - top0) * sp[1]
            if sp[0] == "u":
                return a + (b - a) * sp[1]
            return b - sp[1] if sp[0] == "top" else a + sp[1]

        # order specs by f at th=0 (the "t"/"u" rows keep their order at every angle by construction)
        spec.sort(key=lambda sp: fval(sp, 0.0))
        ths = [2 * math.pi * i / n for i in range(n)] if arc is None else [arc[0] + (arc[1] - arc[0]) * i / (n - 1) for i in range(n)]
        pts = [[r.torso_point(fval(sp, th), th, off, e) for th in ths] for sp in spec]
        fs_rows = [[fval(sp, th) for th in ths] for sp in spec]

        def sw(ri, ci):
            if ri < 0:
                return swfn(f0f(0), 0)
            if ri >= len(spec) - 1:
                return swfn(f1f(0), 0)
            fm = 0.5 * (fs_rows[ri][ci] + fs_rows[ri + 1][ci])
            th = ths[ci]
            for end, w, tsw in trims:
                if end == "top" and fm > f1f(th) - w:
                    return tsw
                if end == "bot" and fm < f0f(th) + w:
                    return tsw
            return swfn(fm, th)

        extra_top = []
        if open_top and inset_top:
            pts.append([r.torso_point(f1f(th), th, -0.006, e) for th in ths])
            fs_rows.append([f1f(th) for th in ths])
        if inset_bot and not pole_bottom:
            pts.insert(0, [r.torso_point(f0f(th), th, -0.006, e) for th in ths])
            fs_rows.insert(0, [f0f(th) for th in ths])
        pole0 = r.torso_point(-0.245, 0, 0) * 0 + Vector((0, r.torso_ring(-0.24)[1], r.H - 0.245 * (r.N - r.H) - 0.005)) if pole_bottom else None
        pole1 = None
        if not open_top:
            z = r.H + f1f(0) * (r.N - r.H)
            pole1 = Vector((0, r.torso_ring(f1f(0))[1], z + 0.01))
        grid_surface(P, pts, wfn or r.torso_w, mask, sw, closed=closed, pole0=pole0, pole1=pole1)

    def limb_shell(self, P, side, arm, s0, s1, off, mask, swfn, cap0=False, cap1=False, inset=True, trims=(), rscale=1.0, flare=0.0, rows_k=1.0):
        r = self.r
        l1, l2 = r.chain_len(side, arm)
        if s1 is None:
            s1 = l2
        n = self.nl
        # rows on ONE global grid along the chain (shared by skin and every garment), so layers deform identically
        step = l2 / max(6, int((26 if not arm else 20) * self.q))
        ss = [s0, s1] + [k * step for k in range(int(s0 / step) - 1, int(s1 / step) + 2) if s0 + 1e-4 < k * step < s1 - 1e-4]
        for end, w, _ in trims:
            ss.append(s1 - w if end == "top" else s0 + w)
        base = r.cap_base(arm)
        if cap0:  # the dome: rings from its pole down to the cap base
            r0 = r.limb_radius(side, arm, base) * rscale
            ss = [x for x in ss if x >= base] + [base - r0 * k for k in (0.95, 0.85, 0.7, 0.5, 0.3, 0.12)]
            s0 = min(ss)
        ss = sorted(set(round(x, 5) for x in ss))
        ths = [2 * math.pi * i / n for i in range(n)]

        def o(s):  # garments straighten below the knee (flare) instead of hugging the calf
            if arm and s < base:  # thin sleeve over the dome so it tucks under the shoulder line
                return off * (0.35 + 0.65 * smooth(base - 0.05, base, s))
            return off + flare * smooth(l1 * 0.7, l1 * 1.25, s) if not arm else off + flare * smooth(s1 - 0.12, s1, s)
        pts = [[r.limb_point(side, arm, s, th, o(s), rscale) for th in ths] for s in ss]
        wfn = r.limb_w(side, arm)

        def sw(ri, ci):
            ri = max(0, min(len(ss) - 2, ri))
            sm = 0.5 * (ss[ri] + ss[ri + 1])
            for end, w, tsw in trims:
                if end == "top" and sm > s1 - w:
                    return tsw
                if end == "bot" and sm < s0 + w:
                    return tsw
            return swfn(sm, ths[ci])
        pole0 = pole1 = None
        if cap0:
            pole0 = r.limb_point(side, arm, s0 - 0.001, 0, 0, rscale)
            p, F = r.limb_axis(side, arm, base)
            r0 = r.limb_radius(side, arm, base) * rscale + (off * 0.35 if arm else off) * 0.6
            pole0 = p + (p - r.chain_point(side, arm, base + 0.02)[0]).normalized() * r0
        elif inset:
            pts.insert(0, [r.limb_point(side, arm, ss[0], th, o(ss[0]) - 0.006, rscale) for th in ths])
            ss.insert(0, ss[0])
        if cap1:
            p, F = r.limb_axis(side, arm, l2)
            pole1 = p + F.col[2] * r.limb_radius(side, arm, l2) * 0.8
        elif inset:
            pts.append([r.limb_point(side, arm, ss[-1], th, o(ss[-1]) - 0.008, rscale) for th in ths])
            ss.append(ss[-1])
        grid_surface(P, pts, wfn, mask, sw, pole0=pole0, pole1=pole1)

    # ---------------- head / face
    def head(self, shape):
        r = self.r
        P = Part()
        sk, skm = self.SW("skin"), self.M("skin")
        nu, nv = max(12, int(32 * self.q)), max(8, int(20 * self.q))
        rows = []
        for j in range(1, nv):
            el = -math.pi / 2 + math.pi * j / nv
            rows.append([r.head_point(2 * math.pi * i / nu, el, 0, shape) for i in range(nu)])
        grid_surface(P, rows, r.head_w, skm, lambda a, b: sk, pole0=r.head_point(0, -math.pi / 2, 0, shape), pole1=r.head_point(0, math.pi / 2, 0, shape))
        # ears
        for sx in (-1, 1):
            c = r.head_point(sx * math.pi / 2, -0.02, -0.004, shape)
            ellipsoid(P, c, 0.012 * r.hs, 0.022 * r.hs, 0.03 * r.hs, 10 if self.q > 0.6 else 6, 6, r.head_w, skm, sk)
        return P

    def face(self, name, shape, feats):
        """head + features. feats: dict of options."""
        r = self.r
        P = self.head(shape)
        verts = [tuple(v) for v in P.v]
        bvh = BVHTree.FromPolygons(verts, [f for f in P.f])
        hs = r.hs
        c = r.head_c
        q = self.q

        def on(x, z, lift=0.0):
            o = Vector((c.x + x, c.y + 0.5, c.z + z))
            hit, nrm, _, _ = bvh.ray_cast(o, Vector((0, -1, 0)))
            if hit is None:
                return Vector((c.x + x, c.y + r.head_r.y, c.z + z)), Vector((0, 1, 0))
            if nrm.dot(hit - c) < 0:  # outward
                nrm = -nrm
            return hit + nrm * lift, nrm

        dark = self.pal.sw("#2A201D", "flat")
        mk = self.M("fixed")
        wh = r.head_w
        ey = feats.get("eye_z", -0.012) * hs
        ex = feats.get("eye_x", 0.043) * hs
        esz = feats.get("eye_size", 1.0) * 1.22  # build 3: bigger features so faces read at 3-5 m
        for sx in (-1, 1):
            p, nrm = on(sx * ex, ey, -0.003 * hs)
            F = frame_from(nrm, Vector((0, 0, 1)))  # columns: ax ~ up, ay, normal
            F = Matrix((F.col[1], F.col[0], F.col[2])).transposed()
            ellipsoid(P, p, 0.0115 * hs * esz, 0.0165 * hs * esz, 0.007 * hs, 12 if q > 0.6 else 8, 8 if q > 0.6 else 6, wh, mk, dark, frame=frame_from(nrm, Vector((1, 0, 0))), )
            if q > 0.6:
                hp, hn = on(sx * ex + 0.004 * hs, ey + 0.006 * hs, 0.0035 * hs)
                ellipsoid(P, hp, 0.0036 * hs, 0.0036 * hs, 0.002 * hs, 6, 4, wh, mk, self.pal.sw("#FFFFFF", "flat"), frame=frame_from(hn, Vector((1, 0, 0))))
            # brows
            bz = ey + feats.get("brow_z", 0.036) * hs
            tilt = feats.get("brow_tilt", 0.0)
            bw = feats.get("brow_w", 0.019) * hs * 1.12
            path = []
            for k in range(5):
                t = -1 + 2 * k / 4
                pp, _ = on(sx * (ex + t * bw), bz + (0.004 * hs) * (1 - t * t) + sx * t * tilt * hs, 0.001 * hs)
                path.append(pp)
            bt = feats.get("brow_t", 0.0042) * hs * 1.35
            tube(P, path, [bt * 0.7, bt, bt, bt, bt * 0.7], 6, wh, self.M("brow"), self.SW("brow"), hint=Vector((0, 0, 1)), squash=0.55)
            if feats.get("lashes"):
                a, _ = on(sx * (ex + 0.011 * hs), ey + 0.011 * hs, 0.001 * hs)
                b, _ = on(sx * (ex + 0.02 * hs), ey + 0.017 * hs, 0.002 * hs)
                tube(P, [a, a.lerp(b, 0.5), b], [0.0028 * hs, 0.0024 * hs, 0.0014 * hs], 5, wh, mk, dark)
            # blush
            if feats.get("blush", True):
                bp, bn = on(sx * (ex + 0.02 * hs), ey - 0.032 * hs, -0.0025 * hs)
                ellipsoid(P, bp, 0.017 * hs, 0.011 * hs, 0.004 * hs, 10 if q > 0.6 else 6, 5, wh, self.M("blush"), self.SW("blush"), frame=frame_from(bn, Vector((1, 0, 0))))
        # mouth: a small smile arc
        mz = feats.get("mouth_z", -0.066) * hs
        mw = feats.get("mouth_w", 0.017) * hs
        curve = feats.get("smile", 0.006) * hs
        path = []
        for k in range(7):
            t = -1 + 2 * k / 6
            pp, _ = on(t * mw, mz + curve * t * t, 0.0005 * hs)
            path.append(pp)
        mt = 0.0044 * hs
        tube(P, path, [mt * 0.6] + [mt] * 5 + [mt * 0.6], 6, wh, mk, self.pal.sw("#6E3530", "flat"), hint=Vector((0, 0, 1)), squash=0.6)
        # nose: a small shaded bump (skin swatch a step darker) so the face has a centre line
        a_ = self.authored
        nose_sw = self.pal.sw("#E0E0E0", "skin") if not a_ else self.pal.sw("#%02X%02X%02X" % tuple(int(min(255, v * 255 * 0.86)) for v in hex3(a_["skin"])), "skin")
        npnt, nnrm = on(0.0, ey - 0.036 * hs, 0.002 * hs)
        ellipsoid(P, npnt, 0.0105 * hs, 0.0085 * hs, 0.0125 * hs, 8 if q > 0.6 else 6, 5, wh, self.M("skin"), nose_sw, frame=frame_from(nnrm, Vector((1, 0, 0))))
        if feats.get("freckles"):
            rnd = random.Random(7)
            for sx in (-1, 1):
                for k in range(5):
                    fp, fn = on(sx * (ex + 0.004 * hs + rnd.uniform(-0.012, 0.016) * hs), ey - 0.024 * hs + rnd.uniform(-0.008, 0.006) * hs, 0.0006 * hs)
                    ellipsoid(P, fp, 0.0022 * hs, 0.0022 * hs, 0.001 * hs, 5, 3, wh, self.M("brow"), self.SW("brow"), frame=frame_from(fn, Vector((1, 0, 0))))
        if feats.get("glasses"):
            gsw = self.pal.sw(feats.get("glasses_hex", "#3A2E2A"), "flat")
            rim = 0.0028 * hs
            rr = 0.021 * hs
            for sx in (-1, 1):
                cc, cn = on(sx * ex, ey + 0.002 * hs, 0.02 * hs)
                F = frame_from(Vector((0, 1, 0)), Vector((1, 0, 0)))
                path = [cc + F @ Vector((math.cos(2 * math.pi * k / 14) * rr * 1.05, math.sin(2 * math.pi * k / 14) * rr * 0.85, 0)) for k in range(15)]
                tube(P, path, [rim] * 15, 5, wh, mk, gsw, caps=(False, False))
                # temple arm to the ear
                a = cc + Vector((sx * rr * 1.05, 0, 0.004 * hs))
                b = r.head_point(sx * math.pi * 0.5, 0.03, 0.006, shape)
                tube(P, [a, a.lerp(b, 0.5) + Vector((sx * 0.008 * hs, 0, 0)), b], [rim * 0.8] * 3, 4, wh, mk, gsw)
            a, _ = on(-ex + rr, ey + 0.006 * hs, 0.02 * hs)
            b, _ = on(ex - rr, ey + 0.006 * hs, 0.02 * hs)
            tube(P, [a, a.lerp(b, 0.5) + Vector((0, 0.002 * hs, 0.002 * hs)), b], [rim * 0.8] * 3, 4, wh, mk, gsw)
        if feats.get("beard"):
            self.beard(P, shape, feats)
        return P

    def beard(self, P, shape, feats):
        r = self.r
        hs = r.hs
        nu, nv = max(10, int(22 * self.q)), max(4, int(8 * self.q))
        rows = []
        az0 = 1.75
        for j in range(nv + 1):
            t = j / nv
            row = []
            for i in range(nu):
                az = -az0 + 2 * az0 * i / (nu - 1)
                top = 0.02 + (-0.72 - 0.02) * max(0.0, math.cos(az * 1.05)) ** 0.8
                el = -1.25 + (top + 1.25) * t
                thick = 0.012 * hs * (1 - 0.5 * t) * (0.6 + 0.4 * math.cos(az * 0.5))
                row.append(r.head_point(az, el, thick, shape))
            rows.append(row)
        # close edges with inner row
        rows.append([r.head_point(-az0 + 2 * az0 * i / (nu - 1), 0.02 + (-0.72 - 0.02) * max(0.0, math.cos((-az0 + 2 * az0 * i / (nu - 1)) * 1.05)) ** 0.8, -0.004, shape) for i in range(nu)])
        grid_surface(P, rows, r.head_w, self.M("hair"), lambda a, b: self.SW("hair"), closed=False)
        # moustache
        mz = feats.get("mouth_z", -0.066) * hs + 0.011 * hs
        c = r.head_c
        verts = [tuple(v) for v in P.v]
        path = []
        for k in range(7):
            t = -1 + 2 * k / 6
            path.append(r.head_c + Vector((t * 0.024 * hs, 0, mz - 0.006 * hs * t * t)))
        # project forward onto head surface
        pp = []
        for p in path:
            y = c.y + r.head_r.y * 0.97
            pp.append(Vector((p.x, y + 0.004 * hs, p.z)))
        tube(P, pp, [0.004 * hs, 0.0065 * hs, 0.0075 * hs, 0.0075 * hs, 0.0075 * hs, 0.0065 * hs, 0.004 * hs], 6, r.head_w, self.M("hair"), self.SW("hair"), squash=0.6, hint=Vector((0, 0, 1)))

    # ---------------- hair
    def hair_shell(self, P, shape, el_min, thick, nu=None, nv=None, top_extra=0.0, mask="hair", sw=None, az_range=None, lift=0.0):
        """shell over the head from the crown down to el_min(az); thick(az, el) outward offset.
        az_range = (a0, a1) for open bands (bald ring)."""
        r = self.r
        nu = nu or max(12, int(32 * self.q))
        nv = nv or max(5, int(12 * self.q))
        closed = az_range is None
        azs = [2 * math.pi * i / nu for i in range(nu)] if closed else [az_range[0] + (az_range[1] - az_range[0]) * i / (nu - 1) for i in range(nu)]
        rows = []
        el_top = el_min_top = None
        for j in range(nv + 1):
            t = j / nv
            row = []
            for az in azs:
                e_lo = el_min(az)
                e_hi = math.pi / 2 * 0.97 if closed else az_range[2](az)
                el = e_hi + (e_lo - e_hi) * t
                row.append(r.head_point(az, el, thick(az, el) + lift, shape))
            rows.append(row)
        # hem: tuck back inside the head
        rows.append([r.head_point(az, el_min(az) + 0.02, -0.006, shape) for az in azs])
        m = self.M(mask)
        s = sw if sw is not None else self.SW("hair")
        pole = r.head_point(0, math.pi / 2, thick(0, math.pi / 2) + lift, shape) if closed else None
        if not closed:  # also tuck the top edge
            rows.insert(0, [r.head_point(az, az_range[2](az) - 0.02, -0.006, shape) for az in azs])
        grid_surface(P, rows, r.hair_w if mask == "hair" else r.head_w, m, lambda a, b: s, closed=closed, pole0=pole)

    def hair(self, style, shape):
        r = self.r
        hs = r.hs
        P = Part()
        if style == "bald":
            # a friendly horseshoe of short hair around the back
            band = lambda az: math.sin(max(0.0, min(1.0, (abs(math.pi - az)) / (math.pi * 0.62))) * math.pi) if False else max(0.0, math.cos((az - math.pi) * 0.78))
            self.hair_shell(P, shape, lambda az: -0.26, lambda az, el: 0.0045 * hs * (0.3 + 0.7 * band(az)),
                            az_range=(math.pi * 0.42, math.pi * 1.58, lambda az: -0.24 + 0.4 * band(az) ** 0.5), nv=4)
            return P

        def front_line(front, side, back, part=0.12, open_face=False):
            def f(az):
                c = math.cos(az)  # 1 front, -1 back
                if c >= 0:
                    # open_face: the hairline stays at the forehead across the face and drops only past the temples
                    k = smooth(0.35, 0.75, c) if open_face else c ** 1.5
                    v = side + (front - side) * k
                    # a soft side-swept fringe: dips on one side of the parting
                    v -= part * math.exp(-((az - 0.42) / 0.32) ** 2) - part * 0.5 * math.exp(-((az + 0.35) / 0.3) ** 2)
                    return v
                return side + (back - side) * (-c) ** 1.2
            return f
        if style == "crop":
            self.hair_shell(P, shape, front_line(0.50, 0.02, -0.45, 0.14), lambda az, el: (0.005 + 0.011 * max(0, math.sin(el))) * hs)
        elif style == "curls":
            self.hair_shell(P, shape, front_line(0.46, 0.10, -0.42), lambda az, el: (0.012 + 0.016 * max(0, math.sin(el))) * hs)
            rnd = random.Random(3)
            n = 34 if self.q > 0.6 else 12
            for k in range(n):
                az = rnd.uniform(0, 2 * math.pi)
                el = rnd.uniform(0.25, 1.45)
                if math.cos(az) > 0.3 and el < 0.55:
                    el = 0.6
                p = r.head_point(az, el, 0.026 * hs, shape)
                rr = rnd.uniform(0.022, 0.03) * hs
                ellipsoid(P, p, rr, rr, rr * 0.85, 8 if self.q > 0.6 else 6, 5, r.head_w, self.M("hair"), self.SW("hair"))
        elif style == "afro":
            self.hair_shell(P, shape, front_line(0.46, -0.24, -0.40, 0.0), lambda az, el: (0.03 + 0.06 * max(0, math.sin(el + 0.9)) ** 0.9) * hs, nv=max(6, int(14 * self.q)))
        elif style == "bob":
            self.hair_shell(P, shape, front_line(0.36, -0.66, -0.52, 0.07, True), lambda az, el: (0.016 + 0.012 * max(0, math.sin(el)) + 0.008 * (1 - abs(math.sin(el)))) * hs)
        elif style == "long":
            self.hair_shell(P, shape, front_line(0.36, -0.68, -0.56, 0.07, True), lambda az, el: (0.016 + 0.012 * max(0, math.sin(el)) + 0.008 * (1 - abs(math.sin(el)))) * hs)
            self.hair_curtain(P, shape)
        elif style == "ponytail":
            self.hair_shell(P, shape, front_line(0.46, 0.05, -0.40), lambda az, el: (0.008 + 0.012 * max(0, math.sin(el))) * hs)
            a = r.head_point(math.pi, 0.42, 0.01 * hs, shape)
            path = [a, a + Vector((0, -0.04, -0.015)) * hs, a + Vector((0, -0.07, -0.06)) * hs, a + Vector((0, -0.08, -0.12)) * hs, a + Vector((0, -0.075, -0.16)) * hs]
            tube(P, path, [0.022 * hs, 0.03 * hs, 0.027 * hs, 0.018 * hs, 0.007 * hs], 10 if self.q > 0.6 else 6, r.hair_w, self.M("hair"), self.SW("hair"))
            tie = self.pal.sw("#D2525A", "cloth")
            tube(P, [a + Vector((0, -0.016, -0.004)) * hs, a + Vector((0, -0.028, -0.01)) * hs], [0.021 * hs, 0.021 * hs], 10 if self.q > 0.6 else 6, r.head_w, self.M("fixed"), tie)
        elif style == "bun":
            self.hair_shell(P, shape, front_line(0.46, 0.08, -0.45), lambda az, el: (0.008 + 0.01 * max(0, math.sin(el))) * hs)
            c = r.head_point(math.pi, 1.05, 0.03 * hs, shape)
            ellipsoid(P, c, 0.045 * hs, 0.042 * hs, 0.04 * hs, 12 if self.q > 0.6 else 8, 8 if self.q > 0.6 else 5, r.head_w, self.M("hair"), self.SW("hair"))
        elif style == "cap":
            self.hair_shell(P, shape, front_line(0.30, 0.02, -0.35), lambda az, el: 0.005 * hs)
            capc = self.SW("tint")
            capm = self.M("tint", 1.0)
            self.hair_shell(P, shape, front_line(0.40, 0.30, 0.10), lambda az, el: 0.016 * hs, mask="tint", sw=capc)
            # brim
            n = 12 if self.q > 0.6 else 7
            base = [r.head_point(-0.95 + 1.9 * i / (n - 1), 0.40, 0.012 * hs, shape) for i in range(n)]
            ctr = r.head_c + Vector((0, 0, 0))
            outer = []
            for i, p in enumerate(base):
                t = -1 + 2 * i / (n - 1)
                d = Vector((p.x - ctr.x, p.y - ctr.y, 0)).normalized()
                outer.append(p + d * (0.07 * hs * (1 - 0.35 * t * t)) + Vector((0, 0, -0.018 * hs)))
            top = [p + Vector((0, 0, 0.006 * hs)) for p in base]
            topo = [p + Vector((0, 0, 0.006 * hs)) for p in outer]
            brim = self.pal.sw("#2F3A4A", "cloth")
            grid_surface(P, [base, outer, topo, top], r.head_w, self.M("fixed"), lambda a, b: brim, closed=False)
            btn = r.head_point(0, math.pi / 2, 0.02 * hs, shape)
            ellipsoid(P, btn, 0.009 * hs, 0.009 * hs, 0.005 * hs, 6, 4, r.head_w, capm, capc)
        return P

    def hair_curtain(self, P, shape):
        """shoulder-length back hair: a rounded tapered lock from the nape to just above the shoulder blades, kept
        clear of hoods, collars and backpacks (ends above them) and driven by the spine below the nape"""
        r = self.r
        hs = r.hs
        top = r.head_point(math.pi, -0.15, 0.0, shape)
        z_end = r.H + 0.9 * (r.N - r.H)
        nr = max(5, int(10 * self.q))
        n = max(8, int(16 * self.q))
        pts = []
        for j in range(nr + 1):
            t = j / nr
            z = top.z + (z_end - top.z) * t
            f = (z - r.H) / (r.N - r.H)
            yb = top.y - 0.02 * hs - 0.015 * t
            yb = min(yb, r.torso_point(min(f, 1.1), math.pi, 0.08)[1])
            w = (0.1 + 0.03 * math.sin(t * math.pi * 0.8)) * hs * (1 - 0.35 * t ** 3)
            d = (0.032 - 0.008 * t) * hs
            pts.append([Vector((math.sin(2 * math.pi * i / n) * w, yb + math.cos(2 * math.pi * i / n) * d, z)) for i in range(n)])

        def w_(p):
            w = r.hair_w(p)
            t = smooth(r.b["head"][0].z - 0.02, r.b["neck"][0].z - 0.02, p.z) * 0.9
            return {"head": w["head"] * (1 - t), "neck": w["neck"] * (1 - t), "spine": t}
        tip = Vector((0, pts[-1][0].y * 0 + sum(q.y for q in pts[-1]) / n, z_end - 0.02 * hs))
        grid_surface(P, pts, w_, self.M("hair"), lambda a, b: self.SW("hair"), pole1=tip)

    HELMET_RIM = staticmethod(lambda az: 0.34 - 0.24 * max(0.0, -math.cos(az)) ** 1.6)  # helmet(): lower edge elevation

    def hair_under(self, style, shape):
        """b36: the part of a long style that shows below a bike helmet (or a hat), worn with hair_tucked: a band from
        just under the helmet lip down to the style's own hem (open across the brow), plus the bob's / long hair's
        length, or for the ponytail a low tail tied at the nape that comes out from under the back of the helmet."""
        r = self.r
        hs = r.hs
        P = Part()

        def fl(front, side, back, part=0.12, open_face=False):
            def f(az):
                c = math.cos(az)
                if c >= 0:
                    k = smooth(0.35, 0.75, c) if open_face else c ** 1.5
                    return side + (front - side) * k - part * math.exp(-((az - 0.42) / 0.32) ** 2) + part * 0.5 * math.exp(-((az + 0.35) / 0.3) ** 2)
                return side + (back - side) * (-c) ** 1.2
            return f
        if style in ("bob", "long"):
            lo = fl(0.36, -0.66 if style == "bob" else -0.68, -0.52 if style == "bob" else -0.56, 0.07, True)
            th = lambda az, el: (0.016 + 0.012 * max(0, math.sin(el)) + 0.008 * (1 - abs(math.sin(el)))) * hs
        else:  # ponytail
            lo = fl(0.46, 0.05, -0.40)
            th = lambda az, el: (0.008 + 0.012 * max(0, math.sin(el))) * hs
        # the band starts at the helmet's inner seat row (rim - 0.075) with no thickness and swells below it, so the
        # helmet lip (and a hat's cuff) closes over its top edge instead of the hair poking out through the lip
        top = lambda az: self.HELMET_RIM(az) - 0.075
        thk = lambda az, el: th(az, el) * smooth(top(az), top(az) - 0.09, el)
        a0 = next(k * math.pi / 180 for k in range(0, 181) if lo(k * math.pi / 180) < top(k * math.pi / 180) - 0.06)
        self.hair_shell(P, shape, lambda az: min(lo(az), top(az) - 0.06), thk, az_range=(a0, 2 * math.pi - a0, top),
                        nu=max(10, int(24 * self.q)), nv=max(3, int(6 * self.q)))
        if style == "long":
            self.hair_curtain(P, shape)
        elif style == "ponytail":
            n = 10 if self.q > 0.6 else 6
            # tied low at the nape, well under the back of the helmet / the hat cuff, so the knot never meets the shell
            a = r.head_point(math.pi, -0.2, 0.01 * hs, shape)
            path = [a, a + Vector((0, -0.032, -0.016)) * hs, a + Vector((0, -0.06, -0.045)) * hs, a + Vector((0, -0.075, -0.082)) * hs, a + Vector((0, -0.077, -0.108)) * hs]  # short, springing back off the collar
            tube(P, path, [0.019 * hs, 0.027 * hs, 0.025 * hs, 0.017 * hs, 0.007 * hs], n, r.hair_w, self.M("hair"), self.SW("hair"))
            tie = self.pal.sw("#D2525A", "cloth")
            tube(P, [a + Vector((0, -0.01, -0.006)) * hs, a + Vector((0, -0.021, -0.013)) * hs], [0.025 * hs, 0.026 * hs], n, r.head_w, self.M("fixed"), tie)
        return P

    # ---------------- clothes
    def shoes(self, P, hexc, sole, style="sneaker", height=0.0):
        r = self.r
        for side in ("L", "R"):
            f0, f1 = r.b["foot." + side]
            t0, t1 = r.b["toe." + side]
            k = r.s * (1.12 if r.child else 1.0) * (1.05 if r.body == "sturdy" else 1.0)
            y0 = f0.y - 0.07 * k
            y1 = t1.y + 0.022 * k
            cy = (y0 + y1) / 2
            L = (y1 - y0) / 2
            hx = 0.06 * k
            hz = 0.056 * k + height * 0.5
            c = Vector((f0.x, cy, hz * 0.35 + 0.001))
            sw_top = self.pal.sw(hexc, "cloth")
            sw_sole = self.pal.sw(sole, "cloth")
            wfn = r.foot_w(side)
            solez = 0.02 * k

            def deform(q, L=L, hz=hz):
                # toe lower than heel, flat bottom
                t = (q.y / L)
                zt = q.z
                if q.z < 0:
                    zt = q.z * 0.35
                zt -= 0.25 * hz * max(0, t) ** 2 * (1 if q.z > 0 else 0)
                return Vector((q.x * (1 - 0.12 * max(0, t)), q.y, zt))
            nu = max(10, int(18 * self.q))
            nv = max(6, int(10 * self.q))
            rows = []
            for j in range(1, nv):
                el = -math.pi / 2 + math.pi * j / nv
                row = []
                for i in range(nu):
                    az = 2 * math.pi * i / nu
                    x, y, z = se(math.sin(az), 2.6) * math.cos(el) ** (2 / 2.6), se(math.cos(az), 2.6) * math.cos(el) ** (2 / 2.6), math.sin(el)
                    row.append(c + deform(Vector((x * hx, y * L, z * hz))))
                rows.append(row)
            zz = [[p.z for p in row] for row in rows]

            def swf(ri, ci, rows=rows):
                if ri < 0:
                    return sw_sole
                if ri >= len(rows) - 1:
                    return sw_top
                z = 0.5 * (rows[ri][ci].z + rows[ri + 1][ci].z)
                return sw_sole if z < solez else sw_top
            grid_surface(P, rows, wfn, self.M("fixed"), swf, pole0=c + deform(Vector((0, 0, -hz))), pole1=c + deform(Vector((0, 0, hz))))
            # ankle cuff: closes the gap between the trouser hem / bare leg and the shoe
            a = r.b["shin." + side][1]
            rr = r.limb_radius(side, False, r.chain_len(side, False)[1]) + 0.012 * k
            path = [Vector((a.x, a.y - 0.004, 0.03 * k)), Vector((a.x, a.y - 0.002, a.z * 0.6)), Vector((a.x, a.y, a.z + 0.018 * k))]
            wc = lambda p, side=side: {"foot." + side: 1 - smooth(r.b["shin." + side][1].z - 0.01, r.b["shin." + side][1].z + 0.03, p.z) * 0.6,
                                        "shin." + side: smooth(r.b["shin." + side][1].z - 0.01, r.b["shin." + side][1].z + 0.03, p.z) * 0.6}
            tube(P, path, [rr * 1.05, rr, rr * 0.96], max(8, int(14 * self.q)), wc, self.M("fixed"), sw_top, caps=(False, True))
            if style == "boot" and height > 0:
                pass

    def sleeves(self, P, s1, sw, mask, trim=None, off=0.009, cuff_w=0.018, flare=0.0):
        for side in ("L", "R"):
            trims = [("top", cuff_w * self.r.s, trim)] if trim is not None else []
            self.limb_shell(P, side, True, -0.05, s1, off, mask, lambda s, th: sw, cap0=True, trims=trims, flare=flare)

    def pant_legs(self, P, s1, sw, mask, trim=None, off=0.01, cuff_w=0.022, flare=0.012):
        for side in ("L", "R"):
            trims = [("top", cuff_w * self.r.s, trim)] if trim is not None else []
            self.limb_shell(P, side, False, -0.11, s1, off, mask, lambda s, th: sw, cap0=True, trims=trims, inset=True, flare=flare, rows_k=1.6)

    def elbow_s(self, frac=1.0):
        l1, l2 = self.r.chain_len("L", True)
        return l1 * frac

    def knee_s(self, frac=1.0):
        l1, l2 = self.r.chain_len("L", False)
        return l1 * frac

    def ankle_s(self):
        l1, l2 = self.r.chain_len("L", False)
        return l2 - 0.012

    def wrist_s(self):
        l1, l2 = self.r.chain_len("L", True)
        return l2 - 0.005

    def neck_f(self, kind):
        """neckline f(th) functions"""
        if kind == "crew":
            return lambda th: 1.02
        if kind == "v":
            return lambda th: 1.02 - 0.2 * max(0.0, math.cos(th)) ** 3
        if kind == "scoop":
            return lambda th: 0.99 - 0.12 * max(0.0, math.cos(th)) ** 2 - 0.03 * max(0.0, -math.cos(th)) ** 2
        if kind == "hi":
            return lambda th: 1.05
        return lambda th: 1.02

    def top(self, P, sw, mask, neck="crew", hem=-0.08, sleeve=None, trim=None, off=0.012, neck_trim=None, hem_trim=None, cuff=None, e=2.3, flare=0.012):
        hem = max(hem, -0.07)  # below this the torso narrows into the seat and a hem reads as a leotard
        trims = []
        if neck_trim is not None:
            trims.append(("top", 0.035, neck_trim))
        if hem_trim is not None:
            trims.append(("bot", 0.04, hem_trim))
        self.torso_shell(P, hem, self.neck_f(neck), off, mask, lambda f, th: sw, trims=trims, e=e, flare=flare)
        if sleeve is not None:
            self.sleeves(P, sleeve, sw, mask, trim=cuff)

    def shorts(self, P, sw, mask, leg_s, trim=None, top=0.24, off=0.016, waist=None):
        # pelvis part
        trims = [("top", 0.05, waist)] if waist is not None else []
        self.torso_shell(P, -0.24, top, off, mask, lambda f, th: sw, pole_bottom=True, trims=trims)
        self.pant_legs(P, leg_s, sw, mask, trim=trim, off=off * 0.8)

    def skirt(self, P, sw, mask, top_f, length, flare, trim=None, off=0.02):
        """A-line skirt from the waist; weights blend hips -> thighs by side so walking legs stay covered."""
        r = self.r
        n = self.nt
        z0 = r.H + top_f * (r.N - r.H)
        z1 = z0 - length * r.s
        rows = max(6, int(12 * self.q))
        rings = []
        hem_w = 0.022 * r.s
        zs = [z0 + (z1 - z0) * i / rows for i in range(rows + 1)]
        if trim is not None:
            zs.append(z1 + hem_w)
            zs.sort(reverse=True)
        f_top = top_f
        for z in zs:
            t = (z0 - z) / (z0 - z1)
            f = (z - r.H) / (r.N - r.H)
            ring = []
            for i in range(n):
                th = 2 * math.pi * i / n
                base = r.torso_point(max(f, -0.1) if f > -0.1 else -0.1, th, off)
                p0 = r.torso_point(f_top, th, off)
                d = Vector((base.x, base.y - r.torso_ring(f_top)[1], 0))
                d0 = Vector((p0.x, p0.y - r.torso_ring(f_top)[1], 0))
                rad = d0.length * (1 + flare * t ** 0.9)
                dd = d0.normalized()
                ring.append(Vector((dd.x * rad, r.torso_ring(f_top)[1] + dd.y * rad * 0.92, z)))
            rings.append(ring)
        rings.append([Vector((p.x * 0.9, p.y * 0.9, p.z + 0.004)) for p in rings[-1]])
        rings.insert(0, [r.torso_point(f_top, 2 * math.pi * i / n, off - 0.008) for i in range(n)])
        hipz = r.H
        yc = r.torso_ring(f_top)[1]

        def w(p):
            # b36: skinned to both thighs (all of it at the hem, split left / right within 7 cm of the centre line), so
            # a striding, pedalling or sitting thigh carries its half of the skirt with it instead of passing through
            back = smooth(yc + 0.02 * r.s, yc - 0.06 * r.s, p.y)  # 1 behind the hips: the seat stays covered sitting
            t = smooth(hipz + 0.09 - 0.12 * back, hipz - (0.26 + 0.06 * back) * r.s, p.z) ** 0.8
            side = max(-1.0, min(1.0, p.x / (0.07 * r.s)))
            wl = t * (0.5 + 0.5 * side)
            wr = t * (0.5 - 0.5 * side)
            base = r.torso_w(p)
            k = 1 - wl - wr
            out = {kk: v * k for kk, v in base.items()}
            out["thigh.L"] = wl
            out["thigh.R"] = wr
            return out

        def swf(ri, ci):
            if trim is not None and ri >= len(rings) - 3:
                return trim
            return sw
        grid_surface(P, rings, w, mask, swf)
        P.skirt = (z0, z1)  # b36: finish_target slims the legs hidden under it (shrink_under_skirt)

    def belt(self, P, f, hexc, off=0.022, buckle="#C9A45C"):
        sw = self.pal.sw(hexc, "cloth")
        self.torso_shell(P, f - 0.035, f + 0.035, off, self.M("fixed"), lambda a, b: sw, rows=2)
        r = self.r
        p = r.torso_point(f, 0.0, off + 0.004)
        ellipsoid(P, p, 0.018 * r.s, 0.006 * r.s, 0.016 * r.s, 8, 4, r.torso_w, self.M("fixed"), self.pal.sw(buckle, "cloth"), e=3)

    def panel(self, P, f0, f1, th0, th1, off, sw, mask, wfn=None, e=2.3):
        """a patch following the torso surface (apron bib, pocket, stripe) as a thin closed slab;
        below the hips it hangs straight down instead of wrapping the seat"""
        r = self.r
        tp = r.torso_point
        FH = -0.06
        span = r.N - r.H

        class _R:
            pass
        def hang(f, th, o, e=2.3):
            if f >= FH:
                return tp(f, th, o, e)
            p = tp(FH, th, o, e)
            return Vector((p.x, p.y + 0.01 * (FH - f), p.z - (FH - f) * span))
        r = _R()
        r.torso_point = hang
        r.torso_w = self.r.torso_w
        nth = max(5, int(10 * self.q))
        nf = max(3, int(6 * self.q))
        outer, inner = [], []
        for j in range(nf + 1):
            f = f0 + (f1 - f0) * j / nf
            outer.append([r.torso_point(f, th0 + (th1 - th0) * i / nth, off, e) for i in range(nth + 1)])
        # build as closed slab: outer rows then back along an inset
        rows = outer + [[r.torso_point(f1, th0 + (th1 - th0) * i / nth, off - 0.006, e) for i in range(nth + 1)]]
        rows = [[r.torso_point(f0, th0 + (th1 - th0) * i / nth, off - 0.006, e) for i in range(nth + 1)]] + rows
        grid_surface(P, rows, wfn or r.torso_w, mask, lambda a, b: sw, closed=False)
        # side walls
        for th in (th0, th1):
            a = [r.torso_point(f0 + (f1 - f0) * j / nf, th, off, e) for j in range(nf + 1)]
            b = [r.torso_point(f0 + (f1 - f0) * j / nf, th, off - 0.006, e) for j in range(nf + 1)]
            grid_surface(P, [a, b] if th == th0 else [b, a], wfn or r.torso_w, mask, lambda x, y: sw, closed=False)

    def strap(self, P, th, sw, off=0.028, f0=0.55, width=0.035):
        """shoulder strap over the top (front f0 -> over shoulder -> back f0)"""
        r = self.r
        pts = []
        for k in range(9):
            t = k / 8
            a = (-1 + 2 * t)  # -1 front, 1 back
            f = 0.98 - (0.98 - f0) * abs(a) ** 1.6
            thh = th if a < 0 else math.pi - th
            pts.append(r.torso_point(f, thh * abs(a) + (math.pi / 2 * (1 if th > 0 else -1)) * (1 - abs(a)), off + 0.012 * (1 - abs(a))))
        tube(P, pts, [width * 0.35 * r.s] * len(pts), 6, r.torso_w, self.M("fixed"), sw, squash=0.4, hint=Vector((0, 0, 1)))

    def backpack(self, P, hexc, trim):
        r = self.r
        s = r.s
        c = r.torso_point(0.6, math.pi, 0.075 * s)
        sw = self.pal.sw(hexc, "cloth")
        tw = self.pal.sw(trim, "cloth")
        wf = lambda p: {"spine": 1.0}
        ellipsoid(P, c, 0.14 * s * r.W, 0.06 * s, 0.17 * s, max(10, int(16 * self.q)), max(6, int(10 * self.q)), wf, self.M("fixed"), sw, e=3.2)
        ellipsoid(P, c + Vector((0, -0.06 * s, -0.07 * s)), 0.1 * s * r.W, 0.03 * s, 0.06 * s, max(8, int(12 * self.q)), 5, wf, self.M("fixed"), tw, e=3.2)
        for sx in (-1, 1):
            path = [r.torso_point(0.95, sx * 0.62 * math.pi, 0.02), r.torso_point(0.99, sx * 0.5 * math.pi, 0.012), r.torso_point(0.92, sx * 0.25 * math.pi, 0.014),
                    r.torso_point(0.7, sx * 0.3 * math.pi, 0.016), r.torso_point(0.45, sx * 0.4 * math.pi, 0.018)]
            path[1] = path[1] + Vector((0, 0, 0.012))
            tube(P, path, [0.012 * s] * 5, 6, r.torso_w, self.M("fixed"), tw, squash=0.45, hint=Vector((0, 0, 1)))

    def hood(self, P, sw, mask):
        r = self.r
        s = r.s
        n = max(10, int(18 * self.q))
        path = []
        for k in range(n + 1):
            a = -0.62 * math.pi + 1.24 * math.pi * k / n  # around the back of the neck
            th = math.pi + a
            path.append(r.torso_point(0.95, th, 0.035 * s))
        rad = [0.018 * s + 0.014 * s * math.cos((k / n - 0.5) * math.pi) for k in range(n + 1)]
        tube(P, path, rad, 8, lambda p: {"spine": 1.0}, mask, sw, squash=0.7)

    def gloves(self, P, hexc):
        sw = self.pal.sw(hexc, "cloth")
        for side in ("L", "R"):
            self.hand(P, side, sw, self.M("fixed"), scale=1.08)

    def socks(self, P, hexc, h=0.07):
        sw = self.pal.sw(hexc, "cloth")
        s2 = self.ankle_s()
        for side in ("L", "R"):
            self.limb_shell(P, side, False, s2 - h * self.r.s, s2 + 0.012, 0.006, self.M("fixed"), lambda s, th: sw)

    # ---------------- outfits
    def outfit(self, name, variant=None):
        r = self.r
        P = Part()
        T = self.SW("tint")
        TM = self.M("tint", 1.0)
        F = self.M("fixed")
        c = lambda h: self.pal.sw(h, "cloth")
        el = self.elbow_s
        kn = self.knee_s
        ank = self.ankle_s()
        wr = self.wrist_s()
        fem = r.sex == "female"
        if name == "casual":
            self.top(P, T, TM, neck="crew", hem=0.06, sleeve=el(0.42), neck_trim=c("#F4EFE6"), cuff=c("#F4EFE6"), flare=0.0)  # tucked
            self.shorts(P, c("#3E5C86"), F, ank, top=0.16, trim=c("#6F8DB5"), off=0.02)
            self.belt(P, 0.12, "#6B4A33", off=0.026)
            self.shoes(P, "#F5F2EA", "#D86A4A")
        elif name == "cycling":
            self.top(P, T, TM, neck="hi", hem=-0.06, sleeve=el(0.45), neck_trim=c("#2B2F36"), hem_trim=c("#2B2F36"), cuff=c("#2B2F36"), off=0.016)
            self.panel(P, 0.35, 0.62, 0.75, 1.25, 0.02, c("#FFFFFF"), F)
            self.panel(P, 0.35, 0.62, -1.25, -0.75, 0.02, c("#FFFFFF"), F)
            self.shorts(P, c("#24272D"), F, kn(0.82), trim=c("#E2E24A"), top=0.1, off=0.01)
            self.socks(P, "#FFFFFF", 0.08)
            self.shoes(P, "#2B2F36", "#E2E24A")
            self.gloves(P, "#2B2F36")
        elif name == "hoodie":
            self.top(P, T, TM, neck="hi", hem=-0.14, sleeve=wr, hem_trim=c("#E9E4DA"), cuff=c("#E9E4DA"), off=0.02)
            self.hood(P, T, TM)
            self.panel(P, 0.05, 0.3, -0.65, 0.65, 0.028, T, self.M("tint", 0.8))  # kangaroo pocket
            for sx in (-1, 1):
                p = r.torso_point(0.92, sx * 0.14, 0.03)
                tube(P, [p, p + Vector((0, 0.006, -0.08 * r.s))], [0.004, 0.004], 5, r.torso_w, F, c("#F4EFE6"))
            self.shorts(P, c("#6B6F78"), F, ank, trim=c("#4F535C"), top=0.12, waist=c("#4F535C"), off=0.012)
            self.shoes(P, "#E4E0D8", "#8C4F3E")
        elif name == "business":
            self.top(P, T, self.M("tint", 0.32), neck="crew", hem=0.06, sleeve=wr - 0.01, off=0.01, flare=0.0)
            # blazer: open V over the shirt
            jacket = c("#33415C" if not fem else "#4A3F5E")
            self.torso_shell(P, -0.07, lambda th: 1.02 - 0.34 * max(0.0, math.cos(th)) ** 6, 0.026, F, lambda f, th: jacket, flare=0.01,
                             trims=[("top", 0.03, c("#26324A" if not fem else "#3A3050"))])
            self.sleeves(P, wr - 0.025, jacket, F, off=0.02)
            tie = [r.torso_point(0.97, 0, 0.018), r.torso_point(0.9, 0, 0.021), r.torso_point(0.72, 0, 0.022), r.torso_point(0.62, 0, 0.022)]
            if not fem:
                tube(P, tie, [0.009, 0.014, 0.017, 0.006], 6, r.torso_w, F, c("#B8433F"), squash=0.3, hint=Vector((1, 0, 0)))
            self.shorts(P, c("#2F3440" if not fem else "#3B3347"), F, ank, top=0.16, off=0.018)
            self.shoes(P, "#5A3A28", "#2C211B")
        elif name == "sundress":
            self.top(P, T, TM, neck="scoop", hem=0.12, sleeve=None, off=0.01, neck_trim=c("#FFF8EC"))
            self.skirt(P, T, TM, 0.2, 0.52 if not r.child else 0.4, 0.55, trim=c("#FFF8EC"))
            self.belt(P, 0.2, "#FFF8EC", off=0.018, buckle="#FFF8EC")
            for sx in (-1, 1):
                pass
            self.shoes(P, "#C99A6B", "#8A5E3C")
        elif name == "uniform":  # park / transit uniform: sage polo, khakis
            self.top(P, c("#7E9C7A"), F, neck="crew", hem=0.06, sleeve=el(0.45), neck_trim=c("#E9E4D6"), cuff=c("#667F62"), flare=0.0)
            p = r.torso_point(0.66, 0.3, 0.016)
            ellipsoid(P, p, 0.022 * r.s, 0.005, 0.028 * r.s, 8, 4, r.torso_w, F, c("#E7C35A"), e=3)
            self.shorts(P, c("#C8B48A"), F, ank, top=0.16, trim=c("#B19C73"), off=0.02)
            self.belt(P, 0.12, "#3A2C22", off=0.026)
            self.shoes(P, "#4A3A2E", "#2A221C")
        elif name == "furman":  # Furman purple hoodie, white band, backpack
            pur = c("#5B3A8E")
            self.top(P, pur, F, neck="hi", hem=-0.14, sleeve=wr, hem_trim=c("#472C72"), cuff=c("#472C72"), off=0.02)
            self.hood(P, pur, F)
            self.panel(P, 0.58, 0.68, -0.7, 0.7, 0.024, c("#FFFFFF"), F)
            self.shorts(P, c("#C9B98F"), F, kn(0.85), trim=c("#B3A37A"), top=0.12, off=0.012)
            self.socks(P, "#FFFFFF", 0.06)
            self.shoes(P, "#FFFFFF", "#5B3A8E")
            self.backpack(P, "#34495E", "#22303F")
        elif name == "barista":  # Swamp Rabbit Cafe: cream tee, green apron, black pants
            self.top(P, c("#F1E8D8"), F, neck="crew", hem=0.06, sleeve=el(0.35), cuff=c("#DDD1BC"), flare=0.0)
            self.shorts(P, c("#2C2C30"), F, ank, top=0.16, off=0.02)
            ap = c("#3E6B4A")
            self.panel(P, -0.42 if not r.child else -0.3, 0.8, -1.05, 1.05, 0.03, ap, F, wfn=self.apron_w)
            self.panel(P, 0.66, 0.74, -0.2, 0.2, 0.034, c("#F1E8D8"), F)  # rabbit logo patch
            self.strap(P, 0.28, ap, off=0.022, f0=0.78)
            self.strap(P, -0.28, ap, off=0.022, f0=0.78)
            self.belt(P, 0.18, "#2F553A", off=0.034, buckle="#2F553A")
            self.shoes(P, "#2C2C30", "#1C1C1E")
        elif name == "gardener":  # Falls Park gardener: green tee, brown overalls, gloves, boots
            self.top(P, c("#6F9A5B"), F, neck="crew", hem=0.1, sleeve=el(0.45), cuff=c("#5C8249"), flare=0.0)
            ov = c("#8A6844")
            self.shorts(P, ov, F, ank, top=0.3, trim=c("#6F5236"), off=0.02)
            self.panel(P, 0.3, 0.78, -0.75, 0.75, 0.026, ov, F)
            self.panel(P, 0.52, 0.66, -0.25, 0.25, 0.03, c("#6F5236"), F)
            self.strap(P, 0.3, ov, off=0.024, f0=0.72)
            self.strap(P, -0.3, ov, off=0.024, f0=0.72)
            self.gloves(P, "#D8B56A")
            self.shoes(P, "#4F6B3F", "#33452A")
            self.socks(P, "#4F6B3F", 0.1)
        elif name == "trolley":  # trolley driver: white shirt, red vest, navy trousers, navy tie
            self.top(P, c("#F6F4EE"), F, neck="crew", hem=0.06, sleeve=el(0.42), off=0.01, cuff=c("#E4E0D6"), flare=0.0)
            red = c("#B9352F")
            self.torso_shell(P, -0.05, lambda th: 0.98 - 0.3 * max(0.0, math.cos(th)) ** 4, 0.026, F, lambda f, th: red, flare=0.006,
                             trims=[("top", 0.03, c("#23304D")), ("bot", 0.035, c("#23304D"))])
            tie = [r.torso_point(0.99, 0, 0.014), r.torso_point(0.9, 0, 0.02), r.torso_point(0.75, 0, 0.028)]
            tube(P, tie, [0.008, 0.013, 0.012], 6, r.torso_w, F, c("#23304D"), squash=0.3, hint=Vector((1, 0, 0)))
            p = r.torso_point(0.64, 0.35, 0.026)
            ellipsoid(P, p, 0.018 * r.s, 0.005, 0.01 * r.s, 8, 4, r.torso_w, F, c("#E7C35A"), e=3)
            self.shorts(P, c("#23304D"), F, ank, top=0.14, off=0.017)
            self.shoes(P, "#1F1F24", "#111114")
        elif name == "biketaxi":  # Greenville Bike Taxi: lime jersey, black panels, shorts, gloves
            self.top(P, c("#B4D234"), F, neck="hi", hem=-0.06, sleeve=el(0.45), off=0.016, neck_trim=c("#1E2226"), hem_trim=c("#1E2226"), cuff=c("#1E2226"))
            self.panel(P, 0.3, 0.86, 0.85, 1.35, 0.02, c("#1E2226"), F)
            self.panel(P, 0.3, 0.86, -1.35, -0.85, 0.02, c("#1E2226"), F)
            self.panel(P, 0.52, 0.66, -0.45, 0.45, 0.02, c("#FFFFFF"), F)
            self.shorts(P, c("#1E2226"), F, kn(0.85), trim=c("#B4D234"), top=0.1, off=0.01)
            self.gloves(P, "#1E2226")
            self.socks(P, "#FFFFFF", 0.07)
            self.shoes(P, "#1E2226", "#B4D234")
        elif name == "runner":  # tank + short shorts + bright shoes
            self.top(P, T, TM, neck="scoop", hem=-0.04, sleeve=None, off=0.017, neck_trim=c("#FFFFFF"), hem_trim=c("#FFFFFF"))
            self.shorts(P, c("#2E3440"), F, kn(0.42), trim=c("#FF7A59"), top=0.1, off=0.01)
            for side in ("L", "R"):  # wristband
                self.limb_shell(P, side, True, wr - 0.05, wr - 0.02, 0.006, F, lambda s, th: c("#FF7A59"))
            self.socks(P, "#FFFFFF", 0.04)
            self.shoes(P, "#FF7A59", "#FFFFFF")
        return P

    def apron_w(self, p):
        r = self.r
        t = smooth(r.H + 0.02, r.H - 0.3 * r.s, p.z)
        base = r.torso_w(p)
        k = 1 - t * 0.5
        out = {kk: v * k for kk, v in base.items()}
        out["thigh.L"] = t * 0.25
        out["thigh.R"] = t * 0.25
        return out


# ----------------------------------------------------------------------------------------------
# rider outfits (authored, single mesh)
RIDER_LOOKS = {
    "casual": dict(skin="#D9A377", hair="#3F2A1D", hairstyle="crop", face="oval", outfit="casual_rider"),
    "cycling": dict(skin="#D9A377", hair="#3F2A1D", hairstyle="crop", face="oval", outfit="cycling_rider"),
    "furman": dict(skin="#D9A377", hair="#3F2A1D", hairstyle="crop", face="oval", outfit="furman"),
    "jogger": dict(skin="#D9A377", hair="#3F2A1D", hairstyle="cap", face="oval", outfit="jogger_rider"),
    "skater": dict(skin="#D9A377", hair="#3F2A1D", hairstyle="crop", face="oval", outfit="skater_rider"),
}
LEGACY_LOOKS = {  # one fixed person each (content.gd leaves skin/hair tints white for these)
    "slim": dict(skin="#EDC3A2", hair="#9C4E2B", hairstyle="bob", face="oval", outfit="casual"),
    "average": dict(skin="#94603D", hair="#1F1712", hairstyle="curls", face="round", outfit="casual"),
    "athletic": dict(skin="#BC7F55", hair="#3F2A1D", hairstyle="crop", face="angular", outfit="cycling"),
    "sturdy": dict(skin="#6E4128", hair="#1F1712", hairstyle="crop", face="glasses", outfit="furman"),
}

FACES = {
    "oval": (dict(wz=1.03, cheek=0.05), dict()),
    "round": (dict(wx=1.06, wz=0.97, cheek=0.09), dict(smile=0.008, mouth_w=0.019, eye_x=0.045)),
    "angular": (dict(e=2.5, cheek=0.02, jaw=0.08), dict(brow_t=0.005, brow_tilt=-0.004, smile=0.004, mouth_w=0.015, blush=False)),
    "glasses": (dict(wz=1.02, cheek=0.05), dict(glasses=True)),
    "freckles": (dict(wx=1.03, cheek=0.07), dict(freckles=True, smile=0.007)),
    "beard": (dict(wz=1.02, cheek=0.04), dict(beard=True, blush=False, brow_t=0.005)),
}


def rider_outfit(bld, name):
    r = bld.r
    P = Part()
    c = lambda h: bld.pal.sw(h, "cloth")
    F = bld.M("fixed")
    el, kn, ank, wr = bld.elbow_s, bld.knee_s, bld.ankle_s(), bld.wrist_s()
    if name == "casual_rider":  # the player's everyday look: teal tee, denim, white sneakers
        bld.top(P, c("#2F8C8C"), F, neck="crew", hem=0.06, sleeve=el(0.42), neck_trim=c("#F4EFE6"), cuff=c("#F4EFE6"), flare=0.0)
        bld.panel(P, 0.56, 0.7, -0.35, 0.35, 0.016, c("#F2C14E"), F)
        bld.shorts(P, c("#3E5C86"), F, ank, top=0.16, trim=c("#6F8DB5"), off=0.02)
        bld.belt(P, 0.12, "#6B4A33", off=0.026)
        bld.shoes(P, "#F5F2EA", "#D86A4A")
    elif name == "cycling_rider":  # Swamp Rabbit green kit, cream trim, helmet
        bld.top(P, c("#3F8F5A"), F, neck="hi", hem=-0.06, sleeve=el(0.45), neck_trim=c("#F2E6C8"), hem_trim=c("#F2E6C8"), cuff=c("#F2E6C8"), off=0.016)
        bld.panel(P, 0.45, 0.58, -1.0, 1.0, 0.02, c("#F2E6C8"), F)
        bld.shorts(P, c("#24272D"), F, kn(0.82), trim=c("#3F8F5A"), top=0.1, off=0.01)
        bld.socks(P, "#FFFFFF", 0.08)
        bld.shoes(P, "#F5F2EA", "#3F8F5A")
        bld.gloves(P, "#24272D")
    elif name == "jogger_rider":  # tank, shorts, cap
        bld.top(P, c("#E0604A"), F, neck="scoop", hem=-0.04, sleeve=None, off=0.017, neck_trim=c("#FFFFFF"), hem_trim=c("#FFFFFF"))
        bld.shorts(P, c("#2E3440"), F, kn(0.42), trim=c("#E0604A"), top=0.1, off=0.01)
        bld.socks(P, "#FFFFFF", 0.04)
        bld.shoes(P, "#F5F2EA", "#E0604A")
    elif name == "skater_rider":  # jersey, shorts, knee/elbow pads
        bld.top(P, c("#3C6FB6"), F, neck="crew", hem=-0.07, sleeve=el(0.5), neck_trim=c("#F2C14E"), hem_trim=c("#F2C14E"), cuff=c("#F2C14E"), off=0.02)
        bld.shorts(P, c("#2E3440"), F, kn(0.95), trim=c("#F2C14E"), top=0.12, off=0.012)
        for side in ("L", "R"):
            l1, l2 = r.chain_len(side, False)
            bld.limb_shell(P, side, False, l1 - 0.06, l1 + 0.07, 0.036, F, lambda s, th: c("#2A2D33"), rows_k=2.0)
            a1, a2 = r.chain_len(side, True)
            bld.limb_shell(P, side, True, a1 - 0.04, a1 + 0.05, 0.03, F, lambda s, th: c("#2A2D33"), rows_k=2.0)
        bld.socks(P, "#FFFFFF", 0.09)
        bld.shoes(P, "#2A2D33", "#F2C14E")
    else:
        return bld.outfit(name)
    return P


# road / commuter bike helmet (build 3): an elongated teardrop shell that sits ON the skull, not a bowl over the ears.
# rim: high on the brow, above the ears, dipping at the nape; the tail runs back past the skull and narrows;
# painted vent slots, a stripe along the ridge, a dark liner rim and a chin-strap hint. ~350-520 tris.
HELMET_VARIANTS = {  # id: (shell hex, accent hex); "riding" helmets are tinted at runtime through the R mask
    "white": ("#F5F2EA", "#3F8F5A"), "teal": ("#356B78", "#F2E6C8"), "red": ("#D2453A", "#2A2D33"),
    "yellow": ("#F2C14E", "#2A2D33"), "black": ("#2B2F36", "#E2E24A"), "blue": ("#3C6FB6", "#F5F2EA")}


def helmet(bld, shape, hexc, stripe, with_hair=True, tint=False):
    """Road / commuter bike helmet (build 3, rev 2). A thin shell that hugs the skull (1.1 cm off the head at the sides,
    1.9 cm on the crown): rounded front, crown highest behind the middle, a longer tapered tail over the occipital.
    The lower edge sits just above the brow in front and above the ears, dropping over the nape. Dark recessed-look
    vent slots run front to back, a ridge stripe, a lip that turns in and seats on the tucked hair, and flat chin straps
    (continuous ribbons in front of and behind the ear, meeting under the jaw, lying on the skin)."""
    P = Part()
    r = bld.r
    hs = r.hs
    c = r.head_c
    q = bld.q
    if with_hair:
        bld.hair_shell(P, shape, lambda az: 0.02 + 0.36 * max(0.0, math.cos(az)) ** 2, lambda az, el: 0.006 * hs)
    nu = max(14, int(24 * q))
    nu += nu % 2
    nv = max(3, int(5 * q))

    def rim(az):  # lower edge elevation: brow line in front, above the ears, dropping over the occipital
        return 0.34 - 0.24 * max(0.0, -math.cos(az)) ** 1.6

    def pos(az, el, extra):
        p = r.head_point(az, el, extra, shape)
        d = p - c
        back = max(0.0, -math.cos(az))
        s = max(0.0, math.sin(el))
        d.y -= (0.030 * hs * back ** 1.4 * (0.35 + 0.65 * math.cos(el)) + 0.022 * hs * s * s)  # tail, and the crown moves back
        d.x *= 1 - 0.07 * back ** 1.5
        d.z += 0.016 * hs * s * s
        return c + d

    def thick(az, el):
        return (0.011 + 0.008 * max(0.0, math.sin(el))) * hs

    azs = [2 * math.pi * i / nu for i in range(nu)]
    rows = []
    for j in range(nv + 1):
        t = j / nv
        row = []
        for az in azs:
            el = math.pi / 2 * 0.97 + (rim(az) - math.pi / 2 * 0.97) * t
            row.append(pos(az, el, thick(az, el)))
        rows.append(row)
    rows.append([pos(az, rim(az) - 0.035, thick(az, rim(az)) * 0.7) for az in azs])   # lip turning in
    rows.append([pos(az, rim(az) - 0.075, -0.003 * hs) for az in azs])                  # seated on the (tucked) hair
    dark = bld.pal.sw("#23272C", "cloth")
    acc = bld.pal.sw(stripe, "cloth")
    shell_sw = bld.SW("tint") if tint else bld.pal.sw(hexc, "cloth")
    shell_m = bld.M("tint", 1.0) if tint else bld.M("fixed")
    nrows = len(rows) - 1

    def swf(rr, cc):
        if rr < 0:
            return shell_sw
        if rr >= nrows - 2:
            return dark
        az = azs[cc] + math.pi / nu  # cell centre
        if rr >= 1 and abs(math.sin(az)) < 0.3 and math.cos(az) > 0:
            return acc
        return shell_sw
    f_before = len(P.f)
    v_before = len(P.v)
    grid_surface(P, rows, r.head_w, shell_m, swf, pole0=pos(0, math.pi / 2, thick(0, math.pi / 2)))
    shell_bvh = BVHTree.FromPolygons([tuple(v) for v in P.v], [tuple(f) for f in P.f[f_before:]])
    # vent slots: near-black insets running front to back, tapered ends (u = sideways, v = forwards on the unit dome)
    vent = bld.pal.sw("#101317", "cloth")
    fm = bld.M("fixed")

    def dome(u, v, lift):
        # target point from the ideal dome, then dropped onto the actual (faceted) shell so the slot lies on it
        rr = min(0.93, math.hypot(u, v))
        az = math.atan2(u, v)
        el = math.acos(rr)
        p = pos(az, el, thick(az, el))
        hit, nrm, _, _ = shell_bvh.ray_cast(Vector((p.x, p.y, p.z + 0.15)), Vector((0, 0, -1)))
        if hit is None:
            return p
        if nrm.dot(hit - c) < 0:
            nrm = -nrm
        return hit + nrm * lift * hs
    for u0, v0, v1 in ((0.15, 0.58, -0.66), (0.40, 0.42, -0.42)):
        for sx in (-1, 1):
            ws = [0.012, 0.028, 0.038, 0.040, 0.038, 0.028, 0.012]
            st = [(v0 + (v1 - v0) * k / 6, ws[k]) for k in range(7)]
            cols = []
            for v, w in st:
                a = P.add_v(dome(sx * u0 - w, v, 0.0026), r.head_w(c), fm)
                b = P.add_v(dome(sx * u0 + w, v, 0.0026), r.head_w(c), fm)
                cols.append((a, b))
            for k in range(6):
                a0, b0 = cols[k]
                a1, b1 = cols[k + 1]
                P.add_f((a0, b0, b1, a1), vent)
                P.add_f((a1, b1, b0, a0), vent)
    # chin straps: flat ribbons on the skin, double sided so culling never loses them
    strap = bld.pal.sw("#23272C", "cloth")
    hw = 0.0058 * hs

    def ribbon(path0):
        path = []
        for k in range(len(path0) - 1):
            for m in range(3):
                f = m / 3
                path.append((path0[k][0] + (path0[k + 1][0] - path0[k][0]) * f, path0[k][1] + (path0[k + 1][1] - path0[k][1]) * f))
        path.append(path0[-1])
        L, R = [], []
        for k, (a, e) in enumerate(path):
            p = r.head_point(a, e, 0.008 * hs, shape)
            a2, e2 = path[min(k + 1, len(path) - 1)]
            a1, e1 = path[max(k - 1, 0)]
            t = r.head_point(a2, e2, 0.008 * hs, shape) - r.head_point(a1, e1, 0.008 * hs, shape)
            n = (p - c).normalized()
            s = n.cross(t).normalized() * hw
            L.append(P.add_v(p + s, r.head_w(p), fm))
            R.append(P.add_v(p - s, r.head_w(p), fm))
        for k in range(len(path) - 1):
            P.add_f((L[k], R[k], R[k + 1], L[k + 1]), strap)
            P.add_f((L[k + 1], R[k + 1], R[k], L[k]), strap)
    for sx in (-1, 1):
        jaw = (sx * 1.45, -0.92)
        ribbon([(sx * 1.10, rim(sx * 1.10) + 0.03), (sx * 1.14, -0.15), (sx * 1.28, -0.6), jaw])
        ribbon([(sx * 2.05, rim(sx * 2.05) + 0.03), (sx * 1.95, -0.2), (sx * 1.72, -0.65), jaw])
        ribbon([jaw, (sx * 0.95, -1.08), (sx * 0.35, -1.16)])
    return P


# ----------------------------------------------------------------------------------------------
# blender object creation / export
def make_obj(name, part, arm, pal, mat, masks):
    me = bpy.data.meshes.new(name)
    me.from_pydata([tuple(v) for v in part.v], [], part.f)
    me.update()
    # outward winding: each connected island is flipped when its signed volume is negative
    bm = bmesh.new()
    bm.from_mesh(me)
    bm.faces.ensure_lookup_table()
    seen = set()
    flips = []
    for f0 in bm.faces:
        if f0.index in seen:
            continue
        isl, stack = [], [f0]
        seen.add(f0.index)
        while stack:
            f = stack.pop()
            isl.append(f)
            for e in f.edges:
                for g in e.link_faces:
                    if g.index not in seen:
                        seen.add(g.index)
                        stack.append(g)
        cen = sum((v.co for f in isl for v in f.verts), Vector()) / sum(len(f.verts) for f in isl)
        vol = 0.0
        for f in isl:
            vs = [v.co - cen for v in f.verts]
            for i in range(1, len(vs) - 1):
                vol += vs[0].dot(vs[i].cross(vs[i + 1]))
        if vol < 0:
            flips.extend(f.index for f in isl)
    bm.to_mesh(me)
    bm.free()
    me.update()
    if flips:
        fl = set(flips)
        for poly in me.polygons:
            if poly.index in fl:
                poly.flip()
        me.update()
    ob = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(ob)
    for p in me.polygons:
        p.use_smooth = True
    me.materials.append(mat)
    # UVs: swatch per face; loops whose vertex normal faces down take the shade half
    uvl = me.uv_layers.new(name="UVMap")
    for poly, sw in zip(me.polygons, part.fs):
        for li in poly.loop_indices:
            vi = me.loops[li].vertex_index
            n = me.vertices[vi].normal
            uvl.data[li].uv = pal.uv(sw, (n.z < -0.62 and pal.keys[sw][1] == "skin") or (n.z < -0.4 and pal.keys[sw][1] == "hair"))
    if masks:
        ca = me.color_attributes.new("Color", "FLOAT_COLOR", "POINT")
        for i, m in enumerate(part.m):
            ca.data[i].color = (m[0], m[1], m[2], 1.0)
        me.color_attributes.active_color = ca
    groups = {}
    for i, w in enumerate(part.w):
        tot = sum(max(0.0, x) for x in w.values())
        items = sorted(((k, v / tot) for k, v in w.items() if v > 1e-4), key=lambda kv: -kv[1])[:4]
        tot = sum(v for _, v in items)
        for k, v in items:
            groups.setdefault(k, []).append((i, v / tot))
    for bname in [b.name for b in arm.data.bones]:
        vg = ob.vertex_groups.new(name=bname)
        for i, v in groups.get(bname, []):
            vg.add([i], v, "REPLACE")
    ob.parent = arm
    mod = ob.modifiers.new("Armature", "ARMATURE")
    mod.object = arm
    return ob


def make_material(name, albedo_img, orm_img, masks):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    m.use_backface_culling = True
    nt = m.node_tree
    bsdf = nt.nodes["Principled BSDF"]
    t = nt.nodes.new("ShaderNodeTexImage")
    t.image = albedo_img
    t.interpolation = "Linear"
    nt.links.new(t.outputs[0], bsdf.inputs["Base Color"])
    o = nt.nodes.new("ShaderNodeTexImage")
    o.image = orm_img
    sep = nt.nodes.new("ShaderNodeSeparateColor")
    nt.links.new(o.outputs[0], sep.inputs[0])
    nt.links.new(sep.outputs[1], bsdf.inputs["Roughness"])
    nt.links.new(sep.outputs[2], bsdf.inputs["Metallic"])
    if masks:  # keep the vertex colour referenced so the exporter writes COLOR_0 (masks, never albedo in game)
        va = nt.nodes.new("ShaderNodeVertexColor")
        va.layer_name = "Color"
    return m


SKATE_LIFT = 0.08  # player.gd MODES.skates offset: crowd.gd lifts rider_skater by this over a static vehicles/skates.glb


def plant_feet_on_skates(arm, clips=("skate", "idle"), lift=SKATE_LIFT):
    """crowd.gd shows rider_skater over vehicles/skates.glb whose foot bones stay at rest (only player.gd copies the
    rider's feet onto the skates). Re-bake the listed clips so both feet sit exactly on those boots every frame: the
    upper body keeps Codex's motion, the hips drop into a bent-knee skating stance, the legs are solved by two-bone IK
    to the boot positions, the feet take the boots' rest orientation and the toes rest flat. Names/lengths unchanged."""
    sc = bpy.context.scene
    pbs = arm.pose.bones
    bones = arm.data.bones
    report = {}
    for clip in clips:
        act = next((a for a in bpy.data.actions if a.name == clip), None)
        if act is None:
            continue
        f0, f1 = int(act.frame_range[0]), int(act.frame_range[1])
        arm.animation_data_create()
        arm.animation_data.action = act
        if hasattr(arm.animation_data, "action_slot") and act.slots:
            arm.animation_data.action_slot = act.slots[0]
        cap = {}
        for f in range(f0, f1 + 1):
            sc.frame_set(f)
            bpy.context.view_layer.update()
            cap[f] = {pb.name: (pb.matrix_basis.copy(), pb.matrix.copy()) for pb in pbs}
        # targets: boot foot heads (vehicles/skates foot.L/R rest) in rider armature space
        tgt = {s: bones["foot." + s].matrix_local.copy() for s in ("L", "R")}
        for s in tgt:
            tgt[s].translation.z -= lift
        L = {s: ((bones["thigh." + s].tail_local - bones["thigh." + s].head_local).length,
                 (bones["shin." + s].tail_local - bones["shin." + s].head_local).length) for s in ("L", "R")}
        need = 0.0
        for f in cap:
            for s in ("L", "R"):
                h = cap[f]["thigh." + s][1].translation
                t = tgt[s].translation
                reach = 0.965 * (L[s][0] + L[s][1])
                dxy = math.hypot(h.x - t.x, h.y - t.y)
                dz_ok = math.sqrt(max(0.0, reach ** 2 - dxy ** 2))
                need = max(need, (h.z - t.z) - dz_ok)
        drop = max(need, 0.0) + 0.035  # a relaxed knee bend on top of what reaching the boots needs
        old_name = act.name
        act.name = old_name + "_codex"
        new = bpy.data.actions.new(old_name)
        arm.animation_data.action = new
        worst = 0.0
        for f in range(f0, f1 + 1):
            sc.frame_set(f)
            for pb in pbs:
                pb.matrix_basis = cap[f][pb.name][0]
            bpy.context.view_layer.update()
            hm = cap[f]["hips"][1].copy()
            hm.translation.z -= drop
            pbs["hips"].matrix = hm
            bpy.context.view_layer.update()
            for s in ("L", "R"):
                th, sh, ft, to = pbs["thigh." + s], pbs["shin." + s], pbs["foot." + s], pbs["toe." + s]
                a, b = L[s]
                h = th.matrix.translation.copy()
                t = tgt[s].translation.copy()
                dv = t - h
                d = min(dv.length, (a + b) * 0.9999)
                u = dv.normalized()
                pole = Vector((0, 1, 0)) - u * u.y  # knees bend forward (+Y front)
                pole.normalize()
                ca = (a * a + d * d - b * b) / (2 * a * d)
                sa = math.sqrt(max(0.0, 1 - ca * ca))
                knee = h + (u * ca + pole * sa) * a

                def aim(pb, head, tail):
                    m = pb.matrix.copy()
                    cur = (m.to_3x3() @ Vector((0, 1, 0))).normalized()
                    q = cur.rotation_difference((tail - head).normalized())
                    r = (q.to_matrix() @ m.to_3x3()).to_4x4()
                    r.translation = head
                    pb.matrix = r
                    bpy.context.view_layer.update()
                aim(th, h, knee)
                aim(sh, knee, t)
                ft.matrix = tgt[s]
                bpy.context.view_layer.update()
                to.matrix_basis = Matrix.Identity(4)
                bpy.context.view_layer.update()
                worst = max(worst, (ft.matrix.translation - t).length)
            for pb in pbs:
                pb.keyframe_insert("location", frame=f)
                pb.keyframe_insert("rotation_quaternion", frame=f)
                pb.keyframe_insert("scale", frame=f)
        bpy.data.actions.remove(act)
        report[old_name] = {"frames": [f0, f1], "hip_drop_m": round(drop, 4), "max_foot_error_m": round(worst, 5)}
        print("PLANTED", old_name, report[old_name])
    arm.animation_data.action = None
    return report


def load_rig(glb):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.context.scene.render.fps = 24
    bpy.ops.import_scene.gltf(filepath=glb)
    arm = next(o for o in bpy.data.objects if o.type == "ARMATURE")
    front = next((o for o in bpy.data.objects if o.name.startswith("front_reference")), None)
    for o in list(bpy.data.objects):
        if o.type == "MESH":
            me = o.data
            bpy.data.objects.remove(o)
            if me.users == 0:
                bpy.data.meshes.remove(me)
    for m in list(bpy.data.materials):
        bpy.data.materials.remove(m)
    for im in list(bpy.data.images):
        bpy.data.images.remove(im)
    arm.data.pose_position = "REST"
    return arm, front


def export(path, masks):
    bpy.context.scene.frame_set(1)
    for o in bpy.data.objects:
        if o.type == "ARMATURE":
            o.data.pose_position = "POSE"
    bpy.ops.export_scene.gltf(filepath=path, export_format="GLB", export_animations=True, export_animation_mode="ACTIONS",
                              export_force_sampling=True, export_optimize_animation_size=False, export_keep_originals=True,
                              export_vertex_color="ACTIVE" if masks else "NONE", export_all_vertex_colors=False,
                              export_skins=True, export_influence_nb=4, export_def_bones=False, export_yup=True,
                              export_apply=False, export_tangents=False, export_extras=False, export_reset_pose_bones=True,
                              export_rest_position_armature=True, export_anim_slide_to_zero=False, export_frame_range=False,
                              export_materials="EXPORT", export_image_format="AUTO")


def strip_embedded_images(path):
    """Blender's keep-originals GLB writes images with both uri and bufferView (Godot warns). Keep the external
    uri, drop the embedded copies and compact the binary chunk."""
    import struct
    b = open(path, "rb").read()
    jl = struct.unpack("<I", b[12:16])[0]
    j = json.loads(b[20:20 + jl])
    off = 20 + jl
    bl = struct.unpack("<I", b[off:off + 4])[0]
    bin_ = b[off + 8:off + 8 + bl]
    drop = set()
    for im in j.get("images", []):
        if "uri" in im and "bufferView" in im:
            drop.add(im.pop("bufferView"))
            im.pop("mimeType", None)
    if not drop:
        return
    remap, views, out = {}, [], bytearray()
    for i, v in enumerate(j["bufferViews"]):
        if i in drop:
            continue
        while len(out) % 4:
            out += b"\0"
        data = bin_[v.get("byteOffset", 0):v.get("byteOffset", 0) + v["byteLength"]]
        v = dict(v)
        v["byteOffset"] = len(out)
        out += data
        remap[i] = len(views)
        views.append(v)
    j["bufferViews"] = views
    for a in j.get("accessors", []):
        if "bufferView" in a:
            a["bufferView"] = remap[a["bufferView"]]
    for im in j.get("images", []):
        if "bufferView" in im:
            im["bufferView"] = remap[im["bufferView"]]
    while len(out) % 4:
        out += b"\0"
    j["buffers"][0]["byteLength"] = len(out)
    js = json.dumps(j, separators=(",", ":")).encode()
    js += b" " * ((4 - len(js) % 4) % 4)
    total = 12 + 8 + len(js) + 8 + len(out)
    with open(path, "wb") as f:
        f.write(struct.pack("<III", 0x46546C67, 2, total))
        f.write(struct.pack("<II", len(js), 0x4E4F534A) + js)
        f.write(struct.pack("<II", len(out), 0x004E4942) + bytes(out))


def sha(path):
    return hashlib.sha256(open(path, "rb").read()).hexdigest()


# ----------------------------------------------------------------------------------------------
# player wardrobe: rider_wardrobe_<build>.glb, same rider_rig + 16 clips, toggleable parts, runtime skin / hair tints
WARDROBE_BUILDS = ["male", "female"]
WARDROBE_OUTFITS = {  # node suffix: (display name, headwear)
    "casual": ("Everyday tee and jeans", False), "cycling": ("Swamp Rabbit cycling kit", True),
    "furman": ("Furman hoodie", False), "jogger": ("Trail runner", False), "skater": ("Skate jersey and pads", True),
    "sundress": ("Sundress", False), "hoodie": ("Green hoodie", False), "business": ("Downtown suit", False),
    "flannel": ("Flannel and jeans", False), "rainshell": ("Rain shell", False),
    "volunteer": ("Trail volunteer vest", False), "wintercoat": ("Winter coat and scarf", False)}
WARDROBE_HAIR = {"crop": "Short crop", "curls": "Curls", "ponytail": "Ponytail", "bob": "Bob", "long": "Long",
                 "bald": "Bald", "cap": "Ball cap", "bun": "Top bun", "afro": "Afro"}
WARDROBE_UNDER = ["ponytail", "long", "bob"]  # b36: styles that come out from under a helmet / hat (hair_under_<style>)
WARDROBE_FACES = {"male": {"oval": "Classic", "round": "Round", "glasses": "Glasses", "beard": "Beard"},
                  "female": {"oval": "Classic", "round": "Round", "glasses": "Glasses", "freckles": "Freckles"}}
SKIN_NAMES = ["Porcelain", "Fair", "Light tan", "Tan", "Brown", "Deep brown", "Dark brown"]
HAIR_NAMES = ["Black", "Dark brown", "Brown", "Auburn", "Blond", "Grey"]


def wardrobe_outfit(bld, name, shape):
    r = bld.r
    c = lambda h: bld.pal.sw(h, "cloth")
    F = bld.M("fixed")
    el, kn, ank, wr = bld.elbow_s, bld.knee_s, bld.ankle_s(), bld.wrist_s()
    fixed = {"casual": "casual_rider", "cycling": "cycling_rider", "jogger": "jogger_rider", "skater": "skater_rider"}
    tints = {"sundress": "#E7B94A", "hoodie": "#6DB38A", "business": "#DCE8F2", "furman": None}
    if name in fixed:
        P = rider_outfit(bld, fixed[name])
        if name == "cycling":
            P.extend(helmet(bld, shape, "#F5F2EA", "#3F8F5A", with_hair=False))
        if name == "skater":
            P.extend(helmet(bld, shape, "#E0604A", "#2A2D33", with_hair=False))
        return P
    if name in tints:
        bld.tint_override = tints[name]
        P = bld.outfit(name)
        bld.tint_override = None
        return P
    P = Part()
    if name == "flannel":  # red flannel with dark check bands, rolled sleeves, jeans, boots
        red, dk = c("#B8433F"), c("#7A2A28")
        bld.top(P, red, F, neck="crew", hem=-0.07, sleeve=el(1.05), off=0.018, neck_trim=dk, cuff=dk, hem_trim=dk)
        for f0 in (0.2, 0.45, 0.7):
            bld.torso_shell(P, f0, f0 + 0.045, 0.021, F, lambda f, th: dk, rows=2, inset_top=True, inset_bot=True, flare=0.012)
        for side in ("L", "R"):
            l1, l2 = r.chain_len(side, True)
            bld.limb_shell(P, side, True, l1 * 0.45, l1 * 0.45 + 0.035, 0.022, F, lambda s, th: dk)
        bld.shorts(P, c("#3E5C86"), F, ank, top=0.16, trim=c("#6F8DB5"), off=0.012)
        bld.shoes(P, "#6B4A33", "#3A2A20")
    elif name == "rainshell":  # yellow shell, hood, zip line, dark trousers
        yel = c("#F2C14E")
        bld.top(P, yel, F, neck="hi", hem=-0.07, sleeve=wr, off=0.026, hem_trim=c("#D9A93A"), cuff=c("#D9A93A"), flare=0.018)
        bld.hood(P, yel, F)
        zp = [r.torso_point(f, 0.0, 0.03) for f in (0.99, 0.7, 0.4, 0.1, -0.06)]
        tube(P, zp, [0.004] * 5, 5, r.torso_w, F, c("#3A3A40"), squash=0.5, hint=Vector((1, 0, 0)))
        bld.shorts(P, c("#2E3440"), F, ank, top=0.14, off=0.012)
        bld.shoes(P, "#3A3A40", "#1E1E22")
    elif name == "volunteer":  # trail volunteer: blue tee, hi-vis vest with reflective bands, cargo shorts, boots
        bld.top(P, c("#5E7FA8"), F, neck="crew", hem=0.06, sleeve=el(0.42), cuff=c("#4B6A91"), flare=0.0)
        vest = c("#C8E03C")
        bld.torso_shell(P, -0.06, lambda th: 0.98 - 0.26 * max(0.0, math.cos(th)) ** 4, 0.03, F, lambda f, th: vest, flare=0.008,
                        trims=[("top", 0.03, c("#F28C28")), ("bot", 0.03, c("#F28C28"))])
        bld.torso_shell(P, 0.36, 0.42, 0.034, F, lambda f, th: c("#E6E6E6"), rows=2)
        bld.shorts(P, c("#B7A77F"), F, kn(0.9), trim=c("#9E8F69"), top=0.16, off=0.02)
        bld.belt(P, 0.12, "#3A2C22", off=0.026)
        bld.socks(P, "#E6E1D6", 0.09)
        bld.shoes(P, "#7A5A3E", "#3A2A20")
    elif name == "wintercoat":  # navy puffer with quilting bands, red scarf, charcoal trousers, boots
        navy, band = c("#2F4466"), c("#3D5680")
        bld.top(P, navy, F, neck="hi", hem=-0.07, sleeve=wr, off=0.04, hem_trim=band, cuff=band, flare=0.022)
        for f0 in (0.12, 0.38, 0.64):
            bld.torso_shell(P, f0, f0 + 0.04, 0.044, F, lambda f, th: band, rows=2, flare=0.02)
        n = 14
        sc = [r.torso_point(0.97, 2 * math.pi * k / n, 0.046) for k in range(n + 1)]
        tube(P, sc, [0.022] * (n + 1), 8, r.torso_w, F, c("#C0443C"), caps=(False, False))
        tail = [r.torso_point(0.98, 0.35, 0.07), r.torso_point(0.8, 0.4, 0.072), r.torso_point(0.62, 0.42, 0.07)]
        tube(P, tail, [0.018, 0.018, 0.016], 6, r.torso_w, F, c("#C0443C"), squash=0.45, hint=Vector((1, 0, 0)))
        bld.shorts(P, c("#3A3D45"), F, ank, top=0.14, off=0.014)
        bld.shoes(P, "#4A3A2E", "#2A221C")
    return P


def build_wardrobe(target, pal_state):
    lod = target.endswith("_lod1")
    build = target.replace("rider_wardrobe_", "").replace("_lod1", "")
    q = 0.42 if lod else 1.0
    arm, front = load_rig(os.path.join(ORIG, "rider", "rider_casual" + ("_lod1" if lod else "") + ".glb"))
    arm.name = "rider_rig"
    arm.data.name = "rider_rig"
    rig = Rig(arm, "adult", "average", build)
    _bake_wave(arm, rig)
    pal = Palette()
    for k in pal_state.get("family_keys", []):
        pal.sw(*k)
    info = {"target": target, "components": {}}
    bld = Builder(rig, pal, q, masks=True)
    bld.tint_override = "#D2525A"  # the ball cap is authored in the wardrobe
    parts = {"body": bld.body()}
    for fn in WARDROBE_FACES[build]:
        shape, feats = FACES[fn]
        fe = dict(feats)
        if build == "female":
            fe["lashes"] = True
        parts["face_" + fn] = bld.face(fn, shape, fe)
    hshape = FACES["oval"][0]
    for h in WARDROBE_HAIR:
        parts["hair_" + h] = bld.hair(h, hshape)
    P = Part()  # short tucked hair shown instead of the chosen style under helmets
    bld.hair_shell(P, hshape, lambda az: 0.02 + 0.36 * max(0.0, math.cos(az)) ** 2, lambda az, el: 0.006 * rig.hs)  # sideburns and nape only: the brow stays clear under a helmet
    parts["hair_tucked"] = P
    for h in WARDROBE_UNDER:  # b36: shown with hair_tucked under helmets and hats (gear_visuals.gd)
        parts["hair_under_" + h] = bld.hair_under(h, hshape)
    bld.tint_override = None
    helmet(bld, hshape, "#FFFFFF", "#3F8F5A", with_hair=False, tint=True)  # registers the riding-helmet swatches: rider_helmet_* shares this palette
    for o in WARDROBE_OUTFITS:
        parts["outfit_" + o] = wardrobe_outfit(bld, o, hshape)
    alb = os.path.join(RIDER_DIR, "rider_wardrobe_albedo.png")
    orm = os.path.join(RIDER_DIR, "rider_wardrobe_orm.png")
    info["palette_keys"] = list(pal.keys)
    glb = os.path.join(RIDER_DIR, target + ".glb")
    return rig, arm, front, parts, pal, alb, orm, "rider_wardrobe", True, glb, info


def build_helmet(target, pal_state):
    """rider_helmet_<build>.glb: the tintable riding helmet on the wardrobe rig (skinned to the head bone, no clips).
    Code reparents its `helmet_riding` MeshInstance3D under the rider's Skeleton3D (bone names match) and sets
    npc_tint outfit_tint to the chosen colour (R mask on the shell only)."""
    build = target.replace("rider_helmet_", "")
    arm, front = load_rig(os.path.join(ORIG, "rider", "rider_casual.glb"))
    arm.name = "rider_rig"
    arm.data.name = "rider_rig"
    for a in list(bpy.data.actions):
        bpy.data.actions.remove(a)
    arm.animation_data_clear()
    rig = Rig(arm, "adult", "average", build)
    pal = Palette()
    for k in pal_state.get("family_keys", []):
        pal.sw(*k)
    bld = Builder(rig, pal, 1.0, masks=True)
    parts = {"helmet_riding": helmet(bld, FACES["oval"][0], "#FFFFFF", "#3F8F5A", with_hair=False, tint=True)}
    alb = os.path.join(RIDER_DIR, "rider_wardrobe_albedo.png")
    orm = os.path.join(RIDER_DIR, "rider_wardrobe_orm.png")
    return rig, arm, front, parts, pal, alb, orm, "rider_wardrobe", True, os.path.join(RIDER_DIR, target + ".glb"), {"target": target, "components": {}, "palette_keys": list(pal.keys)}


def _bake_wave(arm, rig):
    """b35: replace Codex's overhead `wave` (the stylised arm swung clear of the torso) with wave_clip.py's
    shoulder-attached friendly wave; riders and the wardrobe gain the clip (player.gd celebrate / concert use it)."""
    sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
    from wave_clip import bake_wave
    arm.data.pose_position = "POSE"
    bake_wave(arm, rig=rig)
    arm.data.pose_position = "REST"


def build_target(target, pal_state):
    if target.startswith("rider_helmet_"):
        return build_helmet(target, pal_state)
    if target.startswith("rider_wardrobe_"):
        return build_wardrobe(target, pal_state)
    lod = target.endswith("_lod1")
    base = target[:-5] if lod else target
    q = 0.42 if lod else 1.0
    is_rider = base.startswith("rider_")
    outdir = RIDER_DIR if is_rider else NPC_DIR
    glb = os.path.join(outdir, target + ".glb")
    arm, front = load_rig(os.path.join(ORIG, "rider" if is_rider else "npc", target + ".glb"))
    if is_rider:
        kind, body, sex = "adult", "average", "male"
    elif base in ("child", "elder"):
        kind, body, sex = base, "average", "female" if base == "child" else "male"
    elif base in LEGACY:
        kind, body, sex = "adult", base, "male"
    else:
        kind = "adult"
        body, sex = base.split("_")
    if base == "rider_skater":
        bpy.context.scene.frame_set(1)
        arm.data.pose_position = "POSE"
        plant = plant_feet_on_skates(arm)
        arm.data.pose_position = "REST"
    rig = Rig(arm, kind, body, sex)
    _bake_wave(arm, rig)
    pal = Palette()
    for k in pal_state.get("family_keys", []):  # the NPC family shares ONE palette: indices agree across files
        pal.sw(*k)
    info = {"target": target, "components": {}}
    masks = not is_rider
    objs = []
    if is_rider or base in LEGACY:
        o = base[len("rider_"):] if is_rider else base
        look = RIDER_LOOKS[o] if is_rider else LEGACY_LOOKS[o]
        bld = Builder(rig, pal, q, masks=masks)
        bld.authored = {"skin": look["skin"], "hair": look["hair"]}
        shape, feats = FACES[look["face"]]
        P = bld.body()
        nb = len(P.f)
        P.extend(bld.face(look["face"], shape, feats))
        if is_rider and o in ("cycling", "skater"):
            P.extend(helmet(bld, shape, "#F5F2EA" if o == "cycling" else "#E0604A", "#3F8F5A" if o == "cycling" else "#2A2D33"))
        else:
            P.extend(bld.hair(look["hairstyle"], shape))
        g0 = len(P.f)
        P.extend(rider_outfit(bld, look["outfit"]) if is_rider else bld.outfit(look["outfit"]))
        P.mask_ranges = ((0, nb), (g0, len(P.f)))
        parts = {("rider_" + o) if is_rider else "body": P}
    else:
        bld = Builder(rig, pal, q, masks=True)
        parts = {"body": bld.body()}
        face_names = ["oval", "round", "angular", "glasses"] + (["beard"] if sex == "male" and kind == "adult" else ["freckles"] if kind != "elder" else [])
        # elder: glasses variant plus a beard only in the male-typed rig would misfire for senior women, so none
        base_shape = {}
        for fn in face_names:
            shape, feats = FACES[fn]
            fe = dict(feats)
            if sex == "female" and kind == "adult":
                fe["lashes"] = True
            if kind == "child":
                fe["eye_size"] = 1.12
            if kind == "elder":
                fe.setdefault("brow_t", 0.0048)
            parts["face_" + fn] = bld.face(fn, shape, fe)
            base_shape[fn] = shape
        hshape = FACES["oval"][0]
        for h in HAIRS:
            parts["hair_" + h] = bld.hair(h, hshape)
        for o in OUTFITS:
            parts["outfit_" + o] = bld.outfit(o)
    # material + images (palette shared by the family; the builder is deterministic so all targets agree)
    if is_rider:
        o = base[len("rider_"):]
        alb = os.path.join(RIDER_DIR, "rider_%s_albedo.png" % o)
        orm = os.path.join(RIDER_DIR, "rider_%s_orm.png" % o)
        matname = "rider_" + o
    else:
        alb = os.path.join(NPC_DIR, "npc_atlas_albedo.png")
        orm = os.path.join(NPC_DIR, "npc_atlas_orm.png")
        matname = "npc_atlas"
    info["palette_keys"] = list(pal.keys)
    return rig, arm, front, parts, pal, alb, orm, matname, masks, glb, info


# ----------------------------------------------------------------------------------------------
# body masking (build 3): body faces fully hidden under a garment are removed, so nothing of the skin can poke through
# a garment when the rig bends (knees and hips when pedalling, elbows, shoulders). The shared `body` node keeps only
# faces no outfit ever covers (head-neck, hands, ...); each outfit_* node also carries the exposed body faces that
# only it leaves uncovered (forearms with short sleeves, calves in shorts). Loading code is unchanged: it still shows
# body + exactly one outfit_*. Single-mesh riders / legacy bodies simply lose the covered faces.
MASK_BODIES = "--no-mask" not in sys.argv
MASK_MARGIN = 0.025  # keep skin this close to a garment's open rim (neck, cuffs, hems) so nothing is seen through
MASK_DEPTH = 0.002   # a body vertex counts as covered when it is at least this far inside a garment shell
MASK_KEEP_MIN = 8   # faces left uncovered by at least this many outfits stay in the shared body (12 = every outfit: strict)


def _islands_bm(bm):
    bm.faces.ensure_lookup_table()
    seen, out = set(), []
    for f0 in bm.faces:
        if f0.index in seen:
            continue
        st, fs = [f0], []
        seen.add(f0.index)
        while st:
            f = st.pop()
            fs.append(f)
            for e in f.edges:
                for g in e.link_faces:
                    if g.index not in seen:
                        seen.add(g.index)
                        st.append(g)
        out.append(fs)
    return out


def garment_cover(body_me, body_vis, gar_me, gar_faces):
    """set of body vertex indices (of body_vis) lying inside the garment faces gar_faces of gar_me (rest pose)."""
    from mathutils.kdtree import KDTree
    bm = bmesh.new()
    bm.from_mesh(gar_me)
    bm.faces.ensure_lookup_table()
    keep = set(gar_faces)
    for f in list(bm.faces):
        if f.index not in keep:
            bm.faces.remove(f)
    bm.faces.ensure_lookup_table()
    isl = _islands_bm(bm)
    trees, rim_pts = [], []
    for k_isl, fs in enumerate(isl):
        vs = {v.index: v.co.copy() for f in fs for v in f.verts}
        idx = {vi: k for k, vi in enumerate(vs)}
        co = list(vs.values())
        polys = [[idx[v.index] for v in f.verts] for f in fs]
        t = BVHTree.FromPolygons(co, polys)
        lo = Vector((min(c.x for c in co), min(c.y for c in co), min(c.z for c in co))) - Vector((0.03,) * 3)
        hi = Vector((max(c.x for c in co), max(c.y for c in co), max(c.z for c in co))) + Vector((0.03,) * 3)
        trees.append((t, lo, hi))
        if len(fs) > 40:
            for f in fs:
                for e in f.edges:
                    if len(e.link_faces) == 1:
                        rim_pts.extend((k_isl, v.co.copy()) for v in e.verts)
    bm.free()

    def under_other(p, k):  # a rim buried inside another shell (shorts waist under a jacket) is not an opening
        for j, (t, lo, hi) in enumerate(trees):
            if j == k or not (lo.x <= p.x <= hi.x and lo.y <= p.y <= hi.y and lo.z <= p.z <= hi.z):
                continue
            loc, nrm, idx, d = t.find_nearest(p, 0.03)
            if loc is not None and (p - loc).dot(nrm) < -MASK_DEPTH:
                return True
        return False
    rim_pts = [p for k, p in rim_pts if not under_other(p, k)]
    kd = KDTree(max(1, len(rim_pts)))
    for i, p in enumerate(rim_pts):
        kd.insert(p, i)
    kd.balance()
    cov = set()
    for vi in body_vis:
        p = body_me.vertices[vi].co
        if rim_pts and kd.find_n(p, 1)[0][2] < MASK_MARGIN:
            continue
        for t, lo, hi in trees:
            if not (lo.x <= p.x <= hi.x and lo.y <= p.y <= hi.y and lo.z <= p.z <= hi.z):
                continue
            loc, nrm, idx, d = t.find_nearest(p, 0.03)
            if loc is not None and (p - loc).dot(nrm) < -MASK_DEPTH:
                cov.add(vi)
                break
    return cov


def _delete_faces(ob, drop):
    me = ob.data
    bm = bmesh.new()
    bm.from_mesh(me)
    bm.faces.ensure_lookup_table()
    fl = [bm.faces[i] for i in sorted(drop)]
    bmesh.ops.delete(bm, geom=fl, context="FACES")
    loose = [v for v in bm.verts if not v.link_faces]
    bmesh.ops.delete(bm, geom=loose, context="VERTS")
    bm.to_mesh(me)
    bm.free()
    me.update()


def mask_bodies(objs, parts, info):
    """objs: name -> blender object (rest pose); parts: name -> Part. Edits objs in place and records stats in info."""
    stats = info.setdefault("body_mask", {})
    body = objs.get("body")
    outfits = sorted(n for n in objs if n.startswith("outfit_"))
    if body is not None and outfits:
        me = body.data
        nf = len(me.polygons)
        vis = list(range(len(me.vertices)))
        cov_f = {}
        for o in outfits:
            gm = objs[o].data
            cv = garment_cover(me, vis, gm, range(len(gm.polygons)))
            cov_f[o] = {p.index for p in me.polygons if all(v in cv for v in p.vertices)}
        unc = {o: set(range(nf)) - cov_f[o] for o in outfits}
        n_unc = [sum(1 for o in outfits if f in unc[o]) for f in range(nf)]
        shared = {f for f in range(nf) if n_unc[f] >= MASK_KEEP_MIN}
        tris = lambda ob: sum(len(p.vertices) - 2 for p in ob.data.polygons)
        stats["body_faces_full"] = nf
        stats["shared_faces"] = len(shared)
        stats["kept_even_if_covered"] = sum(1 for f in shared if any(f in cov_f[o] for o in outfits))
        add = {}
        for o in outfits:
            need = unc[o] - shared
            add[o] = need
        # build each outfit's extra faces from a copy of the full body, then join
        for o in outfits:
            need = add[o]
            if not need:
                continue
            dup = body.copy()
            dup.data = body.data.copy()
            bpy.context.scene.collection.objects.link(dup)
            _delete_faces(dup, set(range(nf)) - need)
            bpy.ops.object.select_all(action="DESELECT")
            dup.select_set(True)
            objs[o].select_set(True)
            bpy.context.view_layer.objects.active = objs[o]
            bpy.ops.object.join()
        _delete_faces(body, set(range(nf)) - shared)
        for o in outfits:
            stats[o] = {"extra_body_faces": len(add[o]), "covered_faces": len(cov_f[o])}
        for n in ["body"] + outfits:
            info["components"][n] = sum(len(p.vertices) - 2 for p in objs[n].data.polygons)
        return
    for n, P in parts.items():  # single mesh: body faces [0, nb) lose what the garment faces [g0, g1) cover
        rng = getattr(P, "mask_ranges", None)
        if not rng or n not in objs:
            continue
        (b0, b1), (g0, g1) = rng
        ob = objs[n]
        me = ob.data
        cv = garment_cover(me, sorted({v for p in list(me.polygons)[b0:b1] for v in p.vertices}), me, range(g0, g1))
        drop = {p.index for p in list(me.polygons)[b0:b1] if all(v in cv for v in p.vertices)}
        stats[n] = {"body_faces": b1 - b0, "removed": len(drop)}
        _delete_faces(ob, drop)
        info["components"][n] = sum(len(p.vertices) - 2 for p in ob.data.polygons)



SKIRT_SLIM = 0.45  # b36: thigh skin under a skirt loses this share of its girth (fully from 9 cm above the hem)


def shrink_under_skirt(ob, rig, zz):
    """b36: the skirted outfit's own copy of the thighs (body masking gives each outfit its exposed body faces) is
    slimmed toward the thigh bones where the skirt hides it, so a striding / pedalling / sitting thigh stays inside the
    skirt that follows it. Ramps back to full girth just above the hem, so the knees and legs below look unchanged.
    Only skin vertices (COLOR_0.G mask) dominated by a thigh or the hips move. Returns the vertex count."""
    z0, z1 = zz
    me = ob.data
    ca = me.color_attributes.get("Color")
    if ca is None:
        return 0
    names = {g.index: g.name for g in ob.vertex_groups}
    segs = {k: rig.b[k] for k in ("thigh.L", "thigh.R") if k in rig.b}
    n = 0
    for v in me.vertices:
        if ca.data[v.index].color[1] < 0.5 or not (z1 < v.co.z < z0):
            continue
        dom = max(v.groups, key=lambda g: g.weight, default=None)
        bn = names.get(dom.group, "") if dom else ""
        if bn not in ("thigh.L", "thigh.R", "hips"):
            continue
        side = "thigh.L" if v.co.x > 0 else "thigh.R"
        if side not in segs:
            continue
        a, b = segs[side]
        d = b - a
        t = max(0.0, min(1.0, (v.co - a).dot(d) / d.length_squared))
        q = a + d * t
        k = smooth(z1 + 0.02, z1 + 0.09, v.co.z) * SKIRT_SLIM
        if bn == "hips":
            k *= smooth(rig.H + 0.04, rig.H - 0.04, v.co.z)  # the seat, from just above the hip joint
        v.co = q + (v.co - q) * (1 - k)
        n += 1
    me.update()
    return n


def finish_target(rig, arm, front, parts, pal, alb, orm, matname, masks, glb, info, write_images):
    if write_images:
        img = pal.image(alb)
        oimg = orm_image(orm)
    else:
        img = bpy.data.images.load(alb)
        oimg = bpy.data.images.load(orm)
    oimg.colorspace_settings.name = "Non-Color"
    mat = make_material(matname, img, oimg, masks)
    objs = {}
    for name, P in parts.items():
        objs[name] = make_obj(name, P, arm, pal, mat, masks)
        info["components"][name] = P.tris()
    if MASK_BODIES:
        mask_bodies(objs, parts, info)
        for name, P in parts.items():
            if getattr(P, "skirt", None) and name in objs and name != "body":
                info.setdefault("skirt_slim", {})[name] = shrink_under_skirt(objs[name], rig, P.skirt)
    # front reference: front-most point of the default look
    ys = [v.y for n in ("body", "outfit_casual", "face_oval") if n in parts for v in parts[n].v]
    if not ys:
        ys = [v.y for P in parts.values() for v in P.v]
    if front:
        front.location.y = max(ys)
    zs = [v.z for n, P in parts.items() if n.startswith(("body", "face_oval", "hair_crop", "rider_")) for v in P.v]
    info["height_m"] = max(zs) if zs else None
    return objs


def main():
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    targets = [a for a in argv if not a.startswith("--")]
    if not targets:
        targets = LIB_TARGETS + [t + "_lod1" for t in LIB_TARGETS] + LEGACY + ["rider_" + o for o in RIDERS] + ["rider_%s_lod1" % o for o in RIDERS]
    bpy.context.preferences.filepaths.save_version = 0
    report = {}
    # pass 1: NPC family palette (dry build of every NPC target's palette) so indices are shared
    fam_keys = json.load(open(os.path.join(SRC_NPC, "palette_keys.json"))) if os.path.exists(os.path.join(SRC_NPC, "palette_keys.json")) and "--repalette" not in argv else None
    if fam_keys is None:
        keys = []
        for t in LIB_TARGETS + LEGACY:
            st = build_target(t, {"family_keys": keys})
            keys = [list(k) for k in st[4].keys]
        fam_keys = keys
        json.dump(fam_keys, open(os.path.join(SRC_NPC, "palette_keys.json"), "w"), indent=0)
    wk_p = os.path.join(SRC_NPC, "palette_keys_wardrobe.json")
    ward_keys = json.load(open(wk_p)) if os.path.exists(wk_p) and "--repalette" not in argv else None
    if ward_keys is None and any(t.startswith("rider_wardrobe_") for t in targets):
        keys = []
        for b in WARDROBE_BUILDS:
            st = build_target("rider_wardrobe_" + b, {"family_keys": keys})
            keys = [list(k) for k in st[4].keys]
        ward_keys = keys
        json.dump(ward_keys, open(wk_p, "w"), indent=0)
    wrote_npc_img = "--no-images" in argv
    wrote_rider = set()
    if "--no-images" in argv or any(t.startswith("rider_helmet_") for t in targets):
        wrote_rider.add(os.path.join(RIDER_DIR, "rider_wardrobe_albedo.png"))
    for t in targets:
        is_rider = t.startswith("rider_")
        ward = t.startswith(("rider_wardrobe_", "rider_helmet_"))
        st = build_target(t, {"family_keys": [tuple(k) for k in ward_keys] if ward else [] if is_rider else [tuple(k) for k in fam_keys]})
        if ward:
            assert [list(k) for k in st[4].keys] == [list(k) for k in ward_keys], "wardrobe palette drift in %s: rerun with --repalette" % t
        rig, arm, front, parts, pal, alb, orm, matname, masks, glb, info = st
        if not is_rider:
            assert [list(k) for k in pal.keys] == [list(k) for k in fam_keys], "palette drift in %s: rerun with --repalette" % t
        write = (not wrote_npc_img) if not is_rider else (alb not in wrote_rider)
        finish_target(*st, write_images=write)
        if not is_rider:
            wrote_npc_img = True
        else:
            wrote_rider.add(alb)
        export(glb, masks)
        strip_embedded_images(glb)
        src_dir = SRC_RIDER if is_rider else SRC_NPC
        bpy.ops.wm.save_as_mainfile(filepath=os.path.join(src_dir, t + ".blend"), compress=True)
        info["sha256"] = sha(glb)
        info["bytes"] = os.path.getsize(glb)
        if not is_rider:
            del info["palette_keys"]
        report[t] = info
        print("BUILT", t, sum(info["components"].values()), "tris stored")
    d = os.path.join(SRC_NPC, "build_report")  # one file per target: parallel builds never race on a shared report
    os.makedirs(d, exist_ok=True)
    for t, info in report.items():
        json.dump(info, open(os.path.join(d, t + ".json"), "w"), indent=1, sort_keys=True)


if __name__ == "__main__":
    main()
