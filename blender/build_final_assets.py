"""Frozen v1 final civic silhouettes and house kit."""
from pathlib import Path
import math
import sys
import bpy
from mathutils import Vector
sys.path.insert(0,str(Path(__file__).resolve().parent))
import build_assets as B
from build_world_assets import window,text_mesh,picnic
from build_expansion_assets import arch_window,hip_roof


def save(category,name,metadata):
    return B.export(category+'/'+name,metadata=metadata,command=
        f'blender -b --factory-startup --python blender/build_final_assets.py -- {name}')


def gable_roof(cx,cy,z,width,depth,rise,color='roof_dark'):
    v=[(cx-width/2,cy-depth/2,z),(cx+width/2,cy-depth/2,z),(cx,cy-depth/2,z+rise),
       (cx-width/2,cy+depth/2,z),(cx+width/2,cy+depth/2,z),(cx,cy+depth/2,z+rise)]
    B.mesh('gable_roof',v,[(0,3,5,2),(2,5,4,1),(0,2,1),(3,4,5),(0,1,4,3)],color)


def side_window(x,y,z,width,height,side=1):
    start=len(B.PIECES);window(y,abs(x),z,width,height,'ivory')
    angle=-math.pi/2 if side>0 else math.pi/2
    for obj in B.PIECES[start:]:
        px,py,pz=obj.location
        obj.location=(math.cos(angle)*px-math.sin(angle)*py,math.sin(angle)*px+math.cos(angle)*py,pz)
        obj.rotation_euler.z+=angle


def house(name):
    B.reset();alt=name.endswith('_alt');kind=name.removesuffix('_alt')
    dims={'house_small':(6,8,3.2),'house_medium':(10,10,6.2),'house_mill_village':(4,12,3.2)}
    w,d,h=dims[kind]
    color={'house_small':('ivory','mint'),'house_medium':('brick','denim'),
           'house_mill_village':('wood_light','peach')}[kind][int(alt)]
    B.box('foundation',(0,0,.20),(w+.12,d+.12,.4),'warm_gray')
    B.box('house_shell',(0,0,.4+h/2),(w,d,h),color)
    gable_roof(0,0,h+.4,w+.55,d+.55,1.8 if w>6 else 1.4)
    # Shallow horizontal siding bands are geometry only, with no extra texture.
    if kind!='house_medium':
        for z in [.7,1.2,1.7,2.2,2.7,3.2]:
            B.box('siding_course',(0,0,z),(w+.024,d+.024,.025),'light_gray' if not alt else color)
    door_x=-.70 if kind=='house_mill_village' else 0
    B.box('front_door',(door_x,d/2+.05,1.55),(.96,.10,2.3),'teal_dark' if not alt else 'berry')
    B.box('door_handle',(door_x+.32,d/2+.12,1.48),(.05,.055,.15),'gold')
    xs=[.95] if kind=='house_mill_village' else [-w*.31,w*.31]
    for x in xs:
        window(x,d/2+.04,1.95,1.0 if w<6 else 1.25,1.45,'ivory')
    if kind=='house_medium':
        for x in [-3,0,3]:window(x,d/2+.04,4.95,1.25,1.55,'ivory')
    for side in [-1,1]:
        for y in [-d*.25,d*.20]:side_window(side*(w/2+.04),y,1.95,1.15,1.45,side)
    porch_width=w if kind!='house_medium' else 7
    B.box('porch_floor',(0,d/2+.8,.36),(porch_width,2,.22),'wood')
    B.box('porch_roof',(0,d/2+.9,2.97),(porch_width+.25,2.4,.15),'roof')
    for x in [-porch_width/2+.22,porch_width/2-.22]:
        B.box('porch_post',(x,d/2+1.65,1.65),(.14,.14,2.6),'ivory')
    for i in range(2):B.box('porch_step',(door_x,d/2+2.0+i*.35,.09*(2-i)),(1.35,.4,.18*(2-i)),'concrete')
    B.box('chimney',(-w*.22,-d*.20,h+1.6),(.58,.72,2.5),'brick_dark')
    B.join_meshes(name)
    return save('buildings',name,{'shell_footprint_m':[w,d],'porch_projection_m':2.55,'snap_grid_m':1,
        'origin':'shell footprint center at ground','front_godot':'-Z','wall_palette':color,
        'style_note':'Generic regional house kit, including a long narrow shotgun/mill-village type'})


def mansard(cx,cy,z,w,d,rise):
    verts=[(cx+x*w/2,cy+y*d/2,z) for x,y in [(-1,-1),(1,-1),(1,1),(-1,1)]]
    verts += [(cx+x*w*.32,cy+y*d*.32,z+rise) for x,y in [(-1,-1),(1,-1),(1,1),(-1,1)]]
    B.mesh('mansard',verts,[(0,1,5,4),(1,2,6,5),(2,3,7,6),(3,0,4,7),(4,5,6,7)],'roof_dark')


def lanneau():
    B.reset();name='lanneau_norwood_funderburk_house'
    B.box('foundation',(0,0,.3),(18,14,.6),'sandstone')
    B.box('mansion',(0,0,4.3),(16,12,8),'peach')
    mansard(0,0,8.3,17,13,2.6)
    B.box('central_tower',(0,4.5,6.0),(4.6,5,12),'peach')
    B.box('tower_cornice',(0,4.5,12.1),(5.2,5.6,.3),'ivory')
    mansard(0,4.5,12.25,5.3,5.7,3.1)
    for z in [.65,4.4,8.35]:B.box('belt_course',(0,0,z),(16.3,12.3,.15),'ivory')
    # Wraparound porch and slender painted columns.
    B.box('porch_floor',(0,0,.47),(20,17,.22),'wood_light')
    B.box('porch_canopy',(0,0,3.30),(20.4,17.4,.18),'roof')
    # Avoid hiding the full house beneath the porch roof by retaining its shell above.
    for x in [-9,-6,-3,3,6,9]:
        B.rod('porch_column',(x,8,.55),(x,8,3.25),.09,'ivory',vertices=8)
        B.rod('column_bracket',(x,8,2.72),(x+.42,8,3.25),.05,'ivory',vertices=4)
        B.rod('column_bracket',(x,8,2.72),(x-.42,8,3.25),.05,'ivory',vertices=4)
    for side in [-1,1]:
        for y in [-6,-2,2,6]:B.rod('side_column',(side*9,y,.55),(side*9,y,3.25),.09,'ivory',vertices=8)
    for x in [-6,-3,3,6]:
        arch_window(x,6.05,4.9,1.35,2.7,'river_deep','ivory')
        arch_window(x,6.05,.9,1.35,2.25,'river_deep','ivory')
    for z in [5.0,9.0]:
        for x in [-.90,.90]:arch_window(x,7.05,z,1.0,2.25,'river_deep','ivory')
    B.box('front_entry',(0,7.08,1.60),(1.65,.10,2.7),'wood')
    for i in range(3):B.box('front_steps',(0,8.9+i*.42,.12*(3-i)),(2.6,.48,.24*(3-i)),'sandstone')
    # Flat-topped mansard crown with fine iron cresting.
    for x in [-1.6,1.6]:
        B.rod('crest_rail',(x,2.8,15.65),(x,6.2,15.65),.025,'navy',vertices=4)
        for y in [2.8,3.65,4.5,5.35,6.2]:B.rod('crest_pick',(x,y,15.36),(x,y,15.80),.022,'navy',vertices=4)
    B.join_meshes(name)
    return save('landmarks',name,{'footprint_m':[20.4,19.0],'front_godot':'-Z',
        'style_note':'Approximate Second Empire silhouette: pale masonry, central mansard tower, arched windows, wraparound porch.',
        'references':['https://npgallery.nps.gov/AssetDetail/NRIS/82003860']})


def art_museum():
    B.reset();name='greenville_county_museum_of_art'
    B.box('plaza',(0,1,-.07),(55,43,.14),'brick')
    B.box('gallery_left',(-12,-1,6),(20,30,12),'concrete')
    B.box('gallery_right',(12,-1,5),(20,30,10),'light_gray')
    B.box('entry_recess',(0,8,3.3),(8,10,6.6),'navy')
    B.box('entry_header',(0,10,9),(8,12,4.8),'concrete')
    for i in range(15):
        B.box('board_form_groove',(-21+i*1.35,14.02,6),(.025,.025,11.8),'warm_gray')
    for x,c in [(-2.8,'blue'),(0,'yellow'),(2.8,'flower_red')]:B.box('primary_entry_panel',(x,13.05,5.2),(2.4,.10,2.2),c)
    for x in [-2,0,2]:B.box('door',(x,13.08,2.1),(1.8,.10,3.7),'river_deep')
    for i in range(5):B.box('entry_step',(0,15.1+i*.60,.10*(5-i)),(11,.70,.20*(5-i)),'concrete')
    text_mesh('GREENVILLE COUNTY',(12,14.10,7.2),.61,'navy')
    text_mesh('MUSEUM OF ART',(12,14.10,6.3),.67,'navy')
    # Original angular outdoor sculpture, not a replica of any collected artwork.
    B.box('sculpture_plinth',(-14,18,.4),(4,3,.8),'concrete')
    for a,b,r in [((-14,18,.8),(-15,18,4),.25),((-15,18,4),(-12,18,6),.3),((-15,18,4),(-17,18,5.6),.3),((-12,18,6),(-11,18,4.7),.2)]:
        B.rod('abstract_sculpture',a,b,r,'rust_dark',vertices=4)
    B.join_meshes(name)
    return save('landmarks',name,{'footprint_m':[55,43],'front_godot':'-Z',
        'style_note':'Concrete gallery masses and recessed primary-color entry; original abstract plaza sculpture.',
        'references':['https://gcma.org/']})


def sigal():
    B.reset();name='sigal_music_museum'
    B.box('plaza',(0,0,-.06),(33,25,.12),'sand')
    B.box('historic_brick',(0,-2,3.8),(25,16,7.6),'brick')
    hip_roof('hipped_roof',0,-2,7.65,26.3,17.3,1.6,'roof')
    B.box('deep_eaves',(0,-2,7.55),(26.6,17.6,.24),'wood_light')
    for x in [-10,-6,-2,2,6,10]:
        for z in [2.0,5.55]:window(x,6.06,z,1.4,1.85,'ivory')
        B.box('eave_bracket',(x,6.45,7.25),(.16,.75,.4),'wood_light')
    B.box('entry',(0,6.10,1.40),(1.30,.10,2.8),'wood')
    B.box('music_sign',(10,10,1.75),(4.1,.35,3.5),'navy')
    text_mesh('SIGAL',(10,10.20,2.6),.70,'ivory')
    text_mesh('MUSIC',(10,10.20,1.75),.52,'ivory')
    text_mesh('MUSEUM',(10,10.20,1.05),.44,'ivory')
    B.join_meshes(name)
    return save('landmarks',name,{'footprint_m':[33,25],'front_godot':'-Z',
        'style_note':'Historic two-story brick building with broad eaves; authored approximate silhouette.',
        'references':['https://sigalmusicmuseum.org/']})


def hampton():
    B.reset();name='hampton_station'
    B.box('courtyard',(0,0,-.08),(64,50,.16),'sand')
    for x,y,w,d,c in [(-20,-3,18,30,'brick'),(0,-15,22,12,'brick_dark'),(22,-3,17,29,'brick')]:
        B.box('warehouse',(x,y,3.4),(w,d,6.8),c)
        gable_roof(x,y,6.8,w+.4,d+.4,2.5,'roof_dark')
        for dx in [-w*.30,0,w*.30]:
            B.box('warehouse_door',(x+dx,y+d/2+.08,2),(w*.20,.13,4),'teal_dark')
            B.box('clerestory',(x+dx,y+d/2+.08,5.4),(w*.20,.13,1.3),'river')
    for x in [-8,0,8]:picnic(x,7)
    for x in [-9,9]:
        B.box('container_kiosk',(x,15,1.6),(6,2.6,3.2),'teal' if x<0 else 'coral')
        B.box('kiosk_window',(x,16.33,1.8),(4,.10,1.6),'navy')
        B.box('kiosk_counter',(x,16.75,1.0),(4.8,.8,.1),'wood_light')
    B.rod('sign_post',(-5,21,0),(-5,21,5),.13,'steel',vertices=6)
    B.rod('sign_post',(5,21,0),(5,21,5),.13,'steel',vertices=6)
    B.box('campus_sign',(0,21,4.7),(12,.35,1.2),'brick_dark')
    text_mesh('HAMPTON STATION',(0,21.20,4.36),.70,'ivory')
    B.join_meshes(name)
    return save('landmarks',name,{'footprint_m':[64,50],'front_godot':'-Z',
        'courtyard_godot_m':[0,0,-7],'style_note':'Industrial courtyard composition; tenant brands and interiors omitted.',
        'references':['https://www.hamptonstation.com/']})


def sirrine():
    B.reset();name='sirrine_stadium'
    B.box('field',(0,0,-.10),(48.8,109.7,.20),'grass')
    for y in [-54.85,54.85]:B.box('endzone',(0,y-math.copysign(4.55,y),.012),(48.8,9.1,.025),'forest')
    for y in [i*9.144 for i in range(-5,6)]:B.box('yard_line',(0,y,.027),(48.8,.11,.015),'ivory')
    for x in [-24.4,24.4]:B.box('sideline',(x,0,.03),(.10,109.7,.02),'ivory')
    for y in [i*1.8288 for i in range(-24,25)]:
        for x in [-6.1,6.1]:B.box('hashmark',(x,y,.03),(.65,.075,.015),'ivory')
    for y in [-59,59]:
        B.rod('goalpost',(0,y,0),(0,y,3),.12,'yellow',vertices=6)
        B.rod('crossbar',(-2.82,y,3),(2.82,y,3),.10,'yellow',vertices=6)
        for x in [-2.82,2.82]:B.rod('upright',(x,y,3),(x,y,9),.085,'yellow',vertices=6)
    for side in [-1,1]:
        for row in range(12):
            B.box('grandstand_tier',(side*(29+row*.85),0,.35+row*.43),(.88,94,.36),'concrete')
            B.box('bench_row',(side*(29+row*.85),0,.59+row*.43),(.43,93,.09),'silver')
        B.box('brick_stand_wall',(side*39,0,2.8),(.6,96,5.6),'brick')
    B.box('press_box',(-39,0,6.1),(4.0,17,3.0),'brick')
    B.box('press_glass',(-36.95,0,6.2),(.10,15,1.5),'river_deep')
    for x in [-39,39]:
        for y in [-40,40]:
            B.rod('light_mast',(x,y,0),(x,y,20),.23,'steel',vertices=6)
            B.box('floodlight',(x,y,20),(3,.6,1.3),'cream')
    B.box('scoreboard',(0,65,5),(18,.6,5),'navy')
    text_mesh('SIRRINE STADIUM',(0,65.35,6.1),.74,'ivory')
    B.join_meshes(name+'_visual');B.PIECES.clear()
    B.mesh('field-colonly',[(-24.4,-54.85,0),(24.4,-54.85,0),(24.4,54.85,0),(-24.4,54.85,0)],[(0,1,2,3)],'grass')
    return save('landmarks',name,{'footprint_m':[82,132],'field_m':[48.8,109.7],'field_axis':'Z',
        'collision':'field-colonly is flat and unobstructed; grandstands need separate collision if enabled',
        'style_note':'Approximate football stadium silhouette with brick stands and lights.'})


if __name__=='__main__':
    builders={'greenville_county_museum_of_art':art_museum,'sigal_music_museum':sigal,
              'hampton_station':hampton,'sirrine_stadium':sirrine,'lanneau_norwood_funderburk_house':lanneau}
    for name in sys.argv[sys.argv.index('--')+1:]:
        if name=='houses':
            for house_name in ['house_small','house_medium','house_mill_village']:
                house(house_name);house(house_name+'_alt')
        elif name.startswith('house_'):house(name)
        else:builders[name]()
