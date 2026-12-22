"""Falls Park core: broad Piedmont granite shelves and two asymmetrical Reedy cascades.

The 124 x 80 m local frame, outer two metre elevations, and named Godot nodes
match the v2 Falls Park contract. Blender coordinates: +Y is north, +Z is up.
Reference: Bennett V02/V04/V07/V09/V12 and W02/W05; all art authored here.
"""
from pathlib import Path
import math
import random
import sys
import json
import struct
import tempfile

import bpy

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "assets-src"))
sys.path.insert(0, str(Path(__file__).resolve().parent))
import pipeline as P
import v3_falls_bank as BANK
from geometry import Geometry

OUT = ROOT / "game/assets/v3/falls_core.glb"
SOURCE = ROOT / "assets-src/landmarks/v3_falls_core.blend"
RNG = random.Random(1005)

# --- Falls Park tiers (build 3): terrain CUTS for the flat SRT bench, the two Liberty Bridge landings and their stairs ---
# The design lives in game/data/falls_district.json "tiers" (tools/build_falls_district.py) in the core's local frame
# (Godot x, z; Blender y = -z). Cut-only: ground is never raised (slabs and walls in falls_district.gd cover fills),
# and it is lowered to the design line inside each corridor; walls + coping ledges built at runtime hide the 1 m grid alias.
_TIERS = json.loads((ROOT / "game/data/falls_district.json").read_text()).get("tiers", {})
_CARVES = []
for _c in _TIERS.get("carve", []):
    _pts = _c["pts"]
    _CARVES.append((_pts, float(_c["hw"]), float(_c["drop"]), min(p[0] for p in _pts) - _c["hw"], max(p[0] for p in _pts) + _c["hw"],
                    min(p[1] for p in _pts) - _c["hw"], max(p[1] for p in _pts) + _c["hw"]))


def carve(x, y, z):
    gz = -y
    for pts, hw, drop, x0, x1, z0, z1 in _CARVES:
        if x < x0 or x > x1 or gz < z0 or gz > z1:
            continue
        best = None
        for a, b in zip(pts, pts[1:]):
            dx, dz = b[0] - a[0], b[1] - a[1]
            l2 = dx * dx + dz * dz
            t = 0.0 if l2 < 1e-9 else max(0.0, min(1.0, ((x - a[0]) * dx + (gz - a[1]) * dz) / l2))
            d = math.hypot(x - (a[0] + dx * t), gz - (a[1] + dz * t))
            if best is None or d < best[0]:
                best = (d, a[2] + (b[2] - a[2]) * t)
        if best is not None and best[0] <= hw:
            z = min(z, best[1] - drop)
    return z


def smooth(a, b, x):
    t = max(0.0, min(1.0, (x - a) / (b - a)))
    return t * t * (3.0 - 2.0 * t)


def center(y):
    # OSM Reedy centerline in the corrected bridge frame (world origin 0,95).
    # Blender +Y exports to Godot -Z, flowing south across the rock shelves.
    points=[(-50,-13),(-46.4,-11.9),(-27.1,-11.3),(-11.6,-6.1),
            (5,-6.2),(24.8,-6.5),(34.4,-7.0),(44,-8.6),(50,-12.3)]
    for (y0,x0),(y1,x1) in zip(points,points[1:]):
        if y<=y1:
            return x0+(x1-x0)*(y-y0)/(y1-y0)
    return points[-1][1]


def half_width(y):
    # Upstream of the shelves the shaded Reedy is 12–18 m across (D07/W01).
    # It fans across exposed granite at the falls, then gathers below them.
    return (8.0 + 10.2 * smooth(-36, -25, y) - 10.5 * smooth(-8, 13, y)
            + .7 * math.sin(y*.16) + .35 * math.sin(y*.39))


# --- Three-cascade Reedy falls (Bennett refs V04/V09/X01/V03/V12) ---------------------------------
# Looking upstream from the Liberty Bridge / lower pool (Blender -Y = upstream, Godot local +Z):
#   RIGHT  = east bank  = Blender -X  : the MAJOR wide two-tier cascade (A then B)
#   LEFT   = west bank  = Blender +X  : the MINOR cascade (two short tiers)
#   FAR-LEFT                          : a THIN third cascade against the west bank
# Between them dark granite buttresses stepped in <=0.75 m ledges (a walkable/hoppable staircase).
# u is the lateral offset from the OSM Reedy centreline, x = center(y) + u.
LANES = {'maj': dict(u0=-16.5, u1=-3.0, steps=[(-24.0, 2.2, 1.6), (-8.0, 2.35, 1.8)]),
         'min': dict(u0=2.6, u1=10.0, steps=[(-15.0, 2.6, 1.4), (-9.0, 1.95, 1.2)]),
         'far': dict(u0=13.0, u1=16.2, steps=[(-19.0, 2.0, 1.0), (-8.0, 2.55, 1.6)])}
# pool reach below the cascades keeps the v3 profile exactly (swim.gd builds its pool rows from `water`)
POOL_PROFILE = [(-5,-10.10),(0,-10.15),(5,-10.40),(10,-10.55),(20,-10.80),(40,-10.94)]
WATER_PROFILE = POOL_PROFILE  # legacy name
POOL_DEEPEN = 1.15   # extra bed depth in the lower pool channel (swim.gd POOL_MIN_DEPTH = 0.5 m of water over the ground)


def upstream(y):
    return -4.90 - 0.020*(y+40.0)


def pool_z(y):
    if y <= POOL_PROFILE[0][0]:
        return POOL_PROFILE[0][1]
    for (y0,z0),(y1,z1) in zip(POOL_PROFILE,POOL_PROFILE[1:]):
        if y <= y1:
            return z0+(z1-z0)*((y-y0)/(y1-y0))
    return POOL_PROFILE[-1][1]


def ripple(x, y):
    return (0.12 * math.sin(x * .28 + y * .09) + 0.07 * math.sin(x * .71 - y * .22)
            + 0.05 * math.cos(x * .49 + y * .37))


def bend_at(u, y):
    # fractured lips: broad lateral waves shift each physical lip up/downstream
    b = (1.6*math.sin(u*.19+.4) + .8*math.sin(u*.43-1.2) + .35*math.sin(u*.77+.8))
    return b*smooth(-40,-34,y)*(1-smooth(-7,1,y))


def lane_level(name, u, y):
    yb = y + bend_at(u, y)
    z = upstream(yb)
    for y0, d, w in LANES[name]['steps']:
        z -= d*smooth(y0-w, y0+w, yb)
    return z*(1-smooth(-7,-3,y)) + pool_z(y)*smooth(-7,-3,y)


def lane_weights(u):
    wmaj = 1-smooth(-1.0, 1.0, u)
    wfar = smooth(10.5, 12.5, u)
    return wmaj, 1-wmaj-wfar, wfar


def water_z(x, y):
    u = x-center(y)
    wm, wn, wf = lane_weights(u)
    return (wm*lane_level('maj',u,y)+wn*lane_level('min',u,y)+wf*lane_level('far',u,y))


def stair(y):
    # granite ledges: 0.72 m risers, ~2.6 m treads (walkable/hoppable), 8 levels from the upper shelf to the pool
    s = (y+22.0)/2.6
    k = min(max(math.floor(s),0),7) + (smooth(.72,1.0,s-math.floor(s)) if 0 <= s < 7.0 else (1.0 if s>=7.0 else 0.0))
    return -4.55 - 0.72*min(max(k,0),7.0)


def buttress(u, y, x):
    m1 = smooth(-3.9,-2.7,u)*(1-smooth(2.2,3.4,u))
    m2 = smooth(9.3,10.4,u)*(1-smooth(12.6,13.7,u))
    wob = 0.05*math.sin(x*1.3+y*.9)+0.04*math.sin(x*2.9-y*1.7)
    lm, ln, lf = lane_level('maj',u,y), lane_level('min',u,y), lane_level('far',u,y)
    t1 = max(stair(y), max(lm,ln)+.32)+wob
    t2 = max(stair(y)-.25, max(ln,lf)+.30)+wob
    return m1, t1, m2, t2


BOWLS = [(-10,-20.4,5.0,2.4,.55),(-10,-4.5,5.5,2.6,.5),(6.2,-11.7,3.4,2.2,.5),(6.2,-6.0,3.4,2.2,.5),
         (14.6,-16.4,1.7,1.6,.3),(14.6,-5.0,1.7,2.3,.3)]


def ground_z(x,y):
    c = center(y)
    r = abs(x - c)
    u = x-c
    w = half_width(y)
    dem = BANK.sample(x, y)
    wz = water_z(x,y)
    # the authored cascade grade owns the channel (the 4 m DEM thalweg is a smooth ramp with no lips)
    bed = wz-.38 + 1.5*smooth(w-4.0, w-.3, r)
    for uc,yc,ru,ry,d in BOWLS:
        bed -= d*math.exp(-((u-uc)/ru)**2-((y-yc)/ry)**2)
    bed += ripple(x,y)*.18
    # swim.gd only swims where the ground is >= 0.5 m under the water surface: the lower pool reach below the cascades
    # (blender y -3..36) gets a real channel, 1.15 m more than the base bed (about 1.5 m deep), tapering into the banks
    bed -= POOL_DEEPEN*smooth(-3,1,y)*(1-smooth(30,36,y))*(1-smooth(w-4.5,w-1.5,r))
    m1,t1,m2,t2 = buttress(u,y,x)
    inside = 1-smooth(w-1.0, w+.5, r)
    if -36 < y < 0.5 and inside > 0:
        bed = max(bed, bed+(max(t1,bed)-bed)*m1*inside)
        bed = max(bed, bed+(max(t2,bed)-bed)*m2*inside)
    river = bed
    bank = smooth(w-.5, w+20, r)
    z = river*(1-bank) + dem*bank
    perimeter = 1-smooth(0, 5, min(62-abs(x),40-abs(y)))
    z += (dem-z)*perimeter
    return carve(x, y, z)


def terrain():
    g = Geometry()
    nx, ny = 124, 80
    verts=[]
    for j in range(ny+1):
        y=-40+j
        for i in range(nx+1):
            x=-62+i
            verts.append((x,y,ground_z(x,y)))
    faces=[];uv=[]
    for j in range(ny):
        for i in range(nx):
            a=j*(nx+1)+i
            f=(a,a+1,a+nx+2,a+nx+1)
            faces.append(f)
            x=-62+i+.5;y=-40+j+.5;r=abs(x-center(y));w=half_width(y)
            rock = r < w+9 and -36 < y < 0
            region=('black' if math.sin(x*.47+y*.19)>.15 else 'steel') if rock else 'dark_paint' if r<w+8 else 'paint'
            uv.append([g.uv_at(region,(verts[k][0]/5)%1,(verts[k][1]/5)%1) for k in f])
    offset=len(g.v)
    for p in verts:g.vert(p)
    for f,c in zip(faces,uv):g.face([offset+k for k in f],c)
    mat=P.material('falls_park',P.OUT/'landmarks')
    obj=g.object('falls_park_terrain',mat)
    obj.data.set_sharp_from_angle(angle=math.radians(50))
    P.mesh('terrain-colonly',verts,faces,uv)


def add_strip(g, name, y0,y1, center_fn, width_fn, elevation_fn, slices=120, across=24):
    start=len(g.v)
    for j in range(slices+1):
        y=y0+(y1-y0)*j/slices
        c=center_fn(y);w=width_fn(y)
        for i in range(across+1):
            x=c+w*(2*i/across-1)
            g.vert((x,y,elevation_fn(x,y)))
    for j in range(slices):
        for i in range(across):
            a=start+j*(across+1)+i
            g.face((a,a+1,a+across+2,a+across+1),
                   [g.uv_at('glass',u,v) for u,v in ((i/across,j/slices),((i+1)/across,j/slices),((i+1)/across,(j+1)/slices),(i/across,(j+1)/slices))])


def shoreline():
    """Per slice (y) the outermost x each side where the ground is really under the water surface, eroded over +-2 slices and 0.2 m.
    The water plane used to run to half_width-0.65, which is up to a metre INSIDE dry bank (the bed rises 1.5 m at the edge), and
    swim.gd builds its pool volume from these extents: riders stood waist-deep in grass on the bank (Bennett/rog nb-shots r3)."""
    n=320
    left=[];right=[]
    for j in range(n+1):
        y=-40+80*j/n
        c=center(y); w=half_width(y)+3.0
        wet=[]
        steps=int(2*w/0.25)
        for i in range(steps+1):
            x=c-w+i*0.25
            if ground_z(x,y) < water_z(x,y)-0.06:
                wet.append(x)
        if wet:
            left.append(min(wet)); right.append(max(wet))
        else:
            left.append(c-1.0); right.append(c+1.0)
    L=[];R=[]
    for j in range(n+1):
        lo=max(0,j-2); hi=min(n,j+2)
        L.append(max(left[lo:hi+1])+0.2)     # inward = larger x on the left edge
        R.append(min(right[lo:hi+1])-0.2)
    return L,R


def water():
    g=Geometry()
    L,R=shoreline()
    n=320; across=40
    start=len(g.v)
    for j in range(n+1):
        y=-40+80*j/n
        for i in range(across+1):
            x=L[j]+(R[j]-L[j])*i/across
            g.vert((x,y,water_z(x,y)))
    for j in range(n):
        for i in range(across):
            a=start+j*(across+1)+i
            g.face((a,a+1,a+across+2,a+across+1),
                   [g.uv_at('glass',u,v) for u,v in ((i/across,j/n),((i+1)/across,j/n),((i+1)/across,(j+1)/n),(i/across,(j+1)/n))])
    g.object('water',P.material('falls_park',P.OUT/'landmarks'))


SHEETS=[]   # (name, lane, y0, drop, w)


def cascade_sheets():
    """Six thin sheet ribbons (three cascades, two tiers each). UV.x = across 0..1; UV.y = along the
    flow 0..1 with the lip at 0.22 and the base at 0.72 (falls_sheet.gdshader draws foam there).
    No collision; runtime gives all six one ShaderMaterial (world_builder._falls_setup)."""
    g=Geometry()
    mat=P.material('falls_park',P.OUT/'landmarks')
    for lane,spec in LANES.items():
        for tier,(y0,d,w) in enumerate(spec['steps']):
            L=4.0*w; s0=-w-0.22*L
            nu=12; nv=14
            start=len(g.v)
            inset=.45
            for j in range(nv+1):
                s=s0+L*j/nv
                for i in range(nu+1):
                    # lane width follows the channel: stay inside the bank
                    u=spec['u0']+inset+(spec['u1']-spec['u0']-2*inset)*i/nu
                    # the sheet spans the lane at this y (bank clamp)
                    y=s+(y0-bend_at(u,y0))
                    x=center(y)+u
                    hw=half_width(y)-.9
                    if abs(u)>hw: u=math.copysign(hw,u); x=center(y)+u
                    g.vert((x,y,lane_level(lane,u,y)+.05))
            for j in range(nv):
                for i in range(nu):
                    a=start+j*(nu+1)+i
                    g.face((a,a+1,a+nu+2,a+nu+1),[(i/nu,j/nv),((i+1)/nu,j/nv),((i+1)/nu,(j+1)/nv),(i/nu,(j+1)/nv)])
            SHEETS.append((f'cascade_{lane}_{tier}',lane,y0,d,w))
    # one object per sheet so the runtime can flag each; but a single merged mesh keeps it one draw
    g.object('cascade_sheets',mat)


ROCKS=[]  # (name, x, y, rx, ry, h_visible, top_z or None, yaw)


def _rnd(i):
    return (math.sin(i*12.9898)*43758.5453)%1.0


def add_rock(vg, idx, x, y, rx, ry, top, yaw=0.0, region='steel', seed=0, slab=False):
    """Low convex boulder with a flat-ish top at falls-local z `top`; buried 0.35 m below the lowest footprint sample."""
    segs=10
    ca,sa=math.cos(yaw),math.sin(yaw)
    foot=[ground_z(x+ca*rx*math.cos(k*math.tau/8)-sa*ry*math.sin(k*math.tau/8),
                   y+sa*rx*math.cos(k*math.tau/8)+ca*ry*math.sin(k*math.tau/8)) for k in range(8)]
    base=min(foot)-.35
    h=top-base
    # Piedmont granite shears along joints. Give each stone two broad faces,
    # a bevel, and an offset, polygonal cap. Keep the cap level for hopping.
    profile=[(.89,0.),(1.,.54),(.93,.84),(.74,1.)]
    if slab:
        profile=[(.94,0.),(1.,.59),(.985,.91),(.91,1.)]
    phase=.44*_rnd(seed*13+84)
    angles=[k*math.tau/segs+phase+.23*(_rnd(seed*54+k)-.5) for k in range(segs)]
    dx,dy=(_rnd(seed*13+61)-.5)*.21,(_rnd(seed*63+55)-.5)*.27
    verts=[]
    for rf,hf in profile:
        for a in angles:
            # An obliquely cut ellipse stays convex at every height. The
            # identical loop goes into the visible ledge and the collision hull.
            lx=(math.cos(a)*rf+dx*hf+math.sin(a)*.14*rf)*rx
            ly=(math.sin(a)*rf+dy*hf)*ry
            verts.append((x+ca*lx-sa*ly, y+sa*lx+ca*ly, base+h*hf))
    cap=len(verts); verts.append((x,y,top))
    faces=[]
    for j in range(len(profile)-1):
        for k in range(segs):
            a=j*segs+k; b=j*segs+(k+1)%segs
            faces.append((a,b,b+segs,a+segs))
    j=len(profile)-1
    for k in range(segs):
        faces.append((j*segs+k,j*segs+(k+1)%segs,cap))
    off=len(vg.v)
    for p in verts: vg.vert(p)
    for f in faces:
        vg.face([off+i for i in f],[vg.uv_at(region,(verts[i][0]/3)%1,(verts[i][1]/3)%1) for i in f])
    P.mesh(f'rock_{idx:02d}-convcolonly',verts,faces)
    ROCKS.append(dict(id=idx,x=x,y=y,rx=rx,ry=ry,top=top,base=base))


def granite():
    """Boulders: pool stepping stones (crossing route), buttress access steps, and cascade-base boulders."""
    vg=Geometry(); idx=0
    def pu(u,y): return center(y)+u
    # Route A: stepping stones across the lower pool, east bank -> west bank (y ~ +2.5..+5)
    xs=[(-11.0,3.0),(-8.5,4.4),(-5.9,3.2),(-3.2,4.6),(-0.5,3.4),(2.2,4.4),(4.8,3.3),(7.4,4.5),(10.0,3.6)]
    # varied: some flat slabs (long axis across the route, low), some tall irregular blocks, random yaw, jittered spots
    kinds=['slab','round','tall','slab','round','slab','tall','round','slab']
    for n,(u,y) in enumerate(xs):
        k=kinds[n]
        u+=.5*(_rnd(n+21)-.5)*2; y+=.45*(_rnd(n+33)-.5)*2
        if k=='slab':
            rx=1.5+.5*_rnd(n); ry=.8+.25*_rnd(n+9); top=water_z(pu(u,y),y)+.26+.08*_rnd(n+3)
        elif k=='tall':
            rx=.75+.2*_rnd(n); ry=.7+.2*_rnd(n+9); top=water_z(pu(u,y),y)+.62+.2*_rnd(n+3)
        else:
            rx=1.05+.3*_rnd(n); ry=.95+.3*_rnd(n+9); top=water_z(pu(u,y),y)+.4+.12*_rnd(n+3)
        add_rock(vg,idx,pu(u,y),y,rx,ry,top,yaw=_rnd(n+50)*3.1,seed=n,slab=(k=='slab')); idx+=1
    # Route B: boulders that take the pool up to the first buttress ledge (both sides of the buttress)
    for (u,y,dz) in [(-5.0,-0.4,.30),(-3.6,-2.0,.55),(3.9,-1.0,.30),(3.4,-2.6,.55)]:
        add_rock(vg,idx,pu(u,y),y,1.2,1.1,water_z(pu(u,y),y)+dz+ .1,yaw=idx*.9,seed=idx); idx+=1
    # bases of the cascades: chunkier boulders in the plunge pools (not on the crossing line)
    for (u,y,rx,ry,dz) in [(-13.0,-19.0,1.7,1.4,.75),(-7.0,-17.5,1.5,1.3,.7),(-12.5,-3.0,1.6,1.5,.7),
                           (-7.6,-6.0,1.4,1.2,.8),(7.5,-7.5,1.4,1.3,.7),(8.2,-12.6,1.6,1.4,.75),
                           (14.2,-14.5,1.1,1.0,.55),(14.8,-3.2,1.3,1.1,.6),(-14.2,-1.0,1.6,1.4,.6)]:
        add_rock(vg,idx,pu(u,y),y,rx,ry,water_z(pu(u,y),y)+dz,yaw=idx*.6,seed=idx); idx+=1
    # V04 / V09. Broken, broad terraces in the middle of the falls,
    # narrower seams beside the third chute. Leave the three channels open.
    for mid, span, ys in [(0, 2.64, [-26.,-23.6,-21.4,-19.2,-16.8,-14.5,-11.9,-9.3,-6.7,-4.3]),
                           (11.5, 1.07, [-23.9,-20.8,-17.9,-15.,-12.5,-9.8,-7.2,-4.7])]:
        for n,y in enumerate(ys):
            halves=[(-.41,.64),(.50,.61)] if span>2. and n%3!=1 else [(0.,1.03)]
            for off,k in halves:
                u=mid+span*(off+(_rnd(idx)-.5)*.18)
                x=pu(u,y)
                z=ground_z(x,y)+.12+.21*_rnd(81+idx)
                add_rock(vg,idx,x,y,span*k,1.44+_rnd(12+idx)*.4,z,
                         yaw=(_rnd(n*11)-.5)*.61,seed=idx,slab=True)
                idx+=1
    # Eroded banks. Deliberately vary the density and use the real channel
    # edge to keep the playable paths and the pool crossing clear.
    for side in [-1.,1.]:
        for n in range(17):
            y=-31.+n*2.19+.51*_rnd(n)
            if y>1.: continue
            u=side*(half_width(y)-1.46+.92*_rnd(idx+77))
            x=pu(u,y)
            z=max(water_z(x,y)+.24,ground_z(x,y)+.31)+.22*_rnd(idx+1)
            add_rock(vg,idx,x,y,1.13+_rnd(idx)*1.3,1.05+_rnd(idx+53)*1.7,
                     z,yaw=(_rnd(idx+8)-.5)*1.36,seed=idx,slab=n%3!=1)
            idx+=1
    # Large, tilted-looking blocks at the foot of the right cascade.
    for u,y,rx,ry,h in [(-10.7,-5.,1.72,1.4,1.23),(-9.55,-3.38,1.23,1.34,1.02),
                         (-11.91,-2.7,1.47,1.13,.69),(-8.14,-2.22,1.14,1.,.55),
                         (-10.39,-.96,1.55,.92,.34),(6.,-4.71,1.19,1.19,.61)]:
        add_rock(vg,idx,pu(u,y),y,rx,ry,water_z(pu(u,y),y)+h,yaw=idx*1.17,seed=idx)
        idx+=1
    stone=vg.object('granite_ledges',P.material('falls_park',P.OUT/'landmarks'))
    stone.data.set_sharp_from_angle(angle=math.radians(22))



def mists():
    for name,lane,u,y in [('mist_maj_a','maj',-10,-20.5),('mist_maj_b','maj',-10,-4.8),
                          ('mist_min_a','min',6.3,-11.8),('mist_min_b','min',6.3,-6.3),
                          ('mist_far_a','far',14.6,-16.5),('mist_far_b','far',14.6,-5.2)]:
        e=bpy.data.objects.new(name,None); bpy.context.collection.objects.link(e)
        e.location=(center(y)+u,y,lane_level(lane,u,y)+.25)


def main():
    P.reset()
    terrain();water();cascade_sheets();granite();mists()
    OUT.parent.mkdir(parents=True,exist_ok=True)
    SOURCE.parent.mkdir(parents=True,exist_ok=True)
    bpy.ops.wm.save_as_mainfile(filepath=str(SOURCE))
    # GLB geometry refers to the existing authored v2 material atlas. Keeping
    # its external URI avoids another 36 MB of copied or reimported textures.
    with tempfile.TemporaryDirectory(prefix='v3-falls-') as tmp:
        path=Path(tmp)/'core.gltf'
        bpy.ops.export_scene.gltf(filepath=str(path),export_format='GLTF_SEPARATE',export_yup=True,
            export_apply=True,export_extras=True,export_cameras=False,export_lights=False)
        doc=json.loads(path.read_text())
        raw=(Path(tmp)/doc['buffers'][0]['uri']).read_bytes()
        doc['buffers'][0].pop('uri')
        atlas_kinds={'albedo','normal','orm','emissive'}
        seen=set()
        for im in doc['images']:
            low=im.get('uri','').lower()
            suffix=next((s for s in atlas_kinds if low.endswith('_'+s+'.png')),None)
            if suffix is None:
                raise ValueError(f'Unknown Falls atlas image: {low}')
            seen.add(suffix)
            im.clear()
            im['uri']='../v2/landmarks/falls_park_'+suffix+'.png'
        assert seen==atlas_kinds, f'Falls material atlas incomplete: {seen}'
        for m in doc['materials']:
            assert m.get('emissiveFactor',[0,0,0])==[1,1,1]
            tex=m.get('emissiveTexture',{}).get('index')
            assert tex is None or doc['images'][doc['textures'][tex]['source']]['uri'].endswith('_emissive.png'), m
        encoded=json.dumps(doc,separators=(',',':')).encode()
        encoded+=b' '*((-len(encoded))%4)
        raw+=b'\0'*((-len(raw))%4)
        total=12+8+len(encoded)+8+len(raw)
        OUT.write_bytes(struct.pack('<4sII',b'glTF',2,total)+struct.pack('<I4s',len(encoded),b'JSON')+encoded+struct.pack('<I4s',len(raw),b'BIN\0')+raw)
    print('V3_FALLS_CORE',OUT,OUT.stat().st_size)

if __name__=='__main__':main()
