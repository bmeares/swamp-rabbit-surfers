"""Low-cost MultiMesh nature and street furniture, all sharing the palette."""
from pathlib import Path
import math
import sys
import bpy
sys.path.insert(0,str(Path(__file__).resolve().parent))
import build_assets as B
from build_world_assets import text_mesh


def save(category,name,metadata=None,scale=1):
    obj=B.join_meshes(name)
    for v in obj.data.vertices: v.co*=scale
    if name in ('bush','trash_can'):
        base=min(v.co.z for v in obj.data.vertices)
        for v in obj.data.vertices: v.co.z-=base
    return B.export(category+'/'+name,metadata=metadata or {},command=
        f'blender -b --factory-startup --python blender/build_scatter_assets.py -- {name}')


def nature(name):
    B.reset()
    kind=name.removesuffix('_small');small=name.endswith('_small')
    if kind=='tree_oak':
        B.rod('trunk',(0,0,0),(0,0,3.8),.30,'bark',vertices=7,radius2=.19)
        for a,b in [((0,0,2.4),(1.1,.2,3.9)),((0,0,2.7),(-1,.5,4)),((0,0,2.9),(.1,-1,4.1))]:
            B.rod('branch',a,b,.14,'bark',vertices=5,radius2=.065)
        for pos,size,color in [((0,0,4.8),(2,1.8,1.9),'forest'),((1.35,.2,4.1),(1.7,1.4,1.4),'leaf'),
                               ((-1.2,.5,4.1),(1.6,1.7,1.5),'leaf'),((.2,-1.2,4.2),(1.6,1.6,1.4),'forest'),
                               ((-.2,.2,5.7),(1.4,1.5,1.1),'grass')]:
            B.ico('canopy',pos,size,color)
    elif kind=='tree_pine':
        B.rod('trunk',(0,0,0),(0,0,5.9),.20,'bark',vertices=6,radius2=.075)
        for z,r,h,color in [(2,1.9,2.9,'pine'),(3.5,1.5,2.7,'forest'),(4.8,1.1,2.4,'leaf')]:
            B.rod('pine_boughs',(0,0,z),(0,0,z+h),r,color,vertices=8,radius2=0)
    elif kind=='tree_crepe_myrtle':
        for x,y in [(-.30,0),(.25,.2),(.15,-.25)]:
            B.rod('multi_stem',(x*.3,y*.3,0),(x,y,2.6),.085,'wood_light',vertices=5,radius2=.045)
        for pos,size,color in [((-.7,0,2.75),(1,.9,1),'pink'),((.7,.1,2.9),(1,.9,1),'pink'),
                               ((0,-.65,2.9),(.95,.8,.9),'berry'),((0,.2,3.45),(1,.85,.9),'pink')]:
            B.ico('flowering_crown',pos,size,color)
    elif kind=='bush':
        for pos,size,color in [((-.35,0,.48),(.55,.55,.6),'forest'),((.34,.1,.51),(.61,.55,.65),'leaf'),((0,-.30,.4),(.60,.53,.5),'grass')]:
            B.ico('foliage',pos,size,color)
    elif kind=='grass_tuft':
        for i in range(7):
            a=i*2.4;x=.15*math.cos(a);y=.15*math.sin(a)
            verts=[(x-.055,y,0),(x+.055,y,0),(x+.17*math.cos(a),y+.13*math.sin(a),.39+(i%3)*.07)]
            B.mesh('grass_blade',verts,[(0,1,2),(2,1,0)],'grass' if i%2 else 'meadow')
    else:raise ValueError(name)
    return save('nature',name,{'usage':'MultiMesh scatter; origin at ground; no collision included',
                              'size_scale':.65 if small else 1},.65 if small else 1)


def furniture(name):
    B.reset()
    if name=='bench':
        for y in [-.19,0,.19]: B.box('seat_slat',(0,y,.48),(1.8,.16,.07),'wood_light')
        for z in [.69,.89]: B.box('back_slat',(0,-.28,z),(1.8,.075,.16),'wood')
        for x in [-.63,.63]:
            for y in [-.2,.2]:B.rod('leg',(x,y,0),(x,y,.47),.038,'navy',vertices=6)
            B.rod('back_support',(x,-.25,.15),(x,-.28,1),.033,'navy',vertices=6)
            B.rod('arm_support',(x,.13,.45),(x,.13,.70),.027,'navy',vertices=6)
            B.rod('armrest',(x,-.25,.70),(x,.23,.70),.034,'navy',vertices=6)
    elif name=='bike_rack':
        for x in [-.40,.4]:
            B.rod('leg',(x,0,0),(x,0,.83),.041,'teal_dark',vertices=8)
            B.box('mount_plate',(x,0,.018),(.15,.15,.036),'steel')
        B.rod('top',(-.4,0,.83),(.4,0,.83),.041,'teal_dark',vertices=8)
    elif name=='trash_can':
        B.rod('bin',(0,0,.04),(0,0,.83),.31,'navy',vertices=10)
        B.rod('lid',(0,0,.83),(0,0,.89),.34,'steel',vertices=10)
        B.rod('opening',(0,0,.894),(0,0,.898),.20,'black',vertices=10)
        for i in range(8):
            a=i*math.pi/4
            B.rod('slat',(.313*math.cos(a),.313*math.sin(a),.12),(.313*math.cos(a),.313*math.sin(a),.77),.012,'steel',vertices=4)
    elif name=='lamp_post':
        B.rod('base',(0,0,0),(0,0,.35),.19,'navy',vertices=8,radius2=.14)
        B.rod('pole',(0,0,.35),(0,0,4.5),.072,'navy',vertices=8,radius2=.05)
        B.rod('lantern_base',(0,0,4.48),(0,0,4.57),.25,'navy',vertices=6)
        B.ico('warm_lantern',(0,0,4.84),(.25,.25,.40),'cream')
        B.rod('lantern_cap',(0,0,5.06),(0,0,5.34),.29,'navy',vertices=6,radius2=.025)
        for x,y in [(-.18,-.12),(.18,-.12),(-.18,.12),(.18,.12)]:
            B.rod('lantern_bar',(x,y,4.54),(x,y,5.13),.018,'navy',vertices=4)
        B.rod('planter_bracket',(0,0,3.35),(.66,0,3.35),.031,'navy',vertices=6)
        B.rod('planter_chain',(.64,0,3.35),(.64,0,2.83),.012,'steel',vertices=4)
        B.rod('hanging_basket',(.64,0,2.52),(.64,0,2.80),.19,'wood',vertices=8,radius2=.32)
        B.ico('planter_leaves',(.64,0,2.84),(.42,.40,.21),'forest')
        for x in [.42,.80]: B.ico('planter_flowers',(x,.17,2.74),(.20,.20,.21),'pink')
    elif name in ('trail_sign','mile_marker'):
        B.box('post',(0,0,1.05),(.12,.12,2.1),'wood')
        B.box('sign',(0,.065,1.76),(.92,.07,.72),'forest')
        if name=='trail_sign':
            text_mesh('SWAMP RABBIT',(0,.106,1.85),.088,'ivory')
            text_mesh('TRAIL',(0,.106,1.69),.10,'ivory')
            # Palette-only rabbit silhouette centered under the trail name.
            B.ico('rabbit_icon',(0,.112,1.50),(.10,.013,.068),'ivory')
            B.ico('rabbit_head',(-.09,.112,1.55),(.045,.013,.045),'ivory')
            B.box('rabbit_ear',(-.095,.112,1.602),(.026,.02,.10),'ivory')
            B.box('rabbit_foot',(.035,.112,1.44),(.11,.02,.026),'ivory')
        else:
            text_mesh('MILE',(0,.108,1.89),.13,'ivory')
            text_mesh('01',(0,.108,1.52),.30,'ivory')
    else:raise ValueError(name)
    return save('props',name,{'front_godot':'-Z','usage':'Static palette prop; choose simple collider only where needed',
                               'style_note':'Authored downtown/trail interpretation, not surveyed product geometry'})


if __name__=='__main__':
    args=sys.argv[sys.argv.index('--')+1:]
    for name in args:
        if name=='nature':
            for tree in ['tree_oak','tree_pine','tree_crepe_myrtle']:
                nature(tree);nature(tree+'_small')
            nature('bush');nature('grass_tuft')
        elif name=='furniture':
            for item in ['lamp_post','bench','bike_rack','trail_sign','mile_marker','trash_can']: furniture(item)
        elif name.startswith('tree_') or name in ('bush','grass_tuft'):nature(name)
        else:furniture(name)
