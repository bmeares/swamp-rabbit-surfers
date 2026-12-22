"""Validate exported GLB geometry and external PBR dependencies from bytes."""
from pathlib import Path
import struct,json,hashlib,math
from urllib.parse import unquote
ROOT=Path(__file__).resolve().parents[1]
MODELS=ROOT/'game/assets/v2'
def read_glb(path):
    data=path.read_bytes()
    assert struct.unpack_from('<4sII',data)==(b'glTF',2,len(data)), 'Bad GLB header'
    n,kind=struct.unpack_from('<I4s',data,12)
    assert kind==b'JSON'
    doc=json.loads(data[20:20+n])
    length,kind=struct.unpack_from('<I4s',data,20+n)
    assert kind==b'BIN\0'
    return doc,data[28+n:28+n+length]


def accessor(doc,buf,index):
    a=doc['accessors'][index]
    view=doc['bufferViews'][a['bufferView']]
    dims={'SCALAR':1,'VEC2':2,'VEC3':3,'VEC4':4,'MAT4':16}[a['type']]
    char={5120:'b',5121:'B',5122:'h',5123:'H',5125:'I',5126:'f'}[a['componentType']]
    fmt='<'+char*dims
    stride=view.get('byteStride',struct.calcsize(fmt))
    start=view.get('byteOffset',0)+a.get('byteOffset',0)
    values=[struct.unpack_from(fmt,buf,start+i*stride) for i in range(a['count'])]
    if a.get('normalized'):
        divisor={5120:127,5121:255,5122:32767,5123:65535}[a['componentType']]
        values=[tuple(max(-1,x/divisor) for x in row) for row in values]
    return values


def validate(path):
    doc,buf=read_glb(path);name=path.stem;extra={}
    colliders={n['mesh'] for n in doc['nodes'] if n.get('name','').endswith(('-col','-colonly')) and 'mesh' in n}
    points=[];triangles=0;colors=[];front=[]
    for i,m in enumerate(doc['meshes']):
        for p in m['primitives']:
            assert p.get('mode',4)==4,(name,'not triangles')
            indices=accessor(doc,buf,p['indices']);a=p['attributes'];pos=accessor(doc,buf,a['POSITION'])
            assert len(indices)%3==0 and all(0<=j[0]<len(pos) for j in indices)
            assert all(math.isfinite(x) for xyz in pos for x in xyz)
            if i in colliders:
                collider_names=[n.get('name','') for n in doc['nodes'] if n.get('mesh')==i]
                if any(n.startswith(('deck-','observation_deck-','terrain-','playscape-','slide_','splash_surface-','patio-','field-','apron-','stands-','plaza-','entry-','balcony-','porch-')) for n in collider_names):
                    for t in range(0,len(indices),3):
                        aa,bb,cc=[pos[indices[t+j][0]] for j in range(3)]
                        up=(bb[2]-aa[2])*(cc[0]-aa[0])-(bb[0]-aa[0])*(cc[2]-aa[2])
                        assert up>=-1e-8,(name,'downward walkable collision face',collider_names,t//3,up)
                continue
            triangles+=len(indices)//3
            if name.startswith('storefront_') and m.get('name')=='sign':
                anchor=next(n for n in doc['nodes'] if n.get('mesh')==i)
                assert 'matrix' not in anchor and 'rotation' not in anchor and 'scale' not in anchor
                offset=anchor.get('translation',[0,0,0]);points.extend(tuple(v[j]+offset[j] for j in range(3)) for v in pos)
            else:points.extend(pos)
            assert 'TEXCOORD_0' in a,(name,'missing UV')
            uv=accessor(doc,buf,a['TEXCOORD_0']);assert all(math.isfinite(x) for pair in uv for x in pair)
            if name=='axis_probe':front.extend(pos[j] for j,u in enumerate(uv) if u[0]>.5)
            if 'COLOR_0' in a:colors.extend(accessor(doc,buf,a['COLOR_0']))
            if 'WEIGHTS_0' in a:assert all(abs(sum(w)-1)<1e-4 for w in accessor(doc,buf,a['WEIGHTS_0']))
    lo=[min(p[i] for p in points) for i in range(3)];hi=[max(p[i] for p in points) for i in range(3)]
    ref=next(n for n in doc['nodes'] if n.get('name')=='front_reference')
    assert abs(ref.get('translation',[0,0,0])[2]-lo[2])<(1e-3 if name.endswith('_lod1') else 1e-4),(name,'-Z front witness mismatch')
    if name=='liberty_bridge':
        deck=next(n for n in doc['nodes'] if n.get('name')=='deck-colonly');pr=doc['meshes'][deck['mesh']]['primitives'][0];pos=accessor(doc,buf,pr['attributes']['POSITION'])
        assert all(abs(p[1])<1e-5 for p in pos),(name,'deck origin not zero')
        assert 50000<=triangles<=150000,(name,'hero budget',triangles)
    elif name in ('unity_park_bridge','unity_park_bridge_west'):
        deck=next(n for n in doc['nodes'] if n.get('name')=='deck-colonly');pr=doc['meshes'][deck['mesh']]['primitives'][0];pos=accessor(doc,buf,pr['attributes']['POSITION'])
        assert abs(max(p[1] for p in pos))<1e-5 and abs(min(p[1] for p in pos)+.35)<1e-5,(name,'deck midpoint/end elevations')
        assert abs(max(p[0] for p in pos)-min(p[0] for p in pos)-(51 if name=='unity_park_bridge' else 34))<.001,(name,'deck length')
        assert 50000<=triangles<=150000,(name,'bridge budget',triangles)
    elif name=='falls_park':
        water=next(n for n in doc['nodes'] if n.get('name')=='water');assert water['mesh'] not in colliders
        wp=doc['meshes'][water['mesh']]['primitives'][0];positions=accessor(doc,buf,wp['attributes']['POSITION'])
        assert abs((max(v[1] for v in positions)-min(v[1] for v in positions))-8)<.06,(name,'water drop')
        assert len(colliders)==1 and any(n.get('name')=='terrain-colonly' for n in doc['nodes'])
        assert 50000<=triangles<=150000,(name,'hero budget',triangles)
    elif name=='porch_swing':assert abs(lo[1]-.4675)<.001,(name,'hanging-seat ground clearance',lo[1])
    elif path.parent.name!='sky':assert abs(lo[1])<.03,(name,'ground origin wrong',lo[1])
    if name.startswith('storefront_'):
        assert 5000<=triangles<=30000 and len(colliders) in (1,2),(name,'storefront/collision budget',triangles,len(colliders))
        assert all(any(n.get('name')==key for n in doc['nodes']) for key in ['entrance','sign','light'])
    if name.startswith('mill_'):
        assert 5000<=triangles<=30000 and len(colliders)==(2 if name.startswith(('mill_wing_','mill_main_')) or name=='mill_tower' else 1),(name,'mill/collision budget',triangles,len(colliders))
        required=['entrance','light','snap_left','snap_right'] if name.startswith(('mill_wing_','mill_main_')) else ['entrance','light','corner_left_front','corner_right_front','corner_left_rear','corner_right_rear'] if name=='mill_tower' else ['light','ladder_base'] if name=='mill_water_tower' else ['base']
        assert all(any(n.get('name')==key for n in doc['nodes']) for key in required),(name,'missing mill marker')
    if name.startswith('townhouse_row_') or name=='mixed_use_3f':assert 5000<=triangles<=30000,(name,'neighborhood row budget',triangles)
    if name=='school_1920s':assert 5000<=triangles<=30000 and len(colliders)==2,(name,'school/collision budget',triangles)
    if name.startswith('church_'):
        assert 5000<=triangles<=30000 and len(colliders)==3,(name,'church/collision budget',triangles,len(colliders))
        assert all(any(n.get('name')==k for n in doc['nodes']) for k in ['entrance','light','bell','stairs_entry'])
    if name.startswith('warehouse_'):
        assert 5000<=triangles<=30000 and len(colliders)==1,(name,'warehouse/collision budget',triangles,len(colliders))
        assert all(any(n.get('name')==k for n in doc['nodes']) for k in ['entrance','light','sign'])
    if name.startswith('house_'):
        assert 5000<=triangles<=30000 and len(colliders)==3,(name,'house/collision budget',triangles,len(colliders))
        assert all(any(n.get('name')==key for n in doc['nodes']) for key in ['entrance','porch','light','stairs_entry'])
    if name.startswith('lamp_post_'):
        assert (100<=triangles<=500 if name.endswith('_lod1') else 1000<=triangles<=10000),(name,'lamp budget',triangles)
        assert len(colliders)==1 and any(n.get('name')=='light' for n in doc['nodes'])
    if name in ['bench','bike_rack','picnic_table','trail_sign','mile_marker','trail_counter','food_truck','market_tent','bcycle_station','bcycle_bike']:
        assert 1000<=triangles<=10000 and len(colliders)==1,(name,'street prop/collision budget',triangles,len(colliders))
    if name=='swamp_rabbit_cafe':assert 50000<=triangles<=150000 and len(colliders)==2,(name,'hero/collision budget',triangles,len(colliders))
    if name in ('peace_center','hughes_main_library','childrens_museum_upstate','upcountry_history_museum','sigal_music_museum','greenville_county_museum_of_art'):assert 50000<=triangles<=150000 and len(colliders)==4,(name,'civic hero/collision budget',triangles,len(colliders))
    if name=='kgmu_terminal':assert 50000<=triangles<=150000 and len(colliders)==4,(name,'terminal budget',triangles,len(colliders))
    if name in ['kgmu_hangar','kgmu_hangar_large']:assert 5000<=triangles<=30000 and len(colliders)==5,(name,'hangar module budget',triangles,len(colliders))
    if name in ['airport_windsock','runway_edge_light','taxiway_edge_light']:
        assert 1000<=triangles<=10000 and any(n.get('name')=='light' for n in doc['nodes']),(name,'prop budget/light marker')
    if name=='fluor_field':
        assert 50000<=triangles<=150000 and len(colliders)==3,(name,'hero/collision budget',triangles,len(colliders))
        field=next(n for n in doc['nodes'] if n.get('name')=='field-colonly');pr=doc['meshes'][field['mesh']]['primitives'][0];fp=accessor(doc,buf,pr['attributes']['POSITION'])
        assert max(abs(p[1]) for p in fp)<1e-6,(name,'field is not flat at origin')
    storefront_b=name.startswith('storefront_') and doc.get('extras',{}).get('storefront_revision')=='b'
    selectable=doc.get('extras',{}).get('neighborhood_selectable',{})
    hyatt_glass=name in ('hyatt_regency','hyatt_regency_lod1') and doc.get('extras',{}).get('hyatt_revision')=='c'
    if name == 'greenlink_bus' and len(doc['materials']) == 2:
        # Content applies the night material per mesh. Glass must be a separate
        # skinned batch or the override will make the whole vehicle translucent.
        paint, glass = doc['materials']
        assert paint.get('alphaMode', 'OPAQUE') == 'OPAQUE'
        assert glass['alphaMode'] == 'BLEND' and glass['doubleSided']
        assert 0 < glass['pbrMetallicRoughness']['baseColorFactor'][3] < 1
        assert paint['emissiveTexture'] == glass['emissiveTexture']
        parts = [n for n in doc['nodes'] if 'mesh' in n]
        assert len(parts) == 2 and all(n['skin'] == 0 for n in parts)
        for n in parts:
            surface, = doc['meshes'][n['mesh']]['primitives']
            assert surface['material'] == int(n['name'].endswith('_glazing'))
            assert {'JOINTS_0', 'WEIGHTS_0', 'TANGENT'} <= surface['attributes'].keys()
        assert {n['name'] for n in parts} == {'greenlink_bus', 'greenlink_bus_glazing'}
    else:
        assert len(doc['materials'])==(2 if hyatt_glass else 1+len(selectable) if selectable else 3 if storefront_b or doc.get('extras',{}).get('falls_revision') in ['3','3b'] else 1)
    if hyatt_glass:
        glass=doc['materials'][1];pbr=glass['pbrMetallicRoughness']
        assert glass['alphaMode']=='BLEND' and glass['doubleSided']
        assert pbr=={'baseColorFactor':[.48,.70,.74,.35],'roughnessFactor':.05,'metallicFactor':0}
        glass_mesh=next(n['mesh'] for n in doc['nodes'] if n.get('name')=='atrium_glass')
        assert all(p['material']==int(i==glass_mesh) for i,m in enumerate(doc['meshes']) for p in m['primitives'])
    if storefront_b:
        assert all(any(n.get('name')==key and 'mesh' in n for n in doc['nodes']) for key in ['sign','awning'])
        assert 'KHR_materials_unlit' in doc['materials'][1].get('extensions',{})
    textures=[]
    for im in doc['images']:
        assert 'uri' in im and 'bufferView' not in im,(name,'embedded image')
        p=(path.parent/unquote(im['uri'])).resolve();assert p.parent==path.parent.resolve(),(name,'external path escapes delivery folder')
        data=p.read_bytes();assert data[:8]==b'\x89PNG\r\n\x1a\n'
        textures.append({'file':str(p.relative_to(ROOT)),'size':list(struct.unpack('>II',data[16:24])),'sha256':hashlib.sha256(data).hexdigest()})
    emissive=doc['materials'][0].get('emissiveTexture')
    assert len(textures)==((4 if emissive else 3)+len(selectable) if selectable else 10 if doc.get('extras',{}).get('falls_revision') in ['3','3b'] else 6 if storefront_b else 4 if emissive else 3)
    if emissive:
        image=doc['images'][doc['textures'][emissive['index']]['source']]['uri']
        assert image.endswith('_emissive.png') and doc['materials'][0]['emissiveFactor']==[1,1,1]
    if name=='axis_probe':
        assert all(abs(hi[i]-lo[i]-1)<1e-5 for i in range(3))
        assert front and all(abs(v[2]+.5)<1e-5 for v in front),(name,'red front face wrong')
        assert len(colliders)==1
    if name=='hammock':
        aa=next(n for n in doc['nodes'] if n.get('name')=='attach_a')['translation'];bb=next(n for n in doc['nodes'] if n.get('name')=='attach_b')['translation']
        assert abs(math.dist(aa,bb)-4)<1e-5 and len(colliders)==1,(name,'hammock anchors/collision')
        assert 1000<=triangles<=10000 and doc['materials'][0]['doubleSided'],(name,'hammock budget/material')
    if name=='unity_park_playground':
        assert 50000<=triangles<=150000 and len(colliders)==4,(name,'playscape budget/collision',triangles,len(colliders))
    if name=='unity_park_splash_pad':
        assert 50000<=triangles<=150000 and len(colliders)==1,(name,'splash budget/collision',triangles,len(colliders))
        assert sum(n.get('name','').startswith('jet_') for n in doc['nodes'])==42,(name,'jet anchors')
        water=next(n for n in doc['nodes'] if n.get('name')=='water_jets');assert water['mesh'] not in colliders
    if name=='unity_park_observation_tower':
        assert 50000<=triangles<=150000 and abs(hi[1]-38.1)<.001,(name,'tower budget/height')
        deck=next(n for n in doc['nodes'] if n.get('name')=='observation_deck-colonly');pr=doc['meshes'][deck['mesh']]['primitives'][0]
        assert all(abs(p[1]-30.18)<.001 for p in accessor(doc,buf,pr['attributes']['POSITION'])),(name,'observation height')
    if name=='rusty_the_rabbit':
        assert 50000<=triangles<=150000 and abs(hi[1]-3.7)<.001,(name,'sculpture budget/height',triangles,hi[1])
    if name=='trail_edge_line':
        assert not colliders and doc['materials'][0].get('alphaMode')=='MASK' and doc['materials'][0]['doubleSided']
    if path.parent.name=='foliage':
        assert colors,(name,'missing wind colors')
        mat=doc['materials'][0];assert mat['alphaMode']=='MASK' and mat['doubleSided']
        tree=any(name.startswith(s) for s in ['willow_oak','southern_magnolia','loblolly_pine','crepe_myrtle','red_maple','dogwood'])
        bare=bool(doc.get('extras',{}).get('winter_bare'))
        assert (500<=triangles<=9000 if bare else 2500<=triangles<=4000 if name.endswith('_lod1') else 8000<=triangles<=20000) if tree else triangles<600,(name,'foliage budget',triangles)
        if tree:assert len(colliders)==1
        else:assert not colliders
    if path.parent.name in ('rider','npc'):
        component_counts={n['name']:sum(doc['accessors'][p['indices']]['count']//3 for p in doc['meshes'][n['mesh']]['primitives']) for n in doc['nodes'] if 'mesh' in n}
        library=any(n.startswith('outfit_') for n in component_counts)
        if library:
            expected_components={'body'}|{'face_'+v for v in ['oval','round','angular']}|{'hair_'+v for v in ['crop','curls','ponytail','bob','long','bald','cap']}|{'outfit_'+v for v in ['casual','cycling','hoodie','business','sundress','uniform']}
            assert expected_components==set(component_counts),(name,'variant selectors')
            active=component_counts['body']+sum(max(v for k,v in component_counts.items() if k.startswith(pre)) for pre in ['face_','hair_','outfit_'])
            assert (7000<=active<=8200 if name.endswith('_lod1') else 25000<=active<=40000),(name,'visible combination budget',active)
            extra={'max_visible_triangles':active,'component_triangles':component_counts}
            if name in ('child','child_lod1'):assert 1.16<hi[1]<1.28,(name,'child height',hi[1])
        else:assert (7000<=triangles<=8200 if name.endswith('_lod1') else 25000<=triangles<=40000),(name,'rider budget',triangles)
        bones={doc['nodes'][j]['name'] for skin in doc.get('skins',[]) for j in skin['joints']}
        required={'hips','spine','neck','head'}|{b+'.'+side for b in ['upper_arm','forearm','hand','thigh','shin','foot','toe'] for side in ['L','R']}
        assert required<=bones,(name,'missing rig bones',required-bones)
        expected={'idle','walk','talk','sit','wave'} if path.parent.name=='npc' else {'idle','walk','run','sprint','jump','pedal','coast','skate','fly','sit','lie'}
        if path.parent.name=='npc':
            assert colors and any(n.get('name')=='body' for n in doc['nodes']),(name,'body/tint mask missing')
            assert doc['materials'][0]['name']=='npc_atlas'
            assert min(c[0] for c in colors)<.01 and max(c[0] for c in colors)>.99,(name,'tint range')
            if library:
                for channel in range(3):assert min(c[channel] for c in colors)<.01 and max(c[channel] for c in colors)>.99,(name,'RGB palette mask',channel)
        life_extensions=doc.get('extras',{}).get('life_animation_extensions',{})
        assert set(life_extensions)<={'glide','swim','tread','climb_out','dive'},(name,'unknown life animation extension')
        expected|=set(life_extensions)
        assert {a['name'] for a in doc.get('animations',[])}==expected,(name,'clip set')
        for a in doc['animations']:
            for sampler in a['samplers']:
                times=accessor(doc,buf,sampler['input']);values=accessor(doc,buf,sampler['output'])
                assert all(x[0]<y[0] for x,y in zip(times,times[1:]))
                assert all(math.isfinite(v) for value in values for v in value)
                if life_extensions.get(a['name'],{}).get('loop',True):assert max(abs(x-y) for x,y in zip(values[0],values[-1]))<2e-4,(name,a['name'],'loop seam')
    if path.parent.name=='vehicles':
        glider=name.removesuffix('_lod1') in ('paraglider','paraglider_swamp_rabbit')
        road=name.removesuffix('_lod1') in ('bike','ebike','road_bike')
        ambient=name.removesuffix('_lod1') in ('sedan','small_suv','pickup','delivery_van')
        assert ((1000<=triangles<=6500 if name.endswith('_lod1') else 20000<=triangles<=60000) if glider or road else (1000<=triangles<=5000 if name.endswith('_lod1') else 8000<=triangles<=15000) if ambient else 20000<=triangles<=60000),(name,'vehicle budget',triangles)
        bones={doc['nodes'][j]['name'] for skin in doc.get('skins',[]) for j in skin['joints']}
        if glider:required={'wing_root','brake_L','brake_R'}
        elif road:required={'wheel_front','wheel_rear','crank','handlebar'}
        elif ambient:required={'chassis','steer_front_L','steer_front_R','wheel_front_L','wheel_front_R','wheel_rear_L','wheel_rear_R'}
        elif name in ('bike','ebike','skates'):required={'wheel_front','wheel_rear','crank','handlebar'}
        elif name=='trishaw':required={'wheel_L','wheel_R','wheel_rear','crank','handlebar'}
        elif name=='jetpack':required={'mount','thruster.L','thruster.R'}
        elif name=='greenlink_bus':required={'chassis','steer_front_L','steer_front_R','wheel_front_L','wheel_front_R','wheel_rear_L','wheel_rear_R','door_front','door_rear'}
        else:required={'prop','gear_nose','gear_L','gear_R','aileron_L','aileron_R','elevator','rudder','flap_L','flap_R'}
        assert required<=bones,(name,'missing vehicle bones',required-bones)
    return {'asset':str(path.relative_to(ROOT)),'sha256':hashlib.sha256(path.read_bytes()).hexdigest(),**extra,
        'triangles':triangles,'bounds_m':[lo,hi],'textures':textures,'colliders':len(colliders),
        'checks':'PASS: real GLB indices/finite geometry/UVs, ground origin, -Z witness, external PNG dependencies and sizes, PBR material contract, skin weights; probe scale/front face; foliage budget/mask/wind/collision'}
if __name__=='__main__':
    import sys
    paths=[Path(p).resolve() for p in sys.argv[1:]] or sorted(MODELS.rglob('*.glb'))
    print(json.dumps([validate(p) for p in paths],indent=2))
