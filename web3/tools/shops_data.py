#!/usr/bin/env python3
"""Shops / visits / BCycle / storefront-sign data for the web build (phase 4c): web3/public/shops/shops.json. No deps. Re-run after the web map grows.
Everything is keyed by Godot / web map coordinates (the same frame), never by 'inside the map' flags: the runtime decides what to show from the tiles it has.
  cafe      Swamp Rabbit Cafe (landmark, counter point from main.gd COUNTER rotated by the landmark heading), prices from main.gd PRICES
  bcycle    every station of game/data/places.json (name, x, z, road heading) - 14 stations
  visits    museums + library (content.gd VISITS) at their landmark; bucks + messages
  trucks    the four permanent food-truck spots (world_builder food_trucks) + their vendors
  signs     storefront signs: [name, x, z, nx, nz, halfWidth, sy] one per business / landmark, put on the facade of the building it stands in (or the nearest one)
            facing the nearest road; from restaurants.json + landmark names. Wall convention = tileworker.js buildBuildings (footprint extruded)."""
import json, os, math, re
ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), '..', '..'))
G = os.path.join(ROOT, 'game', 'data'); C = os.path.join(G, 'content')
OUT = os.path.join(ROOT, 'web3', 'public', 'shops'); os.makedirs(OUT, exist_ok=True)
J = lambda *a: json.load(open(os.path.join(*a)))
places = J(G, 'places.json'); lms = {l['id']: l for l in J(G, 'landmarks.json')}
rest = J(C, 'restaurants.json')['restaurants']

def rot(h, x, z):   # Godot Basis(UP, heading): x' = x cos + z sin, z' = -x sin + z cos
    a = math.radians(h); return x * math.cos(a) + z * math.sin(a), -x * math.sin(a) + z * math.cos(a)

# ---- roads (for BCycle headings + sign facing): the web map's own list
mp = J(ROOT, 'web3', 'public', 'ui', 'map2.json')
segs = []
for r in mp['roads']:
    p = r[1]
    for i in range(0, len(p) - 3, 2): segs.append((p[i], p[i + 1], p[i + 2], p[i + 3]))
GRID = {}
for i, s in enumerate(segs):
    for cx in range(int(min(s[0], s[2]) // 60), int(max(s[0], s[2]) // 60) + 1):
        for cz in range(int(min(s[1], s[3]) // 60), int(max(s[1], s[3]) // 60) + 1): GRID.setdefault((cx, cz), []).append(i)
def near_road(x, z, R=60):
    best = (1e9, None)
    for cx in range(int((x - R) // 60), int((x + R) // 60) + 1):
        for cz in range(int((z - R) // 60), int((z + R) // 60) + 1):
            for i in GRID.get((cx, cz), ()):
                ax, az, bx, bz = segs[i]; dx, dz = bx - ax, bz - az; l2 = dx * dx + dz * dz or 1e-6
                t = max(0, min(1, ((x - ax) * dx + (z - az) * dz) / l2)); px, pz = ax + dx * t, az + dz * t; d = math.hypot(x - px, z - pz)
                if d < best[0]: best = (d, (px, pz, dx, dz))
    return best

mp_trail = J(ROOT, 'web3', 'public', 'ui', 'map.json')['trail']
# ---- cafe
cf = lms['swamp_rabbit_cafe']; cx, cz = rot(cf['heading_deg'], -3.2, -3.6)
cafe = dict(name='Swamp Rabbit Cafe & Grocery', x=cf['x'], z=cf['z'], heading=cf['heading_deg'], counter=[round(cf['x'] + cx, 1), round(cf['z'] + cz, 1)],
            prices=dict(bike=500, ebike=2000, skates=300, trishaw=800))

# the Cafe itself is north of the web map's edge: until the world grows, a trailside pop-up (same shop) stands on the Swamp Rabbit Trail point inside the map nearest to it
X0, Z0, X1, Z1 = J(ROOT, 'web3', 'public', 'data', 'meta.json')['bbox']; fb = None
for l in mp_trail:
    for p in l:
        if X0 + 60 < p[0] < X1 - 60 and Z0 + 60 < p[1] < Z1 - 60:
            d = math.hypot(p[0] - cf['x'], p[1] - cf['z'])
            if fb is None or d < fb[0]: fb = (d, p)
cafe['fallback'] = [fb[1][0], fb[1][1]]

# ---- BCycle
bc = []
for b in places['bcycle']:
    x, z = b['xz']; d, r = near_road(x, z, 80); hd = math.atan2(r[2], r[3]) if r else 0.0   # yaw so the docks run along the road
    bc.append(dict(name=b['name'], x=round(x, 1), z=round(z, 1), yaw=round(hd, 3)))

# ---- visits (content.gd VISITS)
VIS = {"childrens_museum_upstate": [25, "Visited the Children's Museum of the Upstate!", "Come back tomorrow for another visit.", "Children's Museum of the Upstate"],
       "upcountry_history_museum": [25, "Visited the Upcountry History Museum!", "Come back tomorrow for another visit.", "Upcountry History Museum"],
       "greenville_county_museum_of_art": [25, "Visited the Greenville County Museum of Art!", "Come back tomorrow for another visit.", "Greenville County Museum of Art"],
       "sigal_music_museum": [25, "Visited the Sigal Music Museum!", "Come back tomorrow for another visit.", "Sigal Music Museum"],
       "hughes_main_library": [10, "Returned a library book.", "The book return is full until tomorrow.", "Hughes Main Library"]}
visits = [dict(id=k, name=v[3], x=lms[k]['x'], z=lms[k]['z'], bucks=v[0], msg=v[1], again=v[2], kind='return' if k.startswith('hughes') else 'visit') for k, v in VIS.items()]

# ---- permanent food trucks: falls_park (+-30, -52) x2, unity_park (+25, +25), main_street (+12, 0) - world_builder.gd
TRUCK_VENDORS = ["Reedy Tacos", "Falls Dog Stand", "Swamp Rabbit Scoops", "Mill Village Crepes", "Liberty Lemonade"]
fx = lms['falls_park']; spots = []
for dx, dz in ((-30, -52), (30, -52)):
    ox, oz = rot(fx['heading_deg'], dx, dz); spots.append([fx['x'] + ox, fx['z'] + oz])
spots.append([lms['unity_park']['x'] + 25, lms['unity_park']['z'] + 25]); spots.append([lms['main_street']['x'] + 12, lms['main_street']['z']])
trucks = [dict(name=TRUCK_VENDORS[i % 5], x=round(s[0], 1), z=round(s[1], 1), menu=i % 4) for i, s in enumerate(spots)]

# ---- buildings inside the web bbox
B = []
for ln in open(os.path.join(G, 'buildings.json')):
    ln = ln.strip()
    if not ln: continue
    b = json.loads(ln); P = b['pts']
    if not P or not (X0 - 50 < P[0][0] < X1 + 50 and Z0 - 50 < P[0][1] < Z1 + 50): continue
    a = sum(P[i][0] * P[(i + 1) % len(P)][1] - P[(i + 1) % len(P)][0] * P[i][1] for i in range(len(P))) / 2
    if abs(a) < 8: continue
    if a < 0: P = P[::-1]
    B.append(dict(P=P, h=b.get('height') or 0, t=b['type'], bb=(min(p[0] for p in P), min(p[1] for p in P), max(p[0] for p in P), max(p[1] for p in P))))
BG = {}
for i, b in enumerate(B):
    for cx in range(int(b['bb'][0] // 50), int(b['bb'][2] // 50) + 1):
        for cz in range(int(b['bb'][1] // 50), int(b['bb'][3] // 50) + 1): BG.setdefault((cx, cz), []).append(i)
def inpoly(P, x, z):
    c = False
    for i in range(len(P)):
        a, b = P[i], P[i - 1]
        if (a[1] > z) != (b[1] > z) and x < (b[0] - a[0]) * (z - a[1]) / (b[1] - a[1]) + a[0]: c = not c
    return c
def cand(x, z, R=26):
    out = set()
    for cx in range(int((x - R) // 50), int((x + R) // 50) + 1):
        for cz in range(int((z - R) // 50), int((z + R) // 50) + 1): out.update(BG.get((cx, cz), ()))
    return out
def seg_near(a, b, x, z):
    dx, dz = b[0] - a[0], b[1] - a[1]; l2 = dx * dx + dz * dz or 1e-6; t = max(0, min(1, ((x - a[0]) * dx + (z - a[1]) * dz) / l2))
    return t, math.hypot(x - a[0] - dx * t, z - a[1] - dz * t)

def place_sign(name, x, z):
    """the facade for a business at (x, z): its building (or the nearest within 24 m); the edge whose midpoint is nearest a road, >= 3.6 m long"""
    ids = cand(x, z); inside = [i for i in ids if inpoly(B[i]['P'], x, z)]
    if inside: bi = min(inside, key=lambda i: B[i]['h'] or 99)
    else:
        best = None
        for i in ids:
            P = B[i]['P']; d = min(seg_near(P[k], P[(k + 1) % len(P)], x, z)[1] for k in range(len(P)))
            if d < 24 and (best is None or d < best[0]): best = (d, i)
        if not best: return None
        bi = best[1]
    P = B[bi]['P']; N = len(P); pick = None
    for k in range(N):
        a, c = P[k], P[(k + 1) % N]; dx, dz = c[0] - a[0], c[1] - a[1]; L = math.hypot(dx, dz)
        if L < 3.6: continue
        nx, nz = dz / L, -dx / L
        mx, mz = (a[0] + c[0]) / 2, (a[1] + c[1]) / 2
        if inpoly(P, mx + nx * 0.4, mz + nz * 0.4): nx, nz = -nx, -nz   # outward
        t, d = seg_near(a, c, x, z); rd, _ = near_road(mx + nx * 3, mz + nz * 3, 45)
        score = rd + 0.25 * d - min(L, 12) * 0.25
        if pick is None or score < pick[0]: pick = (score, a, c, L, nx, nz, t)
    if not pick: return None
    _, a, c, L, nx, nz, t = pick
    half = min(3.0, (L - 1.0) / 2); tt = min(max(t, (half + 0.4) / L), 1 - (half + 0.4) / L)
    px, pz = a[0] + (c[0] - a[0]) * tt, a[1] + (c[1] - a[1]) * tt
    h = B[bi]['h'] or 0
    return px, pz, nx, nz, half, h, bi

biz = [(r['name'], r.get('x'), r.get('z')) for r in J(ROOT, 'web3', 'public', 'story', 'story.json')['restaurants']]
lmnames = [('childrens_museum_upstate', "Children's Museum"), ('upcountry_history_museum', 'Upcountry History Museum'), ('greenville_county_museum_of_art', 'Greenville County Museum of Art'),
           ('sigal_music_museum', 'Sigal Music Museum'), ('hughes_main_library', 'Hughes Main Library'), ('peace_center', 'Peace Center'), ('hyatt_regency', 'Hyatt Regency Greenville')]
for id_, nm in lmnames: biz.append((nm, lms[id_]['x'], lms[id_]['z']))
signs = []; used = {}
for nm, x, z in biz:
    if x is None or not (X0 < x < X1 and Z0 < z < Z1): continue
    s = place_sign(nm, x, z)
    if not s: continue
    px, pz, nx, nz, half, h, bi = s
    # keep signs of one building apart: a second sign on the same wall slides along it, else is dropped
    clash = any(math.hypot(px - o[0], pz - o[1]) < 3.4 and nx * o[2] + nz * o[3] > 0.9 for o in used.get(bi, ()))
    if clash: continue
    used.setdefault(bi, []).append((px, pz, nx, nz))
    sy = 3.25 if h == 0 or h >= 6.5 else max(2.3, h - 1.0)
    signs.append([nm, round(px, 2), round(pz, 2), round(nx, 3), round(nz, 3), round(half, 2), round(sy, 2)])
# visits: the entrance is the front of the facade the landmark's sign goes on (3.5 m out); the runtime radius is 9 m of it
for v in visits:
    sg = place_sign(v['name'], v['x'], v['z'])
    if sg: v['x'], v['z'] = round(sg[0] + sg[2] * 3.5, 1), round(sg[1] + sg[3] * 3.5, 1); v['door'] = [round(sg[0], 1), round(sg[1], 1)]; v['r'] = 9
    else: v['r'] = 24   # no footprint found: the landmark point itself, generous radius
json.dump(dict(cafe=cafe, bcycle=bc, visits=visits, trucks=trucks, signs=signs), open(os.path.join(OUT, 'shops.json'), 'w'), separators=(',', ':'))
print(len(bc), 'bcycle,', len(visits), 'visits,', len(trucks), 'trucks,', len(signs), 'signs of', len(biz), 'businesses; cafe counter', cafe['counter'])
