"""Small mesh kit for the grounds of Unity Park: paving that follows the terrain, stone edges, planting, lamps.

Everything ends in vertex colours for game/world/park_grounds.gdshader. UV2.x says what a surface is (KIND), UV is in metres
(paving), how far a leaf may sway (PLANT) or how strongly a lamp glows (LAMP). Frame: x east, y up, z south, as in the game.
"""
import json, math, random, sys, zlib
from pathlib import Path
import numpy as np
from shapely import Polygon, constrained_delaunay_triangles, STRtree
from shapely.geometry import LineString, MultiPolygon, Point, box
from shapely.geometry.polygon import orient

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[2]
sys.path.insert(0, str(ROOT/"assets-src/downtown"))
import glb
PAINT, MULCH, CONCRETE, BRICK, PLANT, LAMP, STONE, WOOD = range(8)


def rgb(c, light=1.):
    return [min(1., int(c[i:i+2], 16)/255*light) for i in (0, 2, 4)]+[1.]


def mix(a, b, t):
    p, q = rgb(a), rgb(b)
    return "".join("%02x" % round(255*(p[i]+(q[i]-p[i])*t)) for i in range(3))


class Ground:
    """The game's own terrain: 4 m squares, each split from north-west to south-east."""
    def __init__(self, name):
        d = json.load(open(HERE/"heights.json"))[name]
        self.x0, self.z0, self.h = d["x0"], d["z0"], np.array(d["h"])

    def __call__(self, x, z):
        u, v = x-self.x0, z-self.z0
        i = min(max(int(u), 0), self.h.shape[1]-2); j = min(max(int(v), 0), self.h.shape[0]-2)
        fu, fv = u-i, v-j
        g = self.h
        if fu >= fv:
            return g[j, i]*(1-fu)+g[j, i+1]*(fu-fv)+g[j+1, i+1]*fv
        return g[j, i]*(1-fv)+g[j+1, i]*(fv-fu)+g[j+1, i+1]*fu

    def normal(self, x, z, e=1.5):
        n = np.array([self(x-e, z)-self(x+e, z), 2*e, self(x, z-e)-self(x, z+e)])
        return n/np.linalg.norm(n)


class Mesh:
    def __init__(self, name):
        self.name = name
        self.pos, self.nrm, self.col, self.uv, self.uv2, self.idx = [], [], [], [], [], []

    @property
    def tris(self):
        return len(self.idx)//3

    def v(self, p, n, c, uv=(0., 0.), kind=PAINT, extra=0.):
        self.pos.append(tuple(p)); self.nrm.append(tuple(n)); self.col.append(c); self.uv.append(uv); self.uv2.append((kind, extra))
        return len(self.pos)-1

    def fan(self, pts, colour, kind=PAINT, light=1., normals=None, uv=None):
        p = [np.array(q, float) for q in pts]
        n = np.zeros(3)
        for a, b in zip(p, p[1:]+p[:1]):
            n += np.cross(a, b)
        l = np.linalg.norm(n)
        if l < 1e-9:
            return
        lights = light if isinstance(light, (list, tuple)) else [light]*len(p)
        k = [self.v(q, normals[i] if normals else n/l, rgb(colour, lights[i]), uv[i] if uv else (0., 0.), kind) for i, q in enumerate(p)]
        for i in range(1, len(k)-1):
            self.idx += [k[0], k[i], k[i+1]]

    def grid(self, rows, colour, kind=PAINT, light=None, closed=False, uv=None):
        """Smooth skin over rows of points (each row the same length)."""
        P = np.array(rows, float)
        r, c = P.shape[:2]
        n = np.zeros_like(P)
        for i in range(r-1):
            for j in range(c if closed else c-1):
                a, b, d, e = P[i, j], P[i, (j+1) % c], P[i+1, (j+1) % c], P[i+1, j]
                f = np.cross(d-a, e-b)
                for q in ((i, j), (i, (j+1) % c), (i+1, (j+1) % c), (i+1, j)):
                    n[q] += f
        n /= np.maximum(1e-9, np.linalg.norm(n, axis=2, keepdims=True))
        base = len(self.pos)
        for i in range(r):
            for j in range(c):
                l = light(i, j) if light else 1.
                col = colour(i, j) if callable(colour) else colour
                self.v(P[i, j], n[i, j], rgb(col, l), uv(i, j) if uv else (0., 0.), kind)
        for i in range(r-1):
            for j in range(c if closed else c-1):
                a, b, d, e = base+i*c+j, base+i*c+(j+1) % c, base+(i+1)*c+(j+1) % c, base+(i+1)*c+j
                self.idx += [a, b, d, a, d, e]

    def lathe(self, at, profile, colour, sides=12, kind=PAINT, glow=0.):
        """Turned shape. profile: (y, radius[, colour[, kind]]); repeat a row for a crisp edge."""
        x, y, z = at
        run = []
        for row in list(profile)+[None]:
            if row is not None and (not run or abs(row[0]-run[-1][0])+abs(row[1]-run[-1][1]) > 1e-6):
                run.append(row); continue
            if len(run) > 1:
                k = run[-1][3] if len(run[-1]) > 3 else kind
                self.grid([[(x+r[1]*math.cos(t), y+r[0], z-r[1]*math.sin(t)) for t in np.arange(sides)*math.tau/sides] for r in run],
                          lambda i, j, run=run: run[i][2] if len(run[i]) > 2 and run[i][2] else colour, k, closed=True,
                          uv=(lambda i, j: (glow, 0.)) if k == LAMP else None)
            run = [row] if row is not None else []

    def tube(self, pts, r, colour, sides=7, kind=PAINT):
        P = [np.array(p, float) for p in pts]
        rows = []
        for i, p in enumerate(P):
            t = P[min(i+1, len(P)-1)]-P[max(i-1, 0)]
            t /= np.linalg.norm(t)
            u = np.cross(t, (0, 1, 0) if abs(t[1]) < .9 else (1, 0, 0)); u /= np.linalg.norm(u)
            w = np.cross(t, u)
            rr = r[i] if isinstance(r, (list, tuple)) else r
            rows.append([p+rr*(math.cos(a)*u+math.sin(a)*w) for a in np.arange(sides)*math.tau/sides])
        self.grid(rows, colour, kind, closed=True)

    def slab(self, centre, size, colour, yaw=0., bevel=.02, kind=PAINT, light=1., tilt=None):
        """A box with a soft edge all round the top and the four corners."""
        first = len(self.uv)
        hx, hy, hz = [s/2 for s in size]
        b = min(bevel, hx*.45, hz*.45, hy*.9)
        c, s = math.cos(yaw), math.sin(yaw)

        def w(x, y, z):
            if tilt is not None:
                x, y, z = tilt@np.array((x, y, z))
            return (centre[0]+c*x+s*z, centre[1]+y, centre[2]-s*x+c*z)
        ring = [(-hx+b, -hz), (hx-b, -hz), (hx, -hz+b), (hx, hz-b), (hx-b, hz), (-hx+b, hz), (-hx, hz-b), (-hx, -hz+b)]
        top = [(max(-hx+b, min(hx-b, x)), max(-hz+b, min(hz-b, z))) for x, z in ring]
        for i in range(8):
            j = (i+1) % 8
            (x0, z0), (x1, z1) = ring[i], ring[j]
            u0, u1 = (x0, x1) if i % 4 == 0 else (z0, z1)
            self.fan([w(x1, -hy, z1), w(x0, -hy, z0), w(x0, hy-b, z0), w(x1, hy-b, z1)], colour, kind, [.8*light, .8*light, light, light],
                     uv=[(u1, -hy), (u0, -hy), (u0, hy), (u1, hy)])
            self.fan([w(x1, hy-b, z1), w(x0, hy-b, z0), w(top[i][0], hy, top[i][1]), w(top[j][0], hy, top[j][1])], colour, PAINT, 1.07*light)
        self.fan([w(x, hy, z) for x, z in ((-hx+b, -hz+b), (-hx+b, hz-b), (hx-b, hz-b), (hx-b, -hz+b))], colour, kind, 1.04*light,
                 uv=[(-hx, -hz), (-hx, hz), (hx, hz), (hx, -hz)])
        if kind == LAMP:        # a lit pane: UV.x says how strongly it glows, not where it is
            self.uv[first:] = [(.32, 0.)]*(len(self.uv)-first)

    def drape(self, shape, height, normal, colour, kind, uv=None, cells=None, light=None):
        """Lay a flat area on the ground. cells: the pieces to cut it into (the terrain's own triangles, or finer)."""
        seen = {}
        for cell in cells(shape):
            part = cell.intersection(shape)
            for g in getattr(part, "geoms", [part]):
                if not isinstance(g, Polygon) or g.area < 1e-5:
                    continue
                tris = [g] if len(g.exterior.coords) == 4 and not g.interiors else constrained_delaunay_triangles(g).geoms
                for t in tris:
                    k = []
                    for x, z in list(orient(t, 1.).exterior.coords)[:3]:
                        key = (round(x, 4), round(z, 4))
                        if key not in seen:
                            l = light(x, z) if light else 1.
                            c = colour(x, z) if callable(colour) else colour
                            seen[key] = self.v((x, height(x, z), z), normal(x, z), rgb(c, l), uv(x, z) if uv else (x, z), kind)
                        k.append(seen[key])
                    self.idx += [k[0], k[2], k[1]]

    def out(self, centre=(0., 0., 0.)):
        return {"name": self.name, "pos": np.array(self.pos, np.float64)-np.array(centre), "nrm": np.array(self.nrm, np.float32),
                "col": np.array(self.col, np.float32), "uv": np.array(self.uv, np.float32), "uv2": np.array(self.uv2, np.float32),
                "idx": np.array(self.idx, np.uint32)}

    def solid(self, centre=(0., 0., 0.), suffix="-colonly"):
        return {"name": self.name+suffix, "pos": np.array(self.pos, np.float64)-np.array(centre), "idx": np.array(self.idx, np.uint32), "collision_only": True}


def terrain_cells(shape):
    x0, z0, x1, z1 = shape.bounds
    for i in range(math.floor(x0/4), math.ceil(x1/4)):
        for j in range(math.floor(z0/4), math.ceil(z1/4)):
            a, b, c, d = (4*i, 4*j), (4*i+4, 4*j), (4*i+4, 4*j+4), (4*i, 4*j+4)
            for t in ((a, b, c), (a, d, c)):
                p = Polygon(t)
                if p.intersects(shape):
                    yield p


def fine_cells(step):
    def cells(shape):
        for c in terrain_cells(shape):
            x0, z0, x1, z1 = c.bounds
            for i in range(round((x1-x0)/step)):
                for j in range(round((z1-z0)/step)):
                    q = box(x0+i*step, z0+j*step, x0+(i+1)*step, z0+(j+1)*step).intersection(c)
                    if isinstance(q, Polygon) and q.area > 1e-6 and q.intersects(shape):
                        yield q
    return cells


def spline(pts, step=.5, closed=False):
    """Centripetal Catmull-Rom through the points, sampled evenly."""
    P = [np.array(p, float) for i, p in enumerate(pts) if i == 0 or math.dist(p, pts[i-1]) > 1e-4]
    P = [P[-1]]+P+[P[0], P[1]] if closed else [2*P[0]-P[1]]+P+[2*P[-1]-P[-2]]
    out = []
    for i in range(1, len(P)-2):
        a, b, c, d = P[i-1:i+3]
        t0 = 0.; t1 = np.linalg.norm(b-a)**.5; t2 = t1+np.linalg.norm(c-b)**.5; t3 = t2+np.linalg.norm(d-c)**.5
        n = max(2, int(np.linalg.norm(c-b)/step))
        for t in np.linspace(t1, t2, n, endpoint=False):
            A1 = (t1-t)/t1*a+t/t1*b; A2 = (t2-t)/(t2-t1)*b+(t-t1)/(t2-t1)*c; A3 = (t3-t)/(t3-t2)*c+(t-t2)/(t3-t2)*d
            B1 = (t2-t)/t2*A1+t/t2*A2; B2 = (t3-t)/(t3-t1)*A2+(t-t1)/(t3-t1)*A3
            out.append(tuple((t2-t)/(t2-t1)*B1+(t-t1)/(t2-t1)*B2))
    if not closed:
        out.append(tuple(P[-2]))
    return out


def curb(m, line, base, colour, wide=.3, high=.14, bevel=.045, kind=STONE, sink=.25, closed=False):
    """A rounded stone edge along a line on the ground."""
    pts = [np.array(p, float) for p in line]
    n = len(pts)
    rows, s, prev = [], 0., None
    for i, p in enumerate(pts):
        a, b = (pts[i-1], pts[(i+1) % n]) if closed else (pts[max(0, i-1)], pts[min(n-1, i+1)])
        t = (b-a)/np.linalg.norm(b-a); o = np.array((-t[1], t[0]))
        w, y = wide/2, base(*p)
        rows.append([(p[0]+o[0]*u, y+v, p[1]+o[1]*u) for u, v in
                     ((-w, -sink), (-w, high-bevel), (-w+bevel*.35, high-bevel*.3), (-w+bevel, high), (w-bevel, high), (w-bevel*.35, high-bevel*.3), (w, high-bevel), (w, -sink))])
    if closed:
        rows.append(rows[0])
    d = [0.]
    for a, b in zip(rows, rows[1:]):
        d.append(d[-1]+math.dist(a[3], b[3]))
    prof = [0, sink+high, sink+high+.03, sink+high+.06, sink+high+wide, sink+high+wide+.03, sink+high+wide+.06, 2*sink+2*high+wide]
    m.grid(rows, colour, kind, light=lambda i, j: (.78, .94, 1.02, 1.05, 1.05, 1.02, .94, .78)[j], uv=lambda i, j: (d[i], prof[j]))
    if not closed:
        for r, s in ((rows[0], 1), (rows[-1], -1)):
            m.fan(r if s > 0 else r[::-1], colour, PAINT, .95)


# ---- planting ------------------------------------------------------------------------------------------------
def mound(m, at, rx, ry, colour, rnd, sides=9, rings=4, blooms=None, n=0, seat=.25):
    """A soft, slightly lumpy shrub. blooms: colours of the flowers sitting on it."""
    x, y, z = at
    ph = rnd.random()*6.28
    rows = []
    for i in range(rings+1):
        t = -.45+(math.pi/2+.45)*i/rings
        rows.append([(x+rx*math.cos(t)*k*math.cos(a), y+ry*seat+ry*math.sin(t)*k, z+rx*math.cos(t)*k*math.sin(a))
                     for a in -(np.arange(sides)*math.tau/sides+ph+i*.35) for k in (1+(.10*math.sin(3*a+ph+i)+.06*math.sin(5*a+2*ph)) if i < rings else 1.,)])
    m.grid(rows, lambda i, j: mix(colour, "e8d873", .20*max(0, i/rings-.45)*2), PLANT, light=lambda i, j: .62+.46*(i/rings)**.8,
           closed=True, uv=lambda i, j: (.25*i/rings, 0.))
    for k in range(n):
        t, a = .35+rnd.random()*1.0, rnd.random()*6.28
        c = np.array((math.cos(t)*math.cos(a), math.sin(t), math.cos(t)*math.sin(a)))
        flower(m, (x+rx*c[0]*1.02, y+ry*seat+ry*c[1]*1.02, z+rx*c[2]*1.02), c, .055+.03*rnd.random(), rnd.choice(blooms), rnd)


def flower(m, at, n, r, colour, rnd, heart="e9b646"):
    n = np.array(n, float); n = n+np.array((0, .6, 0)); n /= np.linalg.norm(n)
    u = np.cross(n, (.3, .2, .9)); u /= np.linalg.norm(u); w = np.cross(n, u)
    p = np.array(at); a0 = rnd.random()
    k = [p+n*.012]+[p+r*(math.cos(a)*u+math.sin(a)*w)*(1. if i % 2 == 0 else .52)+n*(.022 if i % 2 == 0 else 0.) for i in range(8) for a in (a0+i*math.tau/8,)]
    c = m.v(k[0], n, rgb(heart), (.3, 0), PLANT)
    ids = [m.v(q, n, rgb(colour, 1.05 if i % 2 == 0 else .8), (.3, 0), PLANT) for i, q in enumerate(k[1:])]
    for i in range(8):
        m.idx += [c, ids[i], ids[(i+1) % 8]]


def grass(m, at, h, colour, rnd, blades=11, spread=.55, tip=None, wide=.05):
    """A tuft of broad blades that arch outwards."""
    x, y, z = at
    for i in range(blades):
        a, s = math.tau*(i+.6*rnd.random())/blades, .72+.4*rnd.random()
        c, q, r, t, hh = math.cos(a), math.sin(a), h*spread*(.45+.75*rnd.random()), wide*(.8+.4*rnd.random()), h*s
        n = (c*.45, .9, q*.45)
        pts = [(0., 0., t*.7), (.16, .52, t), (.46, .86, t*.85), (.84, .99, t*.55), (1.22, .93, 0.)]
        k = []
        for j, (o, u, w) in enumerate(pts):
            col = rgb(mix(colour, tip or colour, min(1., o)), .62+.45*u)
            for side in ((-1, 1) if w else (0,)):
                k.append(m.v((x+c*r*o-q*w*side, y+hh*u, z+q*r*o+c*w*side), n, col, (u, 0.), PLANT))
        m.idx += [k[0], k[1], k[3], k[0], k[3], k[2], k[2], k[3], k[5], k[2], k[5], k[4], k[4], k[5], k[7], k[4], k[7], k[6], k[6], k[7], k[8]]


def perennials(m, at, h, colour, bloom, heart, rnd, stems=6, leaf="6f8f3f"):
    """Coneflowers and black-eyed Susans: a leafy clump with big round blooms."""
    x, y, z = at
    grass(m, at, h*.6, leaf, rnd, 5, .75, wide=.075)
    for i in range(stems):
        a, r, hh = math.tau*(i+rnd.random()*.7)/stems, .10+.24*rnd.random(), h*(.72+.42*rnd.random())
        px, pz = x+r*math.cos(a), z+r*math.sin(a)
        k = [m.v((x+r*.3*math.cos(a)+s, y, z+r*.3*math.sin(a)), (0, 1, 0), rgb(leaf, .7), (0., 0.), PLANT) for s in (-.012, .012)]
        k += [m.v((px+s, y+hh, pz), (0, 1, 0), rgb(leaf, .95), (1., 0.), PLANT) for s in (.01, -.01)]
        m.idx += [k[0], k[1], k[2], k[0], k[2], k[3]]
        c, R = m.v((px, y+hh+.045, pz), (0, 1, 0), rgb(heart), (1., 0.), PLANT), .10+.025*rnd.random()
        inner = [m.v((px+.04*math.cos(t), y+hh+.02, pz+.04*math.sin(t)), (math.cos(t)*.5, .8, math.sin(t)*.5), rgb(heart, .8), (1., 0.), PLANT) for t in np.arange(6)*math.tau/6]
        ring = [m.v((px+q*math.cos(t), y+hh+(-.02 if j % 2 == 0 else .0), pz+q*math.sin(t)), (0, 1, 0), rgb(bloom, 1.05 if j % 2 == 0 else .82), (1., 0.), PLANT)
                for j in range(10) for t, q in ((j*math.tau/10+rnd.random()*.1, R if j % 2 == 0 else R*.62),)]
        for j in range(6):
            m.idx += [c, inner[(j+1) % 6], inner[j]]
        hub = m.v((px, y+hh+.012, pz), (0, 1, 0), rgb(bloom, .8), (1., 0.), PLANT)
        for j in range(10):
            m.idx += [hub, ring[(j+1) % 10], ring[j]]


def blob(m, at, r, h, colour, light=1.):
    """What a plant is from far away: five sides and a point."""
    x, y, z = at
    top = m.v((x, y+h, z), (0, 1, 0), rgb(colour, 1.02*light), (.2, 0), PLANT)
    ring = [m.v((x+r*math.cos(a), y+h*.12, z+r*math.sin(a)), (math.cos(a)*.8, .6, math.sin(a)*.8), rgb(colour, .74*light), (0, 0), PLANT) for a in np.arange(5)*math.tau/5]
    for i in range(5):
        m.idx += [top, ring[(i+1) % 5], ring[i]]


def scatter(shape, gap, rnd, tries=30):
    """Evenly loose points in an area."""
    x0, z0, x1, z1 = shape.bounds
    pts, grid = [], {}
    from shapely.prepared import prep
    P = prep(shape)
    for _ in range(int((x1-x0)*(z1-z0)/gap/gap*tries/6)):
        x, z = rnd.uniform(x0, x1), rnd.uniform(z0, z1)
        k = (int(x//gap), int(z//gap))
        if any(math.dist((x, z), q) < gap for i in (-1, 0, 1) for j in (-1, 0, 1) for q in grid.get((k[0]+i, k[1]+j), ())):
            continue
        if P.contains(Point(x, z)):
            pts.append((x, z)); grid.setdefault(k, []).append((x, z))
    return pts


def write(path, meshes, material="park_grounds"):
    path = Path(path); path.parent.mkdir(parents=True, exist_ok=True)
    tmp = path.with_suffix(".tmp")
    size = glb.write(tmp, meshes, material)
    tmp.replace(path)      # never write into the old file: many copies of the game share it by hard link
    print(path.name, size, "bytes")
