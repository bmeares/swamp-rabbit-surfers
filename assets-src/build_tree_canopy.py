#!/usr/bin/env python3
"""b40 CANOPY: stylised opaque trees (soft clustered blob crowns, A Short Hike style) that replace the ps2 leaf-clump trees.

Why: the ps2 crowns are alpha-tested (discard) leaf clumps. On the Mobile renderer (High / Low / Basic / Deck / phones) a
discard shader turns off the tile GPUs' hidden-surface removal, and the foliage was ~half of the M1's 1080p frame
(docs/CHECKPOINT-b39-perf.md, "foliage fill"). These crowns are closed, opaque, back-face-culled meshes with no texture at
all: world/canopy.gdshader colours them from per-species / per-season uniforms (world/canopy.gd).

Output (game/assets/v2/foliage/canopy/), same ids and envelopes (height, crown radius) as the ps2 set, so world_builder's
scatter, scales and tiers are untouched:
  <species>_<age>.glb        near tier: clusters of subdivided blobs (a main puff + smaller satellite puffs) on a trunk / limbs
  <species>_<age>_lod1.glb   middle distance: the near tree's outline (each large puff, the one at the branch's end, two at
                             the edge, in the same places) in puffs of 36 and 16 faces
  <species>_<age>_impostor.png / _normal.png / .json
                             8 azimuths x 2 elevations of 256 x 512 (the ps2 / v2 layout and the ps2 frame sizes exactly, so
                             the card scaling already baked into launch caches still fits), rendered here by a small numpy
                             rasteriser (no Blender). Albedo is a GREY shade (AO x top light x variation) / 2.2: the
                             impostor shader's season tint (tint * lum * 2.2 at tint_mix 1) turns it into the species colour,
                             so canopy.gd colours near trees and far cards from one palette.
  canopy_meta.json           per id: height, crown radius, triangle counts
Vertex data: COLOR_0 = (wind weight, ambient occlusion, leaf flag, per-blob variation); TEXCOORD_0 / TEXCOORD_1.x = the blob's
pivot (tree-local, Y up). TEXCOORD_1.y groups a branch so winter thinning leaves no detached sprays.
Run:  python3 assets-src/build_tree_canopy.py [--write] [ids...]   (without --write it builds and reports only)
Owner: b40 CANOPY.
"""
import json, math, struct, sys
from pathlib import Path

import numpy as np
from PIL import Image

ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / 'game' / 'assets' / 'v2' / 'foliage' / 'canopy'
PS2 = ROOT / 'game' / 'assets' / 'v2' / 'foliage' / 'ps2'
AGES = ['young', 'medium', 'mature']
# height m, crown radius m per age: identical to assets-src/build_tree_ps2.py (measured from the v2 glbs)
DIMS = {
    'willow_oak': ([7.6, 13.6, 20.0], [2.4, 4.6, 6.5]),
    'red_maple': ([6.1, 10.9, 16.0], [3.5, 6.2, 8.8]),
    'loblolly_pine': ([10.6, 19.0, 28.0], [2.6, 4.2, 6.2]),
    'dogwood': ([3.0, 5.2, 7.5], [2.2, 3.6, 5.1]),
    'southern_magnolia': ([4.9, 8.8, 13.0], [2.8, 4.6, 7.0]),
    'crepe_myrtle': ([2.4, 4.2, 6.2], [2.2, 3.8, 6.0]),
    'river_birch': ([10.0, 10.0, 14.0], [3.0, 3.0, 3.1]),
}


# --- icospheres ------------------------------------------------------------------------------------------------------
def _ico():
    p = (1 + 5 ** 0.5) / 2
    v = np.array([(-1, p, 0), (1, p, 0), (-1, -p, 0), (1, -p, 0), (0, -1, p), (0, 1, p), (0, -1, -p), (0, 1, -p),
                  (p, 0, -1), (p, 0, 1), (-p, 0, -1), (-p, 0, 1)], float)
    f = [(0, 11, 5), (0, 5, 1), (0, 1, 7), (0, 7, 10), (0, 10, 11), (1, 5, 9), (5, 11, 4), (11, 10, 2), (10, 7, 6), (7, 1, 8),
         (3, 9, 4), (3, 4, 2), (3, 2, 6), (3, 6, 8), (3, 8, 9), (4, 9, 5), (2, 4, 11), (6, 2, 10), (8, 6, 7), (9, 8, 1)]
    return v / np.linalg.norm(v, axis=1, keepdims=True), f


def _subdiv(v, f):
    v = [tuple(x) for x in v]
    cache, out = {}, []

    def mid(a, b):
        k = (min(a, b), max(a, b))
        if k not in cache:
            m = (np.array(v[a]) + np.array(v[b])) / 2
            v.append(tuple(m / np.linalg.norm(m)))
            cache[k] = len(v) - 1
        return cache[k]
    for a, b, c in f:
        ab, bc, ca = mid(a, b), mid(b, c), mid(c, a)
        out += [(a, ab, ca), (b, bc, ab), (c, ca, bc), (ab, bc, ca)]
    return np.array(v), out


ICO0 = _ico()
ICO1 = _subdiv(*ICO0)


def puff_rings(steps, levels):
    """Staggered latitude rings with closed ends for partly occluded lobes."""
    v, f = [[0.,0.,-1.]], []
    for i in range(levels):
        z = math.sin(math.pi * ((i+1.)/(levels+1.)-.5))
        r = math.sqrt(1.-z*z)
        for j in range(steps):
            a = math.tau*(j+.5*i)/steps
            v.append([r*math.cos(a),r*math.sin(a),z])
    top = len(v)
    v.append([0.,0.,1.])
    for j in range(steps):
        k = (j+1)%steps
        f.append((0,1+k,1+j))
        for i in range(levels-1):
            a = 1 + i*steps
            f.extend([(a+j,a+k,a+j+steps),(a+k,a+k+steps,a+j+steps)])
        f.append((top-steps+j,top-steps+k,top))
    return np.asarray(v), f


INNER_LOBE = puff_rings(7,3)
MID_LOBE = puff_rings(6,3)
FAR_LOBE = puff_rings(4,2)
INNER_CORE = puff_rings(4,1)


class Mesh:
    """Z-up build space (x, y horizontal, z up); exported Y-up."""
    def __init__(self):
        self.p, self.n, self.c, self.bc, self.i = [], [], [], [], []
        self.sprays = {}  # leaf vertex -> supporting fork index, zero on ungrouped trees
        self.blobs = []   # (centre, rx, rz) of every leaf blob, for the AO pass

    def v(self, p, n, col, bc):
        self.p.append(np.asarray(p, float)); self.n.append(np.asarray(n, float)); self.c.append(list(col)); self.bc.append(np.asarray(bc, float))
        return len(self.p) - 1

    def tri(self, a, b, c):
        self.i += [a, b, c]


def prism(m, a, b, ra, rb, sides, w0=0.0, w1=0.0, var=0.5):
    a, b = np.array(a, float), np.array(b, float)
    d = b - a
    L = np.linalg.norm(d)
    d /= L
    t = np.cross(d, [0, 0, 1.0] if abs(d[2]) < 0.9 else [1.0, 0, 0])
    t /= np.linalg.norm(t)
    s = np.cross(d, t)
    ra_, rb_ = [], []
    for k in range(sides):
        ang = k * math.tau / sides
        dv = t * math.cos(ang) + s * math.sin(ang)
        pa, pb = a + dv * ra, b + dv * rb
        ra_.append(m.v(pa, dv, [w0, 0.8, 0.0, var], pa))
        rb_.append(m.v(pb, dv, [w1, 0.8, 0.0, var], pb))
    for k in range(sides):
        k1 = (k + 1) % sides
        m.tri(ra_[k], ra_[k1], rb_[k1]); m.tri(ra_[k], rb_[k1], rb_[k])
    # top cap (limb ends poke out of crowns now and then)
    cc = m.v(b + d * rb * 0.3, d, [w1, 0.8, 0.0, var], b)
    for k in range(sides):
        m.tri(rb_[k], rb_[(k + 1) % sides], cc)


def blob(m, rng, c, rx, rz, crown, var, lod_hi, yaw=0.0, jitter=0.05, local=0.2, shape=None, like=None):
    """One closed puff: an icosphere or ring mesh squashed to rx / rz. Normals blend the
    crown's ellipsoid normal (the whole crown shades as one soft volume) with the puff's own (each puff still reads).
    like: the near tree's puff that this coarser one stands for. It draws as many random numbers, so that every puff
    after it sits where the near tree has it."""
    v, f = shape or (ICO1 if lod_hi else ICO0)
    if like:
        rng = iter(rng.uniform(-jitter, jitter, len(like[0])))
    c = np.asarray(c, float)
    cc, crx, crz = crown
    cy, sy = math.cos(yaw), math.sin(yaw)
    R = np.array([[cy, -sy, 0], [sy, cy, 0], [0, 0, 1]])
    ids = []
    for d in v:
        dd = d * (1.0 + (next(rng) if like else rng.uniform(-jitter, jitter)))
        p = c + R @ (dd * np.array([rx, rx, rz]))
        q = (p - cc) / np.array([crx * crx, crx * crx, crz * crz])  # ellipsoid gradient
        q /= (np.linalg.norm(q) + 1e-9)
        ln = R @ (d / np.array([rx, rx, rz]))
        ln /= np.linalg.norm(ln)
        n = q * (1.0 - local) + ln * local
        ids.append(m.v(p, n / np.linalg.norm(n), [0.0, 1.0, 1.0, var], c))
    for a, b, cc_ in f:
        m.tri(ids[a], ids[b], ids[cc_])
    m.blobs.append((c, rx, rz))


def cluster(m, rng, q, r, crown, lod, sats=3, flat=1.0, sat_k=0.64):
    """A puff cluster: a main puff and `sats` smaller ones on its outward side (LOD1: the same in few faces; without `sats`
    the main puff only, a bit bigger)."""
    var = rng.uniform(0, 1)
    q = np.asarray(q, float)
    if lod and not sats:
        blob(m, rng, q, r * 1.14, r * 1.0 * flat, crown, var, False, yaw=rng.uniform(0, 6.28), shape=MID_LOBE)
        return
    few = {'shape': MID_LOBE, 'like': ICO1} if lod else {}
    blob(m, rng, q, r * 1.04, r * 0.9 * flat, crown, var, True, yaw=rng.uniform(0, 6.28), **few)
    out = q - crown[0]
    out[2] *= 0.6
    out = out / (np.linalg.norm(out) + 1e-9)
    for s in range(min(sats, 2)):  # two satellites, smooth (80 triangles): budget for soft near crowns
        d = out + rng.normal(0, 0.55, 3)
        d[2] = abs(d[2]) * 0.8 + 0.15
        d /= np.linalg.norm(d)
        rr = r * sat_k * rng.uniform(0.8, 1.1)
        few = {'shape': FAR_LOBE, 'like': ICO1} if lod else {}
        blob(m, rng, q + d * r * 0.72, rr, rr * 0.88 * flat, crown, (var + rng.uniform(-0.18, 0.18)) % 1.0, True, **few)


def fib(n, z_lo=-1.0, z_hi=1.0):
    """n near-even unit directions with z in [z_lo, z_hi]."""
    out = []
    for k in range(n):
        z = z_hi - (z_hi - z_lo) * (k + 0.5) / n
        rr = math.sqrt(max(0.0, 1 - z * z))
        a = k * 2.399963
        out.append(np.array([math.cos(a) * rr, math.sin(a) * rr, z]))
    return out


def branch_tip(m, start, tip, width, weight):
    """Closed by the trunk at the thick end. Three tapered faces suffice
    for the distant limb and for the last twig at the crown edge."""
    axis = np.asarray(tip)-np.asarray(start)
    axis = axis / np.linalg.norm(axis)
    u = np.cross(axis,[1.,0.,0.] if abs(axis[0]) < .93 else [0.,1.,0.])
    u /= np.linalg.norm(u)
    v = np.cross(axis,u)
    ring = []
    for j in range(3):
        a = math.tau*j/3
        n = u*math.cos(a)+v*math.sin(a)
        at = start + n*width
        ring.append(m.v(at,n,[weight,.8,0.,.4],at))
    end = m.v(tip,axis,[.5,.8,0.,.4],tip)
    for j in range(3):
        m.tri(ring[j],ring[(j+1)%3],end)


def bough(m, path, widths, wind, sides, shade):
    """Build one tapered branch with continuous bark across each joint."""
    along = None
    last = []
    for i, pos in enumerate(path):
        axis = path[min(i+1,len(path)-1)] - path[max(0,i-1)]
        axis /= np.linalg.norm(axis)
        if along is None:
            along = np.cross(axis,[1.,0.,0.] if abs(axis[0]) < .93 else [0.,1.,0.])
        else:
            along -= axis * np.dot(along,axis)
        along /= np.linalg.norm(along)
        across = np.cross(axis,along)
        ring = []
        for j in range(sides):
            a = math.tau*j/sides
            normal = along*math.cos(a)+across*math.sin(a)
            vertex = pos + widths[i]*normal
            ring.append(m.v(vertex,normal,[wind[i],.8,0.,shade],vertex))
        if last:
            for j in range(sides):
                k = (j+1)%sides
                m.tri(last[j],last[k],ring[k])
                m.tri(last[j],ring[k],ring[j])
        last = ring


def leaf_sprays(m, rng, center, rx, rz, yaw, tint, count):
    """Cupped leaf groups along the lit outer half of a crown. The folds
    catch the sun at grazing angles without an alpha pass or extra batch."""
    for j in range(count):
        az = yaw + math.pi * (j * .6180339887 % 1. - .49)
        el = math.asin(rng.uniform(-.79,.89))
        outward = np.array([math.cos(az)*math.cos(el), math.sin(az)*math.cos(el),math.sin(el)])
        tangent = np.array([-math.sin(az),math.cos(az),0])
        up = np.cross(outward, tangent)
        loc = center + .91 * outward * np.array([rx, rx, rz])
        k = min(.48,rx*.342)*rng.uniform(.77,1.11)
        along = (.63*outward + tangent*.74 + up*.25)*k
        across = (up*.65 - tangent*.30 + outward*.29)*k
        shade = np.clip(tint + rng.uniform(-.16,.25), .03,.97)
        coords = [(-.73,0,-.29),(-.49,-.67,.01),(.24,-.86,.07),(.94,-.44,.14),
                  (1.06,.16,.074),(.64,.73,.09),(-.18,.88,.04),(.14,.0,.319)]
        ids = []
        for x,y,h in coords:
            p = loc + along*x + across*y + outward*k*h
            n = outward + .39*x*tangent + .31*y*up + np.array([0.,0.,.16])
            ids.append(m.v(p,n/np.linalg.norm(n),[0.,1.,1.,shade],center))
        for a in range(7):
            m.tri(ids[a],ids[(a+1)%7],ids[7])


def outer_fork(m, rng, root, rise, outward, side, width, wind, reduced=False):
    """Fans of fine lateral growth
    follow the rising branch at each tip, with unequal forks at the nodes.
    Three narrow faces keep each final twig visible from any side."""
    up = np.array([0.,0.,1.])
    length = np.linalg.norm(outward)
    axis = outward + side*rng.uniform(-.13,.14) + up*rise
    base = root + axis*.54
    tip = root + axis + up*(.24*rise) + side*rng.uniform(-.28,.28)
    if reduced:
        branch_tip(m,root,tip,width*1.14,wind)
        return
    bough(m,[root,base,tip-axis*.15],[width,width*.62,width*.19],[wind,.46,.49],3,.56)
    branch_tip(m,tip-axis*.15,tip+up*length*.16,width*.21,.49)
    turn = rng.choice([-1.,1.])
    for j, p in enumerate([root*.35+base*.65,base*.57+(tip-axis*.15)*.43]):
        shift = turn*(-1 if j else 1)
        end = p + axis*rng.uniform(.25,.45) + side*(shift*rng.uniform(.23,.56)) + up*length*rng.uniform(.16,.49)
        branch_tip(m,p,end,width*(.57-j*.14),.46)
        branch_tip(m,.46*p+.54*end,end+outward*.26-up*.13*length,width*.25,.48)
    branch_tip(m,base,base+up*(length*.46+rise*.45)-side*turn*.13,width*.45,.46)


def forked_tree(species, age_i, lod, H, R, trunk_r):
    """Broadleaf street silhouette from M01/M03: flared base, rising forks
    and layered, overhanging sprays. Lead branches terminate inside their
    crowns. Keep the branch layout identical on the two opaque tiers."""
    m = Mesh()
    seed = 8129 + list(DIMS).index(species)*71 + 3*age_i
    branch = np.random.default_rng(seed)
    leaf = np.random.default_rng(seed+324)
    sprays = np.random.default_rng(seed+789)
    tips = np.random.default_rng(seed+117)
    magnolia = species == "southern_magnolia"
    oak = species == 'willow_oak'
    dogwood = species == 'dogwood'
    birch = species == 'river_birch'
    crown_start = .37 if oak else (.21 if magnolia else .27 if dogwood else .31)
    top = np.array([0,0,H*(.99+crown_start)*.5])
    crown = (top, R*.95, H*(1.-crown_start)*.5)
    n = (6,9,12)[age_i] - (2 if birch else 1 if dogwood else 0)
    n = max(n,5) + int(magnolia)
    r = trunk_r*(.657 if magnolia else .78)
    z0 = min((2.7,3.83,4.27)[age_i],H*(.194 if oak else .167))
    lean = np.array([branch.uniform(-.112,.112),branch.uniform(-.082,.082),0.])*R
    lean[2] = z0
    # An uninterrupted shaft at cycling height. Its foot stays on the
    # surveyed trunk centre even when the crown leans over the pavement.
    origin = np.array([0.,0.,0.])
    foot = lean*.14
    foot[2] = 2.65*r
    middle = (foot+lean)*.49
    middle[1] -= .26*r
    leader = np.array([-.48*lean[0],.02*R,H*.493])
    shoulder = np.array([.085*R,.105*R,H*.687])
    peak = np.array([.02*R,.05*R,H*.87])
    if not lod:
        bough(m,[origin,foot,middle,lean,leader,shoulder,peak],
              [1.62*r,1.07*r,.973*r,.878*r,.435*r,.213*r,.095*r],
              [0.,0.,.012,.033,.13,.317,.47],8,.44)
        for j in range(5):
            t = j*math.tau/5
            wedge = np.array([2.09*math.cos(t),2.09*math.sin(t),.13])*r
            prism(m,wedge,foot*.63,.13*r,.68*r,4,0.,0.,.19+.15*j)
    else:
        bough(m,[origin,lean,leader,shoulder,peak],
              [1.19*r,.878*r,.44*r,.225*r,.109*r],[0.,.033,.13,.317,.47],3,.44)
    birth = branch.uniform(0.,math.tau)
    if not magnolia:
        # Split the top leader out to the two shoulders instead of leaving
        # a flat stub above the last pair of lateral branches.
        for side in [-1.,1.]:
            outer_fork(m,tips,peak,H*.085,
                       np.array([.172*R*side,.037*R,0.]),np.array([0.,R*.29,0.]),.11*r,.47,lod)
    for k in range(n):
        t = (k+.35)/n
        phi = birth+2.399963*k+branch.uniform(-.21,.21)
        length = (.596 if oak else .574)*R*math.sqrt(1.-t**2*.92)
        if magnolia: length *= 1.13-.55*t
        direction = np.array([math.cos(phi),math.sin(phi),0.])
        lateral = np.array([-math.sin(phi),math.cos(phi),0.])
        width = R*branch.uniform(.327,.412) * (.926 if age_i==2 else .994)
        if magnolia: width *= 1.19-.39*t
        z = H*(crown_start + (.825-crown_start)*t) + (.31 if oak else .21)*width
        target = direction*length*branch.uniform(.91,1.08)
        target[2] = z
        # Stagger branch collars along the shaft and vary the pitch. The
        # upper arms have their own shoulder instead of radiating from a hub.
        tier = t*1.62
        trunk = [lean,leader,shoulder]
        start = trunk[int(tier)] + (trunk[int(tier)+1]-trunk[int(tier)])*(tier%1.)
        stem_wind = .033 + .096*min(tier,1.) + .187*max(tier-1.,0.)
        # The curve rises out of the fork, flattens toward the drip line
        # and lifts again. Keep some negative space between lower boughs.
        bend = start+(target-start)*(.416+.061*(k%2))+lateral*branch.uniform(-.454,.454)*width
        bend[2] += width*(.169 if k%2==0 else -.186)
        fork = bend*.58+target*.42
        end = target*.92+lateral*width*.69
        end[2] = target[2]-.22*width
        rad = (.542-.332*t)*r
        if not lod:
            elbow = start*.53+bend*.47+lateral*(.096 if k%2 else -.117)*width
            elbow[2] += width*(.094 if k%3 else -.048)
            elbow += direction*width*(.094 if k%3 else -.087)
            bough(m,[start,elbow,bend,target],[rad*1.19,rad*.903,rad*.709,rad*.226],
                  [stem_wind,stem_wind+.04,stem_wind+.12,.44],5,.27+.03*k)
            bough(m,[fork,fork*.5+end*.5+direction*width*.091,end],
                  [rad*.529,rad*.332,rad*.131],[.25,.31,.41],4,.29)
            if magnolia:
                twig = target+.533*width*direction+.227*width*lateral
                twig[2] += .231*width
                branch_tip(m,target,twig,.284*rad,.44)
            else:
                outer_fork(m,tips,target,width*(.36+.24*t),direction*width*.71,lateral*width,.318*rad,.44)
                outer_fork(m,tips,end,width*.34,(direction*.19+lateral*.44)*width,direction*width,.202*rad,.41)
                outer_fork(m,tips,bend,width*.86,(direction*.56-lateral*.44)*width,lateral*width,.456*rad,stem_wind+.12)
                branch_tip(m,fork,fork+np.array([0.,0.,.57])*width+.31*width*lateral,.198*rad,.25)
                offshoot = elbow + (.341*direction - .37*lateral)*width
                offshoot[2] += width*.86
                branch_tip(m,elbow,offshoot,.359*rad,stem_wind+.04)
                branch_tip(m,.5*(elbow+offshoot),offshoot+lateral*.46*width,.196*rad,.28)
        else:
            branch_tip(m,start,target,(.62-.36*t)*r,stem_wind)
            if not magnolia:
                outer_fork(m,tips,target,width*(.40+.23*t),direction*width*.71,lateral*width,.31*rad,.5,True)
                join = start*.38+target*.62
                branch_tip(m,join,end+(.24*direction+.19*lateral)*width,.38*rad,.33)
        first = len(m.p)
        tinge = branch.uniform(.08,.87)
        high = min(width*(.697 if oak else .56 if dogwood else .925 if magnolia else .832),H*.192)
        if lod:
            blob(m,leaf,target,width*1.08,high*1.05,crown,tinge,False,phi,.061,.42,MID_LOBE)
            blob(m,leaf,end,width*.80,high*.78,crown,tinge+.12,False,phi,.061,.44,FAR_LOBE)
            for j in (0,1):
                q = target + ((.814 if j==1 else .553)*direction+.61*lateral*(j-1))*width
                q[2] += (-.399 if j else .268)*high
                blob(m,leaf,q,width*.60,high*.53,crown,tinge+.09*(1-j),False,phi,.061,.46,FAR_LOBE)
            for i in range(first,len(m.p)):
                m.sprays[i] = k+1
                m.bc[i] = target
            continue
        blob(m,leaf,target,width,high,crown,tinge,True,phi,.133,.48)
        blob(m,leaf,end,width*.749,high*.728,crown,tinge+.12,True,phi,.129,.48,INNER_LOBE)
        # Short lobes on the outside of each mass break up its edge against
        # the sky. Only the large masses use the subdivided icosphere.
        for j in range(3):
            q = target + ((.814 if j==1 else .553)*direction+.61*lateral*(j-1))*width
            q[2] += (-.399 if j else .268)*high
            blob(m,leaf,q,width*.534,high*.466,crown,tinge+.09*(1-j),False,phi,.113,.52)
            leaf_sprays(m,sprays,q,width*.505,high*.54,phi,tinge+.09*(1-j),2 if magnolia else 1)
        leaf_sprays(m,sprays,target,width,high,phi,tinge,3 if magnolia else 1)
        leaf_sprays(m,sprays,end,width*.749,high*.728,phi+1.02,tinge+.093,4 if magnolia else 1)
        # Wind and winter thinning act on the group, never leaving an
        # individual outer lobe hanging in the air without a twig.
        for i in range(first,len(m.p)):
            m.sprays[i] = k+1
            m.bc[i] = target
    # Rounded cap and an occluded core bind the upper canopy. The lower
    # third remains open so the forks are visible in the riding camera.
    first = len(m.p)
    blob(m,leaf,np.array([0,0,H*.694]),R*.565,H*.231,crown,.45,False,birth,.093,.29,INNER_CORE if lod else None)
    if not lod:
        blob(m,leaf,np.array([.084*R,-.07*R,H*.866]),R*.45,H*.125,crown,.587,True,birth,.126,.37,INNER_LOBE)
    for i in range(first,len(m.p)):
        m.sprays[i] = 29
        m.bc[i] = np.array([0.,0.,H*.796])
    return m,crown


def build_tree(species, age_i, lod, trunk_k=1.0):
    H = DIMS[species][0][age_i]
    R = DIMS[species][1][age_i]
    rng = np.random.default_rng(4000 + list(DIMS).index(species) * 31 + age_i * 7)
    m = Mesh()
    age = AGES[age_i]
    trunk_r = max(0.14, {'young': 0.17, 'medium': 0.3, 'mature': 0.48}[age] * (0.6 if species == 'crepe_myrtle' else (0.8 if species == 'dogwood' else 1.0))) * trunk_k
    sides = 4 if lod else 6

    def limbs(z0, pts, k=0.4):
        for p in pts:
            prism(m, (0, 0, z0), tuple(np.asarray(p) * np.array([0.85, 0.85, 1.0])), trunk_r * k, trunk_r * k * 0.35, 4, 0.05, 0.3)

    if species in ('willow_oak', 'red_maple', 'river_birch', 'dogwood', 'southern_magnolia'):
        return forked_tree(species, age_i, lod, H, R, trunk_r)
    if species == 'loblolly_pine':                     # tall bare trunk, flat-topped irregular puffs
        lo = H * 0.58
        zc = H * 0.8
        crown = (np.array([0, 0, zc]), R * 0.9, H * 0.2)
        lean = np.array([rng.uniform(-0.2, 0.2), rng.uniform(-0.2, 0.2), 0.0])
        prism(m, (0, 0, 0), tuple(lean + [0, 0, lo]), trunk_r * 1.15, trunk_r * 0.8, sides, 0.0, 0.05)
        prism(m, tuple(lean + [0, 0, lo]), (0, 0, H * 0.95), trunk_r * 0.8, trunk_r * 0.2, sides, 0.05, 0.2)
        n = (5, 7, 9)[age_i]
        pts = []
        for j in range(n):
            a = j * 2.39996 + rng.uniform(-0.3, 0.3)
            rr = R * 0.62 * math.sqrt((j + 0.6) / n)
            z = H * 0.9 - (H * 0.26) * (rr / R) - rng.uniform(0, H * 0.06)
            pts.append(np.array([math.cos(a) * rr, math.sin(a) * rr, z]))
        pts.append(np.array([0, 0, H * 0.88]))
        if not lod:
            limbs(lo + H * 0.05, pts[:-1], 0.45)
        blob(m, rng, np.array([0, 0, zc]), R * 0.45, H * 0.1, crown, rng.uniform(0, 1), True,
             **({'shape': MID_LOBE, 'like': ICO1} if lod else {}))
        for p in pts:
            r = R * 0.42 * rng.uniform(0.85, 1.1)
            cluster(m, rng, p, r, crown, lod, sats=3, flat=0.55, sat_k=0.6)
        return m, crown
    if species == 'crepe_myrtle':                      # several smooth stems in a vase, a mop of puffs on each
        stems = 3 if lod else (3 if age_i == 0 else (4 if age_i == 1 else 5))
        zc = H * 0.74
        crown = (np.array([0, 0, zc]), R * 0.9, H * 0.28)
        blob(m, rng, np.array([0, 0, zc]), R * 0.55, H * 0.2, crown, rng.uniform(0, 1), not lod, shape=MID_LOBE if lod else None)
        for s in range(stems):
            a = s * math.tau / stems + rng.uniform(-0.25, 0.25)
            d = np.array([math.cos(a), math.sin(a), 0.0])
            top = d * R * 0.45 + np.array([0, 0, H * 0.74])
            mid = d * R * 0.12 + np.array([0, 0, H * 0.32])
            prism(m, (0, 0, 0), tuple(mid), trunk_r * 1.2, trunk_r * 0.95, sides, 0.0, 0.05)
            prism(m, tuple(mid), tuple(top), trunk_r * 0.95, trunk_r * 0.5, sides, 0.05, 0.2)
            cluster(m, rng, top, R * 0.46 * rng.uniform(0.9, 1.1), crown, lod, sats=0 if lod else 3)
        cluster(m, rng, np.array([0, 0, H * 0.86]), R * 0.4, crown, lod, sats=0 if lod else 2)
        return m, crown
    raise ValueError(species)


def fit(m, crown, H, R):
    """Height exactly H, horizontal extent at most 2R (the ps2 envelope); the blob centres move with the vertices."""
    P = np.array(m.p)
    B = np.array(m.bc)
    z0, z1 = P[:, 2].min(), P[:, 2].max()
    kz = H / max(z1 - z0, 1e-6)
    w = max(P[:, 0].max() - P[:, 0].min(), P[:, 1].max() - P[:, 1].min())
    k = min(1.0, 2.0 * R / max(w, 1e-6))
    sc = np.array([k, k, kz])
    sh = np.array([0, 0, -z0])
    m.p = list((P + sh) * sc)
    m.bc = list((B + sh) * sc)
    # normals: the inverse-transpose of the non-uniform scale
    N = np.array(m.n) / sc
    m.n = list(N / np.linalg.norm(N, axis=1, keepdims=True))
    m.blobs = [((c + sh) * sc, rx * k, rz * kz) for c, rx, rz in m.blobs]
    cc, crx, crz = crown
    return ((cc + sh) * sc, crx * k, crz * kz)


# --- b41 TREES2: limbed-up street trees ------------------------------------------------------------------------------
# The City's street trees over sidewalks (world_builder _inventory_trees) whose crowns hang below 2.6 m over the walk, as a
# city arborist prunes them: the lower limbs removed, a longer clear trunk, the crown raised. Per id, the lowest leaf at
# planting scale 1 (m): the 99th-100th percentile of what the kept street trees need (tools/probe_b41_trees2.gd: max over
# the walks a crown reaches of (2.6 - (foot - walk surface)) / planting scale), x 1.065 for canopy.gdshader's +-6 % height
# variety, + 5 cm. The crown keeps its shape and width; where the tree is tall enough the crown is shortened (top kept, as
# real limbing does) by at most LIMB_SQUASH, else the tree grows by the lift (young trees: a standard on a clear stem).
# Young trees grow by the lift: their crowns also grow by LIMB_GROW (a nursery standard, not a lollipop), and every clear
# trunk thickens with its stretch (LIMB_TRUNK).
LIMBED = {'dogwood_young': 4.56, 'dogwood_medium': 3.80, 'crepe_myrtle_young': 4.05, 'crepe_myrtle_medium': 3.72,
          'red_maple_young': 4.47, 'red_maple_medium': 5.30, 'southern_magnolia_young': 4.15, 'southern_magnolia_medium': 3.54,
          'southern_magnolia_mature': 3.55, 'willow_oak_young': 4.83}
LIMB_GROW = {'young': 1.2, 'medium': 1.0, 'mature': 1.0}


def limb_trunk(lb, L_t):  # trunk radius factor for a clear trunk stretched from lb to L_t
    return min(1.8, max(1.0, (L_t / lb) ** 0.35))
LIMB_SQUASH = 0.7
# = world_builder CARD_FAMILY: far cards are shared per family, so only the families' card ids get an impostor
LIMB_CARD_FAMILY = {'dogwood': 'red_maple', 'crepe_myrtle': 'red_maple'}


def lowest_leaf(meshes):
    return min(np.array(m.p)[np.array(m.c)[:, 2] > 0.5][:, 2].min() for m in meshes)


def limb_up(meshes, crown, H, L_t, g=1.0):
    """Raise every mesh's crown so its lowest leaf sits at L_t (one map for LOD0 and LOD1: no pop between them); a crown
    that grows (the tree is too short to shorten it) is also scaled by g round the trunk."""
    lb = lowest_leaf(meshes)
    T = H - lb
    if H - L_t >= LIMB_SQUASH * T:
        Tn, g = H - L_t, 1.0
    else:
        Tn = T * g
    k = Tn / T
    s2 = L_t / lb

    def zmap(z):
        return np.where(z >= lb - 1e-6, L_t + (z - lb) * k, z * s2)
    for m in meshes:
        P = np.array(m.p); B = np.array(m.bc); N = np.array(m.n)
        up = P[:, 2] >= lb - 1e-6
        N[:, 2] /= np.where(up, k, s2)  # inverse-transpose of the scale
        N[:, :2] /= np.where(up, g, 1.0)[:, None]
        P[:, 2] = zmap(P[:, 2]); B[:, 2] = zmap(B[:, 2])
        P[up, :2] *= g; B[up, :2] *= g
        m.p = list(P); m.bc = list(B)
        m.n = list(N / np.linalg.norm(N, axis=1, keepdims=True))
        m.blobs = [(np.array([c[0] * g, c[1] * g, float(zmap(np.array(c[2])))]), rx * g, rz * k) for c, rx, rz in m.blobs]
    cc, crx, crz = crown
    return (np.array([cc[0] * g, cc[1] * g, float(zmap(np.array(cc[2])))]), crx * g, crz * k), L_t + Tn, lb, g


def build_limbed_meshes(sp, ai, L_t):
    """LOD0 + LOD1 of the base tree, fitted, with the trunk thickened for the stretch it will get."""
    H, R = DIMS[sp][0][ai], DIMS[sp][1][ai]
    probe = []
    for lod in (0, 1):
        m, c = build_tree(sp, ai, lod)
        fit(m, c, H, R)
        probe.append(m)
    tk = limb_trunk(lowest_leaf(probe), L_t)
    ms, crown = [], None
    for lod in (0, 1):
        m, c = build_tree(sp, ai, lod, tk)
        c = fit(m, c, H, R)
        ms.append(m)
        crown = c if lod == 0 else crown
    return ms, crown


def build_limbed(write):
    meta = json.load(open(OUT / 'canopy_meta.json')) if (OUT / 'canopy_meta.json').exists() else {}
    for tid, L_t in LIMBED.items():
        sp, age = tid.rsplit('_', 1)
        ai = AGES.index(age)
        H, R = DIMS[sp][0][ai], DIMS[sp][1][ai]
        ms, crown = build_limbed_meshes(sp, ai, L_t)
        crown, Hn, lb, g = limb_up(ms, crown, H, L_t, LIMB_GROW[age])
        lid = f'{sp}_limbed_{age}'
        e = {'height_m': round(Hn, 3), 'crown_radius_m': round(R * g, 3), 'limbed_from': tid, 'crown_base_m': L_t}
        for lod, m in enumerate(ms):
            bake_vertex(m, crown, Hn)
            nm = lid + ('_lod1' if lod else '')
            e['tris_lod1' if lod else 'tris'] = len(m.i) // 3
            if write:
                write_glb(OUT / f'{nm}.glb', m, nm)
        # the far card: the family's first age (medium, mature, young) that has a limbed variant, as world_builder _card_id
        fam = LIMB_CARD_FAMILY.get(sp, sp)
        card_age = next((a for a in ('medium', 'mature', 'young') if f'{fam}_{a}' in LIMBED), None)
        if fam == sp and age == card_age:
            frame = json.load(open(PS2 / f'{tid}_impostor.json'))
            fh = max(frame['frame_height_m'], Hn * 1.15)
            fj = dict(frame)
            fj.update({'tree_height_m': Hn, 'frame_height_m': fh, 'frame_width_m': fh / 2, 'center_height_m': Hn / 2,
                       'quad_center_local': [0, Hn / 2, 0], 'source_glb': f'game/assets/v2/foliage/canopy/{lid}.glb',
                       'generator': 'assets-src/build_tree_canopy.py (b41 limbed-up)',
                       'lighting': 'grey shade (AO x top light x variation) / 2.2, no colour: world/canopy.gd sets season_tint = the '
                                   'species leaf colour at tint_mix 1 (world/impostor.gdshader: tint * lum * 2.2); tree-local normals'})
            e['impostor'] = True
            if write:
                a, n = render_impostor(ms[0], fj, lid)
                for img, suf in ((a, ''), (n, '_normal')):
                    png = OUT / f'{lid}_impostor{suf}.png'
                    img.save(png, optimize=True)
                    imp = Path(str(png) + '.import')
                    if not imp.exists():  # PolISH2's halved atlases: the same import params (size_limit 1024) as the base set
                        base = (OUT / f'{tid}_impostor{suf}.png.import').read_text()
                        imp.write_text('[remap]\n\nimporter="texture"\ntype="CompressedTexture2D"\n\n' + base[base.index('[params]'):])
                (OUT / f'{lid}_impostor.json').write_text(json.dumps(fj, indent=2) + '\n')
        meta[lid] = e
        print(lid, e, 'lowest leaf was', round(lb, 2), flush=True)
    if write:
        json.dump(meta, open(OUT / 'canopy_meta.json', 'w'), indent=1)


def bake_vertex(m, crown, H):
    """COLOR_0: r wind weight, g ambient occlusion, (b leaf flag, a variation already set)."""
    P = np.array(m.p)
    N = np.array(m.n)
    C = np.array(m.c, float)
    leaf = C[:, 2] > 0.5
    cc, crx, crz = crown
    # occlusion by the other puffs: rays along 10 directions round the normal, 3 steps each
    bc = np.array([b[0] for b in m.blobs])
    brx = np.array([b[1] for b in m.blobs])
    brz = np.array([b[2] for b in m.blobs])
    dirs = np.array(fib(10, 0.15, 0.98))
    occ = np.zeros(len(P))
    step = np.array([0.35, 0.8, 1.6]) * max(crx, crz) * 0.32
    for i in np.nonzero(leaf)[0]:
        n = N[i]
        t = np.cross(n, [0, 0, 1.0] if abs(n[2]) < 0.9 else [1.0, 0, 0]); t /= np.linalg.norm(t)
        s = np.cross(n, t)
        D = dirs[:, 0:1] * t + dirs[:, 1:2] * s + dirs[:, 2:3] * n            # 10 x 3
        Q = P[i] + D[:, None, :] * step[None, :, None]                         # 10 x 3 x 3
        rel = (Q[:, :, None, :] - bc[None, None, :, :]) / np.stack([brx, brx, brz], 1)[None, None]
        inside = (rel ** 2).sum(-1) < 0.92                                     # 10 x 3 x nb
        hit = inside.any(-1).any(-1)
        occ[i] = hit.mean()
    e = np.sqrt((((P - cc) / np.array([crx, crx, crz])) ** 2).sum(1))          # 0 centre .. 1 crown surface
    inner = np.clip((e - 0.3) / 0.75, 0, 1)
    under = 0.5 + 0.5 * N[:, 2]
    ao_leaf = (1.0 - 0.55 * occ) * (0.5 + 0.5 * inner) * (0.78 + 0.22 * under)
    # bark: dark inside / under the crown, a little at the root
    zrel = P[:, 2] / H
    in_crown = e < 1.05
    ao_bark = np.where(in_crown, 0.5, 0.85) * (0.8 + 0.2 * np.clip(zrel * 6, 0, 1))
    C[:, 1] = np.clip(np.where(leaf, ao_leaf, ao_bark), 0.18, 1.0)
    # wind: leaves 0.45 at the crown base .. 1 at the top / rim; bark keeps its prism weights
    lo = cc[2] - crz
    hfrac = np.clip((P[:, 2] - lo) / max(2 * crz, 1e-6), 0, 1)
    C[:, 0] = np.where(leaf, 0.45 + 0.4 * hfrac + 0.15 * np.clip(e, 0, 1), C[:, 0])
    m.c = [list(x) for x in C]


def to_yup(a):
    a = np.asarray(a, float)
    return np.stack([a[..., 0], a[..., 2], -a[..., 1]], -1)


def write_glb(path, m, name):
    P = to_yup(np.array(m.p)).astype(np.float32)
    N = to_yup(np.array(m.n)).astype(np.float32)
    N /= np.maximum(np.linalg.norm(N, axis=1, keepdims=True), 1e-6)
    C = np.array(m.c, np.float32)
    B = to_yup(np.array(m.bc)).astype(np.float32)
    UV = B[:, 0:2].copy()
    # UV2.y identifies a group of leaves growing from one branch. Leave
    # it at zero on conifers and shrubs, which thin by individual lobe.
    groups = np.zeros(len(B), np.float32)
    for i, branch in m.sprays.items():
        groups[i] = .01 + .98*((branch*.61803398875)%1.)
    UV2 = np.stack([B[:, 2], groups], 1).astype(np.float32)
    I = np.array(m.i, np.uint16 if len(P) < 65535 else np.uint32)
    blobs = [P.tobytes(), N.tobytes(), C.tobytes(), UV.tobytes(), UV2.tobytes(), I.tobytes()]
    specs = [(34962, 5126, 'VEC3', len(P), P.min(0).tolist(), P.max(0).tolist()), (34962, 5126, 'VEC3', len(N), None, None),
             (34962, 5126, 'VEC4', len(C), None, None), (34962, 5126, 'VEC2', len(UV), None, None), (34962, 5126, 'VEC2', len(UV2), None, None),
             (34963, 5123 if I.dtype == np.uint16 else 5125, 'SCALAR', len(I), None, None)]
    views, accessors, binary = [], [], b''
    for k, (b, sp) in enumerate(zip(blobs, specs)):
        binary += b'\0' * ((-len(binary)) % 4)
        views.append({'buffer': 0, 'byteOffset': len(binary), 'byteLength': len(b), 'target': sp[0]})
        binary += b
        acc = {'bufferView': k, 'componentType': sp[1], 'count': sp[3], 'type': sp[2]}
        if sp[4] is not None:
            acc['min'], acc['max'] = sp[4], sp[5]
        accessors.append(acc)
    binary += b'\0' * ((-len(binary)) % 4)
    j = {'asset': {'version': '2.0', 'generator': 'assets-src/build_tree_canopy.py'},
         'scene': 0, 'scenes': [{'nodes': [0]}], 'nodes': [{'mesh': 0, 'name': name}],
         'meshes': [{'name': name, 'primitives': [{'attributes': {'POSITION': 0, 'NORMAL': 1, 'COLOR_0': 2, 'TEXCOORD_0': 3, 'TEXCOORD_1': 4},
                                                    'indices': 5, 'material': 0}]}],
         'materials': [{'name': 'canopy', 'pbrMetallicRoughness': {'baseColorFactor': [0.3, 0.5, 0.25, 1.0], 'metallicFactor': 0.0, 'roughnessFactor': 0.9}}],
         'bufferViews': views, 'accessors': accessors, 'buffers': [{'byteLength': len(binary)}]}
    jb = json.dumps(j, separators=(',', ':')).encode()
    jb += b' ' * ((-len(jb)) % 4)
    with open(path, 'wb') as f:
        f.write(struct.pack('<4sII', b'glTF', 2, 12 + 8 + len(jb) + 8 + len(binary)))
        f.write(struct.pack('<I4s', len(jb), b'JSON')); f.write(jb)
        f.write(struct.pack('<I4s', len(binary), b'BIN\0')); f.write(binary)


# --- impostors -------------------------------------------------------------------------------------------------------
SS = 2  # supersampling


def shade_of(m):
    """The grey the canopy shader's albedo would have before the species colour: variation x AO x top light (leaves)."""
    C = np.array(m.c)
    N = to_yup(np.array(m.n))
    up = N[:, 1]
    leaf = C[:, 2] > 0.5
    ao = C[:, 1]
    var = C[:, 3]
    s_leaf = (0.9 + 0.2 * var) * (1.0 + 0.35 * (up * 0.5 + 0.5) - 0.175) * (1.0 - 0.75 * (1.0 - ao))  # = canopy.gdshader
    s_bark = 0.3 * (0.6 + 0.4 * ao)
    return np.where(leaf, s_leaf, s_bark)


def render_impostor(m, frame, tid):
    """Rasterise 8 x 2 orthographic frames exactly as world/impostor.gdshader displays them: column u along the billboard's
    right = (-d.z, 0, d.x) (d = flat direction to the camera, az 0 = camera on -Z), rows top = center_h + frame_h / 2."""
    fw, fh, ch = frame['frame_width_m'], frame['frame_height_m'], frame['center_height_m']
    W, Hh = 256 * SS, 512 * SS
    P = to_yup(np.array(m.p))
    N = to_yup(np.array(m.n))
    S = shade_of(m)
    I = np.array(m.i).reshape(-1, 3)
    alb = np.zeros((1024, 2048, 4), np.uint8)
    nrm = np.zeros((1024, 2048, 4), np.uint8)
    for row, el in enumerate([0.0, 30.0]):
        e = math.radians(el)
        for col in range(8):
            a = col * math.tau / 8
            d = np.array([math.sin(a), 0.0, -math.cos(a)])                   # flat direction to the camera
            right = np.array([-d[2], 0.0, d[0]])
            view = np.array([d[0] * math.cos(e), math.sin(e), d[2] * math.cos(e)])  # towards the camera
            upv = np.array([-d[0] * math.sin(e), math.cos(e), -d[2] * math.sin(e)])
            rel = P - np.array([0, ch, 0])
            sx = (rel @ right / fw + 0.5) * W
            sy = (0.5 - rel @ upv / fh) * Hh
            sz = rel @ view
            zb = np.full((Hh, W), -1e9)
            cb = np.zeros((Hh, W)); nb = np.zeros((Hh, W, 3)); ab = np.zeros((Hh, W), bool)
            for t in I:
                x, y, z = sx[t], sy[t], sz[t]
                x0, x1 = int(max(0, math.floor(x.min()))), int(min(W - 1, math.ceil(x.max())))
                y0, y1 = int(max(0, math.floor(y.min()))), int(min(Hh - 1, math.ceil(y.max())))
                if x1 < x0 or y1 < y0:
                    continue
                den = (y[1] - y[2]) * (x[0] - x[2]) + (x[2] - x[1]) * (y[0] - y[2])
                if abs(den) < 1e-9:
                    continue
                gx, gy = np.meshgrid(np.arange(x0, x1 + 1) + 0.5, np.arange(y0, y1 + 1) + 0.5)
                w0 = ((y[1] - y[2]) * (gx - x[2]) + (x[2] - x[1]) * (gy - y[2])) / den
                w1 = ((y[2] - y[0]) * (gx - x[2]) + (x[0] - x[2]) * (gy - y[2])) / den
                w2 = 1 - w0 - w1
                inside = (w0 >= 0) & (w1 >= 0) & (w2 >= 0)
                if not inside.any():
                    continue
                zz = w0 * z[0] + w1 * z[1] + w2 * z[2]
                sub = zb[y0:y1 + 1, x0:x1 + 1]
                upd = inside & (zz > sub)
                if not upd.any():
                    continue
                sub[upd] = zz[upd]
                cb[y0:y1 + 1, x0:x1 + 1][upd] = (w0 * S[t[0]] + w1 * S[t[1]] + w2 * S[t[2]])[upd]
                nn = w0[..., None] * N[t[0]] + w1[..., None] * N[t[1]] + w2[..., None] * N[t[2]]
                nb[y0:y1 + 1, x0:x1 + 1][upd] = nn[upd]
                ab[y0:y1 + 1, x0:x1 + 1][upd] = True
            # downsample: coverage -> alpha, colour / normal averaged over covered samples
            cov = ab.reshape(512, SS, 256, SS).mean((1, 3))
            cs = (cb * ab).reshape(512, SS, 256, SS).sum((1, 3)) / np.maximum(ab.reshape(512, SS, 256, SS).sum((1, 3)), 1)
            ns = (nb * ab[..., None]).reshape(512, SS, 256, SS, 3).sum((1, 3))
            ns /= np.maximum(np.linalg.norm(ns, axis=-1, keepdims=True), 1e-6)
            cs = _dilate(cs, cov)
            ns = _dilate(ns, cov)
            lin = np.clip(cs / 2.2, 0, 1)
            srgb = np.where(lin <= 0.0031308, lin * 12.92, 1.055 * lin ** (1 / 2.4) - 0.055)
            ys, xs = row * 512, col * 256
            g = (srgb * 255 + 0.5).astype(np.uint8)
            alb[ys:ys + 512, xs:xs + 256, 0] = g
            alb[ys:ys + 512, xs:xs + 256, 1] = g
            alb[ys:ys + 512, xs:xs + 256, 2] = g
            alb[ys:ys + 512, xs:xs + 256, 3] = (cov * 255 + 0.5).astype(np.uint8)
            nrm[ys:ys + 512, xs:xs + 256, :3] = np.clip((ns * 0.5 + 0.5) * 255 + 0.5, 0, 255).astype(np.uint8)
            nrm[ys:ys + 512, xs:xs + 256, 3] = alb[ys:ys + 512, xs:xs + 256, 3]
    return Image.fromarray(alb, 'RGBA'), Image.fromarray(nrm, 'RGBA')


def _dilate(a, cov, it=6):
    """Spread covered texels' values into the empty border (no dark halos once the mips average them in)."""
    a = a.copy()
    known = cov > 0
    for _ in range(it):
        acc = np.zeros_like(a); cnt = np.zeros(cov.shape)
        for dy, dx in ((0, 1), (0, -1), (1, 0), (-1, 0)):
            sh = np.roll(np.roll(a, dy, 0), dx, 1)
            kn = np.roll(np.roll(known, dy, 0), dx, 1)
            acc += sh * (kn[..., None] if a.ndim == 3 else kn)
            cnt += kn
        fill = (~known) & (cnt > 0)
        if a.ndim == 3:
            a[fill] = acc[fill] / cnt[fill][:, None]
        else:
            a[fill] = acc[fill] / cnt[fill]
        known = known | fill
    return a


# --- shrubs (the Quaternius shrub_round / shrub_hedge / shrub_flowering envelopes: foundation plantings, park edges) ---------
SHRUBS = {'shrub_round': (1.74, 1.67, 1.1), 'shrub_hedge': (2.5, 0.95, 1.6), 'shrub_flowering': (2.46, 0.97, 1.6)}  # x, y, height


def build_shrub(kind, lod):
    sx, sy, H = SHRUBS[kind]
    rng = np.random.default_rng(7000 + list(SHRUBS).index(kind) * 13)
    m = Mesh()
    crown = (np.array([0, 0, H * 0.42]), max(sx, sy) * 0.5, H * 0.55)
    if kind == 'shrub_round':
        blob(m, rng, np.array([0, 0, H * 0.42]), sx * 0.42, H * 0.5, crown, rng.uniform(0, 1), not lod)
        for d in fib(5 if lod else 7, -0.1, 0.9):
            q = np.array([0, 0, H * 0.42]) + d * np.array([sx * 0.3, sy * 0.3, H * 0.32])
            blob(m, rng, q, sx * 0.24, H * 0.26, crown, rng.uniform(0, 1), not lod, yaw=rng.uniform(0, 6.28))
    else:
        n = 3 if lod else 4
        for i in range(n):
            x = (i - (n - 1) / 2) * sx * 0.78 / (n - 1)
            blob(m, rng, np.array([x, 0, H * 0.45]), sx * 0.27, H * 0.44, crown, rng.uniform(0, 1), not lod, yaw=rng.uniform(0, 6.28))
            if not lod:
                blob(m, rng, np.array([x + rng.uniform(-0.1, 0.1), rng.uniform(-0.08, 0.08), H * 0.8]), sx * 0.17, H * 0.2, crown, rng.uniform(0, 1), True)
    return m, crown


def fit_box(m, crown, sx, sy, H):
    P = np.array(m.p); B = np.array(m.bc)
    lo, hi = P.min(0), P.max(0)
    sc = np.array([sx / (hi[0] - lo[0]), sy / (hi[1] - lo[1]), H / (hi[2] - lo[2])])
    sh = np.array([-(lo[0] + hi[0]) / 2, -(lo[1] + hi[1]) / 2, -lo[2]])
    m.p = list((P + sh) * sc); m.bc = list((B + sh) * sc)
    N = np.array(m.n) / sc
    m.n = list(N / np.linalg.norm(N, axis=1, keepdims=True))
    m.blobs = [((c + sh) * sc, rx * sc[0], rz * sc[2]) for c, rx, rz in m.blobs]
    cc, crx, crz = crown
    return ((cc + sh) * sc, crx * sc[0], crz * sc[2])


def build_shrubs(write):
    for kind, (sx, sy, H) in SHRUBS.items():
        for lod in (0, 1):
            if lod and kind == 'shrub_hedge':
                continue  # no _lod1 source for the hedge
            m, crown = build_shrub(kind, lod)
            crown = fit_box(m, crown, sx, sy, H)
            bake_vertex(m, crown, H)
            C = np.array(m.c); C[:, 0] *= 0.5; m.c = [list(x) for x in C]   # shrubs sway half as much
            nm = kind + ('_lod1' if lod else '')
            if write:
                write_glb(OUT / f'{nm}.glb', m, nm)
            print(nm, len(m.i) // 3, 'tris', flush=True)


# --- preview (design iteration only; the game shades with world/canopy.gdshader) ---------------------------------------
PREVIEW_LEAF = {'summer': {'willow_oak': '#4F7A35', 'red_maple': '#4E7D34', 'loblolly_pine': '#2F5532', 'dogwood': '#507E37',
                           'southern_magnolia': '#2C4E2A', 'crepe_myrtle': '#5B8A3A', 'river_birch': '#6B9142'},
                'fall': {'willow_oak': '#B0702E', 'red_maple': '#C8331E', 'loblolly_pine': '#2F5532', 'dogwood': '#9E2A2A',
                         'southern_magnolia': '#2C4E2A', 'crepe_myrtle': '#D8642A', 'river_birch': '#D9B23A'}}
BARK = {'willow_oak': '#5A4A3E', 'red_maple': '#6A6058', 'loblolly_pine': '#6E4A36', 'dogwood': '#5C4E44',
        'southern_magnolia': '#6C6A62', 'crepe_myrtle': '#B48C74', 'river_birch': '#D8D0C4'}


def _lin(h):
    c = np.array([int(h[i:i + 2], 16) for i in (1, 3, 5)]) / 255.0
    return np.where(c <= 0.04045, c / 12.92, ((c + 0.055) / 1.055) ** 2.4)


def preview(path, season='summer', ages=(1, 2)):
    """A lineup lit by a low warm sun + sky fill, every species at the given ages, side by side (1 px = 4 cm)."""
    tiles = []
    for sp in DIMS:
        for ai in ages:
            m, crown = build_tree(sp, ai, 0)
            crown = fit(m, crown, DIMS[sp][0][ai], DIMS[sp][1][ai])
            bake_vertex(m, crown, DIMS[sp][0][ai])
            H, R = DIMS[sp][0][ai], DIMS[sp][1][ai]
            fw = max(2 * R, H * 0.5) * 1.1
            P = to_yup(np.array(m.p)); N = to_yup(np.array(m.n)); C = np.array(m.c)
            S = shade_of(m)
            L = np.array([0.5, 0.6, -0.62]); L /= np.linalg.norm(L)
            lam = np.clip(N @ L, 0, 1)
            sky = 0.35 + 0.25 * (N[:, 1] * 0.5 + 0.5)
            leaf = C[:, 2] > 0.5
            col = np.where(leaf[:, None], _lin(PREVIEW_LEAF[season][sp])[None] * 2.2, _lin(BARK[sp])[None] / 0.32 * 0.9) * S[:, None]
            rgb = col * (lam[:, None] * np.array([1.0, 0.93, 0.8]) * 1.1 + sky[:, None] * np.array([0.75, 0.85, 1.0]) * C[:, 1:2])
            px = 25.0
            W, Hp = int(fw * px), int(H * 1.08 * px)
            img = np.zeros((Hp, W, 3)); zb = np.full((Hp, W), -1e9); cov = np.zeros((Hp, W), bool)
            e = math.radians(8); d = np.array([0.0, 0, -1.0])
            right = np.array([-d[2], 0, d[0]]); view = np.array([0, math.sin(e), -math.cos(e)]); upv = np.array([0, math.cos(e), math.sin(e)])
            sx = (P @ right / fw + 0.5) * W; sy = Hp - 2 - (P @ upv) * px; sz = P @ view
            for t in np.array(m.i).reshape(-1, 3):
                x, y, z = sx[t], sy[t], sz[t]
                x0, x1 = int(max(0, x.min())), int(min(W - 1, x.max() + 1)); y0, y1 = int(max(0, y.min())), int(min(Hp - 1, y.max() + 1))
                den = (y[1] - y[2]) * (x[0] - x[2]) + (x[2] - x[1]) * (y[0] - y[2])
                if x1 < x0 or y1 < y0 or abs(den) < 1e-9: continue
                gx, gy = np.meshgrid(np.arange(x0, x1 + 1) + 0.5, np.arange(y0, y1 + 1) + 0.5)
                w0 = ((y[1] - y[2]) * (gx - x[2]) + (x[2] - x[1]) * (gy - y[2])) / den
                w1 = ((y[2] - y[0]) * (gx - x[2]) + (x[0] - x[2]) * (gy - y[2])) / den
                w2 = 1 - w0 - w1
                ins = (w0 >= 0) & (w1 >= 0) & (w2 >= 0)
                zz = w0 * z[0] + w1 * z[1] + w2 * z[2]
                sub = zb[y0:y1 + 1, x0:x1 + 1]; upd = ins & (zz > sub)
                sub[upd] = zz[upd]
                c = w0[..., None] * rgb[t[0]] + w1[..., None] * rgb[t[1]] + w2[..., None] * rgb[t[2]]
                img[y0:y1 + 1, x0:x1 + 1][upd] = c[upd]; cov[y0:y1 + 1, x0:x1 + 1][upd] = True
            bg = _lin('#BFD8EE')
            img = np.where(cov[..., None], img, bg)
            img = np.where(img <= 0.0031308, img * 12.92, 1.055 * np.clip(img, 0, None) ** (1 / 2.4) - 0.055)
            tiles.append((np.clip(img * 255, 0, 255).astype(np.uint8)))
    Hmax = max(t.shape[0] for t in tiles)
    row = np.concatenate([np.concatenate([np.full((Hmax - t.shape[0], t.shape[1], 3), (191, 216, 238), np.uint8), t], 0) for t in tiles], 1)
    Path(path).parent.mkdir(parents=True, exist_ok=True)
    Image.fromarray(row).save(path)
    print('preview', path, row.shape)


def main():
    write = '--write' in sys.argv
    for a in sys.argv:
        if a.startswith('--preview='):
            for season in ('summer', 'fall'):
                preview(a.split('=', 1)[1].replace('.png', f'_{season}.png'), season)
            return
    only = [a for a in sys.argv[1:] if not a.startswith('--')]
    if write:
        OUT.mkdir(parents=True, exist_ok=True)
    if only == ['limbed']:  # b41 TREES2: the limbed-up street-tree variants only (python3 ... --write limbed)
        build_limbed(write)
        return
    if not only or 'shrubs' in only:
        build_shrubs(write)
    meta = json.load(open(OUT / 'canopy_meta.json')) if (OUT / 'canopy_meta.json').exists() else {}
    for sp in DIMS:
        for ai, age in enumerate(AGES):
            tid = f'{sp}_{age}'
            if only and tid not in only or only == ['shrubs']:
                continue
            e = {'height_m': DIMS[sp][0][ai], 'crown_radius_m': DIMS[sp][1][ai]}
            near = None
            for lod in (0, 1):
                m, crown = build_tree(sp, ai, lod)
                crown = fit(m, crown, DIMS[sp][0][ai], DIMS[sp][1][ai])
                bake_vertex(m, crown, DIMS[sp][0][ai])
                nm = tid + ('_lod1' if lod else '')
                e['tris_lod1' if lod else 'tris'] = len(m.i) // 3
                if write:
                    write_glb(OUT / f'{nm}.glb', m, nm)
                if lod == 0:
                    near = m
            frame = json.load(open(PS2 / f'{tid}_impostor.json'))
            if write:
                a, n = render_impostor(near, frame, tid)
                a.save(OUT / f'{tid}_impostor.png', optimize=True)
                n.save(OUT / f'{tid}_impostor_normal.png', optimize=True)
                fj = dict(frame)
                fj.update({'source_glb': f'game/assets/v2/foliage/canopy/{tid}.glb', 'generator': 'assets-src/build_tree_canopy.py',
                           'lighting': 'grey shade (AO x top light x variation) / 2.2, no colour: world/canopy.gd sets season_tint = the species '
                                       'leaf colour at tint_mix 1 (world/impostor.gdshader: tint * lum * 2.2); tree-local normals'})
                (OUT / f'{tid}_impostor.json').write_text(json.dumps(fj, indent=2) + '\n')
            meta[tid] = e
            print(tid, e, flush=True)
    if write:
        json.dump(meta, open(OUT / 'canopy_meta.json', 'w'), indent=1)
    if not only:
        build_limbed(write)


if __name__ == '__main__':
    main()
