"""Final v1 hero landmarks and modular architecture; authored geometry."""
from pathlib import Path
import math
import sys
import bpy
from mathutils import Vector
sys.path.insert(0,str(Path(__file__).resolve().parent))
import build_assets as B
from build_world_assets import text_mesh,window


def save(category,name,metadata):
    return B.export(category+'/'+name,metadata=metadata,command=
        f'blender -b --factory-startup --python blender/build_expansion_assets.py -- {name}')


def clock_face(center,radius,rotation=0):
    start=len(B.PIECES)
    x,y,z=center
    B.rod('clock_rim',(x,y-.035,z),(x,y+.035,z),radius*1.10,'sandstone',vertices=16)
    B.rod('clock_face',(x,y+.035,z),(x,y+.075,z),radius,'ivory',vertices=16)
    for i in range(12):
        a=i*math.pi/6
        mark=B.box('hour_mark',(x+radius*.81*math.sin(a),y+.087,z+radius*.81*math.cos(a)),(.075,.025,.15),'navy')
        mark.rotation_euler.y=a
    B.rod('minute_hand',(x,y+.11,z),(x-radius*.53,y+.11,z+radius*.53),.038,'navy',vertices=4)
    B.rod('hour_hand',(x,y+.12,z),(x+radius*.36,y+.12,z-.26*radius),.045,'navy',vertices=4)
    if rotation:
        for obj in B.PIECES[start:]:
            obj.location=Vector((math.cos(rotation)*obj.location.x-math.sin(rotation)*obj.location.y,
                                 math.sin(rotation)*obj.location.x+math.cos(rotation)*obj.location.y,obj.location.z))
            obj.rotation_euler.z+=rotation


def arch_window(x,y,z,width,height,color='river_deep',trim='ivory'):
    r=width/2;spring=z+height-r
    verts=[(x-r,y,z),(x+r,y,z),(x+r,y,spring)]
    verts += [(x+r*math.cos(a),y,spring+r*math.sin(a)) for a in [math.pi*i/10 for i in range(1,11)]]
    B.mesh('arched_recess',verts,[tuple(range(len(verts)))],color)
    for sign in [-1,1]:B.rod('arch_jamb',(x+sign*r,y+.025,z),(x+sign*r,y+.025,spring),.065,trim,vertices=4)
    for i in range(10):
        a=i*math.pi/10;b=(i+1)*math.pi/10
        B.rod('arch_trim',(x+r*math.cos(a),y+.025,spring+r*math.sin(a)),
              (x+r*math.cos(b),y+.025,spring+r*math.sin(b)),.065,trim,vertices=4)


def hip_roof(name,cx,cy,z,width,depth,rise,color='roof'):
    verts=[(cx-width/2,cy-depth/2,z),(cx+width/2,cy-depth/2,z),
           (cx+width/2,cy+depth/2,z),(cx-width/2,cy+depth/2,z),(cx,cy,z+rise)]
    B.mesh(name,verts,[(0,1,4),(1,2,4),(2,3,4),(3,0,4),(3,2,1,0)],color)


def unity_bridge(name):
    B.reset();west=name.endswith('_west');length=28 if west else 48;width=4
    n=24
    def deck(x):return -.55*(x/(length/2))**2
    for i in range(n):
        x0=-length/2+i*length/n;x1=x0+length/n
        verts=[(x,y,deck(x)+z) for z in [-.20,0] for x in [x0,x1] for y in [-2,2]]
        B.mesh('timber_deck',verts,[(4,6,7,5),(0,1,3,2),(0,4,5,1),(2,3,7,6),(0,2,6,4),(1,5,7,3)],'wood_light')
        for side in [-2.1,2.1]:
            B.rod('top_rail',(x0,side,deck(x0)+1.25),(x1,side,deck(x1)+1.25),.065,'rust',vertices=6)
            B.rod('deck_girder',(x0,side,deck(x0)-.28),(x1,side,deck(x1)-.28),.11,'rust_dark',vertices=6)
            if i%2==0:
                B.rod('railing_post',(x0,side,deck(x0)),(x0,side,deck(x0)+1.25),.04,'rust',vertices=6)
            for z in [.3,.6,.9]:B.rod('guard_wire',(x0,side,deck(x0)+z),(x1,side,deck(x1)+z),.01,'steel',vertices=4)
    if west:
        for side in [-2.14,2.14]:
            for i in range(8):
                x0=-length/2+i*length/8;x1=x0+length/8
                B.rod('truss_diagonal',(x0,side,deck(x0)),(x1,side,deck(x1)+1.25),.07,'rust',vertices=6)
    else:
        for x in [-15,15]:
            for side in [-2.65,2.65]:B.box('portal_post',(x,side,3.9),(.44,.44,12.2),'rust')
            B.box('portal_crossbeam',(x,0,9.1),(.40,5.7,.35),'rust')
            for side in [-1,1]: B.rod('portal_chevron',(x,side*2.65,9.5),(x,0,8.5),.16,'rust',vertices=4)
        for side in [-2.65,2.65]:
            for i in range(24):
                x0=-15+i*30/24;x1=x0+30/24
                z0=2.1+7.4*(x0/15)**2;z1=2.1+7.4*(x1/15)**2
                B.rod('suspension_cable',(x0,side,z0),(x1,side,z1),.05,'steel',vertices=6)
                if i%2==0:B.rod('hanger',(x0,side,z0),(x0,side/2.65*2.1,deck(x0)+.12),.024,'steel',vertices=4)
            for sign in [-1,1]:B.rod('backstay',(sign*15,side,9.5),(sign*24,side,deck(24)),.05,'steel',vertices=6)
    B.join_meshes(name+'_visual');B.PIECES.clear()
    verts=[(x,y,deck(x)) for x in [-length/2+i*length/n for i in range(n+1)] for y in [-2,2]]
    B.mesh('deck-colonly',verts,[(2*i,2*i+2,2*i+3,2*i+1) for i in range(n)],'wood_light')
    return save('landmarks',name,{'span_axis':'X','length_m':length,'deck_width_m':4,
        'origin':'deck midpoint at Y=0; endpoints Y=-0.55 in Godot',
        'collision':'deck-colonly continuous curved walkable surface',
        'reference':'https://www.greenvillesc.gov/1875/Trails-Bridges',
        'style_note':'Auro-inspired suspension bridge' if not west else 'Spinks-inspired simple trail bridge; approximate dimensions'})


def honor_tower():
    B.reset();height=38.1;deck_z=30.18
    B.rod('plaza',(0,0,-.12),(0,0,0),8,'sandstone',vertices=24)
    B.box('glass_elevator',(0,0,deck_z/2),(1.65,1.65,deck_z),'river_deep')
    for x in [-.86,.86]:
        for y in [-.86,.86]:B.rod('elevator_frame',(x,y,0),(x,y,deck_z),.045,'silver',vertices=4)
    def point(a,z):
        r=3.7+.5*math.sin(math.pi*z/height)
        twist=z/height*math.pi*.60
        return Vector((r*math.cos(a+twist),r*math.sin(a+twist),z))
    for corner in range(6):
        a=corner*math.pi/3
        for j in range(12):B.rod('twisting_rib',point(a,j*height/12),point(a,(j+1)*height/12),.10,'rust_dark',vertices=6)
    # Horizontal copper-toned louvers trace the changing hexagonal section.
    for j in range(90):
        z=.5+j*(height-.6)/90
        if deck_z<z<deck_z+2.2:continue
        for corner in range(6):
            a=corner*math.pi/3
            B.rod('louver',point(a,z),point(a+math.pi/3,z),.058,'rust_light' if j%3 else 'rust',vertices=4)
    # Visible helical stair ribbon, simplified rather than modeled as an interior.
    for j in range(96):
        a=j*math.pi*8/96;z=deck_z*j/96
        center=(2.1*math.cos(a),2.1*math.sin(a),z)
        step=B.box('stair_tread',center,(1.35,.63,.13),'steel')
        step.rotation_euler.z=a
    B.rod('observation_floor',(0,0,deck_z-.25),(0,0,deck_z),3.9,'warm_gray',vertices=24)
    for j in range(24):
        a=j*math.pi/12;b=(j+1)*math.pi/12
        B.rod('deck_rail',(3.8*math.cos(a),3.8*math.sin(a),deck_z+1.2),(3.8*math.cos(b),3.8*math.sin(b),deck_z+1.2),.04,'silver',vertices=4)
        B.rod('deck_post',(3.8*math.cos(a),3.8*math.sin(a),deck_z),(3.8*math.cos(a),3.8*math.sin(a),deck_z+1.2),.03,'silver',vertices=4)
    B.rod('tower_cap',(0,0,height-.1),(0,0,height),3.8,'rust_dark',vertices=6)
    B.join_meshes('honor_tower_visual');B.PIECES.clear()
    verts=[(3.8*math.cos(j*math.pi/12),3.8*math.sin(j*math.pi/12),deck_z) for j in range(24)]
    B.mesh('observation_deck-colonly',verts,[tuple(range(24))],'warm_gray')
    return save('landmarks','unity_park_observation_tower',{'height_m':height,'observation_deck_godot_y_m':deck_z,
        'viewpoint_godot_m':[2,deck_z,0],'footprint_m':[16,16],
        'collision':'Top deck only; exterior stair ribbon is visual. Use an interaction/elevator to reach viewpoint.',
        'references':['https://www.endrestudio.com/project-uptower.html','https://www.greenvillesc.gov/1868/Honor-Tower']})


def furman_bell_tower():
    B.reset()
    B.rod('plinth',(0,0,-.12),(0,0,0),5.5,'sandstone',vertices=16)
    B.box('tower',(0,0,12.6),(4.8,4.8,25.2),'ivory')
    for z in [.25,4.4,9.4,13.6,17.2,21.0,25.2]:B.box('belt_course',(0,0,z),(5.05,5.05,.20),'light_gray')
    for angle in [0,math.pi/2,math.pi,3*math.pi/2]:
        start=len(B.PIECES)
        for x in [-.85,.85]:
            for z,height in [(1,2.8),(5.5,2.6),(10.5,2.3),(18.1,2.3),(22.0,2.6)]:
                arch_window(x,2.416,z,1.05,height,'navy','light_gray')
        for obj in B.PIECES[start:]:
            x,y,z=obj.location
            obj.location=(math.cos(angle)*x-math.sin(angle)*y,math.sin(angle)*x+math.cos(angle)*y,z)
            obj.rotation_euler.z+=angle
        clock_face((0,2.46,15.3),.90,angle)
    B.box('roof_cornice',(0,0,25.42),(5.5,5.5,.26),'light_gray')
    hip_roof('pyramid_roof',0,0,25.55,5.7,5.7,1.15,'silver')
    B.ico('finial',(0,0,27.05),(.25,.25,.32),'silver')
    B.rod('spire',(0,0,27.2),(0,0,28.25),.052,'silver',vertices=6,radius2=.005)
    B.join_meshes('furman_bell_tower')
    return save('landmarks','furman_bell_tower',{'footprint_m':[11,11],'height_m':28.25,
        'style_note':'Authored cream tower with paired arches, clock faces and finial; height approximated.',
        'references':['https://www.furman.edu/news/?p=8486']})


def museum(name):
    B.reset();children=name=='childrens_museum_upstate'
    width=44 if children else 40;depth=30
    B.box('plaza',(0,1,-.08),(width+10,44,.16),'sand')
    B.box('museum_wing',(0,-2,5.5),(width,depth,11),'warm_gray' if children else 'brick')
    B.box('roof',(0,-2,11.15),(width+.4,depth+.4,.30),'roof_dark')
    if children:
        for x in range(-18,19,3):
            B.box('upper_window',(x,13.04,8.3),(1.6,.10,2.4),'river_deep')
        B.box('entry_band',(0,13.12,4.3),(44,.18,.55),'coral')
        for i in range(7):
            B.box('entrance_step',(0,17+i*.62,.13*(7-i)),(18,4.4-i*.60,.26*(7-i)),'concrete')
        for x in [-6,-3,0,3,6]:
            B.box('entry_glass',(x,13.13,2.7),(2.7,.10,2.7),'river')
        text_mesh("THE CHILDREN'S MUSEUM",(0,13.23,6.0),.94,'ivory')
        text_mesh('OF THE UPSTATE',(0,13.23,4.97),.55,'ivory')
        # Original stacked geometric sculpture conveys the playful entrance.
        B.box('sculpture_base',(-16,18,.55),(5,4,1.1),'concrete')
        B.box('sculpture_block',(-16.6,18,2.25),(2.1,1.8,2.7),'yellow')
        B.ico('sculpture_orb',(-14.6,18,3.1),(1.2,1.1,1.2),'teal')
        tri=B.box('sculpture_diamond',(-17,18,4.5),(2,1.6,2),'purple');tri.rotation_euler.y=.6
        B.rod('sculpture_cone',(-15.9,18,4.7),(-15.9,18,6.2),1.0,'coral',vertices=5,radius2=0)
    else:
        B.box('clock_tower',(8,4,9.6),(8,9,19.2),'brick')
        B.box('tower_cap',(8,4,19.4),(8.6,9.6,.38),'ivory')
        # Local helper clocks rotated about origin, then shifted onto clock tower.
        for angle in [0,math.pi/2]:
            start=len(B.PIECES);clock_face((0,4.56,16.7),1.22,angle)
            for obj in B.PIECES[start:]:obj.location+=Vector((8,4,0))
        for x in [-14,-7,14]:arch_window(x,13.04,5.1,3.2,4.3,'river_deep','sandstone')
        B.box('entry_portal',(-1,14,2.4),(12,2.3,4.8),'steel')
        for x in [-4.7,-2.2,.3,2.8]:B.box('entrance_glass',(x,15.2,1.8),(2.25,.10,3.2),'river')
        text_mesh('UPCOUNTRY HISTORY MUSEUM',(-1,15.24,3.7),.52,'ivory')
    B.join_meshes(name)
    return save('landmarks',name,{'footprint_m':[width+10,44],'front_godot':'-Z',
        'style_note':'Approximate authored museum silhouette; no interior or surveyed footprint.',
        'references':['https://tcmupstate.org/greenville/plan-your-visit/'] if children else ['https://www.upcountryhistory.org/']})


def mill(name):
    B.reset()
    if name=='mill_water_tower':
        for x in [-2.4,2.4]:
            for y in [-2.4,2.4]:B.rod('tank_leg',(x,y,0),(x*.72,y*.72,13),.12,'steel',vertices=6)
        for z in [3,7,11]:
            for side in [-1,1]:
                B.rod('cross_brace',(-2.2,side*2.2,z-2),(2.2,side*2.2,z+2),.05,'steel',vertices=4)
                B.rod('cross_brace',(side*2.2,-2.2,z-2),(side*2.2,2.2,z+2),.05,'steel',vertices=4)
        B.rod('tank',(0,0,12.5),(0,0,17.2),3.3,'silver',vertices=16)
        B.rod('tank_roof',(0,0,17.2),(0,0,18.3),3.5,'roof',vertices=16,radius2=.08)
        footprint=[7,7]
    elif name=='mill_smokestack':
        B.box('stack_foundation',(0,0,1),(4,4,2),'brick_dark')
        B.rod('brick_stack',(0,0,1),(0,0,28),1.5,'brick',vertices=16,radius2=.95)
        for z,r in [(2,1.55),(24,1.13),(27.7,1.16)]:B.rod('stack_band',(0,0,z),(0,0,z+.35),r,'brick_dark',vertices=16)
        B.rod('stack_opening',(0,0,28.01),(0,0,28.04),.79,'black',vertices=16)
        footprint=[4,4]
    else:
        length=12 if name=='mill_wing_12m' else 24;width=12;footprint=[length,width]
        B.box('brick_wing',(0,0,3),(length,width,6),'brick')
        B.box('base_course',(0,0,.25),(length+.06,width+.06,.5),'brick_dark')
        for side in [-1,1]:
            for x in range(-length//2+2,length//2,4):
                start=len(B.PIECES);window(x,6.04,3.2,2.2,3.8,'sandstone')
                if side<0:
                    for obj in B.PIECES[start:]:obj.location.y=-obj.location.y;obj.rotation_euler.z+=math.pi
        for i in range(length//4):
            x0=-length/2+i*4;x1=x0+4
            verts=[(x0,-6,6),(x1,-6,6),(x1,-6,8),(x0,6,6),(x1,6,6),(x1,6,8)]
            B.mesh('sawtooth_roof',verts,[(0,2,1),(3,4,5),(0,3,5,2)],'roof')
            B.mesh('northlight_glass',[(x1,-6,6),(x1,6,6),(x1,6,8),(x1,-6,8)],[(0,1,2,3)],'river')
    B.join_meshes(name)
    return save('buildings',name,{'footprint_m':footprint,'snap_grid_m':1,
        'style_note':'Generic Textile Crescent kit; not a claim that every named mill survives intact.',
        'collision':'Simple shell/column collider; arrange modules from site footprint'})


if __name__=='__main__':
    for name in sys.argv[sys.argv.index('--')+1:]:
        if name in ('unity_park_bridge','unity_park_bridge_west'):unity_bridge(name)
        elif name=='unity_park_observation_tower':honor_tower()
        elif name=='furman_bell_tower':furman_bell_tower()
        elif name in ('childrens_museum_upstate','upcountry_history_museum'):museum(name)
        elif name=='mill_kit':
            for item in ['mill_wing_12m','mill_wing_24m','mill_water_tower','mill_smokestack']:mill(item)
        elif name.startswith('mill_'):mill(name)
        else:raise ValueError(name)
