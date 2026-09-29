#!/usr/bin/env python3
"""Compile the authored Falls district plan from local trail GIS and photo poses.

The city trail layer supplies actual path centerlines. Hand-placed details are
explicitly marked authored/approximate. No source photography enters the build.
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
 ('old_mill_garden','garden',34.84502,-82.40226,'Falls Park garden district; authored placement'),
 ('west_terrace_garden','garden',34.84472,-82.40167,'Bennett V11 stone garden terrace and GPS'),
 ('harriet_wyche_garden','garden',34.84591,-82.40254,'Falls Park upper garden; authored placement'),
 ('great_lawn','lawn',34.84454,-82.40197,'Falls Park aerial X04; authored extent'),
 ('west_overlook','overlook',34.84474,-82.40172,'Bennett V02/W05; authored placement'),
 ('main_st_arches','bridge_arches',34.84630,-82.40215,'Bennett W01/D03; S Main St GIS crossing'),
 ('riverplace_plaza','plaza',34.84667,-82.40249,'Bennett D04/D06; authored footprint'),
 ('riverplace_steps','steps',34.84664,-82.40234,'Bennett D04; authored placement'),
 ('riverplace_fountains','fountain',34.84669,-82.40247,'Bennett D04; authored placement'),
 ('wyche_pavilion','pavilion',34.84686,-82.40183,'OSM way 45268872, Bennett D07'),
 ('huguenot_mill','mill',34.84790,-82.40235,'OSM way 45268878, Bennett D07'),
 ('peace_amphitheatre','lawn',34.84739,-82.40191,'Peace Center riverside; authored extent'),
 ('cancer_survivors_plaza','plaza',34.84152,-82.39802,'Bennett D08/D09; park GIS'),
 ('cancer_survivors_boardwalk','boardwalk',34.84154,-82.39808,'Bennett D09; park GIS'),
 ('rock_quarry_garden','garden',34.84201,-82.39313,'OSM way 66724369; park GIS'),
]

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

def main():
    features=[{'id':id,'kind':kind,'xz':xz(lat,lon),'source':source} for id,kind,lat,lon,source in FEATURES]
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
          'paths':trails(),'features':features,'photo_poses':poses,
          'wildlife_anchors':[{'kind':'geese','xz':xz(34.84466,-82.40154),'count':4},
                              {'kind':'ducks','xz':xz(34.84434,-82.40113),'count':6}],
          'seasonal_flower_anchors':[f['xz'] for f in features if f['kind']=='garden']}
    OUT.write_text(json.dumps(data,separators=(',',':'))+'\n')
    print('paths',len(data['paths']),'features',len(features),'photo poses',len(data['photo_poses']))

if __name__=='__main__':main()
