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
 ('falls_cottage','cottage',34.84528,-82.40188,'Bennett V01/V05/V06; bank placement approximate'),
 ('old_mill_garden','garden',34.84502,-82.40226,'Falls Park garden district; authored placement'),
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
 'V11':'old_mill_garden','V12':'falls_upper'}
TARGETS={'liberty_bridge':[0,0], 'falls_upper':xz(34.84486,-82.40112),
         'falls_lower':xz(34.84442,-82.40100),
         'old_mill_garden':xz(34.84502,-82.40226)}

def camera_poses():
    shots=[]
    for line in REF.read_text().splitlines():
        parts=[p.strip() for p in line.split('|')]
        if len(parts)<6 or not parts[1].startswith('V') or parts[1][:3] not in PHOTO_TARGETS:
            continue
        key=parts[1][:3]
        shots.append({'id':key,'photo':parts[1]+'.jpg','xz':xz(float(parts[2]),float(parts[3])),
                      'target_xz':TARGETS[PHOTO_TARGETS[key]],'eye_height_m':1.65,
                      'fov_deg':70 if key in ('V02','V10','V12') else 60,
                      'source':'Bennett geotag / selected reference; aim authored from scene subject'})
    return shots

def trails():
    source=json.loads((GEO/'trails.geojson').read_text())['features']
    # The core's old trail/bridge is replaced by the new gorge and its bridge;
    # GIS paths start at the fitted perimeter. Include the southward walk to
    # Cancer Survivors and Rock Quarry Garden.
    core=Polygon([(-62,-40),(62,-40),(62,40),(-62,40)])
    angle=math.radians(152.3)
    core=transform(lambda x,z:(x*math.cos(angle)-z*math.sin(angle),x*math.sin(angle)+z*math.cos(angle)),core).buffer(2)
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
    data={'version':1,'coordinate_system':'world_xz_m',
          'core':{'model':'res://assets/v3/falls_core.glb','footprint_local_m':[124,80],
                  'existing_bridge':'res://assets/v2/landmarks/liberty_bridge.glb',
                  'ground_node':'falls_park_terrain','collision_node':'terrain-colonly',
                  'water_node':'water','source':'Bennett V02/V04/V07/V09/V12 and W02/W05; fitted data/elevation/falls_park_footprint.json'},
          'paths':trails(),'features':features,'photo_poses':camera_poses(),
          'south_main_support':{'pts':[[-48.4,-12.8],[-54.0,-4.9],[-73.7,20.3],[-84.3,33.9]],
                                'width_m':17.0,'source':'OSM South Main Street way centerline in game/data/world.json; road ribbon raised over Falls core'},
          'wildlife_anchors':[{'kind':'geese','xz':xz(34.84466,-82.40154),'count':4},
                              {'kind':'ducks','xz':xz(34.84434,-82.40113),'count':6}],
          'seasonal_flower_anchors':[f['xz'] for f in features if f['kind']=='garden']}
    OUT.write_text(json.dumps(data,separators=(',',':'))+'\n')
    print('paths',len(data['paths']),'features',len(features),'photo poses',len(data['photo_poses']))

if __name__=='__main__':main()
