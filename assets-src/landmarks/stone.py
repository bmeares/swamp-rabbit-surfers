"""Sculpting stone: rounded solids melted together as one distance field, then cut into a light mesh.

A solid is a set of planes (outside distance = the largest plane distance, softened by `k` so every edge is worn round).
`Field` collects solids on a voxel grid, keeps for every voxel which solid is nearest (its paint) and hands back the
surface as vertices, triangles and exact normals. World axes: x east, y up, z south, metres.
"""
import math, os, subprocess, tempfile
from pathlib import Path
import numpy as np
from numba import njit, prange

ROOT = Path(__file__).resolve().parents[2]


@njit(cache=True)
def _h(i, j, k):
    n = (i * 73856093) ^ (j * 19349663) ^ (k * 83492791)
    n = (n ^ (n >> 13)) * 1274126177
    return ((n ^ (n >> 16)) & 0xFFFF) / 65535.0


@njit(cache=True)
def vnoise(x, y, z):
    i, j, k = math.floor(x), math.floor(y), math.floor(z)
    f, g, h = x - i, y - j, z - k
    f, g, h = f * f * (3 - 2 * f), g * g * (3 - 2 * g), h * h * (3 - 2 * h)
    i, j, k = int(i), int(j), int(k)
    a = _h(i, j, k) * (1 - f) + _h(i + 1, j, k) * f
    b = _h(i, j + 1, k) * (1 - f) + _h(i + 1, j + 1, k) * f
    c = _h(i, j, k + 1) * (1 - f) + _h(i + 1, j, k + 1) * f
    d = _h(i, j + 1, k + 1) * (1 - f) + _h(i + 1, j + 1, k + 1) * f
    return (a * (1 - g) + b * g) * (1 - h) + (c * (1 - g) + d * g) * h


@njit(parallel=True, cache=True)
def _stamp(D, I, o, h, planes, k, rough, seed, sid, blend, i0, i1, j0, j1, l0, l1):
    for i in prange(i0, i1):
        for j in range(j0, j1):
            for l in range(l0, l1):
                x, y, z = o[0] + i * h, o[1] + j * h, o[2] + l * h
                m, side = -1e9, 1.0
                for q in range(planes.shape[0]):
                    v = planes[q, 0] * x + planes[q, 1] * y + planes[q, 2] * z - planes[q, 3]
                    if v > m: m = v; side = 1.0 - .72 * max(0.0, planes[q, 1])
                s = 0.0
                for q in range(planes.shape[0]):
                    v = planes[q, 0] * x + planes[q, 1] * y + planes[q, 2] * z - planes[q, 3]
                    s += math.exp((v - m) / k)
                f = m + k * math.log(s)
                if rough > 0 and f < 1.5:   # weathering: broad swells and small dents
                    f += side * rough * 1.7 * (2 * vnoise(x * .42 + seed, y * .30, z * .42) - 1) + .33 * rough * (2 * vnoise(x * 1.25, y * 1.7 + seed, z * 1.25) - 1)
                d = D[i, j, l]
                if f < d: I[i, j, l] = sid
                e = blend - abs(f - d)
                D[i, j, l] = min(f, d) - (e * e / (4 * blend) if e > 0 else 0.0)


@njit(cache=True)
def _nets(D, o, h):
    nx, ny, nz = D.shape
    idx = np.full((nx, ny, nz), -1, np.int32)
    vs = []
    for i in range(nx - 1):
        for j in range(ny - 1):
            for l in range(nz - 1):
                n, px, py, pz, neg = 0, 0.0, 0.0, 0.0, 0
                for c in range(8):
                    if D[i + (c & 1), j + ((c >> 1) & 1), l + ((c >> 2) & 1)] < 0: neg += 1
                if neg == 0 or neg == 8: continue
                for a in range(8):
                    for b in (1, 2, 4):
                        if a & b: continue
                        c = a | b
                        da = D[i + (a & 1), j + ((a >> 1) & 1), l + ((a >> 2) & 1)]
                        dc = D[i + (c & 1), j + ((c >> 1) & 1), l + ((c >> 2) & 1)]
                        if (da < 0) == (dc < 0): continue
                        t = da / (da - dc)
                        px += (a & 1) + (t if b == 1 else 0.0); py += ((a >> 1) & 1) + (t if b == 2 else 0.0); pz += ((a >> 2) & 1) + (t if b == 4 else 0.0); n += 1
                idx[i, j, l] = len(vs)
                vs.append((o[0] + (i + px / n) * h, o[1] + (j + py / n) * h, o[2] + (l + pz / n) * h))
    tris = []
    for i in range(1, nx - 1):
        for j in range(1, ny - 1):
            for l in range(1, nz - 1):
                a = D[i, j, l] < 0
                if a != (D[i + 1, j, l] < 0):
                    q = (idx[i, j - 1, l - 1], idx[i, j, l - 1], idx[i, j, l], idx[i, j - 1, l])
                    tris.append((q[0], q[1], q[2]) if a else (q[0], q[2], q[1])); tris.append((q[0], q[2], q[3]) if a else (q[0], q[3], q[2]))
                if a != (D[i, j + 1, l] < 0):
                    q = (idx[i - 1, j, l - 1], idx[i - 1, j, l], idx[i, j, l], idx[i, j, l - 1])
                    tris.append((q[0], q[1], q[2]) if a else (q[0], q[2], q[1])); tris.append((q[0], q[2], q[3]) if a else (q[0], q[3], q[2]))
                if a != (D[i, j, l + 1] < 0):
                    q = (idx[i - 1, j - 1, l], idx[i, j - 1, l], idx[i, j, l], idx[i - 1, j, l])
                    tris.append((q[0], q[1], q[2]) if a else (q[0], q[2], q[1])); tris.append((q[0], q[2], q[3]) if a else (q[0], q[3], q[2]))
    return np.array(vs, np.float64), np.array(tris, np.int64)


@njit(parallel=True, cache=True)
def _sample(D, o, h, P):
    out = np.empty(P.shape[0])
    n = D.shape
    for q in prange(P.shape[0]):
        u, v, w = (P[q, 0] - o[0]) / h, (P[q, 1] - o[1]) / h, (P[q, 2] - o[2]) / h
        u, v, w = min(max(u, 0.0), n[0] - 1.001), min(max(v, 0.0), n[1] - 1.001), min(max(w, 0.0), n[2] - 1.001)
        i, j, l = int(u), int(v), int(w); f, g, e = u - i, v - j, w - l
        a = (D[i, j, l] * (1 - f) + D[i + 1, j, l] * f) * (1 - g) + (D[i, j + 1, l] * (1 - f) + D[i + 1, j + 1, l] * f) * g
        b = (D[i, j, l + 1] * (1 - f) + D[i + 1, j, l + 1] * f) * (1 - g) + (D[i, j + 1, l + 1] * (1 - f) + D[i + 1, j + 1, l + 1] * f) * g
        out[q] = a * (1 - e) + b * e
    return out


@njit(parallel=True, cache=True)
def _tops(D, o, h):   # highest solid surface over each grid column, nan where there is none
    nx, ny, nz = D.shape
    out = np.full((nx, nz), np.nan)
    for i in prange(nx):
        for l in range(nz):
            for j in range(ny - 2, -1, -1):
                if D[i, j, l] < 0:
                    a, b = D[i, j, l], D[i, j + 1, l]
                    out[i, l] = o[1] + (j + (a / (a - b) if b > a else 1.0)) * h
                    break
    return out


class Field:
    def __init__(self, lo, hi, voxel=.22):
        self.o, self.h = np.array(lo, float), voxel
        n = [int(math.ceil((b - a) / voxel)) + 1 for a, b in zip(lo, hi)]
        self.D, self.I = np.full(n, 9.0, np.float32), np.full(n, -1, np.int16)
        self.solids = []

    def add(self, planes, box, k=.25, rough=.1, blend=.25, **tag):
        """box = ((x0, y0, z0), (x1, y1, z1)) around the solid; tag = whatever the painter wants to know"""
        a = np.floor((np.array(box[0]) - .9 - self.o) / self.h).astype(int); b = np.ceil((np.array(box[1]) + .9 - self.o) / self.h).astype(int) + 1
        a, b = np.maximum(a, 0), np.minimum(b, self.D.shape)
        sid = len(self.solids); self.solids.append(tag)
        if (a < b).all(): _stamp(self.D, self.I, self.o, self.h, np.array(planes, float), k, rough, sid * 7.31 % 97, sid, blend, a[0], b[0], a[1], b[1], a[2], b[2])
        return sid

    def crack(self, pts, width=.13, depth=.8, wander=.35, seed=0):
        """An open joint along a polyline [(x, z)]: a narrow cleft cut into whatever is there"""
        P = np.array(pts, float); a = np.floor((P.min(0) - 1 - self.o[[0, 2]]) / self.h).astype(int); b = np.ceil((P.max(0) + 1 - self.o[[0, 2]]) / self.h).astype(int)
        a, b = np.maximum(a, 0), np.minimum(b, np.array(self.D.shape)[[0, 2]]); x = self.o[0] + np.arange(a[0], b[0]) * self.h; z = self.o[2] + np.arange(a[1], b[1]) * self.h; X, Z = np.meshgrid(x, z, indexing="ij")
        w = np.vectorize(lambda u, v: vnoise(u * .8 + seed, 1.7, v * .8))(X, Z) * 2 - 1; q = np.full(X.shape, 1e9)
        for i in range(len(P) - 1):
            d = P[i + 1] - P[i]; t = np.clip(((X - P[i, 0]) * d[0] + (Z - P[i, 1]) * d[1]) / (d @ d), 0, 1); q = np.minimum(q, np.hypot(X - P[i, 0] - d[0] * t, Z - P[i, 1] - d[1] * t))
        end = np.minimum(np.hypot(X - P[0, 0], Z - P[0, 1]), np.hypot(X - P[-1, 0], Z - P[-1, 1])); g = width * np.clip(end / 1.2, .3, 1); q = np.abs(q + wander * w * .5) - g
        D = self.D[a[0]:b[0], :, a[1]:b[1]]; tp = self.tops()[a[0]:b[0], a[1]:b[1]]; y = self.o[1] + np.arange(self.D.shape[1]) * self.h
        floor = np.nan_to_num(tp, nan=-99.0)[:, None, :] - depth - y[None, :, None]; np.maximum(D, -np.maximum(q[:, None, :], floor).astype(np.float32), out=D)

    def dist(self, P): return _sample(self.D, self.o, self.h, np.asarray(P, float))

    def normals(self, P, e=.16):
        P = np.asarray(P, float); g = np.stack([self.dist(P + np.eye(3)[a] * e) - self.dist(P - np.eye(3)[a] * e) for a in range(3)], 1)
        return g / np.maximum(np.linalg.norm(g, axis=1), 1e-9)[:, None]

    def ids(self, P):
        q = np.clip(np.rint((np.asarray(P) - self.o) / self.h).astype(int), 0, np.array(self.D.shape) - 1)
        return self.I[q[:, 0], q[:, 1], q[:, 2]]

    def surface(self): return _nets(self.D, self.o, self.h)

    def tops(self): return _tops(self.D, self.o, self.h)


def slab(poly, tops, bottom, batter=0.0, chamfer=None, seed=0):
    """A flat stone: convex outline `poly` [(x, z)], top planes [(x, z, y, toward, dip)] (toward: 0 = south, 90 = east; degrees),
    side walls leaning in by `batter` degrees, optional worn corners chamfer=(depth, degrees)."""
    from shapely.geometry import MultiPoint
    P = list(MultiPoint(poly).convex_hull.exterior.coords)[:-1]
    if sum(a[0] * b[1] - b[0] * a[1] for a, b in zip(P, P[1:] + P[:1])) < 0: P = P[::-1]
    r = np.random.default_rng(seed); planes = []
    ty = max(t[2] for t in tops)
    for a, b in zip(P, P[1:] + P[:1]):
        dx, dz = b[0] - a[0], b[1] - a[1]; L = math.hypot(dx, dz)
        if L < .05: continue
        n = np.array((dz / L, 0, -dx / L)); t = math.radians(batter + r.uniform(-5, 5))
        q = np.array((a[0], ty, a[1]))
        m = n * math.cos(t) + np.array((0, math.sin(t), 0)); planes.append((*m, m @ q))
        if chamfer:
            t = math.radians(chamfer[1] + r.uniform(-9, 9)); m = n * math.cos(t) + np.array((0, math.sin(t), 0))
            q = np.array((a[0], ty - chamfer[0] * r.uniform(.6, 1.4), a[1])); planes.append((*m, m @ q))
    for x, z, y, toward, dip in tops:
        t, d = math.radians(toward), math.radians(dip)
        m = np.array((math.sin(t) * math.sin(d), math.cos(d), math.cos(t) * math.sin(d))); planes.append((*m, m @ np.array((x, y, z))))
    planes.append((0, -1, 0, -bottom))
    xs, zs = [p[0] for p in P], [p[1] for p in P]; g = max(0, math.tan(math.radians(batter + 5)) * (ty - bottom))
    hi = max(max(t[2] for t in tops) + 1.2, bottom)
    return planes, ((min(xs) - g, bottom, min(zs) - g), (max(xs) + g, hi, max(zs) + g))


def cut(c, faces):
    """A stone given by hand: planes (direction, distance) round the centre c."""
    planes = []
    for v, d in faces:
        v = np.array(v, float); v /= np.linalg.norm(v); planes.append((*v, d + v @ np.array(c)))
    m = max(d for _, d in faces) * 1.6; return planes, (tuple(np.array(c) - m), tuple(np.array(c) + m))


def boulder(c, size, yaw=0.0, seed=0, faces=13, flat=.0, lean=(0, 0)):
    """A broken block: `faces` planes round an ellipsoid of `size` (x, y, z full lengths) at centre c; `flat` levels the top."""
    r = np.random.default_rng(seed + 1000); planes = []
    ca, sa = math.cos(math.radians(yaw)), math.sin(math.radians(yaw)); s = np.array(size) / 2
    dirs = [(0, 1, 0), (0, -1, 0)]
    g = math.pi * (3 - math.sqrt(5)); off = r.uniform(0, 6.28)
    for i in range(faces):
        y = .82 - 1.64 * (i + .5) / faces; w = math.sqrt(1 - y * y); a = i * g + off
        v = np.array((w * math.cos(a), y, w * math.sin(a))) + r.normal(0, .13, 3); dirs.append(v / np.linalg.norm(v))
    for i, v in enumerate(dirs):
        v = np.array(v, float)
        if i == 0: v = np.array((math.sin(lean[0]) + r.normal(0, .06) * (1 - flat), 1, math.sin(lean[1]) + r.normal(0, .06) * (1 - flat))); v /= np.linalg.norm(v)
        d = float(np.linalg.norm(v * s)) * (r.uniform(.80, .97) if i > 1 else .90)
        n = np.array((ca * v[0] + sa * v[2], v[1], -sa * v[0] + ca * v[2])); planes.append((*n, d + n @ np.array(c)))
    m = max(s) * 1.05
    return planes, (tuple(np.array(c) - (m, s[1] * 1.1, m)), tuple(np.array(c) + (m, s[1] * 1.1, m)))


def simplify(V, T, count):
    """Down to about `count` triangles with the engine's own simplifier (meshoptimizer): keeps edges, drops flat parts."""
    godot = os.environ.get("GODOT") or str(ROOT / "build/reedy/engine/godot")
    with tempfile.TemporaryDirectory(prefix="stone-") as t:
        t = Path(t); V.astype("<f4").tofile(t / "v"); T.astype("<i4").tofile(t / "t")
        (t / "s.gd").write_text(f'''extends SceneTree
func _initialize():
	var a := []
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX] = FileAccess.get_file_as_bytes("{t}/v").to_vector3_array()
	a[Mesh.ARRAY_INDEX] = FileAccess.get_file_as_bytes("{t}/t").to_int32_array()
	var st := SurfaceTool.new()
	st.create_from_arrays(a)
	FileAccess.open("{t}/o", FileAccess.WRITE).store_buffer(st.generate_lod(1.0, {int(count) * 3}).to_byte_array())
	quit()
''')
        env = {k: v for k, v in os.environ.items() if k not in ("TMUX", "TMUX_PANE")} | {"XDG_DATA_HOME": str(t / "home")}
        r = subprocess.run([godot, "--headless", "-s", str(t / "s.gd")], capture_output=True, text=True, env=env)
        if not (t / "o").exists(): raise RuntimeError(r.stdout + r.stderr)
        T = np.fromfile(t / "o", "<i4").reshape(-1, 3)
    used, inv = np.unique(T, return_inverse=True)
    return V[used], inv.reshape(-1, 3)


def shade_normals(V, T, crease=52.0):
    """Broad faces stay flat, worn edges stay soft: normals averaged by area, split where faces meet sharper than `crease`."""
    fn = np.cross(V[T[:, 1]] - V[T[:, 0]], V[T[:, 2]] - V[T[:, 0]]); ar = np.linalg.norm(fn, axis=1); keep = ar > 1e-7
    T, fn, ar = T[keep], fn[keep], ar[keep]; un = fn / ar[:, None]
    from collections import defaultdict
    at = defaultdict(list)
    for t, tri in enumerate(T):
        for c, v in enumerate(tri): at[v].append((t, c))
    cosc = math.cos(math.radians(crease)); src, nor, out = [], [], np.empty_like(T)
    for v, L in at.items():
        left = list(L)
        while left:   # grow smooth groups round the vertex
            group, front = [left.pop(0)], None
            grew = True
            while grew:
                grew = False
                for e in list(left):
                    if max(un[e[0]] @ un[g[0]] for g in group) > cosc: group.append(e); left.remove(e); grew = True
            n = sum(fn[g[0]] for g in group); n = n / max(np.linalg.norm(n), 1e-9)
            k = len(src); src.append(v); nor.append(n)
            for t, c in group: out[t, c] = k
    return np.array(src), np.array(nor), out
