"""ONE Greenville, Main Street at W. Washington: two towers on a glassy base.

South tower: tan precast grid with blue metal window boxes, teal glass with
bronze sun fins, the cedar portal and a tan box over the corner shops.
North tower: a glass wedge with a sharp end towards Main and dense fins, over
a brown ribbed base with two rows of wide windows; the ribbed core between
the towers carries the tilted solar roof. Outline and heights are the City
block's (dt_p0167_m0649); the facades follow the photographs listed in
build/round-2026-12-21/models/one_greenville/REPORT.md.

    python3 one_greenville.py [output folder]
"""
import sys
from pathlib import Path

from shapely import LineString

sys.path.insert(0, str(Path(__file__).resolve().parent))
from onewf_kit import *  # noqa: E402,F403
import onewf_street as street  # noqa: E402

ID = "one_greenville"
SLUG = "dt_p0167_m0649"
OUT = ROOT / "build/round-2026-12-21/models" / ID

TAN, TAN2, JOINT = "f1d8b4", "e0c49c", "bd9c78"
CLAY = "86594c"                                    # thin brick bands
BOX, BOX2 = "8fadb5", "66858f"                     # blue metal window boxes
SKYGLASS = "aedbe4"                                # glass in the tan walls
TEAL, PALE, PALE2, STRIP = "9fdbe8", "b8e2de", "a2d3d3", "44707e"
FIN, FIN2, FIN3 = "c9ac86", "8c745a", "a98f70"    # bronze sun fins: edge, dark, underside
LINE = "efe2c8"                                    # thin light mullions
RIB, RIB2 = "836a60", "68514a"                     # brown ribbed precast
ROSE, ROSE2 = "dcb79e", "b98e77"                   # the core
CEDAR, CEDAR2 = "c0794a", "985c3a"
CREAM, BRONZE, IVORY = "fff0d4", "5a4238", "f6e6cb"
ROOF, ROOF2, RIM = "dcc7a5", "cbb28d", "f3e4c8"
PANEL = "8fa363"                                   # the green shop wall

SW, SE, NE, NW = (128.19, -626.93), (189.40, -604.45), (200.08, -633.24), (138.78, -655.75)
LINK = [(120.20, -629.86), SW, NW, (136.34, -656.66), (129.71, -655.78)]
TIP_W, N2, N3, N4, N5, TIP_E = ((132.03, -662.08), (138.10, -678.61), (140.08, -677.87),
                                (145.30, -692.12), (194.22, -682.52), (202.93, -668.79))
CORE = [(162.87, -654.84), (191.99, -657.59), (190.99, -667.66), (161.92, -664.91)]
POD_S, POD_E = (202.38, -639.78), (209.33, -658.69)
STAIR = [(193.22, -645.68), (197.21, -648.58), (202.21, -641.70), (198.23, -638.81)]
GLASS_W = 26.08                                    # where the teal glass begins on Washington
GLASS_E = 19.00                                    # where it ends on Main

FLOORS = [5.0+4.02*i for i in range(10)]           # south tower, second floor and up
NORTH = [(16.10, 18.20), (19.60, 23.70), (25.20, 29.20), (30.60, 33.30), (34.70, 37.30), (38.70, 41.40)]
NORTH_TOP = 43.70


class One:
    def __init__(self, low=False):
        self.low = low
        self.m = Mesh()
        self.o = building(SLUG)["position"]

    def wall(self, left, right):
        return Wall(self.m, left, right, self.o)

    # ------------------------------------------------ the tan grid
    def window(self, w, x0, x1, y0, y1, key, lip):
        """A blue metal box in the precast. Wide ones have a post at two thirds."""
        out, inn = (.12 if lip else .02), -.36
        room = lit(*key) if pick(*key) < .30 else dark(*key)
        if lip is None:
            # Towards the court between the towers: frame and glass only.
            w.reveal(x0, x1, y0, y1, 0, inn, BOX, sill=BOX, head=BOX2)
            w.panes(x0, x1, y0, y1, inn, SKYGLASS, room)
            return
        w.reveal(x0, x1, y0, y1, out, inn, BOX, sill=BOX, head=BOX2)
        if lip:
            t = .10
            w.bar(x0-t, x0, y0-t, y1+t, 0, out, BOX, ends="l", light=1.06)
            w.bar(x1, x1+t, y0-t, y1+t, 0, out, BOX, ends="r", light=1.02)
            w.bar(x0, x1, y1, y1+t, 0, out, BOX, ends="t", light=1.10)
            w.bar(x0, x1, y0-t, y0, 0, out, BOX, ends="b", light=1.05)
        if x1-x0 < 2.6:
            w.quad(x0, x1, y0, y1, inn, SKYGLASS, WINDOW, room, uv=(0, .5, .24, 1.))
            return
        p = x0+(x1-x0)*.70 if key[1] % 2 else x0+(x1-x0)*.30
        w.bar(p-.13, p+.13, y0, y1, inn, out-.03, BOX, ends="lr")
        spans = ((x0, p-.13), (p+.13, x1))
        for a, b in spans:
            n = 2 if b-a > 3.6 else 1
            for i in range(n):
                w.panes(a+(b-a)*i/n, a+(b-a)*(i+1)/n, y0, y1, inn, SKYGLASS,
                        room if i == 0 else min(.99, room+.03))

    def tan_wall(self, w, parts, first, y0, brick_to, lips, name, last=8, top=42.15):
        """Piers, brick piers and windows from left to right; brick and tan
        bands take turns between the floors."""
        xs = [0.]
        for _, width in parts:
            xs.append(xs[-1]+width)
        k = w.width/xs[-1]
        xs = [x*k for x in xs]
        row = [(FLOORS[i]+1.20, FLOORS[i]+3.76) for i in range(9)]
        y = y0
        for i in range(first, last+1):
            s, h = row[i]
            brick = i > first and (i-1) % 2 == 0
            self.band(w, y, s, brick, brick_to)
            for j, (kind, _) in enumerate(parts):
                a, b = xs[j], xs[j+1]
                if kind == "p":
                    w.quad(a, b, s, h, 0, TAN)
                elif kind == "b":
                    w.quad(a, b, s, h, .05, CLAY, BRICK)
                else:
                    self.window(w, a, b, s, h, (name, j, i), i < lips if lips else None)
            y = h
        self.band(w, y, top, last % 2 == 0, brick_to)
        # The brick piers run on through the tan bands.
        for j, (kind, _) in enumerate(parts):
            if kind == "b":
                for i in range(first, last+1):
                    lo = y0 if i == first else row[i-1][1]
                    if (i-1) % 2 or i == first:
                        w.quad(xs[j], xs[j+1], lo, row[i][0], .05, CLAY, BRICK)
        return xs

    def band(self, w, y0, y1, brick, to):
        if brick:
            w.quad(0, to, y0, y1, .05, CLAY, BRICK)
            if to < w.width-.1:
                w.quad(to, w.width, y0, y1, 0, TAN)
        else:
            w.quad(0, w.width, y0, y1, 0, TAN, light=(.985, .985, 1.02, 1.02))
        w.quad(0, w.width, y1-.05, y1, .07, JOINT if brick else TAN2, light=.92)

    # ------------------------------------------------ glass
    def curtain(self, w, x0, x1, floors, top, key, step=1.52, group=2, colour=TEAL, chance=.26, bottom=None,
                posts=0, lines=True):
        """Teal glass in bands: clear panes, a dark strip, pale spandrels."""
        n = max(1, round((x1-x0)/step))
        d = (x1-x0)/n
        blocks = [(x0+d*i, x0+d*min(n, i+group)) for i in range(0, n, group)]
        lo = floors[0][0] if bottom is None else bottom
        if bottom is not None:
            w.quad(x0, x1, lo, floors[0][0], 0, PALE2, METAL)
        for i, (a, b) in enumerate(floors):
            lift = .90+.0045*a
            for j, (p, q) in enumerate(blocks):
                on = pick(key, i, j//2) < chance
                room = lit(key, i, j) if on else dark(key, i, j)
                w.clear(p, q, a, b, -.06, colour, room, pick(key, i, j, 6) < .14, lift)
            c = floors[i+1][0] if i+1 < len(floors) else top
            strip = .40 if i+1 < len(floors) else 0.
            for j in range(0, len(blocks), 3):
                p, q = blocks[j][0], blocks[min(len(blocks)-1, j+2)][1]
                w.quad(p, q, b, c-strip, -.02, PALE, METAL, light=lift*(.97+.06*pick(key, i, j, 8)))
            if strip:
                w.quad(x0, x1, c-strip, c, -.05, STRIP, METAL)
                w.quad(x0, x1, c-strip-.05, c-strip, .02, LINE, light=.95)
        if lines:
            for i in range(n+1):
                if posts and i % posts == 0:
                    continue
                x = min(max(x0+d*i, x0+.04), x1-.04)
                w.quad(x-.035, x+.035, lo, top, .015, LINE, light=.97)
        if posts:
            for i in range(0, n+1, posts):
                x = min(max(x0+d*i, x0+.09), x1-.09)
                w.bar(x-.09, x+.09, lo, top, 0, .34, LINE, ends="lr", light=.98)

    def fins(self, pts, ys, depth, caps="lr", thick=.13):
        for y in ys:
            sweep(self.m, pts, [(-.02, y+.03), (depth, y), (depth, y+thick), (-.02, y+thick+.05)],
                  [FIN3, FIN, FIN], self.o, closed=False, caps=caps, lights=(.96, .98, 1.10))

    # ------------------------------------------------ south tower
    def south(self):
        o, m = self.o, self.m
        s, e, n, w = self.wall(SW, SE), self.wall(SE, NE), self.wall(NE, NW), self.wall(NW, SW)
        self.s, self.e = s, e
        P, N, B, W = "p", "n", "b", "w"
        self.tan_wall(s.sub(0, GLASS_W), [(P, 1.5), (N, 1.75), (B, 1.5), (W, 8.), (P, 1.95), (W, 8.), (P, 3.38)],
                      0, 4.62, 22.7, 2, 1)
        self.tan_wall(e.sub(GLASS_E, e.width), [(P, 1.2), (W, 5.2), (B, 1.5), (N, 1.8), (P, 2.0)],
                      0, 4.75, e.width-GLASS_E, 2, 2)
        self.tan_wall(n, [(P, 1.5), (N, 1.75), (B, 1.6)]+[(W, 7.9), (P, 1.9)]*6+[(P, 1.65)], 1, 7.2, 63.5, 0, 3)
        self.tan_wall(w, [(P, 1.9), (N, 1.7), (B, 1.6), (W, 8.4), (P, 2.6), (W, 8.4), (B, 1.6), (N, 1.7), (P, 2.0)],
                      2, 13.7, w.width, 3, 4)
        # Teal glass over the portal and the tan box, on Washington and Main.
        view = [(f+1.45, f+3.65) for f in FLOORS]
        glass = view[2:]
        self.curtain(s, GLASS_W+1.3, s.width, glass, 47.5, 11, posts=6)
        self.curtain(e, 0, GLASS_E, glass, 47.5, 12, posts=6)
        s.quad(GLASS_W, GLASS_W+1.3, 4., 47.5, 0, TAN, light=.97)
        corner = [s_at(self, s, GLASS_W+1.3), SE, s_at(self, e, GLASS_E)]
        ys = [y for a, b in glass for y in (a-.15, b)]
        self.fins(corner, ys, .55)
        # Its screen wall stands above the roof.
        sweep(m, corner, [(.30, 47.36), (.30, 47.52), (.12, 47.66), (-.70, 47.66), (-.70, 45.7)],
              [FIN, FIN, RIM, PALE2], o, closed=False, caps="lr")
        # Set-back top floor under the floating roof.
        slab = [(152.01, -615.90), (125.47, -625.65), (137.68, -658.96), (202.93, -634.91), (198.02, -621.54), (195.96, -622.29)]
        for wl, a, b, k in ((s, 0, GLASS_W+1.3, 21), (e, GLASS_E, e.width, 22), (n, 0, n.width, 23), (w, 0, w.width, 24)):
            self.topfloor(wl, a, b, k)
        ledge = Polygon([SW, s_at(self, s, GLASS_W+1.3), SE, NE, NW])
        inner = Polygon([p for p in [SW, SE, NE, NW]]).buffer(-.72, join_style=2)
        glassy = Polygon([s_at(self, s, GLASS_W+1.3), SE, s_at(self, e, GLASS_E), s_in(self, e, GLASS_E, -8.), s_in(self, s, GLASS_W+1.3, -8.)])
        flat(m, ledge.difference(inner).difference(glassy), 42.15, RIM, o)
        line = ring(slab+[s_at(self, s, GLASS_W)])
        whole = Polygon(slab[:5]+[slab[5], SE, s_at(self, s, GLASS_W)])
        flat(m, Polygon(slab[:5]+[slab[5], s_in(self, e, GLASS_E, -1.), s_in(self, s, GLASS_W+1.3, -1.)]).difference(inner),
             44.70, IVORY, o, light=.72, down=True)
        edge = [slab[5], slab[4], slab[3], slab[2], slab[1], slab[0], s_at(self, s, GLASS_W)]
        sweep(m, edge, [(-.02, 44.70), (0, 44.78), (0, 45.62), (-.12, 45.80), (-.55, 45.80), (-.62, 45.68)],
              [IVORY, RIM, RIM, RIM, ROOF2], o, closed=False)
        flat(m, whole.buffer(-.55, join_style=2), 45.70, ROOF, o)
        self.soffit_lights(slab)

    def topfloor(self, w, a, b, key):
        z = -.72
        n = max(1, round((b-a)/3.1))
        d = (b-a)/n
        for i in range(n):
            p, q = a+d*i, a+d*(i+1)
            room = lit(key, i) if pick(key, i//2, 7) < .55 else dark(key, i)
            w.quad(p, q, 42.15, 44.70, z, SKYGLASS, WINDOW, room, 1., (.02, .98, .30, .99))
        for i in range(0, n+1, 3):
            x = min(max(a+d*i, a+.16), b-.16)
            w.bar(x-.16, x+.16, 42.15, 44.70, z, -.08, TAN, ends="lr")

    def soffit_lights(self, slab):
        """The floating roof is lit from below all along its edge."""
        for (p, q), n in (((slab[3], slab[2]), 14), ((slab[2], slab[1]), 7), ((slab[1], slab[0]), 5), ((slab[4], slab[3]), 3)):
            w = self.wall(p, q)
            for i in range(n):
                a, b = .8+(w.width-1.6)*(i+.08)/n, .8+(w.width-1.6)*(i+.92)/n
                w.poly(((a, 44.68, -1.02), (b, 44.68, -1.02), (b, 44.68, -.62), (a, 44.68, -.62)), IVORY, NEON)

    # ------------------------------------------------ north tower
    def ribs(self, w, x0, x1, y0, y1, colour=RIB, step=.60):
        w.lapped(x0, x1, y0, y1, 0, step, colour, lip=.055)

    def ribbed_wall(self, w, spans, name, y0=6.7, colour=RIB, glow=.5, rows=((8.05, 10.35), (11.90, 14.30)), top=16.1, step=.60):
        """Brown ribbed precast with two rows of wide windows."""
        y = y0
        for k, (s, h) in enumerate(rows):
            self.ribs(w, 0, w.width, y, s, colour, step)
            x = 0.
            for j, (a, b) in enumerate(spans):
                if a > x+.02:
                    self.ribs(w, x, a, s, h, colour, step)
                on = pick(name, k, j) < glow
                room = lit(name, k, j) if on else dark(name, k, j)
                w.reveal(a, b, s, h, .02, -.38, RIB2, sill=TAN2, head=RIB2)
                n = max(1, round((b-a)/2.9))
                w.ribbon(a, b, s, h, -.38, SKYGLASS, [min(.99, room+.02*i) for i in range(n)], max(1, round((b-a)/1.45)), FIN)
                x = b
            if w.width > x+.02:
                self.ribs(w, x, w.width, s, h, colour, step)
            y = h
        self.ribs(w, 0, w.width, y, top, colour, step)

    def north(self):
        o, m = self.o, self.m
        s1 = self.wall(TIP_W, CORE[3])
        s2 = self.wall(CORE[2], TIP_E)
        ne = self.wall(TIP_E, N5)
        nn = self.wall(N5, N4)
        w1 = self.wall(N4, N3)
        w2 = self.wall(N3, N2)
        w3 = self.wall(N2, TIP_W)
        cut = 5.9
        for w, a, b, key, st, up in ((s1, 0, s1.width, 31, 1.67, None), (s2, 0, s2.width, 32, 1.7, 19.6), (ne, 0, ne.width, 33, 1.62, None),
                                     (nn, 0, nn.width, 34, 1.66, None), (w1, 0, w1.width, 35, 1.7, None), (w2, 0, w2.width, 36, 1.7, None),
                                     (w3, 0, w3.width, 37, 1.76, None)):
            rows = NORTH if up is None else NORTH[1:]
            self.curtain(w, a, b, rows, NORTH_TOP-.12, key, step=st, posts=0, chance=.34 if key in (33, 34) else .24, group=2 if key == 33 else 3)
        ys = [17.75, 18.25, 19.45, 20.4, 21.25, 22.1, 22.95, 23.75, 25.05, 26.0, 26.85, 27.7, 28.5, 29.25, 30.45, 31.5, 32.45, 33.35,
              34.55, 36.2, 37.35, 38.55, 41.0, 41.45]
        self.fins([TIP_W, CORE[3]], ys, .60, caps="l")
        ye = [y for y in ys if y > 20.2]
        strip = s_at(self, ne, cut)
        self.fins([CORE[2], TIP_E, strip], ye, .60, caps="r")
        self.fins([TIP_E, strip], [17.75, 18.25, 19.45], .60, caps="r")
        thin = [y for a, b in NORTH for y in (a-.10, b)]
        for y in thin:
            for w, a, b in ((ne, cut, ne.width), (nn, 0, nn.width), (w1, 0, w1.width), (w3, 0, w3.width)):
                w.bar(a, b, y, y+.10, 0, .12, FIN2, ends="tb", light=1.05)
        top = [TIP_W, CORE[3], CORE[2], TIP_E, N5, N4, N3, N2]
        rim = [N2, TIP_W, CORE[3]]
        for line in (rim, [CORE[2], TIP_E, N5, N4, N3, N2]):
            sweep(m, line, [(0, NORTH_TOP-.14), (.22, NORTH_TOP-.14), (.22, NORTH_TOP+.05), (.10, NORTH_TOP+.22), (-.42, NORTH_TOP+.22), (-.48, NORTH_TOP)],
                  [FIN2, FIN, RIM, RIM, ROOF2], o, closed=False)
        flat(m, Polygon(top).buffer(-.42, join_style=2), NORTH_TOP, ROOF, o)

    def podium(self):
        o, m = self.o, self.m
        main = self.wall(POD_S, POD_E)
        ne = self.wall(POD_E, N5)
        nn = self.wall(N5, N4)
        self.pm, self.pn, self.nn = main, ne, nn
        self.ribbed_wall(main, [(1.5, 6.5), (8.0, 13.0), (14.4, 18.8)], 41)
        self.ribbed_wall(ne, [(.55, 3.1), (4.4, 10.1), (11.3, 17.1), (18.4, 24.5), (25.8, 28.0)], 42)
        self.ribbed_wall(nn, [(.25, 1.9)]+[(3.3+7.6*i, 9.3+7.6*i) for i in range(6)], 43, step=.80)
        w1, w2, w3 = self.wall(N4, N3), self.wall(N3, N2), self.wall(N2, TIP_W)
        self.pw = w1, w2, w3
        self.ribbed_wall(w1, [(1.5, 6.8), (8.4, 13.7)], 44, step=.80)
        self.ribs(w2, 0, w2.width, 6.7, 16.1)
        self.ribbed_wall(w3, [(1.4, 7.4), (9.1, 15.1)], 45, step=.80)
        s1 = self.wall(TIP_W, CORE[3])
        self.ribbed_wall(s1, [(2.4+7.0*i, 7.7+7.0*i) for i in range(4)], 46, y0=5.2, colour=ROSE, step=2.6)
        # Glass floor of the podium, set back under its own floating roof.
        back = [(202.38, -639.78), POD_E, TIP_E]
        for w, a, b, key in ((main, .4, main.width-.45, 47), (ne, .45, 11.9, 48)):
            n = round((b-a)/2.9)
            for i in range(n):
                on = pick(key, i//2, 1) < .6
                w.quad(a+(b-a)*i/n, a+(b-a)*(i+1)/n, 16.05, 19.0, -.62, SKYGLASS, WINDOW,
                       lit(key, i) if on else dark(key, i), 1., (.02, .98, .26, .985))
        off = offsets(back, False)
        inn = [(p[0]-q[0]*.7, p[1]-q[1]*.7) for p, q in zip(back, off)]
        flat(m, Polygon(back+inn[::-1]), 16.10, TAN2, o)
        eave = [(202.12, -638.70), (203.16, -639.45), (210.13, -658.38), (209.79, -659.57), (203.64, -669.25), (202.93, -668.79)]
        sweep(m, eave, [(-1.5, 18.95), (-.05, 19.02), (.10, 19.18), (.10, 19.86), (-.05, 20.0), (-.72, 20.0), (-.78, 19.05)],
              [BRONZE, FIN, RIM, RIM, RIM, IVORY], o, closed=False, caps="lr", lights=(1.05, 1., 1., 1.06, 1.08, .86))
        court = self.wall((191.98, -657.59), (196.43, -647.99))
        self.ribs(court, 0, court.width, 7.2, 19.0, ROSE, .6)
        court.bar(0, court.width, 19.0, 20.0, -.7, .0, RIM, ends="t")
        back2 = self.wall((196.43, -647.99), (191.98, -657.59))
        back2.quad(0, back2.width, 19.0, 20.0, -.7, IVORY, light=.86)

    def core(self):
        """Ribbed precast shafts under the tilted solar roof."""
        o, m = self.o, self.m
        lo = 7.1

        def height(p):
            # 49.9 at the south edge, 55.4 at the north edge.
            a, b = CORE[0], CORE[3]
            t = ((p[0]-a[0])*(b[0]-a[0])+(p[1]-a[1])*(b[1]-a[1]))/((b[0]-a[0])**2+(b[1]-a[1])**2)
            return 49.9+5.5*t
        for k in range(4):
            a, b = CORE[k], CORE[(k+1) % 4]
            w = self.wall(a, b)
            y0 = NORTH_TOP if k == 2 else (19.0 if k == 1 else lo)
            ha, hb = height(a), height(b)
            w.poly(((0, y0, 0), (w.width, y0, 0), (w.width, hb, 0), (0, ha, 0)), ROSE, light=(.94, .94, 1.04, 1.04))
            x, i = .5, 0
            while x < w.width-.3:
                y = ha+(hb-ha)*x/w.width-.35
                w.quad(x-.035, x+.035, y0, y, .012, ROSE2, light=.86)
                x += .80+.70*pick(k, i, 2)
                i += 1
            y = y0+4.4
            while y < min(ha, hb)-2.:
                w.quad(0, w.width, y-.04, y+.04, .016, ROSE2, light=.80)
                y += 4.45
            if k == 0:
                for i, x in enumerate((5.2, 12.4, 21.0, 25.6)):
                    for f in range(8):
                        y = 11.0+4.45*f+(.9 if i % 2 else 0)
                        if y > 45:
                            continue
                        w.quad(x-1.0, x+.45, y+1.95, y+2.35, .03, RIB2, light=.9)
                        if i < 3:
                            w.quad(x-.40, x+.40, y-.08, y+1.68, .014, ROSE2, light=.72)
                            w.clear(x-.30, x+.30, y, y+1.6, .028, TEAL, lit(k, i, f) if pick(k, i, f) < .4 else dark(k, i, f))
        # The solar roof: dark blue panels in a light frame, tipped to the south.
        r = ring(CORE)
        wide = Polygon(r).buffer(.35, join_style=2)
        pts = ring(list(wide.exterior.coords))

        def up(p, d=0.):
            return p[0]-o[0], height(p)+d, p[1]-o[2]
        c = [up(p, .16) for p in pts]
        m.poly(c, RIM, light=1.05)
        for i in range(4):
            p, q = pts[i], pts[(i+1) % 4]
            m.poly((up(p, -.10), up(q, -.10), up(q, .16), up(p, .16)), RIM, light=.95)
        a, b, d_ = np.array(CORE[0]), np.array(CORE[1]), np.array(CORE[3])
        for i in range(12):
            for j in range(3):
                u0, u1 = .025+.95*i/12+.004, .025+.95*(i+1)/12-.004
                v0, v1 = .05+.90*j/3+.012, .05+.90*(j+1)/3-.012
                q = [tuple(a+(b-a)*u+(d_-a)*v) for u, v in ((u0, v0), (u1, v0), (u1, v1), (u0, v1))]
                m.poly([up(p, .22) for p in q], "35476b", METAL, light=.92+.16*pick(i, j))

    # ------------------------------------------------ everything else
    def link(self):
        """The low west wing on Washington and Laurens, with its green roof."""
        o, m = self.o, self.m
        s, w, n = self.wall(LINK[0], SW), self.wall(LINK[4], LINK[0]), self.wall(LINK[3], LINK[4])
        self.ls, self.lw = s, w
        for wl, bays, key in ((s, [(.95, 7.3)], 51), (w, [(1.4, 8.4), (10.2, 17.2), (19.0, 26.0)], 52)):
            self.bigbays(wl, bays, key)
        n.quad(0, n.width, -1.2, 12.3, 0, TAN)
        for wl in (n,):
            wl.quad(0, wl.width, 12.3, 13.7, .03, TAN2)
        sweep(m, [LINK[3], LINK[4], LINK[0], SW], [(0, 13.55), (.14, 13.6), (.14, 13.95), (.02, 14.08), (-.42, 14.08), (-.48, 13.6)],
              [TAN2, RIM, RIM, RIM, IVORY], o, closed=False)
        field = Polygon([LINK[0], SW, NW, LINK[3], LINK[4]])
        flat(m, field, 13.62, ROOF, o)
        # Sedum in flower, with a pale path along the edge.
        bed = field.buffer(-1.55, join_style=2)
        block(m, list(bed.exterior.coords)[:-1], 13.62, 13.80, IVORY, o, top="7c9a4e", bevel=0)
        x0, z0, x1, z1 = bed.bounds
        for i in range(26):
            c = (x0+(x1-x0)*pick(i, 1), z0+(z1-z0)*pick(i, 2))
            r = .7+1.1*pick(i, 3)
            t = pick(i, 4)*3
            leaf = Polygon([(c[0]+math.cos(t+math.tau*k/6)*r*(.7+.5*pick(i, k, 5)), c[1]+math.sin(t+math.tau*k/6)*r*(.7+.5*pick(i, k, 5)))
                            for k in range(6)])
            if bed.buffer(-.2).contains(leaf):
                flat(m, leaf, 13.815+.002*(i % 5), ("c9b848", "93ad55", "5f8348")[i % 3], o)

    def bigbays(self, w, bays, key):
        """Tan frame around tall studio windows over the shops."""
        x = 0.
        w.quad(0, w.width, 12.2, 13.7, 0, TAN, light=1.02)
        w.quad(0, w.width, 4.55, 5.35, 0, TAN)
        for j, (a, b) in enumerate(bays):
            w.quad(x, a, -1.2, 12.2, 0, TAN)
            w.reveal(a, b, 5.35, 12.2, .02, -.45, TAN2)
            n = max(1, round((b-a)/2.3))
            for i in range(n):
                p, q = a+(b-a)*i/n, a+(b-a)*(i+1)/n
                on = pick(key, j, i//2) < .5
                room = lit(key, j, i) if on else dark(key, j, i)
                w.quad(p, q, 5.35, 8.7, -.45, SKYGLASS, WINDOW, room, uv=(.0, 1., .10, 1.))
                w.quad(p, q, 9.0, 10.9, -.45, SKYGLASS, WINDOW, min(.99, room+.04), uv=(.0, 1., .30, 1.))
            w.bar(a, b, 8.7, 9.0, -.45, -.22, BRONZE)
            for i in range(4):
                w.bar(a, b, 10.95+.32*i, 11.10+.32*i, -.45, -.10, FIN2, ends="tb")
            w.quad(a, b, 10.9, 12.2, -.44, STRIP)
            x = b
        w.quad(x, w.width, -1.2, 12.2, 0, TAN)

    def lowroof(self):
        """The one-storey roof between the towers."""
        o, m = self.o, self.m
        area = Polygon([(151.44, -651.10), (193.00, -635.84), (195.72, -642.24), (198.23, -638.81), (193.22, -645.68), (196.43, -647.99),
                        (191.98, -657.59), (162.87, -654.84), (161.92, -664.91), (139.37, -662.78), (139.51, -661.27), (153.31, -656.20)]).buffer(0)
        flat(m, area.buffer(.06, join_style=2), 7.22, ROOF2, o)
        # Rooflights and a walkway of pale slabs, seen from the terrace above.
        for i in range(4):
            x, z = 157.5+8.6*i, -644.6+3.15*i-.6*i
            block(m, rect(x, z, 4.6, 1.9, .3514), 7.22, 7.72, RIM, o, top=PALE, bevel=.16)
        for i in range(9):
            flat(m, Polygon(rect(147.5+4.7*i, -654.0+.26*i, 3.6, 1.1, .05)), 7.235, RIM, o)

    def stairs(self):
        o, m = self.o, self.m
        r = ring(STAIR)
        for i in range(4):
            w = self.wall(r[i], r[(i+1) % 4])
            w.quad(0, w.width, 0, 24.1, 0, ROSE, light=(.92, .92, 1.03, 1.03))
            x, k = .45, 0
            while x < w.width-.2:
                w.quad(x-.035, x+.035, 7.2, 23.9, .012, ROSE2, light=.86)
                x += .62+.5*pick(i, k, 4)
                k += 1
        sweep(m, r, [(0, 23.95), (.16, 24.0), (.16, 24.4), (.04, 24.52), (-.5, 24.52)], [FIN2, FIN, FIN, RIM], o)
        flat(m, Polygon(r).buffer(-.4, join_style=2), 24.45, ROOF, o)

    def terrace(self):
        """The roof garden over Main: a timber deck, red maples, lime chairs."""
        o, m = self.o, self.m
        deck = Polygon([(202.21, -641.70), (209.33, -658.69), (202.93, -668.79), (190.99, -667.66), (191.98, -657.59), (196.43, -647.99),
                        (197.21, -648.58)]).buffer(-.55, join_style=2)
        flat(m, Polygon([(202.38, -639.78), (209.33, -658.69), (202.93, -668.79), (190.99, -667.66), (191.98, -657.59), (196.43, -647.99),
                         (197.21, -648.58), (202.21, -641.70)]), 19.03, ROOF, o)
        flat(m, deck, 19.06, "c08a5c", o)
        for i in range(1, 9):
            a, b_ = (191.2+1.6*i, -668.4), (197.6+1.6*i, -641.)
            cut = LineString([a, b_]).buffer(.035, cap_style=2).intersection(deck.buffer(-.05))
            flat(m, cut, 19.072, "9a6a47", o)
        bed = [(195.2+3.1*math.cos(t)*(1.+.12*math.cos(2*t)), -654.6+4.6*math.sin(t)) for t in [math.tau*k/12 for k in range(12)]]
        block(m, bed, 19.05, 19.42, IVORY, o, top="8a6347", bevel=.10)
        for i, (x, z, h) in enumerate(((195.6, -656.9, 2.6), (194.2, -653.8, 2.9), (196.7, -652.3, 2.3))):
            rod(m, (x, 19.4, z), (x+.1, 19.4+h*.55, z), (.07, .04), "6b4a38", o, 4)
            q = h*.36
            lathe(m, x+.1, z, [(q*.4, 19.4+h*.30), (q*1.1, 19.4+h*.55), (q*.8, 19.4+h*.80), (0, 19.4+h*1.02)],
                  ["7a3140", "a8433f", "c95f45"], o, 8, turn=pick(i))
        for i, (x, z) in enumerate(((201.6, -647.6), (203.9, -653.2), (200.4, -660.6))):
            rod(m, (x, 19.05, z), (x, 19.76, z), (.07, .04), "46505a", o, 4)
            lathe(m, x, z, [(.42, 19.74), (.42, 19.80), (0, 19.81)], ["46505a", "6f7a78"], o, 8)
            for k in range(3):
                t = pick(i, 3)*6+k*2.1
                cx, cz = x+math.cos(t)*.82, z+math.sin(t)*.82
                block(m, rect(cx, cz, .46, .46, t), 19.44, 19.52, "c9d64a", o, bevel=0)
                bx, bz = x+math.cos(t)*1.04, z+math.sin(t)*1.04
                block(m, rect(bx, bz, .06, .44, t), 19.5, 19.92, "c9d64a", o, bevel=0)

    def plant(self):
        """Roof units, never a bare sheet."""
        o, m = self.o, self.m
        big = [(153.59, -631.69), (185.58, -619.71), (188.08, -626.40), (156.09, -638.38)]
        block(m, big, 45.7, 48.80, TAN2, o, top=ROOF2, bevel=.22)
        r = ring(big)
        for i in range(4):
            w = self.wall(r[i], r[(i+1) % 4])
            for k in range(5):
                w.bar(.5, w.width-.5, 46.15+.46*k, 46.38+.46*k, 0, .09, FIN2, ends="tb")
        block(m, [(161.51, -624.22), (168.80, -621.48), (169.82, -624.18), (162.51, -626.92)], 45.7, 47.62, ROSE, o, top=ROOF2, bevel=.2)
        block(m, [(163.52, -670.83), (174.99, -672.88), (175.73, -668.63), (164.29, -666.59)], NORTH_TOP, 45.88, TAN2, o, top=ROOF2, bevel=.22)
        block(m, [(180.23, -675.38), (187.40, -676.65), (187.86, -674.00), (180.71, -672.73)], NORTH_TOP, 45.5, ROSE, o, top=ROOF2, bevel=.2)

    def build(self):
        if self.low:
            import one_far
            one_far.build(self)
            return self.m
        self.south()
        self.north()
        self.podium()
        self.core()
        self.link()
        self.lowroof()
        self.stairs()
        self.terrace()
        self.plant()
        street.one(self)
        return self.m


def s_at(one, w, x):
    """World x, z of a point on a wall."""
    return world(w, one.o, x, 0)


def s_in(one, w, x, z):
    return world(w, one.o, x, z)


if __name__ == "__main__":
    out = Path(sys.argv[1]) if len(sys.argv) > 1 else OUT
    save(One().build(), ID, out/(ID+".glb"))
    save(One(low=True).build(), ID, out/(ID+"_lod1.glb"))
