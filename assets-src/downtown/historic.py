"""Masonry, carvings and shop fronts on the historic buildings of Court Square.

Coordinates are metres along, above and out from each surveyed wall. UV is
local to each piece. UV2 identifies its finish and a stable room light, read
by court_square.gdshader. One opaque surface per mesh.
"""
import math
from functools import lru_cache
from pathlib import Path

import numpy as np
from shapely import Polygon, constrained_delaunay_triangles
from shapely.geometry.polygon import orient

# Material codes. Leave zero to the original city skin format.
PAINT, BRICK, STONE, WINDOW, SHOP, LAMP, NEON, METAL, FRET, FAN, BOOKS, FLUTE, OFFICE = range(1, 14)
BRONZE = "4c3630"
BLACK = "292728"
COPPER = "8b5d3d"
GILT = "e2aa5e"
SILL = "efdaba"
BISQUE = "d3b99b"
RECESS = "8f6b56"
CREAM = "ffecc9"
GLAZE = "425463"
BROWN = "6d3d33"
ROOT = Path(__file__).resolve().parents[2]
CORNERS = ((0, 1), (1, 1), (1, 0), (0, 0))


@lru_cache(maxsize=512)
def shade(colour, brightness):
    return [min(1, int(colour[i:i+2], 16) * brightness / 255.) for i in (0, 2, 4)] + [1.]


class Face:
    """A right-handed local basis, viewed from the street towards the wall."""

    def __init__(self, mesh, a, b, origin, top=39.83):
        self.mesh = mesh
        self.top = top
        self.x, self.z = b[0] - origin[0], b[1] - origin[2]
        self.width = math.dist(a, b)
        self.dx = (a[0] - b[0]) / self.width
        self.dz = (a[1] - b[1]) / self.width

    def point(self, x, y, offset):
        return self.x + x*self.dx - offset*self.dz, y, self.z + x*self.dz + offset*self.dx

    def poly(self, pts, colour, kind=PAINT, room=0., light=1., mapping=None):
        verts = [self.point(*p) for p in pts]
        p, q, r = verts[:3]
        a, b, c = (q[i] - p[i] for i in range(3))
        d, e, f = (r[i] - p[i] for i in range(3))
        n = b*f-c*e, c*d-a*f, a*e-b*d
        length = math.hypot(*n)
        if length < 1e-7:
            return
        normal = tuple(v/length for v in n)
        m = self.mesh
        start = len(m.pos)
        m.pos.extend(verts)
        m.nrm.extend([normal]*len(pts))
        m.col.extend([shade(colour, light)]*len(pts))
        m.uv.extend(mapping if mapping is not None else CORNERS[:len(pts)])
        m.uv2.extend([(kind/16., room)]*len(pts))
        m.idx.extend([start, start+1, start+2])
        if len(pts) == 4:
            m.idx.extend([start, start+2, start+3])

    def pane(self, a, b, y, h, z, colour, kind=PAINT, room=0.):
        self.poly(((a,y,z), (b,y,z), (b,h,z), (a,h,z)), colour, kind, room)

    def box(self, a, b, y, h, back, front, colour, kind=PAINT, *, ends=True, reverse=False):
        # Most reliefs meet a backing wall. Omit the invisible back.
        self.pane(a,b,y,h,front,colour,kind)
        if front == back: return
        if reverse:
            self.pane(b,a,y,h,back,colour,kind)
        self.poly(((a,h,front), (b,h,front), (b,h,back), (a,h,back)), colour, light=1.06)
        self.poly(((a,y,back), (b,y,back), (b,y,front), (a,y,front)), colour, light=.66)
        if ends:
            self.poly(((a,y,back), (a,y,front), (a,h,front), (a,h,back)), colour, light=.88)
            self.poly(((b,y,front), (b,y,back), (b,h,back), (b,h,front)), colour, light=.88)

    def course(self, y, h, depth, colour, kind=PAINT, start=.02, inset=0.):
        self.box(inset, self.width-inset, y, h, start, depth, colour, kind, ends=True)

    def billet(self, a, b, radius, colour, sides=6, kind=PAINT):
        # Small tapered rods for wrought iron, sign supports and columns.
        p, q = np.array(a), np.array(b)
        axis = q-p
        axis = axis / np.linalg.norm(axis)
        u = np.cross(axis, (0,0,1) if abs(axis[2]) < .98 else (0,1,0))
        u = u / np.linalg.norm(u)
        v = np.cross(axis, u)
        r0, r1 = radius if isinstance(radius,tuple) else (radius, radius)
        prev = u
        for i in range(1, sides+1):
            t = math.tau*i/sides
            n = math.cos(t)*u + math.sin(t)*v
            self.poly((p+prev*r0, p+n*r0, q+n*r1, q+prev*r1), colour, kind)
            prev = n

    def ring(self, x, y, inner, outer, z, colour, count=16, start=0., end=math.tau, kind=PAINT):
        def point(a, r):
            return x+math.cos(a)*r, y+math.sin(a)*r, z
        for i in range(count):
            a = start + (end-start)*i/count
            b = start + (end-start)*(i+1)/count
            pts = [point(a, inner), point(a, outer), point(b, outer)]
            if inner: pts.append(point(b, inner))
            self.poly(pts,colour,kind)

    def arch(self, x, spring, radius, thickness, projection, room, *, stone=SILL, steps=14):
        """Fanlight, tapered voussoirs and a projecting keystone."""
        def at(a, r, z):
            return x+math.cos(a)*r, spring+math.sin(a)*r, z
        for i in range(steps):
            a, b = math.pi*i/steps, math.pi*(i+1)/steps
            front = projection + .015*(i%2)
            # Continuous local UV over the fanlight for the radial grille.
            pts = (at(a,0,.14),at(a,radius,.14),at(b,radius,.14))
            uv = tuple((.5+(px-x)/radius*.5, 1-(py-spring)/radius) for px,py,pz in pts)
            self.poly(pts,GLAZE,FAN,room,mapping=uv)
            self.poly((at(a,radius,front),at(a,radius+thickness,front),
                       at(b,radius+thickness,front),at(b,radius,front)),stone, light=1.-.06*(i%2))
            self.poly((at(a,radius,.12),at(a,radius,front),at(b,radius,front),at(b,radius,.12)),RECESS)
        top = spring+radius
        self.poly(((x-.10,top-.05,projection+.06),(x+.10,top-.05,projection+.06),
                   (x+.18,top+thickness+.085,projection+.06),(x-.18,top+thickness+.085,projection+.06)),CREAM)

    def text(self, words, x, y, z, width, height, colour, kind=PAINT, weight=740):
        for tri in letters(words,weight):
            self.poly(tuple((x+u*width, y+v*height, z) for u,v in tri), colour, kind)


@lru_cache(maxsize=6)
def typeface(weight):
    from fontTools.ttLib import TTFont
    from fontTools.varLib.instancer import instantiateVariableFont
    font = TTFont(ROOT/"game/ui/fonts/sourcesans3/SourceSans3.ttf")
    from fontTools import subset
    allowed=subset.Subsetter()
    allowed.populate(text=" ABCDEFGHIJKLMNOPQRSTUVWXYZ.0123456789&'-+Ō")
    allowed.subset(font)
    return instantiateVariableFont(font, {"wght":weight})


@lru_cache(maxsize=32)
def letters(words, weight):
    """Triangulate the bundled typeface, keeping counters open even far away."""
    from fontTools.pens.basePen import BasePen
    font = typeface(weight)
    glyphs = font.getGlyphSet()

    class Outline(BasePen):
        def __init__(self):
            super().__init__(glyphs)
            self.paths = []
        def _moveTo(self, p):
            self.paths.append([p])
        def _lineTo(self, p):
            self.paths[-1].append(p)
        def _qCurveToOne(self, mid, end):
            a = self.paths[-1][-1]
            for t in (.33,.67,1.):
                self._lineTo(tuple((1-t)**2*a[i]+2*t*(1-t)*mid[i]+t*t*end[i] for i in range(2)))

    dx = 0.
    faces = []
    for ch in words:
        name = font.getBestCmap()[ord(ch)]
        pen = Outline()
        glyphs[name].draw(pen)
        poly = Polygon()
        for path in pen.paths:
            poly = poly.symmetric_difference(Polygon(path).buffer(0))
        for tri in constrained_delaunay_triangles(poly.simplify(4.)).geoms:
            vertices = orient(tri, sign=1.).exterior.coords
            faces.append([(x+dx, y) for x,y in vertices[:3]])
        dx += glyphs[name].width+58
    height = font["OS/2"].sCapHeight
    return [[(x/(dx-58)-.5, y/height) for x,y in tri] for tri in faces]


def lantern(f, x, y, z, scale=1.):
    # The frame, finial and projecting bracket silhouette from the sidewalk.
    w = .135*scale
    f.box(x-w*.4,x+w*.4,y-.34*scale,y-.25*scale,.08,z+.05,BRONZE)
    f.box(x-w,x+w,y-.25*scale,y+.16*scale,z-w,z+w,"ffdd92",LAMP,reverse=True)
    for side in (-1,1):
        a = x+side*w
        f.box(a-.019,a+.019,y-.25*scale,y+.16*scale,z+w,z+w+.024,BRONZE)
    f.box(x-1.3*w,x+1.3*w,y+.16*scale,y+.23*scale,z-1.3*w,z+1.3*w,BRONZE,reverse=True)
    f.billet((x,y+.23*scale,z), (x,y+.39*scale,z), (1.31*w,.015), COPPER, 6)


def rosette(f, x, y, radius, z):
    f.ring(x,y,0,radius,z,RECESS)
    f.ring(x,y,.82*radius,radius,z+.012,CREAM)
    for i in range(8):
        a=math.tau*i/8
        def p(r,t):
            return x+radius*r*math.cos(t), y+radius*r*math.sin(t),z+.035
        f.poly((p(.16,a),p(.48,a-.31),p(.78,a),p(.48,a+.31)), SILL)
    f.ring(x,y,0,.22*radius,z+.05,GILT,8)


def room_id(face, bay, level):
    return ((937*face + bay*181 + level*71 + level*bay*7) % 251 + .5) / 251.


def sash(f, x, y, w, h, seed, ornate=False):
    """Recessed, double-hung window set in a shadowed reveal with a stone stool."""
    a, b = x-w/2., x+w/2.
    f.pane(a-.11,b+.11,y-.16,y+h+.10,.079,BRONZE)
    f.pane(a,b,y,y+h,.106,GLAZE,WINDOW,seed)
    f.box(a-.12,b+.12,y-.115,y+.015,.06,.256,SILL)
    if ornate:
        f.box(a-.12,b+.12,y+h-.03,y+h+.10,.06,.23,BISQUE)
        f.box(a-.19,b+.19,y+h+.10,y+h+.18,.055,.305,CREAM)
        for c in (a-.044,b+.044):
            f.box(c-.052,c+.052,y,y+h,.07,.165,BISQUE,ends=False)
    else:
        f.pane(a-.07,b+.07,y+h,y+h+.075,.134,BISQUE)


def entry(f, a, b, y, h, seed):
    # Deep shopfront recess, brass kick plates, transom and door pulls.
    f.pane(a-.15,b+.15,y,h+.13,.12,BRONZE)
    f.pane(a,b,y,h,.15,"5e5248",SHOP,seed)
    mid=(a+b)/2
    for at in [a,mid,b]:
        f.box(at-.052,at+.052,y,h,.09,.246,BLACK)
    f.box(a,b,h-.79,h-.71,.11,.232,COPPER)
    f.box(a,b,y,y+.27,.08,.235,BRONZE)
    f.box(a,b,y+.25,y+.28,.08,.249,GILT)
    for side in (-1,1):
        x=mid+side*.18
        f.billet((x,y+.72,.31),(x,y+1.39,.31),.024,GILT)
        for yy in [y+.72,y+1.39]:
            f.billet((x,yy,.16),(x,yy,.31),.02,GILT)


def canopy(f, center, width, height, lettering):
    a,b = center-width/2, center+width/2
    f.box(a,b,height,height+.38,.18,2.6,BLACK,reverse=True)
    f.box(a-.05,b+.05,height+.36,height+.435,.12,2.7,COPPER)
    f.box(a,b,height-.045,height+.015,.18,2.65,GILT)
    f.pane(a+.17,b-.17,height+.05,height+.32,2.617,"26242b")
    f.text(lettering,center,height+.071,2.645,min(3.25,width*.79),.217,CREAM,LAMP)
    for x in (a+.35,b-.35):
        f.billet((x,height+.4,2.43),(x,height+1.88,.35),.032,BRONZE)
        f.billet((x,height+1.88,.32),(x,height+1.88,.43),.113,GILT)
    for i in range(11):
        x=a+(i+.5)*width/11.
        f.box(x-.04,x+.04,height-.087,height-.046,2.13,2.24,CREAM,LAMP)


def flag(f, x, y, stripes):
    # Two angled flagstaffs on the main entrance. Broad fabric waves have a
    # separate silhouette from the masonry, even when seen along Main.
    f.billet((x,y,.20),(x,y+1.93,2.35),.035,BRONZE)
    f.billet((x,y+1.93,2.35),(x,y+2.04,2.46),(.095,.037),GILT)
    def at(t,s):
        wave = math.sin(t*9.+s*1.8)
        return x+1.56*t, y+1.75-.41*t-.94*s+.082*wave*t, 2.15-1.04*s+.22*wave*t
    for i in range(6):
        a,b = i/6,(i+1)/6
        for j,c in enumerate(stripes):
            lo,hi = j/len(stripes),(j+1)/len(stripes)
            f.poly((at(a,hi),at(b,hi),at(b,lo),at(a,lo)),"304967" if len(stripes)>1 and j<6 and i<3 else c)


def hotel_front(f, side):
    """The two walls of the re-entrant corner have three arches and four
    principal window bays, including the close pair on the eastern wing."""
    w = f.width
    corner = side in (2,4)
    dressed = side in (1,2,4,5,7)
    if w < 3:
        f.pane(0,w,0,f.top,.036,BROWN,BRICK)
        if w > 1.4:
            for i in range(int((f.top-6.8)/3.1)):
                sash(f,w/2,6.78+i*3.1,.81,1.9,room_id(side,0,i))
        return
    f.pane(0,w,-.15,f.top-.09,.042,BROWN,BRICK)
    f.pane(0,w,-.2,5.68,.073,BISQUE,STONE)
    # Three big windows over the main entrance. The curved top lights are
    # independent of the rectilinear shop transoms on the floor below.
    n = 3 if side in (1,2,4,5) else max(2,round((w-1.)/4.65))
    stride = (w-1.3)/n
    for i in range(n):
        x=.65+(i+.5)*stride
        r=min(stride*.363,1.77)
        seed=room_id(side,i,0)
        a,b=x-r,x+r
        if corner:
            entry(f,a-.04,b+.04,2.05,5.16,seed)
        else:
            f.pane(a,b,.65,5.17,.14,GLAZE,SHOP,seed)
        f.box(a-.22,b+.22,5.12,5.33,.055,.38,CREAM)
        if dressed:
            f.box(a-.14,b+.14,5.74,8.61,.04,.17,BISQUE)
            f.arch(x,8.57,r,.18,.31,seed)
            f.pane(a,b,5.98,8.53,.189,GLAZE,WINDOW,seed)
            for c in (a-.08,b+.08):
                f.box(c-.09,c+.09,5.68,8.63,.055,.316,SILL)
                f.box(c-.16,c+.16,8.48,8.63,.04,.38,CREAM)
                f.box(c-.16,c+.16,5.72,6.02,.04,.4,CREAM)
            f.box(a,b,8.52,8.62,.11,.25,SILL)
            f.box(a-.18,b+.18,5.73,5.94,.05,.43,CREAM)
            if i and corner: lantern(f,x-stride/2,7.12,.54,1.36)
        else:
            sash(f,x,6.25,1.48,2.79,seed)
        if i and corner:
            f.box(a-.71,a-.46,1.9,5.17,.06,.26,CREAM)
            lantern(f,x-stride/2,4.1,.52)
    for y,h,d,col in [(5.37,5.53,.26,RECESS),(5.53,5.75,.37,SILL),
                      (10.57,10.74,.29,CREAM),(10.74,10.87,.21,BISQUE),
                      (13.38,13.57,.25,CREAM),(13.57,13.68,.16,RECESS)]:
        f.course(y,h,d,col)
    if side == 2:
        mid = .65+stride*1.5
        canopy(f,mid,7.6,5.05,"THE WESTIN")
        flag(f,mid-3.18,5.84,["b33f3c","ffedc8"]*6+["b33f3c"])
        flag(f,mid+2.46,5.84,["283a57"])
    if side == 4:
        rosette(f,w-1.05,9.04,.53,.32)
    # Narrow vertical bays and alternating room curtains. The four principal
    # groups are set in from each corner as in the Immich Court Square photos.
    if side in (1,2,4,5):
        windows = [.158,.379,.61,.835]
        if side == 4: windows = [.152,.393,.512,.798]
        if side == 5: windows = [.168,.386,.598,.82]
        centres = [w*t for t in windows]
    else:
        n = max(1,round(w/3.42))
        centres = [(i+.5)*w/n for i in range(n)]
    for i,x in enumerate(centres):
        seed=room_id(side,i,1)
        sash(f,x,11.04,1.19,1.96,seed,dressed)
        if dressed and i and x-centres[i-1] > 2.75:
            lo,hi=centres[i-1]+.94,x-.94
            f.pane(lo,hi,11.05,13.03,.09,"6e362c",FRET)
        if f.top < 19.:
            sash(f,x,14.38,1.2,2.1,room_id(side,i,2))
            continue
        levels=8 if f.top>43 else 7
        stride=(f.top-18.86)/levels
        for floor in range(levels):
            sash(f,x,14.05+floor*stride,1.17,2.04,room_id(side,i,floor+2),floor==0 and dressed)
        sash(f,x,f.top-4.61,1.23,2.02,room_id(side,i,11),dressed)
    if f.top < 19.:
        f.course(17.62,17.88,.29,SILL)
        f.course(17.88,18.27,.13,BISQUE)
        f.course(18.27,18.42,.32,SILL)
        return
    rise=f.top-39.83
    # Wide frieze with recessed brick panels between carved terra-cotta
    # piers, dentils, deep overhanging eaves and a stone roof parapet.
    f.course(rise+34.66,rise+34.87,.26,SILL)
    f.course(rise+34.87,rise+37.65,.075,BISQUE,STONE)
    for lo,hi in zip([-.47]+centres,centres+[w+.47]):
        if hi-lo>2.5:
            f.pane(lo+.90,hi-.90,rise+35.10,rise+37.37,.092,"65362d",FRET)
            f.box(lo+.86,hi-.86,rise+35.01,rise+35.12,.08,.19,CREAM)
    for y,h,d,col in [(rise+37.62,rise+37.81,.23,SILL),(rise+37.81,rise+38.10,.32,RECESS),
                      (rise+38.10,rise+38.42,.5,BISQUE),(rise+38.42,rise+38.59,.73,CREAM),
                      (rise+38.59,rise+38.71,.62,RECESS),(rise+38.71,rise+38.9,.82,SILL),
                      (rise+38.90,rise+39.68,.21,BISQUE),(rise+39.68,rise+39.83,.32,CREAM)]:
        f.course(y,h,d,col)
    n=max(1,int(w/1.05))
    for i in range(n):
        x=(i+.5)*w/n
        f.box(x-.134,x+.134,rise+37.8,rise+38.3,.26,.54,SILL)
    n=max(1,round(w/3.7))
    for i in range(n):
        a = i*w/n+.29
        b = (i+1)*w/n-.29
        f.pane(a,b,rise+39.025,rise+39.61,.228,"a47e62",FRET,1.)
        f.box(a-.36,a-.19,rise+38.88,rise+39.71,.21,.325,SILL)
    if corner:
        for x in [.58,w-.58]:
            rosette(f,x,rise+37.99,.19,.566)


def roof_sign(mesh, origin):
    # The roof core measured in the original City GLB faces the same
    # direction as the Main Street wall. Attach a steel cage to its crown.
    f=Face(mesh,(80.64,-398.32),(78.53,-392.85),origin)
    cx=f.width*.5
    for x in [cx-2.55,cx-1.25,cx,cx+1.25,cx+2.55]:
        f.billet((x,55.52,-1.52),(x,59.72,.25),.066,BLACK,5)
        f.box(x-.05,x+.05,55.34,59.95,.21,.31,BRONZE,reverse=True)
    for y in (55.74,56.07,57.52,58.01,59.72):
        f.box(cx-5.25,cx+5.25,y,y+.068,.24,.35,BLACK,reverse=True)
    # Back to back letters read from both sides of the skyline.
    rear=Face(mesh,(78.53,-392.85),(80.64,-398.32),origin)
    for name,y,w,h in [("POINSETT",58.,10.25,1.74),("HOTEL",56.,7.1,1.52)]:
        f.box(cx-w/2-.04,cx+w/2+.04,y-.09,y+h+.075,.17,.377,"362b29",reverse=True)
        f.text(name,cx,y,.41,w,h,"e55530",NEON,weight=855)
        rear.text(name,cx,y,-.14,w,h,"e55530",NEON,weight=855)
    # Bronze louvres and limestone cap on top of the actual elevator core.
    for a,b in [((80.64,-398.32),(78.53,-392.85)),((78.53,-392.85),(72.67,-395.09)),
                ((72.67,-395.09),(74.80,-400.53)),((74.80,-400.53),(80.64,-398.32))]:
        f=Face(mesh,a,b,origin)
        f.pane(0,f.width,46.26,55.76,.071,"713b2e",BRICK)
        f.course(55.32,55.66,.18,RECESS)
        f.course(55.66,55.95,.36,BISQUE)
        for i in range(3):
            x = f.width*(i+.5)/3.
            f.box(x-.45,x+.45,52.2,54.9,.052,.112,BRONZE)
            for k in range(8):
                y=52.25+.323*k
                f.pane(x-.4,x+.4,y,y+.05,.13,COPPER)


def chamber(f, side):
    """Former Chamber of Commerce: tall, dark brick piers and a three-arch attic."""
    w=f.width
    # The ARCH row sits over seven storeys above a two-height base.
    # Lift the attic section into the actual roof line of 135 S Main.
    first=len(f.mesh.pos)
    f.pane(0,w,-.35,30.39,.053,"7f4439",BRICK)
    f.pane(0,w,-.37,4.69,.078,"d1b494",STONE)
    for y,h,d,c in [(0,1.1,.15,RECESS),(4.61,4.86,.33,BISQUE),(4.86,5.02,.46,SILL),
                    (5.02,5.25,.23,BISQUE),(23.14,23.32,.32,BISQUE),(23.32,23.51,.52,CREAM),
                    (23.51,23.72,.32,BISQUE),(28.55,28.76,.30,SILL),(28.76,29.13,.42,BRONZE),
                    (29.13,29.31,.85,COPPER),(29.31,29.47,.97,BRONZE),(29.47,29.62,.88,GILT),
                    (29.62,30.18,.20,BROWN),(30.18,30.39,.35,BISQUE)]:
        f.course(y,h,d,c,inset=-min(.24,d*.58))
    for i in range(14):
        x=(i+.5)*w/14.
        f.box(x-.16,x+.16,28.71,29.17,.29,.7,BISQUE)
    for x in (.32,w-.32):
        for i in range(10):
            y=5.36+i*1.74
            f.pane(x-.29,x+.29,y,y+.85,.096,"b47356",BRICK)
        f.box(x-.26,x+.26,23.67,28.63,.065,.19,"a76145",BRICK)
    bays=3 if w<19. else 6
    for i in range(bays):
        x=.38+(w-.76)*(i+.5)/bays
        room=room_id(side,i,1)
        a,b=x-1.57,x+1.57
        if side in (0,2) and i==1:
            entry(f,a,b,.38,4.28,room)
            for c in (a-.5,b+.5):
                lantern(f,c,3.4,.54,1.32)
        else:
            f.box(a-.11,b+.11,.58,4.32,.057,.16,RECESS)
            f.pane(a,b,.67,4.21,.18,GLAZE,SHOP,room)
        # Paired verticals are narrower than the arcades at the top.
        for j in range(7):
            # In normalized coordinates below the taller attic.
            y=5.56+j*2.53
            sash(f,x,y,2.01,1.72,room_id(side,i,j+2),j==6)
            f.pane(x-1.08,x+1.08,y-.23,y-.12,.14,"ba7860")
        f.arch(x,26.57,1.35,.25,.29,room,stone=BISQUE)
        f.pane(x-1.35,x+1.35,24.13,26.59,.14,GLAZE,WINDOW,room)
        for c in (x-1.42,x+1.42):
            f.box(c-.13,c+.13,23.8,26.59,.05,.28,BISQUE)
            f.box(c-.20,c+.20,26.47,26.64,.07,.39,SILL)
        f.box(x-1.66,x+1.66,23.96,24.16,.07,.44,SILL)
        f.box(x-1.34,x+1.34,26.54,26.62,.14,.24,SILL)
        if i:
            rosette(f,x-(w-.76)*.5/bays,27.23,.39,.18)
    if side==0:
        f.text("135 SOUTH MAIN",w*.50,4.354,.201,6.23,.256,BRONZE,weight=600)
    for j in range(first,len(f.mesh.pos)):
        x,y,z=f.mesh.pos[j]
        f.mesh.pos[j]=(x, y+min(y/23.72,1.)*9.72, z)


def capital(f,x,z):
    """Carved volutes, acanthus leaves and the projecting abacus."""
    f.box(x-.48,x+.48,14.78,14.96,.2,z+.46,BISQUE,reverse=True)
    f.box(x-.53,x+.53,14.90,15.07,.12,z+.51,SILL,reverse=True)
    for side in (-1,1):
        a=x+side*.32
        f.ring(a,14.75,0,.185,z+.45,RECESS,12)
        f.ring(a,14.75,.115,.186,z+.47,CREAM,12)
        f.ring(a,14.75,0,.071,z+.48,SILL,10)
    for i in range(5):
        a=x-.28+.14*i
        c=x+(a-x)*.71
        f.poly(((c-.056,14.28,z+.28),(c+.056,14.28,z+.28),
                (a+.043,14.65,z+.44),(a-.043,14.65,z+.44)),CREAM)


def portico(f):
    w=f.width
    mid=w*.5
    # Wide limestone staircase. Keep the run within the existing stone apron.
    f.box(.05,w-.05,-.37,2.04,.07,1.12,BISQUE)
    for i in range(8):
        y=2.04-i*.151
        front=1.27+i*.283
        f.box(.06,w-.06,y-.17,y,.91,front,BISQUE)
        f.box(.036,w-.036,y-.04,y,front-.095,front+.033,SILL)
    for sign in (-1,1):
        c=mid+sign*(mid-.45)
        f.box(c-.41,c+.41,.2,2.57,.11,3.29,BISQUE,STONE)
        f.box(c-.48,c+.48,2.57,2.68,.18,3.34,SILL)
        f.box(c-.32,c+.32,.21,1.69,3.25,3.36,RECESS)
        lantern(f,c,3.22,2.71,1.54)
        c=mid+sign*1.54
        for i in (0,3,7):
            end=1.14+i*.29
            f.billet((c,1.91-i*.155,end),(c,2.94-i*.155,end),.042,BRONZE)
        f.billet((c,2.94,1.13),(c,1.85,3.26),.051,BRONZE)
    # Three bays, framed by four primary columns. A second column
    # closes each end, closely paired with the outside primary shafts.
    span=(w-3.07)/3
    for i in range(3):
        x=mid+(i-1)*span
        room=room_id(6,i,1)
        a,b=x-.84,x+.84
        if i==1:
            entry(f,a-.11,b+.11,2.03,5.04,room)
        else:
            f.box(a-.20,b+.20,2.09,5.15,.06,.227,RECESS)
            f.pane(a,b,2.17,5.03,.248,"534942",BOOKS,room)
            for c in (a-.078,b+.078):
                f.box(c-.087,c+.087,2.12,5.08,.08,.31,SILL)
            f.box(a-.19,b+.19,2.07,2.21,.04,.38,CREAM)
        for y,h in [(6.67,10.03),(11.52,13.97)]:
            f.pane(a-.13,b+.13,y-.13,h+.13,.161,BRONZE)
            f.pane(a,b,y,h,.182,"485362",WINDOW,room)
            for c in (a-.05,x,b+.05):
                f.box(c-.063,c+.063,y-.04,h+.05,.15,.267,"bb874d")
            f.box(a-.1,b+.1,h-.88,h-.76,.11,.28,"ca985a")
            f.box(a-.22,b+.22,y-.15,y+.015,.04,.295,BISQUE)
        for c in (a-.215,b+.215):
            f.box(c-.072,c+.072,6.52,14.26,.12,.31,SILL)
        f.box(a-.2,b+.2,10.14,11.37,.06,.22,"c19c7d",STONE)
        f.box(a-.16,b+.16,10.26,11.24,.18,.28,BISQUE)
        f.box(a-.21,b+.21,11.25,11.37,.18,.327,CREAM)
        rosette(f,x,10.75,.414,.31)
        f.box(a-.29,b+.29,14.12,14.29,.08,.32,SILL)
    f.course(5.48,5.69,.34,SILL)
    f.course(5.69,6.14,1.32,BISQUE,STONE)
    f.course(6.14,6.26,1.48,CREAM)
    f.text("M. JUDSON BOOKSELLERS",mid,5.182,.41,6.2,.237,BRONZE,weight=675)
    f.pane(.15,w-.15,6.27,15.02,.111,"b99b80",STONE)
    for x in [.48,1.535,mid-span/2,mid+span/2,w-1.535,w-.48]:
        z=.893
        f.box(x-.49,x+.49,6.18,6.61,.11,z+.46,BISQUE,STONE)
        f.box(x-.5,x+.5,6.59,6.71,.16,z+.51,SILL)
        f.billet((x,6.66,z),(x,6.9,z),(.468,.424),RECESS,12)
        f.billet((x,6.8,z),(x,6.98,z),(.45,.387),CREAM,14)
        # Facets are gently tapered. Fluting is drawn in the shader to
        # avoid 40 fins on each shaft aliasing as the player approaches.
        f.billet((x,6.97,z),(x,14.39,z),(.39,.334),SILL,16,FLUTE)
        f.billet((x,14.27,z),(x,14.89,z),(.338,.48),BISQUE,12)
        capital(f,x,z)
    f.course(15.04,15.23,1.47,CREAM)
    f.course(15.23,15.34,1.33,RECESS)
    f.course(15.34,16.11,1.21,"e3cfb2")
    f.text("GREENVILLE COUNTY COURTHOUSE",mid,15.573,1.23,8.81,.324,"735548",weight=455)
    for c in (.52,w-.52): rosette(f,c,15.71,.261,1.24)
    for i in range(23):
        x=(i+.5)*w/23.
        f.box(x-.117,x+.117,16.14,16.44,1.24,1.54,CREAM)
    for y,h,d,c in [(16.10,16.23,1.31,SILL),(16.23,16.5,1.28,RECESS),
                    (16.48,16.67,1.62,BISQUE),(16.67,16.79,1.75,CREAM)]:
        f.course(y,h,d,c,inset=-.19)
    f.box(-.09,w+.09,16.77,17.83,-.21,.98,"c4a785",STONE,reverse=True)
    f.box(-.21,w+.21,17.73,17.92,-.33,1.11,CREAM,reverse=True)


def courthouse(f, side):
    w=f.width
    front= -f.dz > .9 and w>10
    f.pane(0,w,-.28,16.57,.056,"cfac7f",BRICK)
    f.pane(0,w,-.25,5.65,.083,"d6bea0",STONE)
    if front:
        portico(f)
        return
    for y,h,d,c in [(1.74,1.9,.22,BISQUE),(5.55,5.78,.32,SILL),(14.85,15.12,.31,BISQUE),
                    (15.12,16.03,.177,SILL),(16.03,16.24,.39,RECESS),(16.24,16.61,.5,CREAM)]:
        f.course(y,h,d,c)
    if w<4.: return
    n=max(3,int(w/3.52))
    for i in range(n):
        x=(i+.5)*w/n
        for j,(y,h) in enumerate([(1.95,2.91),(6.59,3.31),(11.54,2.45)]):
            sash(f,x,y,1.68,h,room_id(side,i,j),j>0)
        if i in range(1,n-1):
            f.pane(x-1.02,x+1.02,10.41,11.32,.07,BISQUE)
            rosette(f,x,10.86,.34,.147)
    for i in range(2*n+1):
        x=(i+.5)*w/(2*n+1)
        f.box(x-.13,x+.13,15.98,16.29,.26,.53,SILL)


def courtroom_tower(f, side):
    """Cream rear tower within the 130 S Main footprint. The east face
    meets the lower reading rooms, leaving the upper four floors exposed."""
    w=f.width
    f.pane(0,w,-.32,30.35,.064,"cda578",BRICK)
    f.course(-.2,4.78,.095,"d2b895",STONE)
    for y,h,d,c in [(4.63,4.83,.29,SILL),(16.04,16.27,.32,BISQUE),
                    (16.27,16.47,.46,SILL),(24.22,24.58,.33,BISQUE),
                    (27.68,27.96,.32,CREAM),(27.96,28.36,.47,RECESS),
                    (28.36,28.71,.57,BISQUE),(28.71,28.85,.73,SILL),
                    (28.85,30.21,.17,"ccb597"),(30.21,30.36,.32,CREAM)]:
        f.course(y,h,d,c,inset=-d*.44)
    n=4 if side in [0,2] else 3
    for i in range(n):
        x=(i+.5)*w/n
        for j in range(7):
            y=1.74+j*3.84
            sash(f,x,y,1.87,2.08,room_id(side,i,j),j==6)
        if side in [1,3]:
            f.pane(x-1.48,x+1.48,25.76,27.52,.069,BISQUE)
    for i in range(14):
        x=(i+.5)*w/14.
        f.box(x-.128,x+.128,28.01,28.47,.32,.58,SILL)
    if side==1:
        # A stepped central crest just below the top of the tower plant.
        c=w*.5
        f.box(c-5.1,c+5.1,30.25,30.82,-.6,.4,BISQUE,reverse=True)
        f.box(c-3.2,c+3.2,30.77,31.27,-.6,.4,SILL,reverse=True)
        f.box(c-1.1,c+1.1,31.17,31.61,-.6,.4,BISQUE,reverse=True)
        rosette(f,c,30.97,.43,.44)


def band_window(f,a,b,y,h,seed,trim,cross=True):
    f.pane(a-.071,b+.071,y-.06,h+.06,.109,BLACK)
    f.pane(a,b,y,h,.126,"415468",OFFICE,seed)
    if cross:
        f.pane((a+b)*.5-.039,(a+b)*.5+.039,y,h,.138,trim)


def city_hall(f,side):
    """The banded office wing and taller, pale lift slab at 206 S Main."""
    w=f.width
    wing=side in (4,5,6)
    t=42.01 if wing else 45.11
    red="904d38"
    face="bc9066"
    f.pane(0,w,-.28,t,.056,red if wing else "bb9678",BRICK if wing else STONE)
    if side in (2,4):
        f.course(t-1.27,t,.22,COPPER)
        return
    if side==7:
        # The main street end has the same setback and roof height as
        # the eastern pier of the return above.
        wing=True
        f.box(w-10.3,w,-.26,41.9,.06,.092,red,BRICK)
    n=max(3,round((w-1.)/2.41))
    delta=(w-1.55)/n
    for i in range(n):
        x=.775+delta*(i+.5)
        a,b=x-delta*.473,x+delta*.473
        if side==6 and i in [2,3]:
            if i==2: entry(f,a,b+delta,2.18,5.59,.21)
        else:
            f.pane(a,b,1.51,5.62,.122,GLAZE,SHOP,room_id(side,i,0))
        for j in range(9):
            y=6.27+j*3.43
            band_window(f,a,b,y,y+(2.05 if j<8 else 2.71),room_id(side,i,j+1),BRONZE)
        if side not in (1,5):
            for k in range(3):
                c=a+delta*k/3
                f.box(c-.055,c+.055,38.43,t-.08,.064,.33,"c78a60",METAL)
        else:
            band_window(f,a,b,38.5,41.65,room_id(side,i,11),COPPER)
    for j in range(9):
        y=6.27+j*3.43
        f.box(.57,w-.57,y-.154,y,.064,.219,COPPER)
        f.pane(.59,w-.59,y+2.14,y+2.26,.172,BRONZE)
    for x in [.2,w-.2]:
        f.box(x-.19,x+.19,.17,t-.24,.05,.362,red if wing else face,BRICK if wing else STONE)
    f.course(5.66,5.92,.46,BISQUE)
    f.course(37.02,37.47,.34,BRONZE)
    f.course(t-.25,t,.43,BRONZE)
    if side==6:
        canopy(f,w*.5,8.2,5.35,"CITY HALL")
        # Brass civic seal above the top office floor.
        f.ring(w*.76,39.71,0,1.07,.41,"294335",24)
        f.ring(w*.76,39.71,.946,1.05,.46,GILT,24)
        f.text("G",w*.76,39.16,.49,1.06,1.06,GILT)


def plaza_tower(f,side):
    """Limestone piers, recessed office bays and the McBee entrance."""
    w=f.width
    f.pane(0,w,-.5,44.28,.068,"d2b99b",STONE)
    n=6 if w<40 else 10
    pitch=(w-1.42)/n
    for i in range(n):
        a=.71+pitch*i+.29
        b=a+pitch-.58
        seed=room_id(side,i,0)
        if side==0 and i in (2,3):
            entry(f,a,b,2.58,6.35,seed)
        else:
            f.pane(a,b,1.5,6.65,.15,GLAZE,SHOP,seed)
        for j in range(9):
            y=7.78+3.8*j
            band_window(f,a,b,y,y+2.34,room_id(side,i,j+1),BRONZE)
            for c in (a+.88,b-.88):
                f.pane(c-.044,c+.044,y,y+2.34,.163,BLACK)
            f.pane(a,b,y+2.34,y+2.66,.147,"a48872")
        if i:
            c=a-.29
            f.box(c-.184,c+.184,.79,42.28,.096,.394,SILL,STONE)
            f.box(c-.302,c+.302,6.93,7.26,.129,.51,CREAM)
            f.box(c-.302,c+.302,41.93,42.47,.129,.51,BISQUE)
        f.pane(a,b,42.59,43.26,.13,"927964",FRET,1.)
    for y,h,d,c in [(7.21,7.42,.35,RECESS),(7.42,7.56,.57,SILL),
                    (38.02,38.28,.319,RECESS),(41.74,42.03,.336,BISQUE),
                    (42.03,42.35,.49,SILL),(43.37,43.68,.54,SILL),(43.98,44.28,.315,BISQUE)]:
        f.course(y,h,d,c)
    for x in (.35,w-.35):
        f.box(x-.38,x+.38,.06,43.85,.08,.54,BISQUE,STONE)
    if side==0:
        canopy(f,w*.5,11.03,6.42,"POINSETT PLAZA")
        for x in (w*.5-6.14,w*.5+6.14):
            lantern(f,x,5.22,.68,1.8)


def striped_awning(f,a,b,height,colour):
    # Curved canvas and a scalloped valance, narrow cream tape on each seam.
    spans=max(3,int((b-a)/.399)) | 1
    profile=[(.186,.52),(.693,.45),(1.10,.27),(1.32,.03)]
    for i in range(spans):
        lo=a+i*(b-a)/spans
        hi=lo+(b-a)/spans
        tint=colour if i%2==0 else SILL
        for (u,y),(v,h) in zip(profile,profile[1:]):
            f.poly(((lo,height+h,v),(hi,height+h,v),(hi,height+y,u),(lo,height+y,u)),tint)
        f.pane(lo,hi,height-.114,height+.031,1.32,tint)
        f.ring((lo+hi)*.5,height-.112,0,(hi-lo)*.5,1.323,tint,5,math.pi,math.tau)
    for x in [a,b]:
        f.billet((x,height-.45,.15),(x,height+.09,1.30),.021,BLACK)


def main_block(f,side):
    """South Main shops and the recessed patio. Side zero is the party wall
    shared with the Westin, so retain only a backing surface there."""
    w=f.width
    if w<.68: return
    top=9.64 if side in (0,1,2,3,11,12,13) else 12.89
    if side==4:
        top=9.69
    if side in (0,1,2,3):
        return
    public=side in (7,8,9,10,11,12)
    cloth={7:"355342",8:"973b31",9:"283e4e",10:"8b3430",11:"39554a",12:"30353e"}
    brick={7:"88503f",8:"a7674b",9:"87523e",10:"b77b54",11:"723e2e",12:"984c39"}
    f.pane(0,w,-.16,top,.07,brick.get(side,BROWN),BRICK)
    count=max(2,round(w/4.95))
    step=(w-.48)/count
    for i in range(count):
        x=.24+step*(i+.5)
        a,b=x-step*.443,x+step*.443
        room=room_id(side,i,0)
        if public:
            f.box(a-.12,b+.12,.37,5.34,.084,.107,"45382f")
            if i==count//2:
                entry(f,a,b,2.29,5.12,room)
            else:
                f.pane(a,b,2.26,5.12,.236,GLAZE,SHOP,room)
                f.box(a,b,1.83,2.29,.12,.32,BRONZE)
                f.box(a-.03,b+.03,2.29,2.38,.13,.41,GILT)
            if i:
                lantern(f,x-step/2,4.21,.507,1.02)
            if side!=12 or i!=count//2:
                striped_awning(f,a-.13,b+.13,4.95,cloth[side])
        for j in range(2 if top>12 else 1):
            y=6.23+j*3.23
            for sign in [-1,1]:
                c=x+sign*step*.166
                sash(f,c,y,step*.238,2.04,room_id(side,2*i+sign,j+1),False)
            f.box(x-step*.36,x+step*.36,y+2.14,y+2.26,.088,.257,BISQUE)
        if public:
            f.pane(a,b,top-.619,top-.354,.128,RECESS,FRET,1.)
    for a,b,d,col in [(5.48,5.67,.31,BISQUE),(5.68,5.84,.44,SILL),(top-.97,top-.76,.32,RECESS),
                      (top-.76,top-.64,.23,BISQUE),(top-.29,top-.15,.32,BISQUE),(top-.15,top,.42,SILL)]:
        f.course(a,b,d,col)
    if side==12:
        mid=.24+step*(count//2+.5)
        canopy(f,mid,step*.957,5.02,"NOSE DIVE")


def shop_trim(f, left, right, floor, bay, seed, trim):
    x=(left+right)/2
    # A low panel, a deep shop window and a transom. The two doors have a
    # brass push bar, raised mouldings and a broad glazed light over them.
    f.box(left-.1,right+.1,.28,5.61,.074,.142,trim)
    if bay:
        entry(f,left+.14,right-.14,floor,5.19,seed)
    else:
        f.pane(left+.063,right-.063,floor+.46,5.16,.203,GLAZE,SHOP,seed)
        f.box(left,right,floor+.39,floor+.49,.125,.295,COPPER)
        f.box(left,right,4.45,4.535,.128,.277,trim)
        f.box(x-.044,x+.044,floor+.49,5.16,.16,.268,trim)
        for i in (-1,1):
            a=x+i*(right-left)*.239
            f.box(a-.055,a+.055,4.535,5.16,.18,.24,trim)
    for at in (left,right):
        f.box(at-.087,at+.087,.31,5.46,.139,.291,trim)
        f.box(at-.145,at+.145,5.23,5.48,.139,.356,COPPER)
    f.box(left-.16,right+.16,5.42,5.57,.097,.38,trim)


def east_court(f,side):
    """The short returns are at the loading entrance, the broad elevation
    faces the brick terrace beside the seated McBee bronze (B04)."""
    w=f.width
    top=(12.47,11.39,11.1,11.1,6.65,12.47)[side]
    if side==4:
        f.pane(0,w,-.16,top,.06,"995a43",BRICK)
        f.course(6.38,top,.29,BISQUE)
        return
    main=side==0
    court=side==5
    front=main or court
    red,green="a74232","254139"
    end=w if not court else w-4.5
    finish="ac644b" if court else "874431"
    f.pane(0,w,-.16,6.58,.07,finish,BRICK)
    f.pane(0,end,6.56,top-.11,.07,finish,BRICK)
    if court:
        f.box(end,w,6.48,6.647,.06,.247,BISQUE)
    count=4 if main else 7 if court else max(2,round(end/5.27))
    step=(end-.43)/count
    f.course(.13,1.48 if main else 1.01,.13,"987560",STONE)
    for i in range(count):
        x=.215+(i+.5)*step
        a,b=x-step*.425,x+step*.425
        north=main and i<2
        cloth=green if north else red
        # The shop doors on Main, and the patio entrance onto Court.
        if front:
            ground=1.53 if main else 1.395-i*.116
            door=i in (1,3) if main else i in (1,5)
            shop_trim(f,a,b,ground,door,room_id(side,i,1),green if north else "392b2a")
            if main or i in (0,1,3,4,5):
                striped_awning(f,a-.13,b+.13,4.735,cloth)
            if i: lantern(f,x-step*.5,4.07,.595,.934)
        elif i%3:
            sash(f,x,2.256,1.32,2.73,room_id(side,i,1))
        if front:
            for sign in (-1,1):
                col=x+sign*step*.189
                sash(f,col,6.92,1.13,2.59,room_id(side,2*i+sign,2))
                f.box(col-.691,col+.691,9.56,9.787,.059,.254,BISQUE)
                f.box(col-.719,col+.719,9.757,9.827,.235,.323,SILL)
            # Inset brick panel and small limestone corner blocks.
            f.box(a,b,10.21,10.928,.07,.143,"773b31",BRICK)
            for at in (a,b):
                f.box(at-.1,at+.1,10.468,10.67,.098,.178,BISQUE)
        else:
            sash(f,x,6.58,1.47,2.42,room_id(side,i,2))
    if front:
        for i in range(count+1):
            x=.215+i*step
            f.box(x-.189,x+.189,1.01,11.58,.068,.206,"8c4536",BRICK)
            f.box(x-.242,x+.242,5.35,5.59,.11,.296,SILL)
            f.box(x-.247,x+.247,11.09,11.42,.075,.317,BISQUE)
    for low,high,proj,col in ((5.59,5.77,.375,BISQUE),(6.326,6.447,.235,SILL),
                              (top-1.21,top-.98,.25,RECESS),(top-.98,top-.75,.32,BISQUE),
                              (top-.61,top-.46,.41,CREAM),(top-.46,top-.29,.475,BRONZE),
                              (top-.29,top-.101,.555,BISQUE),(top-.101,top,.577,SILL)):
        f.box(0,end,low,high,.079,proj,col)
    if front:
        f.pane(0,end,top-.75,top-.61,.271,BRONZE,FRET,1.)
        for i in range(round(end/.645)):
            x=(i+.5)*end/round(end/.645)
            f.box(x-.095,x+.095,top-.896,top-.505,.254,.423,CREAM)
    if main:
        for x,title,col in ((w*.25,"TRATTORIA GIORGIO",green),(w*.75,"CRUST & CRAFT","522f27")):
            f.box(x-w*.233,x+w*.233,5.586,6.367,.14,.52,col)
            for y in (5.64,6.268):
                f.box(x-w*.221,x+w*.221,y,y+.036,.52,.55,GILT)
            f.text(title,x,5.973,.537,w*.347,.348,CREAM)
    elif court:
        f.box(.363,step*2.,5.653,6.342,.164,.379,"533127")
        f.text("CRUST & CRAFT",step+.181,6.,.394,5.34,.372,CREAM)


def court_block(mesh_factory, building, ident, footprint):
    """Author a skin and an optional named roof mesh in the host coordinate frame."""
    mesh = mesh_factory()
    pos = building["position"]
    poly = orient(footprint.simplify(.35,preserve_topology=True),sign=1.)
    ring = list(poly.exterior.coords[:-1])
    # Resolve the corner from the survey rather than relying on GEOS to
    # return the same starting vertex for the clipped OSM polygon.
    anchors = {"east_court":(131.52,-373.16), "westin_poinsett":(52.3,-418.2), "m_judson":(80.4,-350.3),
               "courthouse_tower":(48.3,-378.8), "chamber_commerce":(116.17,-336.78),
               "main_st_block":(109.2,-396.2), "city_hall":(33.7,-317.5),
               "poinsett_plaza":(67.0,-478.5)}
    start = min(range(len(ring)), key=lambda i: math.dist(ring[i],anchors[ident]))
    ring = ring[start:]+ring[:start]
    if ident=="westin_poinsett":
        # Split the long north wall at the actual roof step on dt_p0088_m0416.
        # The occupied floor plate, rear wing and service annex have different
        # roof heights. Do not extend the annex to the height of the tower.
        if len(ring)!=13 or math.dist(ring[4],(87.06,-387.94))>.8:
            raise ValueError("Recheck Poinsett wall indices against City geometry")
        join = (77.93,-408.46)
        hotel_front(Face(mesh,ring[0],join,pos,18.42),13)
        ring[0]=join
        # Above the rear courtyard the Main wing's west wall is exposed.
        f=Face(mesh,ring[6],join,pos,45.86)
        f.pane(0,f.width,39.2,45.64,.083,BROWN,BRICK)
        f.course(44.15,44.69,.19,RECESS)
        f.course(44.69,45.41,.41,BISQUE)
        f.course(45.41,45.85,.58,SILL)
        for i in range(10):
            sash(f,(i+.5)*f.width/10,41.1,1.25,2.07,room_id(14,i,2))
        f=Face(mesh,ring[10],join,pos)
        f.pane(0,f.width,18.1,39.25,.084,BROWN,BRICK)
        for i in range(4):
            for j in range(6):
                sash(f,(i+.5)*f.width/4,19.23+j*3.33,1.22,1.95,room_id(15,i,j))
    for side,(a,b) in enumerate(zip(ring,ring[1:]+ring[:1])):
        if math.dist(a,b)<.24: continue
        face=Face(mesh,a,b,pos)
        if ident == "westin_poinsett":
            if side==12: face=Face(mesh,a,(52.3,-418.2),pos)
            face.top=45.86 if side<6 else (39.83 if side<=9 else 18.42)
            hotel_front(face,side)
        else:
            draw = {"east_court":east_court,"courthouse_tower":courtroom_tower, "chamber_commerce":chamber,
                    "m_judson":courthouse, "main_st_block":main_block,
                    "city_hall":city_hall, "poinsett_plaza":plaza_tower}
            draw[ident](face,side)
    parts = [mesh.glb_mesh(ident)]
    if ident == "westin_poinsett":
        crown = mesh_factory()
        roof_sign(crown, pos)
        sign = crown.glb_mesh("Poinsett_Hotel_rooftop_neon")
        anchor = np.array([79.9-pos[0],58.,-395.4-pos[2]],np.float32)
        sign["pos"] -= anchor
        sign["translation"] = anchor
        parts.append(sign)
    if ident == "m_judson":
        from square import garden
        parts.append(garden(mesh_factory,pos))
    return parts,round(poly.area,2)
