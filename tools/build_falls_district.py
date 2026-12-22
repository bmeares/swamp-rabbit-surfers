#!/usr/bin/env python3
"""Compile the authored Falls district plan from local trail GIS and photo poses.

The city trail layer supplies actual path centerlines. Hand-placed details are
explicitly marked authored/approximate. No source photography enters the build.

WARNING: with --write this undoes tools/falls_paths_2026.py (the paths of Falls Park as it was rebuilt in December 2026: the
real bridge, its landings, the overlook) and every later edit by hand. Run tools/falls_paths_2026.py after it, then
assets-src/landmarks/falls_2026.py, which shapes the park's ground to the paths.
"""
import json
import math
import os
import sys
from pathlib import Path

from pyproj import Transformer
from shapely.affinity import translate
from shapely.geometry import LineString, Point, Polygon, box, shape
from shapely.ops import transform

ROOT = Path(__file__).resolve().parents[1]
GEO = ROOT / 'data/geo'
OUT = ROOT / 'game/data/falls_district.json'
REF = ROOT / '.claude/mailbox/game-v3-sim/evidence/refs-falls/PICK.md'
LAT0,LON0=34.84545,-82.40113
TM=Transformer.from_crs('EPSG:4326',f'+proj=tmerc +lat_0={LAT0} +lon_0={LON0} +k=1 +x_0=0 +y_0=0 +ellps=WGS84 +units=m +no_defs',always_xy=True)

def xz(lat,lon):
    x,n=TM.transform(lon,lat)
    return [round(x,1),round(-n,1)]

def geo(g):
    return transform(lambda lon,lat:(TM.transform(lon,lat)[0],-TM.transform(lon,lat)[1]),g)

# Bank and civic-space placements by source GIS / reference image, with the
# authored offsets disclosed. Orientations can be tuned against Mac stills.
FEATURES=[
 # old_mill_garden (34.84502,-82.40226) removed in b33: its stone disc, edge blocks and planting sat in the S Main St
 # carriageway by Falls Park (Bennett: "remove the concrete bollards and semicircle in the middle of the roadway").
 ('west_terrace_garden','garden',34.84472,-82.40167,'Bennett V11 stone garden terrace and GPS'),
 ('harriet_wyche_garden','garden',34.84591,-82.40254,'Falls Park upper garden; authored placement'),
 ('great_lawn','lawn',34.84454,-82.40197,'Falls Park aerial X04; authored extent'),
 ('west_overlook','overlook',34.84474,-82.40172,'Bennett V02/W05; authored placement'),
 ('main_st_arches','bridge_arches',34.84630,-82.40215,'Bennett W01/D03; S Main St GIS crossing'),
 ('riverplace_plaza','plaza',34.84667,-82.40249,'Bennett D04/D06; authored footprint'),
 ('riverplace_steps','steps',34.84664,-82.40234,'Bennett D04; authored placement'),
 ('riverplace_fountains','fountain',34.84669,-82.40247,'Bennett D04; authored placement'),
 ('wyche_pavilion','pavilion',34.84670875,-82.401794675,'OSM way 45268872, Bennett D07'),
 ('huguenot_mill','mill',34.84790,-82.40235,'OSM way 45268878, Bennett D07'),
 ('peace_amphitheatre','lawn',34.84739,-82.40191,'Peace Center riverside; authored extent'),
 ('cancer_survivors_plaza','plaza',34.84152,-82.39802,'Bennett D08/D09; park GIS'),
 ('cancer_survivors_boardwalk','boardwalk',34.84154,-82.39808,'Bennett D09; park GIS'),
 ('rock_quarry_garden','garden',34.84201,-82.39313,'OSM way 66724369; park GIS'),
]

# b33: the Rock Quarry Garden disc (9 x 6.3 m) overlapped Sherwood St; centred 10 m further into the park.
XZ_OVERRIDE={'rock_quarry_garden':[740.0,370.0]}

PHOTO_TARGETS={
 'V01':'liberty_bridge','V02':'falls_upper','V03':'falls_lower','V04':'falls_upper','V05':'liberty_bridge',
 'V06':'liberty_bridge','V07':'falls_upper','V08':'falls_lower','V09':'falls_upper','V10':'liberty_bridge',
 'V11':'west_terrace_garden','V12':'falls_upper'}
TARGETS={'liberty_bridge':[0,95],
         # The registered core puts the upper granite shelves around (8,70)
         # and the lower pool just south of the Liberty Bridge.
         'falls_upper':[8.0,70.0], 'falls_lower':[0.0,112.0],
         'old_mill_garden':xz(34.84502,-82.40226),
         'west_terrace_garden':xz(34.84472,-82.40167)}

# Photo GPS is a useful source anchor, but tree cover, paths and the original
# 100 m bridge-registration error made several exact geotags unusable camera
# positions. These disclosed eye offsets place each shot on the appropriate
# bank or deck while retaining the reference subject and direction.
POSE_OVERRIDES={
 'V01':([35,75],[0,95],2.0,55,'east bank, bridge and river in foreground'),
 'V02':(None,[8,70],1.65,70,'east overlook, broad upper falls'),
 'V03':([-22,75],[8,70],2.0,60,'west lawn looking down to cataract'),
 'V04':([-15,84],[8,72],1.7,60,'west ledge below upper cascade'),
 'V05':([-15,115],[0,95],1.7,60,'lower path toward bridge and cottage'),
 'V06':([-10,122],[0,95],1.7,60,'lower pool toward bridge'),
 'V07':([-25,84],[8,73],2.0,60,'west bank rock ledges'),
 'V08':([-20,115],[0,108],2.1,60,'lower path rail and river wall'),
 'V09':(None,[8,70],1.65,60,'rocks looking upstream through falls'),
 'V11':([-55,84],TARGETS['west_terrace_garden'],1.65,55,'west-bank stone terrace and flowers'),
 'V12':(None,[8,70],1.65,70,'lower falls toward skyline'),
}

def camera_poses():
    shots=[]
    for line in REF.read_text().splitlines():
        parts=[p.strip() for p in line.split('|')]
        if len(parts)<6 or not parts[1].startswith('V') or parts[1][:3] not in PHOTO_TARGETS:
            continue
        key=parts[1][:3]
        geotag=xz(float(parts[2]),float(parts[3]))
        eye,target,eye_height,fov,reason=POSE_OVERRIDES.get(key,(None,None,1.65,70 if key=='V10' else 60,'geotag'))
        eye=eye or geotag
        target=target or TARGETS[PHOTO_TARGETS[key]]
        shots.append({'id':key,'photo':parts[1]+'.jpg','geotag_xz':geotag,
                      'xz':eye,'target_xz':target,'eye_height_m':eye_height,
                      'fov_deg':fov,'authored_offset_m':round(math.dist(eye,geotag),1),
                      'source':'Bennett reference/geotag; '+reason})
    return shots

def trails():
    source=json.loads((GEO/'trails.geojson').read_text())['features']
    # The core's old trail/bridge is replaced by the new gorge and its bridge;
    # GIS paths start at the fitted perimeter. Include the southward walk to
    # Cancer Survivors and Rock Quarry Garden.
    core=Polygon([(-62,-40),(62,-40),(62,40),(-62,40)])
    angle=math.radians(188.0)
    core=transform(lambda x,z:(x*math.cos(angle)-z*math.sin(angle),x*math.sin(angle)+z*math.cos(angle)),core)
    core=translate(core, xoff=0.0, yoff=95.0).buffer(2)
    district=box(-400,-420,850,700)
    paths=[]
    for index,f in enumerate(source):
        p=f.get('properties') or {}
        if p.get('status')!='EXISTING' or p.get('trail_type') not in ('GREENWAY','NATURAL'):
            continue
        if (p.get('name') or '').startswith('Swamp Rabbit Trail') or p.get('name')=='Liberty Bridge':
            continue  # already supplied by the world trail and authored bridge
        line=geo(shape(f['geometry']))
        if not line.intersects(district):continue
        cut=line.intersection(district).difference(core)
        parts=[cut] if cut.geom_type=='LineString' else list(getattr(cut,'geoms',[]))
        for n,part in enumerate(parts):
            if part.geom_type!='LineString' or part.length<7:continue
            part=part.simplify(.65,preserve_topology=True)
            # Densify to <=2 m to match the elevation raster and avoid floating
            # diagonals across the hillside.
            samples=max(2,math.ceil(part.length/2)+1)
            pts=[[round(q.x,1),round(q.y,1)] for q in [part.interpolate(i*part.length/(samples-1)) for i in range(samples)]]
            paths.append({'id':f'gis_{index}_{n}','name':p.get('name') or 'Park walk',
                          'kind':'stone' if p.get('trail_type')=='NATURAL' else 'walk',
                          'width_m':2.4 if p.get('trail_type')=='NATURAL' else 3.1,
                          'pts':pts,'source':p.get('source','city.Trails')})
    # Match the new connector's half-metre grade sampling through its last
    # 0.6 m overlap with gis_22_0. Its old 1.93 m terminal quad cut a chord
    # 1–3 cm below the terrain-following connector on this sloped bank.
    old_join=next(p for p in paths if p['id']=='gis_22_0')
    old_a,old_b=old_join['pts'][-2:]
    old_steps=math.ceil(math.dist(old_a,old_b)/.5)
    old_join['pts'][-1:]=[[round(old_a[i]+(old_b[i]-old_a[i])*t/old_steps,6)
                          for i in range(2)] for t in range(1,old_steps+1)]
    # Continue sidewalk 4090 from its exact Falls boundary crossing into the
    # existing east-bank walk; the City emitter grades the exterior kerb join.
    # Match the City's 1.5 m terminal across the exact core edge. A straight
    # 1.5 m lead is perpendicular to that edge; a short cubic then turns into
    # the 3.1 m park path without an acute shoulder projecting past the kerb.
    crossing=[65.563984,73.976398]
    city_out=[83.8,75.8]
    out_len=math.dist(crossing,city_out)
    parkward=[(crossing[i]-city_out[i])/out_len for i in range(2)]
    outside=[crossing[i]-parkward[i]*1.5 for i in range(2)]
    lead=[crossing[i]+parkward[i]*1.5 for i in range(2)]
    bend=[62.5,67.0]
    end=[58.6,60.8]
    end_len=math.dist(bend,end)
    endward=[(end[i]-bend[i])/end_len for i in range(2)]
    control_a=[lead[i]+parkward[i]*.75 for i in range(2)]
    control_b=[bend[i]-endward[i]*2.0 for i in range(2)]
    link_waypoints=[outside,crossing,lead]
    for sample in range(1,17):
        t=sample/16.0
        link_waypoints.append([(1-t)**3*lead[i]+3*(1-t)**2*t*control_a[i]
                              +3*(1-t)*t*t*control_b[i]+t**3*bend[i]
                              for i in range(2)])
    link_waypoints.append(end)
    # The old GIS trail also ends at this point. Continue 0.6 m into its
    # final segment so both full-width ribbons overlap through the turn;
    # two coincident mathematical end edges left an outer 0.2 m walk gap.
    old_penultimate=[57.9,59.0]
    old_last_len=math.dist(old_penultimate,end)
    link_waypoints.append([end[i]+(old_penultimate[i]-end[i])*.6/old_last_len
                           for i in range(2)])
    link_pts=[link_waypoints[0]]
    for a,b in zip(link_waypoints,link_waypoints[1:]):
        # The terrain/collision grid bends over this slope. A single 7 m
        # quad chord dipped below it; <=0.5 m ground samples follow the grade.
        steps=math.ceil(math.dist(a,b)/.5)
        for i in range(1,steps+1):
            t=i/steps
            link_pts.append([round(a[0]+(b[0]-a[0])*t,6),
                             round(a[1]+(b[1]-a[1])*t,6)])
    paths.append({'id':'sidewalk_4090_falls_link','name':'Falls Park Trail',
                  'kind':'walk','width_m':3.1,'pts':link_pts,
                  'source':'OSM sidewalk 4090; Fable #116 path connection'})
    paths.sort(key=lambda p:p['id'])
    return paths



# ---- Falls Park tiers (build 3, Bennett: flat concrete trail, Liberty Bridge on real paths, terraces + stairs) -------------
# Everything below is authored in the falls core's LOCAL frame (x west+, z upstream/north+, y metres over falls.origin.y) and
# is consumed by BOTH assets-src/landmarks/v3_falls_core.py (terrain cuts) and game/world/falls_district.gd (slabs, walls,
# stairs, paths), so the mesh and the ground agree. Natural (pre-carve) core heights that fixed these numbers were sampled
# from the v3 falls_core.glb: west bank shelf 6.2-8.3, SRT bank ~1.2-1.4 at the bridge, east plateau 3.3-4.2, deck top 0.0.
ORIGIN_Y = -3.078578          # falls.origin.y at runtime (terrain DEM mean of the footprint corners); falls_district.gd warns on drift
CX, SX = -0.990268, 0.139173  # cos/sin of the -188 deg landmark heading
DECK_C, DECK_R, DECK_HW = (0.0, 90.0), 91.85, 1.85   # liberty_bridge.glb deck arc (local x,z), radius, half width
# The Liberty Bridge deck is tilted about the arc's chord axis (world_builder._lm_xf) so its walking plane lands flush on the
# upper park paths at both banks: DECK_Y_E at the east end (local x -DECK_HALF_X), DECK_Y_W at the west end. Natural bank tops
# there (sampled from the v3 core before any carve): east 3.0-3.3 (plateau path 3.9 further on), west 7.7-8.2 (shelf 8.3).
# The under-deck truss is ~2 m deep, so the SRT (ground ~0.6 at the west crossing) keeps > 4 m of headroom.
DECK_Y_E, DECK_Y_W, DECK_HALF_X = 3.6, 7.8, 51.017   # MUST equal world_builder.FALLS_DECK_Y_E / _W
def deck_y(x):
    return DECK_Y_E + (x + DECK_HALF_X) / (2.0 * DECK_HALF_X) * (DECK_Y_W - DECK_Y_E)
SRT_HW, SRT_LIFT = 2.4, 0.23   # concrete slab half width; slab top over the design ground (the trail ribbon is 0.2 over falls_y)
RISER = 0.163

def to_local(X, Z):
    dx, dz = X, Z - 95.6
    return (CX * dx - SX * dz, SX * dx + CX * dz)

def to_world(x, z):
    return (CX * x + SX * z, 95.6 - SX * x + CX * z)

def deck_z(x):
    return DECK_C[1] - math.sqrt(DECK_R ** 2 - x * x)

def densify(pts, step=1.0):
    out = [tuple(pts[0])]
    for a, b in zip(pts, pts[1:]):
        n = max(1, int(math.ceil(math.dist(a, b) / step)))
        for k in range(1, n + 1):
            out.append((a[0] + (b[0] - a[0]) * k / n, a[1] + (b[1] - a[1]) * k / n))
    return out

def smooth_poly(pts, passes=3):
    P = [list(p) for p in pts]
    for _ in range(passes):
        Q = [p[:] for p in P]
        for k in range(1, len(P) - 1):
            Q[k] = [P[k - 1][i] * .25 + P[k][i] * .5 + P[k + 1][i] * .25 for i in range(2)]
        P = Q
    return P

def in_core_local(x, z, m=0.0):
    return abs(x) <= 62.0 - m and abs(z) <= 40.0 - m

def tiers(world):
    t = world['trail'][28]                       # the SRT through Falls Park (world.json trail 28, vertices 18..38)
    raw = [tuple(q) for q in t[18:39]]
    dense = smooth_poly(densify(raw, 1.0), 3)
    loc = [to_local(*q) for q in dense]
    inside = [in_core_local(x, z, 0.02) for x, z in loc]
    i0 = inside.index(True)
    i1 = len(inside) - 1 - inside[::-1].index(True)
    core = dense[i0:i1 + 1]
    north_out = [tuple(round(v, 3) for v in q) for q in dense[:i0 + 1]]
    south_out = [tuple(round(v, 3) for v in q) for q in dense[i1:]]
    cl = loc[i0:i1 + 1]
    # arc length along the in-core SRT and the crossing with the Liberty Bridge deck (west end)
    cum = [0.0]
    for a, b in zip(cl, cl[1:]):
        cum.append(cum[-1] + math.dist(a, b))
    cross = None
    for k in range(len(cl) - 1):
        r0 = math.dist(cl[k], DECK_C) - DECK_R
        r1 = math.dist(cl[k + 1], DECK_C) - DECK_R
        if r0 * r1 <= 0 and cl[k][0] > 0:
            u = r0 / (r0 - r1) if r0 != r1 else 0
            cross = cum[k] + u * (cum[k + 1] - cum[k])
    assert cross is not None, 'SRT does not cross the Liberty Bridge arc'
    Y_N, Y_C, Y_S = 1.55, 0.60, -0.40      # design ground: core north edge (DEM), under the raised bridge (natural bank), core south edge
    y = []
    for s in cum:
        y.append(Y_N + (Y_C - Y_N) * s / cross if s <= cross else Y_C + (Y_S - Y_C) * (s - cross) / (cum[-1] - cross))
    core_pts = [[round(a[0], 3), round(a[1], 3), round(v, 3)] for a, v in zip(cl, y)]
    srt = {'hw': SRT_HW, 'lift': SRT_LIFT, 'core_pts': core_pts, 'cross_s': round(cross, 2),
           'north_out_world': [list(q) for q in north_out], 'south_out_world': [list(q) for q in south_out],
           'north_pin_y': Y_N, 'south_pin_y': Y_S,
           'source': 'world.json trail 28 (Swamp Rabbit Trail, Falls Park), vertices 18..38 densified to 1 m'}
    def y_at_srt(zloc):
        best = min(range(len(cl)), key=lambda k: abs(cl[k][1] - zloc))
        return core_pts[best][2], cl[best], cl[min(best + 1, len(cl) - 1)]
    # ---- West stairs: SRT slab edge -> west bank shelf (upper tier), two flights + a railed overlook landing ----
    yb, pa, pb = y_at_srt(19.0)
    tx, tz = pb[0] - pa[0], pb[1] - pa[1]
    tl = math.hypot(tx, tz); tx, tz = tx / tl, tz / tl
    nx, nz = (abs(tz), -tx * (1 if tz < 0 else -1)) if False else (1.0, 0.0)
    west_start = (pa[0] + SRT_HW + 0.5, 19.0)              # first riser starts just past the slab edge
    y_bot = yb + SRT_LIFT
    d = (0.9994, 0.0349)                                    # stair axis, +x (west) with a slight rise in z toward the shelf paths
    TREAD, LAND = 0.34, 2.4
    best = None
    for n in range(24, 52):
        n1 = (n + 1) // 2; n2 = n - n1
        L = n1 * TREAD + LAND + n2 * TREAD
        px, pz = west_start[0] + d[0] * L, west_start[1] + d[1] * L
        yt = y_bot + n * RISER
        # natural shelf height at the top (sampled table, local core H): 6.2 @46 rising to 7.5 @50 along z=19
        nat = 6.18 + (px - 46.0) * (7.45 - 6.18) / 4.0
        err = abs(nat + 0.7 - yt)   # top a little over the natural shelf: the link path to gis_0_0 (8.3) then climbs gently
        if best is None or err < best[0]:
            best = (err, n, n1, n2, L, px, pz, yt)
    _, n, n1, n2, L, px, pz, yt = best
    a = west_start
    m1 = (a[0] + d[0] * n1 * TREAD, a[1] + d[1] * n1 * TREAD)
    m2 = (m1[0] + d[0] * LAND, m1[1] + d[1] * LAND)
    b = (px, pz)
    ym = y_bot + n1 * RISER
    west = {'id': 'west_srt_to_shelf', 'width': 3.2, 'flights': [
        {'a': list(a), 'b': list(m1), 'y0': round(y_bot, 3), 'y1': round(ym, 3), 'n': n1},
        {'a': list(m1), 'b': list(m2), 'y0': round(ym, 3), 'y1': round(ym, 3), 'n': 0, 'landing': True},
        {'a': list(m2), 'b': list(b), 'y0': round(ym, 3), 'y1': round(yt, 3), 'n': n2}],
        'overlook_side': 'river'}
    paths = [
        {'id': 'falls_west_shelf_link', 'width_m': 2.6, 'pts': [list(b), [55.0, 19.0], [60.0, 17.0], [64.1, 15.7]],
         'from_stairs': 'west_srt_to_shelf', 'join_world': list(to_world(64.1, 15.7)),
         'y_end_nat': 8.28, 'source': 'authored: stairs top to the west park path (gis_0_0 end)'},
        {'id': 'falls_west_deck_landing', 'width_m': 3.7, 'pts': [[50.6, 13.4], [52.8, 15.8], [55.0, 19.0]],
         'y_start': round(deck_y(50.6), 3), 'join_world': list(to_world(55.0, 19.0)), 'y_end_nat': 8.0,
         'source': 'authored: Liberty Bridge west deck end (flush) to the shelf link'},
        {'id': 'falls_east_plateau_path', 'width_m': 3.7, 'pts': [[-50.6, 13.3], [-53.5, 16.0], [-56.5, 20.0], [-59.5, 26.0], [-62.0, 30.5]],
         'y_start': round(deck_y(-50.6), 3), 'y_end_nat': 3.94, 'source': 'authored: Liberty Bridge east deck end (flush) to the S Main sidewalk link'}]
    # terrain cuts (cut-only, applied in falls_core.py): design ground line and the corridor half width
    carve = [{'id': 'srt', 'pts': core_pts, 'hw': SRT_HW + 1.2, 'drop': 0.03}]
    for st in (west,):
        pts = []
        for f in st['flights']:
            steps = max(1, f['n'])
            for k in range(steps + 1):
                u = k / steps
                pts.append([f['a'][0] + (f['b'][0] - f['a'][0]) * u, f['a'][1] + (f['b'][1] - f['a'][1]) * u,
                            f['y0'] + (f['y1'] - f['y0']) * u])
        carve.append({'id': st['id'], 'pts': [[round(v, 3) for v in q] for q in pts], 'hw': st['width'] * 0.5 + 1.6, 'drop': 0.42})
    stair_top = {st['id']: st['flights'][-1]['y1'] for st in (west,)}
    for pth in paths:   # authored shelf / plateau paths: cut-only line from the stairs' top to the natural end height (+ walk lift)
        pts = [[q[0], q[1]] for q in pth['pts']]
        dd = densify(pts, 1.0)
        tot = sum(math.dist(a, b) for a, b in zip(dd, dd[1:])) or 1.0
        acc = 0.0
        line = []
        y0p = pth['y_start'] if 'y_start' in pth else stair_top[pth['from_stairs']]
        for k, q in enumerate(dd):
            if k:
                acc += math.dist(dd[k - 1], q)
            u = acc / tot
            line.append([round(q[0], 3), round(q[1], 3), round(y0p + (pth['y_end_nat'] + 0.055 - y0p) * u, 3)])
        carve.append({'id': pth['id'], 'pts': line, 'hw': pth['width_m'] * 0.5 + 0.9, 'drop': 0.06})
    return {'origin_y': ORIGIN_Y, 'deck': {'center': list(DECK_C), 'radius': DECK_R, 'half_width': DECK_HW, 'y_east': DECK_Y_E, 'y_west': DECK_Y_W, 'half_x': DECK_HALF_X},
            'srt': srt, 'stairs': [west], 'paths': paths, 'carve': carve,
            'source': 'build_falls_district.py tiers(): raised Liberty Bridge landing flush on both upper paths; SRT + west stairs to the shelf'}


def river_line():
    world=json.loads((ROOT/'game/data/world.json').read_text())
    return world,[LineString(r) for r in world['river'] if len(r)>1]

def trail_lines(world,bridge_pts):
    """SRT centre-lines densified to 2 m within the bridge's footprint (pier keep-clear + headroom checks)."""
    span=LineString(bridge_pts).buffer(16)
    out=[]
    for t in world['trail']:
        if len(t)<2 or not isinstance(t[0],list): continue
        l=LineString(t)
        if not l.intersects(span): continue
        part=l.intersection(span)
        for g in ([part] if part.geom_type=='LineString' else list(part.geoms)):
            if g.geom_type!='LineString' or g.length<1: continue
            n=max(2,int(g.length/2)+1)
            out.append([[round(g.interpolate(i*g.length/(n-1)).x,2),round(g.interpolate(i*g.length/(n-1)).y,2)] for i in range(n)])
    return out

def riverplace(world):
    """RiverPlace / Wyche Pavilion / River St authored plan (world x,z metres, all derived from GIS or disclosed)."""
    rivers=[LineString(r) for r in world['river'] if len(r)>1]
    reedy=min(rivers,key=lambda l:l.distance(Point(-110,-130)))
    def tangent(pt):
        d=reedy.project(pt)
        a=reedy.interpolate(max(d-6,0)); b=reedy.interpolate(d+6)
        v=(b.x-a.x,b.y-a.y); n=math.hypot(*v); return (v[0]/n,v[1]/n)
    # SRT stretch through RiverPlace: west-bank trail, resampled to 1.5 m, from the Peace Center reach to the Main St approach.
    trail=None
    for i in world['srt']:
        t=LineString(world['trail'][i])
        if t.distance(Point(-124,-135))<15: trail=t;break
    assert trail is not None,'SRT through RiverPlace not found'
    lo=trail.project(Point(-146,-231)); hi=trail.project(Point(-58,-62))
    n=int((hi-lo)/1.5)+1
    prom=[[round(trail.interpolate(lo+i*(hi-lo)/(n-1)).x,2),round(trail.interpolate(lo+i*(hi-lo)/(n-1)).y,2)] for i in range(n)]
    steps=Point(-110.7,-132.0)
    near=reedy.interpolate(reedy.project(steps))
    toward=(near.x-steps.x,near.y-steps.y); L=math.hypot(*toward); toward=(toward[0]/L,toward[1]/L)
    pav=Point(-64.0,-156.4); tp=tangent(pav)
    riv_st=next(r for r in world['roads'] if r.get('name')=='River Street' and r.get('bridge'))
    mid=LineString(riv_st['pts']).interpolate(.5,normalized=True)
    return {
      'promenade':{'pts':prom,'width_m':4.6,'trail_lift_m':0.2,'source':'SRT centreline (world.json trail %s) through RiverPlace; concrete per Bennett playtest'},
      'steps':{'xz':[-110.7,-132.0],'dir':[round(toward[0],4),round(toward[1],4)],'width_m':11.0,'water_width_m':3.4,'source':'Bennett D04 RiverPlace stair fountain; axis faces the Reedy'},
      'pavilion':{'xz':[-60.7899,-139.6431],'axis':[.540597,.841282],'length_m':30.4352,'width_m':12.2587,'bays':6,'source':'OSM way 45268872: footprint centroid, longest-edge axis and surveyed dimensions; D07 open arcade'},
      'river_st_bridge':{'pts':riv_st['pts'],'trail_lines':trail_lines(world,riv_st['pts']),'half_width_m':14.0,'source':'OSM River Street bridge way (layer 1) over the Reedy and the SRT'},
      'main_st_underpass':{'crossing_xz':[-38.4,-27.0],'bridge_xz':[-23.1,-48.6],'note':'SRT crosses S Main St at grade here; needs terrain hole + trail hook (see report)'},
      'removed':{'smokestack_mill':'huguenot_mill'}}

def main():
    features=[{'id':id,'kind':kind,'xz':XZ_OVERRIDE.get(id,xz(lat,lon)),'source':source} for id,kind,lat,lon,source in FEATURES]
    # hand-authored features that are not in FEATURES (e.g. the Grand Bohemian footprint) survive a rebuild
    if OUT.exists():
        have={f['id'] for f in features}
        features+= [f for f in json.loads(OUT.read_text())['features'] if f['id'] not in have]
    world=json.loads((ROOT/'game/data/world.json').read_text())
    crossings=[]
    for road in world['roads']:
        if road.get('name')!='South Main Street':continue
        line=LineString(road['pts'])
        for river in world['river']:
            hit=line.intersection(LineString(river))
            if hit.geom_type=='Point' and hit.distance(Point(0,0))<150:
                crossings.append(hit)
    assert len(crossings)==1, f'Expected one S Main/Reedy crossing near Falls, got {crossings}'
    for f in features:
        if f['id']=='main_st_arches':
            f['xz']=[round(crossings[0].x,1),round(crossings[0].y,1)]
            f['source']='OSM South Main Street and Reedy River centerline intersection; Bennett W01/D03 image composition'
    poses=camera_poses()
    data={'version':1,'coordinate_system':'world_xz_m',
          'core':{'model':'res://assets/v3/falls_core.glb','footprint_local_m':[124,80],
                  'existing_bridge':'res://assets/v2/landmarks/liberty_bridge.glb',
                  'ground_node':'falls_park_terrain','collision_node':'terrain-colonly',
                  'water_node':'water','source':'Bennett V02/V04/V07/V09/V12 and W02/W05; fitted data/elevation/falls_park_footprint.json'},
          'riverplace':riverplace(world),'paths':trails(),'features':features,'photo_poses':poses,'tiers':tiers(world),
          'wildlife_anchors':[{'kind':'geese','xz':xz(34.84466,-82.40154),'count':4},
                              {'kind':'ducks','xz':xz(34.84434,-82.40113),'count':6}],
          'seasonal_flower_anchors':[f['xz'] for f in features if f['kind']=='garden']}
    OUT.write_text(json.dumps(data,separators=(',',':'))+'\n')
    print('paths',len(data['paths']),'features',len(features),'photo poses',len(data['photo_poses']))

if __name__=='__main__':
    import os as _o, sys as _s; _s.path.insert(0, _o.path.join(_o.path.dirname(_o.path.abspath(__file__)), ".")); import srs_write_gate
    if srs_write_gate.allowed():
        print('WARNING: this undoes tools/falls_paths_2026.py and later edits by hand in game/data/falls_district.json.\n'
              '         Run tools/falls_paths_2026.py after it, then assets-src/landmarks/falls_2026.py.', file=sys.stderr)
    srs_write_gate.require("game/data/falls_district.json")  # b36: real data build only with --write (docs/TESTING.md)
    main()
