"""Second asset batch: modular facades, park terrain, cafe and bronze props."""
from pathlib import Path
import math
import random
import sys

import bpy
from mathutils import Vector

sys.path.insert(0,str(Path(__file__).resolve().parent))
import build_assets as B
from palette import uv


def export(asset,metadata):
    name=asset.split('/')[-1]
    return B.export(asset,metadata=metadata,
        command=f'blender -b --factory-startup --python blender/build_world_assets.py -- {name}')


def window(x,y,z,width,height,trim='ivory'):
    B.box('window_glass',(x,y,z),(width,.045,height),'river_deep')
    for dx in [-width/2,width/2]:
        B.box('window_jamb',(x+dx,y+.03,z),(.09,.09,height+.15),trim)
    for dz in [-height/2,height/2]:
        B.box('window_lintel',(x,y+.03,z+dz),(width+.18,.12,.09),trim)
    B.box('window_mullion',(x,y+.06,z),(.045,.06,height),'steel')
    B.box('window_sill',(x,y+.12,z-height/2-.06),(width+.27,.27,.10),trim)


def storefront(kind,upper=1,alt=False):
    B.reset()
    width=4 if kind=='1w' else 8
    depth=8
    height=3*(upper+1)
    wall='ivory' if alt else ('brick' if upper==1 else 'sandstone')
    trim='forest' if alt else ('ivory' if upper==1 else 'teal_dark')
    B.box('building_shell',(0,0,height/2),(width,depth,height),wall)
    B.box('base_course',(0,0,.22),(width+.08,depth+.08,.44),'warm_gray')
    B.box('roof',(0,0,height+.07),(width-.16,depth-.16,.14),'roof_dark')
    B.box('cornice',(0,0,height-.13),(width+.22,depth+.22,.24),trim)
    B.box('floor_band',(0,0,3.08),(width+.09,depth+.09,.17),trim)

    def facade():
        y=depth/2+.035
        bays=1 if kind=='1w' else 2
        centers=[0] if bays==1 else [-2,2]
        for level in range(upper):
            for x in centers: window(x,y,4.55+3*level,1.50,1.80,trim)
        doorx=-.85 if width==4 else -2.65
        B.box('shop_door',(doorx,y+.035,1.2),(.96,.07,2.4),'teal_dark')
        B.box('door_glass',(doorx,y+.081,1.51),(.75,.035,1.43),'river')
        B.box('door_handle',(doorx+.31,y+.12,1.08),(.055,.065,.34),'gold')
        glassx=.70 if width==4 else .75
        glasswidth=1.6 if width==4 else 4.2
        window(glassx,y,1.36,glasswidth,1.90,trim)
        B.box('signboard',(0,y+.10,2.79),(width-.42,.13,.43),'teal_dark' if upper==1 else 'berry')
        # A neutral in-world sign treatment; text can be supplied by Godot.
        B.box('sign_stripe',(0,y+.18,2.79),(width*.52,.025,.055),'gold')
        awning=B.box('awning',(0,y+.48,2.50),(width-.22,1.02,.13),'teal' if upper==1 else 'coral')
        awning.rotation_euler.x=math.radians(9)
        B.box('awning_valance',(0,y+.96,2.36),(width-.22,.045,.19),'cream')
        for x in [-width/2+.16,width/2-.16]:
            B.box('pilaster',(x,y+.09,1.51),(.22,.22,3.02),trim)

    start=len(B.PIECES)
    facade()
    if kind=='corner':
        # Duplicate a second complete facade, facing local +X / Godot +X.
        original=list(B.PIECES[start:])
        for obj in original:
            copy=obj.copy();copy.data=obj.data.copy()
            bpy.context.collection.objects.link(copy)
            x,y,z=obj.location
            copy.location=(y,-x,z)
            copy.rotation_euler=obj.rotation_euler.copy()
            copy.rotation_euler.z-=math.pi/2
            B.PIECES.append(copy)
    B.join_meshes('storefront_'+kind)
    name=f'storefront_{kind}'+('_3f' if upper==3 else '')+('_alt' if alt else '')
    return export('buildings/'+name,{'footprint_m':[width,depth],
        'height_m':height,'upper_floors':upper,'total_floors':upper+1,
        'front_godot':'-Z','corner_second_front_godot':'+X' if kind=='corner' else None,
        'snap_grid_m':1,'origin':'footprint center, ground level',
        'facade_projection_m':1,'wall_palette':wall,
        'collision':'Generate simple building-shell box, excluding awning projection'})


def falls_park():
    B.reset()
    rng=random.Random(741)
    # Shared bridge origin, with the eight-meter drop on its open concave side.
    profile=[(-40,-.5),(-32,-.5),(-29,-2.2),(-25,-2.2),(-22,-4.4),
             (-19,-4.4),(-16,-6.5),(-13,-6.5),(-10,-8.5),(40,-8.5)]
    def river_z(y):
        for (a,za),(b,zb) in zip(profile,profile[1:]):
            if a<=y<=b:return za+(zb-za)*(y-a)/(b-a)
        return profile[0][1] if y<profile[0][0] else profile[-1][1]
    def river_width(y):
        return 10+8*max(0,min(1,(y+24)/30))
    # Sloped banks, rather than vertical-sided flat green plates.
    ys=list(range(-40,41,4))
    fractions=[i/12 for i in range(13)]
    for sign in [-1,1]:
        verts=[]
        for y in ys:
            edge=river_width(y)+1
            for f in fractions:
                x=sign*(edge+(62-edge)*f)
                flat=.15*math.sin(y*.12)+.15*math.cos(x*.15)
                blend=min(1,f/.28)
                z=(river_z(y)-.65)*(1-blend)+flat*blend
                if sign<0:
                    distance=math.hypot(x+42,y-15)
                    if distance<17:
                        bowl=-1.1+1.45*(min(distance,16)/16)**1.5
                        z=min(z,bowl-.55)
                verts.append((x,y,z))
        faces=[]
        width=len(fractions)
        for j in range(len(ys)-1):
            for i in range(width-1):
                a=j*width+i;b=a+1;c=b+width;d=a+width
                faces.extend([(a,b,c),(a,c,d)] if sign>0 else [(a,c,b),(a,d,c)])
        B.mesh('sloping_lawn',verts,faces,'grass')
        # Curving two-level stone bank retaining walls, with lawn above.
        for j in range(8):
            y=-32+j*8
            x=sign*(river_width(y)+9)
            z=-.5+.1*math.sin(y*.12)
            B.box('stone_terrace_wall',(x,y,z-.45),(1.1,8.1,.9),'warm_gray')
            B.box('stone_wall_cap',(x,y,z+.025),(1.3,8.1,.12),'concrete')
        # Chunky granite outcrops at varied elevations frame the actual cascade.
        for j in range(8):
            y=-34+j*4.6
            x=sign*(river_width(y)-1+rng.uniform(-1,2))
            z=river_z(y)+rng.uniform(-.4,.2)
            B.ico('granite_outcrop',(x,y,z),(3.5+rng.random()*2,3+rng.random()*2,1.8+rng.random()*2),'warm_gray',subdivisions=1)
    # The amphitheater is a shallow grass bowl with low concentric stone risers.
    center=(-42,15)
    rings=[(0,-1.10),(4,-.95),(8,-.60),(12,-.15),(16,.35)]
    for (r0,z0),(r1,z1) in zip(rings,rings[1:]):
        for i in range(24):
            a0=2*math.pi*i/24;a1=2*math.pi*(i+1)/24
            verts=[(center[0]+r*math.cos(a),center[1]+r*math.sin(a),z)
                   for r,z in [(r0,z0),(r1,z1)] for a in [a0,a1]]
            faces=[(0,2,3),(0,3,1)] if r0 else [(0,2,3)]
            B.mesh('amphitheater_lawn',verts,faces,'meadow')
            if r1 in [8,12,16] and i<18:
                a=(center[0]+r1*math.cos(a0),center[1]+r1*math.sin(a0),z1)
                b=(center[0]+r1*math.cos(a1),center[1]+r1*math.sin(a1),z1)
                B.rod('bowl_stone_riser',a,b,.10,'sandstone',vertices=4)
    for y0,z0 in profile[:-1]:
        for x in [-7,6]:
            if -32<=y0<=-13:
                B.ico('cascade_granite_shelf',(x,y0, z0-.4),(4.3,2.2,1.1),'slate')
    # Riverbed follows the falls and widens to an open lower pool.
    for (y0,z0),(y1,z1) in zip(profile,profile[1:]):
        w0=river_width(y0)+1;w1=river_width(y1)+1
        B.mesh('riverbed',[(-w0,y0,z0-.5),(w0,y0,z0-.5),(w1,y1,z1-.5),(-w1,y1,z1-.5)],[(0,1,2,3)],'slate')
    land=B.join_meshes('falls_park_terrain')
    land['note']='Shaped banks, eight-meter cascade and shallow lawn bowl; shared bridge origin.'
    B.PIECES.clear()
    for (y0,z0),(y1,z1) in zip(profile,profile[1:]):
        w0=river_width(y0);w1=river_width(y1)
        verts=[(-w0,y0,z0+.06),(w0,y0,z0+.06),(w1,y1,z1+.06),(-w1,y1,z1+.06)]
        B.mesh('cascade',verts,[(0,1,2,3)],'river_light' if z0!=z1 else 'river')
        if z0!=z1:
            B.box('foam_line',(0,y1+.2,z1+.10),(w1*2,.8,.07),'foam')
            for x in [-7,-3,2,6]:
                B.rod('falling_water_ribbon',(x,y0,z0+.12),(x,y1,z1+.12),.075,'foam',vertices=4)
    water=B.join_meshes('water')
    water['shader_swap_target']=True
    return export('landmarks/falls_park',{'footprint_m':[124,80],
        'origin':'same origin and heading as liberty_bridge; bank tops near Godot Y=0',
        'water_node':'water','water_drop_m':8.0,'upper_water_godot_y_m':-.44,'lower_water_godot_y_m':-8.44,
        'water_flow_godot':'-Z; falls on the bridge concave side (+Z)',
        'surface_caveat':'Stylized terraces, not a surveyed terrain model; suppress overlapping procedural river/building patches.',
        'collision':'Concave terrain mesh only; do not make water solid'})


def text_mesh(body,pos,size,color):
    data=bpy.data.curves.new('sign_lettering','FONT')
    data.body=body;data.align_x='CENTER';data.size=size;data.extrude=0;data.resolution_u=1
    obj=bpy.data.objects.new('sign_lettering',data)
    bpy.context.collection.objects.link(obj)
    obj.location=pos;obj.rotation_euler=(math.pi/2,0,math.pi)
    bpy.ops.object.select_all(action='DESELECT')
    obj.select_set(True);bpy.context.view_layer.objects.active=obj
    bpy.ops.object.convert(target='MESH')
    return B.finish(bpy.context.object,'sign_lettering',color)


def picnic(x,y):
    B.box('picnic_top',(x,y,.76),(2.1,.83,.10),'wood_light')
    for dy in [-.66,.66]:
        B.box('picnic_bench',(x,y+dy,.43),(2.1,.25,.08),'wood')
    for dx in [-.67,.67]:
        for sign in [-1,1]:
            B.rod('picnic_leg',(x+dx,y+sign*.61,.08),(x+dx,y+sign*.19,.72),.05,'steel',vertices=4)


def swamp_rabbit_cafe():
    B.reset()
    B.box('brick_grocery',(0,-3,2.6),(20,14,5.2),'brick')
    B.box('roof',(0,-3,5.25),(20.3,14.3,.24),'roof_dark')
    B.box('parapet',(0,4,5.22),(20.4,.25,.70),'brick_dark')
    B.box('trail_patio',(0,9,.06),(25,10,.12),'sand')
    B.box('entrance',(1,4.07,1.45),(1.8,.16,2.9),'gold')
    B.box('entrance_glass',(1,4.17,1.73),(1.46,.07,1.68),'river_deep')
    B.box('door_handle',(1.63,4.24,1.3),(.06,.06,.38),'ivory')
    B.box('serving_window',(-3.2,4.075,1.8),(3.8,.14,1.7),'navy')
    B.box('pickup_counter',(-3.2,4.68,1.02),(4.4,1.30,.15),'wood_light')
    for x in [-7.0,5.0,8.0]: window(x,4.1,1.86,2.1,1.9,'wood_light')
    B.box('sign_board',(0,4.14,4.33),(18.8,.15,1.14),'brick_dark')
    text_mesh('CAFE & GROCERY',(0,4.24,4.05),.86,'ivory')
    B.box('porch_canopy',(0,5.40,3.48),(20,3.0,.17),'wood')
    for x in [-9,-5,5,9]:
        B.box('porch_post',(x,6.68,1.75),(.16,.16,3.5),'wood')
    for x in [-7,0,7]:
        picnic(x,10)
    for x in [-10.7,10.7]:
        B.box('planter',(x,6.8,.4),(1,1.2,.8),'wood')
        B.ico('plant',(x,6.8,1.17),(.63,.69,.65),'leaf')
    for i in range(5):
        x=-4+i*1.2
        B.rod('bike_rack_left',(x,13,.05),(x,13,.8),.034,'teal',vertices=6)
        B.rod('bike_rack_top',(x,13,.8),(x+.55,13,.8),.034,'teal',vertices=6)
        B.rod('bike_rack_right',(x+.55,13,.8),(x+.55,13,.05),.034,'teal',vertices=6)
    # The roof bicycle silhouette is a distinctive landmark detail.
    for x in [-1.6,1.6]:
        bpy.ops.mesh.primitive_torus_add(major_segments=16,minor_segments=4,
            major_radius=.73,minor_radius=.055,location=(x,3.85,6.45),rotation=(math.pi/2,0,0))
        B.finish(bpy.context.object,'roof_bicycle_wheel','flower_red')
    for a,b in [((-1.6,3.85,6.45),(0,3.85,6.30)),((0,3.85,6.30),(-.6,3.85,7.4)),
                ((-.6,3.85,7.4),(-1.6,3.85,6.45)),((-.6,3.85,7.4),(1,3.85,7.4)),
                ((1,3.85,7.4),(0,3.85,6.30)),((1,3.85,7.4),(1.6,3.85,6.45)),
                ((1,3.85,7.4),(1.15,3.85,7.8)),((.85,3.85,7.8),(1.5,3.85,7.8)),
                ((-.6,3.85,7.4),(-.7,3.85,7.65)),((-1,3.85,7.65),(-.35,3.85,7.65))]:
        B.rod('roof_bicycle_frame',a,b,.045,'flower_red',vertices=6)
    B.join_meshes('swamp_rabbit_cafe')
    # Center complete footprint (building and patio) around the asset origin.
    obj=bpy.context.object
    for vertex in obj.data.vertices: vertex.co.y-=2
    return export('landmarks/swamp_rabbit_cafe',{'footprint_m':[25,24],
        'front_godot':'-Z','door_godot_m':[1,0,-2.2],
        'counter_interaction_godot_m':[-3.2,1,-3.6],
        'references':['https://www.swamprabbitcafe.com/ourstory','https://www.swamprabbitcafe.com/visit/'],
        'scale_note':'Stylized building and patio; dimensions approximate, not surveyed',
        'collision':'Building shell only; keep patio and counter approach clear'})


def statue(name):
    B.reset()
    bronze='bronze'
    B.box('plinth',(0,0,.16),(1.05,.95,.32),'warm_gray')
    B.box('plaque',(0,.484,.18),(.50,.02,.17),'gold_dark')
    z=.32
    for sign in [-1,1]:
        x=sign*.14
        B.box('shoe',(x,.075,z+.08),(.19,.33,.16),bronze)
        B.rod('trousers',(x,0,z+.13),(x,0,z+.92),.11,bronze,vertices=6,radius2=.13)
    B.box('suit',(0,0,z+1.17),(.48,.28,.58),bronze,bevel=.03)
    B.rod('neck',(0,0,z+1.42),(0,0,z+1.54),.075,bronze,vertices=6)
    B.ico('head',(0,.02,z+1.68),(.15,.14,.20),bronze,subdivisions=1)
    B.ico('nose',(0,.151,z+1.67),(.039,.05,.044),bronze)
    for sign in [-1,1]:
        shoulder=(sign*.27,0,z+1.37)
        elbow=(sign*.33,.03,z+1.13)
        wrist=(sign*.19,.20,z+1.05)
        if name=='statue_max_heller' and sign<0:
            elbow=(-.40,.11,z+1.15);wrist=(-.52,.26,z+1.29)
        B.rod('jacket_sleeve',shoulder,elbow,.085,bronze,vertices=6)
        B.rod('forearm',elbow,wrist,.069,bronze,vertices=6)
        B.ico('hand',wrist,(.064,.07,.08),bronze)
    if name=='statue_max_heller':
        # Simplified glasses, jacket lapels and an open greeting gesture.
        for x in [-.062,.062]:
            B.box('glasses',(x,.141,z+1.73),(.083,.018,.055),'rust_dark')
        B.box('tie',(0,.151,z+1.25),(.06,.026,.27),'rust_dark')
    B.join_meshes(name)
    return export('props/'+name,{'height_m':2.20,'footprint_m':[1.05,.95],
        'front_godot':'-Z','likeness':'Stylized proxy, not a portrait-level likeness',
        'references':['https://storymaps.arcgis.com/stories/a7d64b2605374b3c9cb292a5c0a901f0'] if name=='statue_max_heller' else []})


if __name__=='__main__':
    args=sys.argv[sys.argv.index('--')+1:] if '--' in sys.argv else ['storefronts']
    for name in args:
        if name=='storefronts':
            for kind in ['1w','2w','corner']:
                for upper in [1,3]: storefront(kind,upper)
        elif name.startswith('storefront_'):
            suffix=name.removeprefix('storefront_');alt=suffix.endswith('_alt')
            suffix=suffix.removesuffix('_alt');upper=3 if suffix.endswith('_3f') else 1
            storefront(suffix.removesuffix('_3f'),upper,alt)
        elif name=='falls_park': falls_park()
        elif name=='swamp_rabbit_cafe': swamp_rabbit_cafe()
        elif name.startswith('statue_'): statue(name)
        else: raise ValueError(name)
