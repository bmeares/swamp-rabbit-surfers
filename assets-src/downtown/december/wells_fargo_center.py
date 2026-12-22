"""15 S. Main Street (formerly Wells Fargo Center; the game keeps its old id).

A clean white box of 1974: nine rows of tall thin windows between splayed
precast fins, a strip of blue glass up the middle of the long sides and a long
set-back box on the roof. Outline and heights are the City block's
(dt_p0240_m0501). The window grid is measured from the drone still of the
south side and the owner's photograph of the court; see
build/round-2026-12-21/models/wells_fargo_center/REPORT.md.

No company name: the building shows its address, on the canopy in S. Brown
Street, at the court door and on a small post sign on Main Street.

    python3 wells_fargo_center.py [output folder]
"""
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
from onewf_street import *  # noqa: E402,F403

ID = "wells_fargo_center"
SLUG = "dt_p0240_m0501"
OUT = ROOT / "build/round-2026-12-21/models" / ID
ADDRESS = "15 S. MAIN STREET"

WHITE, WHITE2, LINE = "fbeeda", "e8d6b8", "cfba98"     # warm white precast, its shade, its joints
NAVY, NAVY2, MULL = "5673ab", "35466f", "efe6d0"       # blue glass, slab glass, light mullions
BASE = "e2d2b4"                                         # the lowest course by the pavement
ROOF, ROOF2, LOUVRE = "e6d8ba", "d2c09b", "8f8474"
GREEN = "5f8f6d"                                        # canvas, as on the block in front

SW, SE, NE, NW = (218.27, -481.12), (243.48, -471.35), (262.47, -520.46), (237.02, -530.28)
SILL = [3.24+3.62*i for i in range(9)]
HEAD = [6.04+3.62*i for i in range(9)]
PITCH, FIN, DEEP = 1.206, .35, .40
TOP, DECK = 36.14, 35.10
R = .42                                                 # rounding of the corners

# Pavement level along each wall, left to right as seen from outside (thirteen equal steps).
GROUND = {
    "s": (.37, .54, .16, -.23, -.21, -.23, -.15, -.17, -.32, -.54, -.70, -.85, -.71, -.46),
    "e": (-.33, -.09, .03, .03, .28, .73, 1.08, 1.24, 1.25, 1.25, 1.34, 1.51, 1.83, 2.11),
    "n": (2.15, 2.38, 2.44, 2.40, 2.36, 2.33, 2.30, 2.27, 2.23, 2.20, 2.16, 2.13, 2.10, 2.09),
    "w": (2.05, 1.91, 1.80, 1.71, 1.60, 1.49, 1.35, 1.26, 1.25, 1.25, 1.07, 1.14, .94, .38)}

# Long sides: windows, the strip of glass, a plain pier, windows.
WEST = ((1.45, 19.20, 15), (19.55, 24.05), (25.35, 51.15, 21))
EAST = ((1.50, 27.30, 21), (28.55, 33.05), (33.40, 51.15, 15))


class Fifteen:
    def __init__(self, low=False):
        self.low = low
        self.m = Mesh()
        self.o = building(SLUG)["position"]
        self.s, self.e = self.wall(SW, SE), self.wall(SE, NE)
        self.n, self.w = self.wall(NE, NW), self.wall(NW, SW)

    def wall(self, left, right):
        return Wall(self.m, left, right, self.o)

    def ground(self, side, x):
        w = getattr(self, side)
        t = min(max(x/w.width, 0.), 1.)*13
        i = min(12, int(t))
        g = GROUND[side]
        return g[i]+(g[i+1]-g[i])*(t-i)

    # ------------------------------------------------ the window grid
    def rooms(self, w, a, b, n, y0, y1, z, key, chance=.27, wide=0.):
        """Glass behind the fins, one to five windows to a room."""
        p = (b-a+FIN)/n
        i = 0
        while i < n:
            k = min(n-i, 1+int(4.6*pick(*key, i)))
            on = pick(*key, i, 2) < chance
            x0 = a+p*i-(FIN/2 if i else wide)
            x1 = a+p*(i+k)-FIN+(FIN/2 if i+k < n else wide)
            w.clear(x0, x1, y0, y1, z, NAVY, lit(*key, i) if on else dark(*key, i), pick(*key, i, 7) < .17)
            i += k

    def row(self, w, a, b, n, y0, y1, key):
        """One row of slots between two piers. The fins are splayed, so that
        their cheeks catch the light and the glass sits in a deep shadow."""
        p = (b-a+FIN)/n
        front, back = FIN*.43, FIN*.68
        self.rooms(w, a, b, n, y0, y1, -DEEP, key)
        w.poly(((a, y1, -DEEP), (b, y1, -DEEP), (b, y1, 0), (a, y1, 0)), WHITE2, light=(.50, .50, .70, .70))
        w.poly(((a, y0, 0), (b, y0, 0), (b, y0+.07, -DEEP), (a, y0+.07, -DEEP)), WHITE, light=(1.05, 1.05, .86, .86))
        w.poly(((a, y0, 0), (a+.08, y0, -DEEP), (a+.08, y1, -DEEP), (a, y1, 0)), WHITE, light=(.92, .84, .62, .78))
        w.poly(((b-.08, y0, -DEEP), (b, y0, 0), (b, y1, 0), (b-.08, y1, -DEEP)), WHITE, light=(.86, .95, .82, .64))
        for i in range(1, n):
            c = a+p*i-FIN/2
            w.quad(c-front, c+front, y0, y1, 0, WHITE)
            w.poly(((c-back, y0, -DEEP), (c-front, y0, 0), (c-front, y1, 0), (c-back, y1, -DEEP)), WHITE, light=(.86, .95, .82, .64))
            w.poly(((c+front, y0, 0), (c+back, y0, -DEEP), (c+back, y1, -DEEP), (c+front, y1, 0)), WHITE, light=(.92, .84, .62, .78))

    def grid(self, w, a, b, n, key, first=0):
        for r in range(first, 9):
            self.row(w, a, b, n, SILL[r], HEAD[r], (key, r))
            if r < 8:
                w.quad(a, b, HEAD[r], SILL[r+1], 0, WHITE, light=(.98, .98, 1.02, 1.02))
        w.quad(a, b, HEAD[8], DECK+.24, 0, WHITE)

    def pier(self, w, a, b, y0=-1.2):
        w.quad(a, b, y0, DECK+.24, 0, WHITE, light=(.95, .95, 1.02, 1.02))

    def joints(self, w, spans, first=0):
        """Fine precast joints, and the moulding under the top row."""
        for a, b in spans:
            for r in range(first, 8):
                y = HEAD[r]+.60
                w.quad(a, b, y-.022, y+.022, .012, LINE, light=.92)
            y = HEAD[7]+.26
            w.bar(a, b, y, y+.20, 0, .13, WHITE, ends="tb")

    def spine(self, w, a, b, y0, key):
        """The strip of blue glass: narrow, wide, wide, narrow, with a pair of
        light bars at every floor."""
        d = b-a
        xs = [a, a+d*.21, a+d*.5, a+d*.79, b]
        w.reveal(a, b, y0, DECK, .0, -.10, WHITE2)
        y = y0
        for r in range(9):
            s, h = SILL[r]-.32, HEAD[r]-.10
            if h < y0+.5:
                continue
            if s > y+.1:
                w.quad(a, b, y, s, -.10, NAVY2, METAL, light=.92+.10*pick(key, r))
                for q in ((y+(s-y)*.5,) if s-y < 1.3 else (y+(s-y)*.34, y+(s-y)*.67)):
                    w.quad(a, b, q-.035, q+.035, -.05, MULL)
                y = s
            for i in range(4):
                on = pick(key, r, i//2) < .42
                w.clear(xs[i], xs[i+1], y, h, -.10, NAVY, lit(key, r, i) if on else dark(key, r, i), pick(key, r, i, 5) < .3)
            for q in (y, h):
                w.bar(a, b, q-.05, q+.05, -.10, .02, MULL, ends="tb")
            y = h
        w.quad(a, b, y, DECK, -.10, NAVY2, METAL)
        for i, x in enumerate(xs):
            t = .03 if i == 2 else .06
            x = min(max(x, a+t), b-t)
            w.bar(x-t, x+t, y0, DECK, -.10, .05 if i != 2 else -.03, MULL if i != 2 else NAVY2, ends="lr")

    # ------------------------------------------------ walls
    def corners(self):
        """Softly rounded corners from the pavement to the parapet, and the
        line that the parapet follows."""
        line = []
        c = [SW, SE, NE, NW]
        for i in range(4):
            p, a, b = c[i], c[i-1], c[(i+1) % 4]
            la, lb = math.dist(a, p), math.dist(p, b)
            u, v = ((p[0]-a[0])/la, (p[1]-a[1])/la), ((b[0]-p[0])/lb, (b[1]-p[1])/lb)
            n0, n1 = (-u[1], u[0]), (-v[1], v[0])
            q = (p[0]-u[0]*R-n0[0]*R, p[1]-u[1]*R-n0[1]*R)
            pts = []
            for k in range(4):
                t = math.pi/2*k/3
                n = (n0[0]*math.cos(t)+n1[0]*math.sin(t), n0[1]*math.cos(t)+n1[1]*math.sin(t))
                pts.append((q[0]+n[0]*R, q[1]+n[1]*R, n))
            for k in range(3):
                (x0, z0, m0), (x1, z1, m1) = pts[k], pts[k+1]
                ox, oz = self.o[0], self.o[2]
                self.m.poly(((x0-ox, -1.2, z0-oz), (x1-ox, -1.2, z1-oz), (x1-ox, DECK+.24, z1-oz), (x0-ox, DECK+.24, z0-oz)), WHITE,
                            light=(.95, .95, 1.02, 1.02), normals=[(m0[0], 0, m0[1]), (m1[0], 0, m1[1]), (m1[0], 0, m1[1]), (m0[0], 0, m0[1])])
            line += [q_[:2] for q_ in pts]
        return line

    def walls(self):
        s, e, n, w = self.s, self.e, self.n, self.w
        self.line = self.corners()
        a = (s.width-(20*PITCH-FIN))/2
        self.pier(s, R, a)
        self.pier(s, s.width-a, s.width-R)
        self.grid(s, a, s.width-a, 20, 1)
        self.joints(s, [(R, s.width-R)])
        s.quad(a, s.width-a, -1.2, SILL[0], 0, WHITE, light=(.93, .93, .99, .99))
        a = (n.width-(20*PITCH-FIN))/2
        self.na = a
        self.pier(n, R, a)
        self.pier(n, n.width-a, n.width-R)
        self.grid(n, a, n.width-a, 20, 3, first=1)
        n.quad(a, n.width-a, HEAD[0], SILL[1], 0, WHITE)
        self.joints(n, [(R, n.width-R)])
        for wl, plan, key in ((e, EAST, 2), (w, WEST, 4)):
            (a, b, k), (g0, g1), (c, d, j) = plan
            self.pier(wl, R, a)
            self.pier(wl, b, g0)
            self.pier(wl, g1, c)
            self.pier(wl, d, wl.width-R)
            west = wl is w
            self.grid(wl, a, b, k, key, first=1 if west else 0)
            # The lower rows of the court side stand behind the block in front.
            self.grid(wl, c, d, j, key+10, first=3 if west else 0)
            self.joints(wl, [(R, g0), (g1, wl.width-R)])
            if west:
                wl.quad(a, b, HEAD[0], SILL[1], 0, WHITE)
                wl.quad(c, d, -1.2, SILL[3], 0, WHITE)
                wl.quad(g0, g1, -1.2, 6.6, 0, WHITE)
            else:
                wl.quad(c, d, -1.2, SILL[0], 0, WHITE, light=(.94, .94, 1., 1.))
        self.spine(e, *EAST[1], 4.95, 31)
        self.spine(w, *WEST[1], 6.60, 32)
        for wl, x0, x1 in ((e, 27.30, 28.55), (w, 24.05, 25.35)):
            for t in (.28, .72):
                x = x0+(x1-x0)*t
                wl.quad(x-.03, x+.03, 6.2, DECK, .012, LINE, light=.92)

    # ------------------------------------------------ the roof
    def roof(self):
        m, o = self.m, self.o
        y = DECK+.24
        sweep(m, self.line, [(0, y), (-.05, y+.05), (-.05, y+.14), (.11, y+.20), (.11, TOP-.14), (0, TOP), (-.40, TOP), (-.46, DECK)],
              [LINE, LINE, WHITE, WHITE, WHITE, WHITE, WHITE2], o)
        flat(m, Polygon(self.line).buffer(-.44, join_style=2), DECK, ROOF, o)
        # The long set-back box, pale panels with fine joints.
        box = [(226.53, -484.71), (239.25, -479.74), (250.88, -509.63), (238.35, -514.64)]
        end = [(241.18, -522.15), (253.32, -517.55)]
        full = [box[0], box[1], end[1], end[0]]
        block(m, [box[0], box[1], box[2], box[3]], DECK, 42.12, WHITE, o, top=ROOF, bevel=0)
        r = ring(full)
        sweep(m, r, [(0, 41.62), (.13, 41.68), (.13, 42.24), (.02, 42.40), (-.38, 42.40), (-.44, 42.05)],
              [WHITE2, WHITE, WHITE, WHITE, WHITE2], o)
        for i in range(4):
            w = self.wall(r[i], r[(i+1) % 4])
            k = max(3, round(w.width/2.5))
            for j in range(1, k):
                w.quad(w.width*j/k-.03, w.width*j/k+.03, DECK, 41.62, .012, LINE, light=.90)
            w.quad(0, w.width, 38.55, 38.61, .014, LINE, light=.90)
        s = self.wall(box[0], box[1])
        s.quad(0, s.width*.50, DECK+.3, 41.4, .02, WHITE2, light=1.0)
        # Open plant court at its north end, with a big slow fan.
        path = [box[2], end[1], end[0], box[3]] if ring(full)[0] != box[0] else [box[2], end[1], end[0], box[3]]
        sweep(m, path, [(0, DECK), (0, 41.7)], WHITE, o, closed=False)
        sweep(m, path, [(-.38, 42.2), (-.38, DECK+.4)], WHITE2, o, closed=False, lights=(.72,))
        back = self.wall(box[2], box[3])
        back.quad(0, back.width, DECK, 42.1, .02, WHITE2, light=.74)
        flat(m, Polygon([box[2], end[1], end[0], box[3]]), DECK+.4, ROOF2, o, light=.8)
        cx, cz = 246.0, -516.9
        turn = math.atan2(SE[1]-SW[1], SE[0]-SW[0])
        block(m, rect(cx, cz, 6.2, 3.7, turn), DECK+.4, 39.70, "cfd3c0", o, top=ROOF2, bevel=.2)
        for k in (-1, 1):
            x, z = cx+math.cos(turn)*1.5*k, cz+math.sin(turn)*1.5*k
            lathe(m, x, z, [(1.12, 39.7), (1.12, 40.0), (.92, 40.0), (.92, 39.82), (0, 39.82)], [LOUVRE, WHITE, LOUVRE, "6b655c"], o, 10)
        # The two ends of the cross bar: white boxes over the strips of glass.
        for w, a, b, ins in ((self.w, 20.0, 31.6, 2.35), (self.e, 21.4, 32.9, 2.05)):
            c = [w.at(a, .0), w.at(b, .0), w.at(b, -ins-.4), w.at(a, -ins-.4)]
            c = [(p[0]+o[0], p[1]+o[2]) for p in c]
            block(m, c, TOP-.2, 39.18, WHITE, o, top=ROOF2, bevel=.16)
            f = w.sub(a, b, .03)
            for i in range(1, 5):
                f.quad(f.width*i/5-.03, f.width*i/5+.03, TOP+.1, 38.9, 0, LINE, light=.92)
            for side in (w.side(a, -ins, 0), w.side(b, 0, -ins)):
                side.quad(.35, ins-.35, TOP+.05, TOP+.75, .02, LOUVRE, light=.7)
        # Units on the long box, where the aerial shows them.
        for x, z, a, b, h in ((240.9, -507.9, 1.7, 1.5, 1.05), (239.6, -504.4, 1.9, 1.7, .95), (245.2, -504.3, 1.3, 1.9, .8), (236.3, -492.6, 3.4, 1.4, .55)):
            block(m, rect(x, z, a, b, turn), 42.12, 42.12+h, "dfcfab", o, top=ROOF2, bevel=.12)
        # Small units by the south parapet.
        block(m, rect(235.95, -479.42, 5.6, 2.5, turn), DECK, 37.3, "d9c9a4", o, top=ROOF2, bevel=.18)
        for i in range(3):
            x, z = 222.6+1.9*i*math.cos(turn), -482.05+1.9*i*math.sin(turn)
            lathe(m, x, z, [(.36, DECK), (.36, DECK+.7), (.52, DECK+.86), (0, DECK+1.12)], [LOUVRE, WHITE2, WHITE], o, 8)

    # ------------------------------------------------ the street
    def opening(self, w, a, b, n, y0, y1, key, holes):
        """The lowest row of the court side, with wider openings for shop
        windows and doors. Returns where they are."""
        p = (b-a+FIN)/n
        out, i = [], 0
        for h0, h1 in list(holes)+[(n, n)]:
            if h0 > i:
                l, r = a+p*i, a+p*h0-FIN
                self.row(w, l, r, h0-i, y0, y1, (key, 0, i))
                w.quad(l, r, -1.2, y0, 0, WHITE, light=(.94, .94, 1., 1.))
            if h0 < n:
                l, r = a+p*h0, a+p*h1-FIN
                if h0:
                    w.quad(l-FIN, l, -1.2, y1, 0, WHITE)
                if h1 < n:
                    w.quad(r, r+FIN, -1.2, y1, 0, WHITE)
                out.append((l, r))
            i = h1
        return out

    def finned(self, w, a, b, y0, y1, n, theme, key, depth=1.25):
        """A shop window behind the building's own fins."""
        g = y0
        p = (b-a+FIN)/n
        w.quad(a, b, -1.2, g, 0, WHITE)
        w.reveal(a, b, g, y1, 0, -depth, WARM, sill=WOOD, head="c79f73")
        w.quad(a, b, g, y1, -depth, BACKS[int(key) % 4], SHOP, .08+.4*pick(key, 4))
        w.bar(a, b, g-.07, g+.03, 0, .12, RIMC, ends="tblr")
        for i in range(1, n):
            c = a+p*i-FIN/2
            w.bar(c-.10, c+.10, g, y1, -.24, 0, WHITE, ends="lr")
        w.bar(a, b, y1-1.22, y1-1.14, -.22, -.12, DARK, ends="b")
        stock(self, w, a, b, g+.012, -depth*.55, theme, key, n)

    def brown_street(self):
        """S. Brown Street: three shops, the front door, and beds that climb
        with the pavement."""
        w, m, o = self.e, self.m, self.o
        g = lambda x: self.ground("e", x)
        head = 2.86
        x = 1.50
        w.quad(x, 27.30, head, SILL[0], 0, WHITE, light=(.96, .96, 1., 1.))
        shops = (("d", 1.75, 5.35, "flowers", 1, LEAF2), ("e", 5.45, 7.35, DARK, 2, None), ("d", 7.45, 9.65, "books", 3, LEAF2),
                 ("p", 9.65, 10.75), ("d", 10.75, 14.75, "bike", 4, CORAL), ("e", 14.85, 16.75, CORAL, 5, None), ("d", 16.85, 18.85, "cakes", 6, CORAL),
                 ("p", 18.85, 19.95), ("d", 19.95, 23.10, "plants", 7, TEALC), ("e", 23.20, 25.10, TEALC, 8, None), ("p", 25.10, 27.30))
        w.quad(1.50, 1.75, -1.2, head, 0, WHITE)
        last = 1.75
        for s in shops:
            a, b = s[1], s[2]
            if a > last+.01:
                w.quad(last, a, -1.2, head, 0, WHITE)
            last = b
            lo = max(g(a), g(b))
            if s[0] == "p":
                w.quad(a, b, -1.2, head, 0, WHITE, light=(.92, .92, 1., 1.))
            elif s[0] == "d":
                display(self, w, a, b, lo+(.42 if s[4] != 4 else .30), head, -.10, s[3], 40+s[4], depth=.95, split=2 if b-a > 3 else 1,
                        transom=.46, riser=blend(s[5], DARK, .25))
            else:
                doors(self, w, a, b, lo+.04, head, -.10, 40+s[4], colour=s[3], top=.36 if lo < .6 else 0, recess=.35, ground=min(g(a), g(b))-.05)
        for a, b, c in ((1.65, 9.75, (GREEN, MILK)), (10.65, 18.95, (CORAL, MILK)), (19.85, 25.2, (GREEN, MILK))):
            awning(self, w, a, b, 3.16, .52, 1.10, c, n=round((b-a)/.68), valance=.24)
        sign(self, w, 10.2, 2.30, .02, "wheel", MUSTARD, .33)
        sign(self, w, 19.4, 2.42, .02, "leaf", TEALC, .33)
        planter(self, w, 10.2, .50, g(10.2), 1.0, .5, key=31, spots=MUSTARD)
        bench(self, w, 25.35, 27.05, .18, g(26.2))
        roundpot(self, *world(w, o, 24.6, .75), g(24.6), .30, .5, CORAL, key=32, spots=PINK)
        # The front door under the strip of glass.
        a, b = EAST[1]
        y = 1.27
        w.reveal(a, b, y, 4.95, 0, -1.0, WHITE, sill=STONEW, head=WHITE2)
        w.quad(a, b, -1.2, y, 0, STONEW)
        w.poly(((a, y, 0), (b, y, 0), (b, y-.02, .9), (a, y-.02, .9)), STONEW, light=1.02)
        z = -1.0
        w.quad(a, b, 4.28, 4.95, z, "c9a070", SHOP, .1, uv=(.53, .75, .31, .45))
        for x0, x1, k in ((a+.12, a+1.12, 0), (b-1.12, b-.12, 1)):
            w.quad(x0, x1, y+.10, 4.22, z, "c9a070", SHOP, .12+.1*k, uv=(.53, .75, .31, .66))
        doors(self, w, a+1.22, b-1.22, y+.01, 4.22, z, 51, colour="46587f", leaves=2, recess=.02, top=.95, step=False)
        for q in (a+.06, a+1.17, b-1.17, b-.06):
            w.bar(q-.06, q+.06, y, 4.95, z, z+.12, MULL, ends="lr")
        w.bar(a, b, 4.20, 4.30, z, z+.12, MULL, ends="tb")
        c0, c1 = a-1.25, b+.75
        w.bar(c0, c1, 4.42, 4.56, 0, 2.15, WHITE2, ends="lrb", light=.98)
        w.bar(c0-.05, c1+.05, 4.56, 4.98, 0, 2.25, WHITE, ends="lrt")
        w.words(ADDRESS, (c0+c1)/2, 4.645, 2.262, 4.75, .265, "b9803a", LAMP, weight=640)
        for i in range(4):
            q = c0+(c1-c0)*(i+.5)/4
            w.poly(((q-.16, 4.408, 1.0), (q+.16, 4.408, 1.0), (q+.16, 4.408, 1.32), (q-.16, 4.408, 1.32)), "ffe2a8", LAMP)
        for q in (a-.55, b+.42):
            globe(self, w, q, 3.35, 0, .17, .28)
        for q, k in ((a-.75, 33), (b+.72, 34)):
            roundpot(self, *world(w, o, q, .95), g(q), .40, .60, "c9b48f", tree=2.3, key=k)
        # Long beds and benches climb with the street.
        for i, q in enumerate((36.2, 41.0, 45.8)):
            y = g(q)
            planter(self, w, q, .48, y+.02, 2.7, .62, .46, key=35+i, spots=(PINK, MUSTARD, CORAL)[i], step=.72)
            if i < 2:
                bench(self, w, q+1.65, q+3.15, .16, g(q+2.4))
        roundpot(self, *world(w, o, 49.4, .62), g(49.4), .34, .55, TEALC, key=39, spots=MILK)
        for q in (43.4, 38.6):
            globe(self, w, q, g(q)+1.62, 0, .13, .22)

    def passage(self):
        """The way from Brown Street into the court."""
        n, o = self.n, self.o
        g = lambda x: self.ground("n", x)
        a, b = self.na, n.width-self.na
        y0 = 3.05
        h = self.opening(n, a, b, 20, y0, HEAD[0], 5, ((2, 6), (9, 12), (15, 19)))
        self.finned(n, *h[0], 2.86, HEAD[0], 4, "dresses", 61)
        self.finned(n, *h[2], 2.62, HEAD[0], 4, "toys", 62)
        p, q = h[1]
        y = g((p+q)/2)
        doors(self, n, p, q, y+.05, HEAD[0], 0, 63, colour=TEALC, leaves=2, recess=.75, top=1.35, ground=y-.06)
        for (l, r), c in ((h[0], (GREEN, MILK)), (h[2], (GREEN, MILK))):
            awning(self, n, l-.15, r+.15, 5.62, .72, 1.15, c, n=7, valance=.24)
        n.bar(p-.35, q+.35, 4.86, 5.10, 0, 1.25, WHITE, ends="lrtb")
        disc(n, (p+q)/2, 5.52, .03, .38, TEALC, MILK, 14)
        picture(n, (p+q)/2, 5.52, .046, .25, "flower")
        for x in (p-.18, q+.18):
            globe(self, n, x, y+2.35)
        planter(self, n, (p-1.6), .50, g(p-1.6), 1.5, .5, key=41, spots=PINK)
        planter(self, n, (q+1.6), .50, g(q+1.6), 1.5, .5, key=42, spots=MUSTARD)
        bench(self, n, h[0][0]+.9, h[0][0]+3.2, .20, g(h[0][0]+2.))
        easel(self, n, h[2][0]-.1, .80, g(h[2][0]), "cup")

    def court(self):
        """The paved court: books, plants, the court door, cypress trees."""
        w, m, o = self.w, self.m, self.o
        g = lambda x: self.ground("w", x)
        a, b, k = WEST[0]
        h = self.opening(w, a, b, k, 2.95, HEAD[0], 6, ((1, 4), (6, 10), (11, 14)))
        self.finned(w, *h[0], 2.52, HEAD[0], 3, "books", 66)
        self.finned(w, *h[1], 2.32, HEAD[0], 4, "plants", 65)
        p, q = h[2]
        y = g((p+q)/2)
        doors(self, w, p, q, y+.05, HEAD[0], 0, 67, colour="46587f", leaves=2, recess=.80, top=1.35, ground=y-.06)
        w.bar(p-.5, q+.5, 4.80, 5.12, 0, 1.55, WHITE, ends="lrtb")
        w.words(ADDRESS, (p+q)/2, 4.865, 1.562, 3.55, .20, "b9803a", LAMP, weight=640)
        for x in (p-.18, q+.18):
            globe(self, w, x, y+2.35)
        awning(self, w, h[0][0]-.15, h[0][1]+.15, 5.62, .72, 1.15, (GREEN, MILK), n=5, valance=.24)
        awning(self, w, h[1][0]-.15, h[1][1]+.15, 5.62, .72, 1.15, (GREEN, MILK), n=7, valance=.24)
        roundpot(self, *world(w, o, p-.75, .75), y+.02, .34, .55, CORAL, key=43, spots=MILK)
        roundpot(self, *world(w, o, q+.70, .75), y, .34, .55, CORAL, key=44, spots=MILK)
        bench(self, w, h[0][1]+.5, h[0][1]+2.2, .18, g(h[0][1]+1.3))
        # Cypresses in square beds, and a table under an orange umbrella.
        for x, z, t, c in ((2.4, 2.9, 6.6, "84a05a"), (12.9, 3.1, 7.4, "b3a453")):
            px, pz = world(w, o, x, z)
            y = g(x)
            planter(self, w, x, z, y+.02, 1.35, 1.35, .42, key=45, spots=None, colour=STONEW, step=.7)
            rod(m, (px, y+.4, pz), (px, y+1.3, pz), (.11, .08), "8a6448", o, 5)
            for i in range(3):
                # Soft, drooping layers with a round shoulder.
                v = y+.95+t*.25*i
                r = 1.06*(1.-.24*i)
                h = t*(.44-.03*i)
                lathe(m, px, pz, [(r*.45, v+.10), (r*.94, v), (r, v+h*.20), (r*.62, v+h*.58), (0, v+h)],
                      [blend(c, "3f5a3c", .55), blend(c, "4f6a45", .22), c, blend(c, "ecd58a", .22)], o, 8, turn=.35*i)
        x, z = 7.6, 3.3
        px, pz = world(w, o, x, z)
        y = g(x)
        tableset(self, w, x, z, y, CORAL)
        rod(m, (px, y+.7, pz), (px, y+2.62, pz), .028, WOOD, o, 4)
        lathe(m, px, pz, [(1.30, y+2.02), (1.32, y+2.12), (0, y+2.66)], ["d96f45", "ee8a58"], o, 8, smooth=False)

    def quiet_side(self):
        """The south side: a trellis, a service door, a lamp or two."""
        s = self.s
        g = lambda x: self.ground("s", x)
        y = -.62
        s.quad(R, s.width-R, -1.2, .25, .035, BASE, light=.96)
        climber(self, s, 13.2, 15.6, y+.5, 3.05, .03, key=5)
        climber(self, s, 20.6, 23.0, y+.4, 3.05, .03, key=6, spots=MUSTARD)
        planter(self, s, 14.4, .50, g(14.4), 2.6, .5, key=46, step=.8)
        planter(self, s, 21.8, .50, g(21.8), 2.6, .5, key=47, step=.8)
        doors(self, s, 17.2, 19.0, g(18.)+.05, 2.2, 0, 68, colour=GREEN, leaves=2, recess=.25, top=.5, ground=g(18.)-.06)
        s.bar(16.95, 19.25, 2.32, 2.46, 0, .75, WHITE2, ends="lrtb")
        for x in (16.7, 19.5):
            globe(self, s, x, 1.55)

    def post_sign(self):
        """A small address sign on the pavement of Main Street, beside the
        passage through the block in front."""
        m, o = self.m, self.o
        x, z, y = 189.12, -529.10, 17.81-self.o[1]
        u, v, half = -.944, -.330, .68                    # square to the shop fronts, so it meets the rider
        w = self.wall((x-u*half, z-v*half), (x+u*half, z+v*half))
        for k in (.10, w.width-.10):
            p = world(w, o, k, 0)
            rod(m, (p[0], y-.2, p[1]), (p[0], y+1.98, p[1]), .05, IRON, o, 6)
            lathe(m, *p, [(.075, y+1.96), (.085, y+2.05), (0, y+2.13)], BRASS, o, 6)
        W = w.width
        for s, sign_ in ((1, 0), (-1, 1)):
            f = w.sub(0, W, .055) if s > 0 else self.wall(*[world(w, o, k, -.055) for k in (W, 0)])
            n = 10
            board = [(W*.5+(W*.5-.02)*math.cos(math.pi*i/n)*1., y+1.58+.30*math.sin(math.pi*i/n)) for i in range(n+1)]
            board = [(.02, y+1.12)]+[(W-.02, y+1.12)]+board
            c = (W*.5, y+1.35, 0)
            for i in range(len(board)):
                p, q = board[i], board[(i+1) % len(board)]
                f.poly(((c[0], c[1], 0), (p[0], p[1], 0), (q[0], q[1], 0)), WHITE)
            f.quad(.08, W-.08, y+1.17, y+1.20, .008, BRASS)
            f.words("15", W/2, y+1.50, .012, .37, .27, "b9803a", LAMP, weight=700)
            f.words("S. MAIN ST.", W/2, y+1.27, .012, 1.02, .15, "8a5f38", weight=640)
        e = [(.02, y+1.12), (W-.02, y+1.12)]
        w.poly(((e[0][0], y+1.12, -.055), (e[1][0], y+1.12, -.055), (e[1][0], y+1.12, .055), (e[0][0], y+1.12, .055)), WHITE2, light=.7)
        n = 10
        arc = [(W*.5-(W*.5-.02)*math.cos(math.pi*i/n), y+1.58+.30*math.sin(math.pi*i/n)) for i in range(n+1)]
        arc = [(.02, y+1.12)]+arc+[(W-.02, y+1.12)]
        for p, q in zip(arc, arc[1:]):
            w.poly(((p[0], p[1], .055), (q[0], q[1], .055), (q[0], q[1], -.055), (p[0], p[1], -.055)), BRASS)
        # A round bed of flowers at its feet.
        c = world(w, o, W/2, 0)
        lathe(m, *c, [(.62, y-.1), (.66, y+.26), (.56, y+.30), (0, y+.26)], [STONEW, RIMC, SOIL], o, 10)
        for i in range(4):
            a = math.tau*i/4+.4
            shrub(m, c[0]+math.sin(a)*.32, c[1]+math.cos(a)*.32, y+.24, .25, .30, LEAF if i % 2 else LEAF2, o, i, 6,
                  spots=(CORAL, MUSTARD, PINK, MILK)[i], full=False)

    def build(self):
        if self.low:
            import wells_fargo_far
            wells_fargo_far.build(self)
            return self.m
        self.walls()
        self.roof()
        self.brown_street()
        self.passage()
        self.court()
        self.quiet_side()
        self.post_sign()
        return self.m


if __name__ == "__main__":
    out = Path(sys.argv[1]) if len(sys.argv) > 1 else OUT
    save(Fifteen().build(), ID, out/(ID+".glb"))
    save(Fifteen(low=True).build(), ID, out/(ID+"_lod1.glb"))
