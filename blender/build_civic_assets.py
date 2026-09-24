"""Authored hero silhouettes for the ballpark and civic architecture."""
from pathlib import Path
import math
import sys
import bpy
from mathutils import Vector
sys.path.insert(0,str(Path(__file__).resolve().parent))
import build_assets as B
from build_world_assets import text_mesh


def save(name,metadata):
    return B.export('landmarks/'+name,metadata=metadata,command=
        f'blender -b --factory-startup --python blender/build_civic_assets.py -- {name}')


def arc_panel(name,radius,a0,a1,z0,z1,color,center=(0,0)):
    vertices=[(center[0]+radius*math.sin(a),center[1]+radius*math.cos(a),z)
              for z in [z0,z1] for a in [a0,a1]]
    return B.mesh(name,vertices,[(0,2,3,1)],color)


def hughes_main_library():
    B.reset()
    B.box('main_wing',(0,-9,5.4),(54,29,10.8),'brick')
    B.box('roof',(0,-9,10.95),(54.4,29.4,.30),'roof_dark')
    B.box('entry_plaza',(0,0,-.06),(60,50,.12),'sand')
    # Curved brick entrance and upper glass band, carried on a colonnade.
    for i in range(20):
        a0=-math.pi/2+i*math.pi/20;a1=a0+math.pi/20
        arc_panel('curved_lower_glass',15.9,a0,a1,.2,4.0,'river_deep')
        arc_panel('curved_brick_band',16,a0,a1,4.0,7.2,'brick')
        arc_panel('upper_glazing',16,a0,a1,7.2,10.7,'river' if i%3 else 'river_deep')
        arc_panel('roof_fascia',16.6,a0,a1,10.7,11.15,'ivory')
        arc_panel('canopy_fascia',17.6,a0,a1,4,4.3,'sandstone')
        x,y=16.1*math.sin(a0),16.1*math.cos(a0)
        B.rod('window_mullion',(x,y,7.2),(x,y,10.7),.065,'silver',vertices=4)
    # Roof caps seal the curved wing rather than leaving a hollow open cylinder.
    front=[(16.6*math.sin(-math.pi/2+i*math.pi/20),16.6*math.cos(-math.pi/2+i*math.pi/20),11.15) for i in range(21)]
    B.mesh('rotunda_roof',[(0,0,11.15)]+front,[tuple(reversed(range(22)))],'roof_dark')
    for i in range(9):
        a=-1.33+i*2.66/8
        x,y=17.1*math.sin(a),17.1*math.cos(a)
        B.rod('column',(x,y,0),(x,y,4.12),.42,'sandstone',vertices=10)
        B.rod('column_cap',(x,y,3.90),(x,y,4.17),.56,'ivory',vertices=10)
    text_mesh('LIBRARY',(0,16.13,5.5),1.22,'ivory')
    for x in [-2.1,-.7,.7,2.1]:
        B.box('entry_door',(x,16.04,1.65),(1.28,.08,3.15),'river')
        B.box('door_handle',(x+.39,16.13,1.5),(.055,.08,.55),'ivory')
    for x in [-24,24]:
        for y in [-17,-10,-3,4]:
            B.box('wing_window',(x,y,6.2),(.12,4.7,3.5),'river_deep')
    B.box('library_sign_base',(-21,20,.60),(8,.8,1.2),'sandstone')
    text_mesh('HUGHES MAIN',(-21,20.42,.65),.50,'navy')
    text_mesh('LIBRARY',(-21,20.42,.22),.40,'navy')
    B.join_meshes('hughes_main_library')
    return save('hughes_main_library',{'footprint_m':[60,50],'front_godot':'-Z',
        'entrance_godot_m':[0,0,-18],'scale_note':'Approximate civic silhouette: curved brick facade, glass band, colonnade; not surveyed.',
        'references':['https://www.greenvillelibrary.org/locations/main']})


def peace_center():
    B.reset()
    B.box('plaza',(0,0,-.08),(74,70,.16),'sandstone')
    B.box('stage_house',(0,-12,11.0),(42,27,22),'brick_dark')
    # The curved brick concert-hall volume rises above a glazed lobby.
    bpy.ops.mesh.primitive_cylinder_add(vertices=32,radius=1,depth=13,location=(0,-1,16.3))
    obj=bpy.context.object;obj.scale=(24,17,1)
    B.finish(obj,'curved_concert_hall','brick')
    bpy.ops.mesh.primitive_cylinder_add(vertices=32,radius=1,depth=.38,location=(0,-1,23.0))
    obj=bpy.context.object;obj.scale=(24.3,17.3,1)
    B.finish(obj,'hall_roof','roof_dark')
    B.box('lobby_core',(0,2,4.8),(51,32,9.6),'river_deep')
    for i in range(17):
        x=-25.5+i*3
        B.box('glass_panel',(x+1.4,18.08,4.8),(2.7,.10,9.1),'river' if i%3 else 'river_deep')
        B.box('vertical_mullion',(x,18.19,4.8),(.09,.12,9.5),'silver')
    for z in [0.25,4.8,9.4]: B.box('horizontal_mullion',(0,18.22,z),(51.2,.15,.12),'silver')
    B.box('entry_canopy',(0,20.1,3.75),(18,4,.20),'steel')
    for x in [-7.5,7.5]: B.rod('canopy_support',(x,21.5,0),(x,21.5,3.7),.095,'steel',vertices=8)
    for x in [-5,-3,-1,1,3,5]:
        B.box('door',(x,18.30,1.65),(1.8,.1,3.15),'river_light')
        B.box('door_mullion',(x,18.40,1.65),(.06,.06,3.15),'silver')
    B.box('monument_sign',(0,29,.75),(22,1.0,1.5),'warm_gray')
    text_mesh('THE PEACE CENTER',(0,29.52,.57),1.02,'ivory')
    for x in [-29,29]:
        B.box('planter',(x,22,.45),(4.5,10,.90),'concrete')
        B.box('planting_bed',(x,22,.93),(4.0,9.5,.06),'bark')
    for x in [-19,19]:
        B.box('plaza_bench',(x,25,.5),(5,.9,.18),'wood')
        for dx in [-1.9,1.9]:B.box('bench_leg',(x+dx,25,.25),(.18,.7,.5),'navy')
    B.join_meshes('peace_center')
    return save('peace_center',{'footprint_m':[74,70],'front_godot':'-Z','entrance_godot_m':[0,0,-21],
        'scale_note':'Authored silhouette of concert hall, curved brick upper volume and glazed lobby; approximate dimensions.',
        'references':['https://www.peacecenter.org/about','https://www.peacecenter.org/']})


def fluor_field():
    B.reset()
    home=Vector((0,-43,0))
    def boundary(a):
        radius=128-34*abs(a/(math.pi/4))
        return home+Vector((radius*math.sin(a),radius*math.cos(a),0))
    wall=[boundary(-math.pi/4+i*math.pi/2/24) for i in range(25)]
    # Whole playing surface stays flat and clear for rideable outfield play.
    # Include foul ground back to the grandstand so field and stands connect.
    foul_arc=[home+Vector((24*math.sin(math.radians(a)),24*math.cos(math.radians(a)),0))
              for a in [68+j*224/20 for j in range(21)]]
    fieldverts=[tuple(v) for v in wall+foul_arc]
    B.mesh('playing_grass',fieldverts,[tuple(reversed(range(len(fieldverts))))],'grass')
    for i in range(24):
        a0=-math.pi/4+i*math.pi/2/24;a1=a0+math.pi/2/24
        mid=(a0+a1)/2
        if i%2==0:
            p0=home+Vector((40*math.sin(a0),40*math.cos(a0),.004))
            p1=home+Vector((40*math.sin(a1),40*math.cos(a1),.004))
            q0=wall[i]+Vector((0,0,.004));q1=wall[i+1]+Vector((0,0,.004))
            B.mesh('mowing_stripe',[tuple(p0),tuple(q0),tuple(q1),tuple(p1)],[(0,3,2,1)],'meadow')
        r=40
        p0=home+Vector((r*math.sin(a0),r*math.cos(a0),.012))
        p1=home+Vector((r*math.sin(a1),r*math.cos(a1),.012))
        B.mesh('infield_dirt',[tuple(home+Vector((0,0,.012))),tuple(p1),tuple(p0)],[(0,1,2)],'terracotta')
        outer_a=wall[i]+Vector((0,0,.018));outer_b=wall[i+1]+Vector((0,0,.018))
        inner_a=outer_a-(outer_a-home).normalized()*3
        inner_b=outer_b-(outer_b-home).normalized()*3
        inner_a.z=inner_b.z=.018
        B.mesh('warning_track',[tuple(inner_a),tuple(outer_a),tuple(outer_b),tuple(inner_b)],[(0,3,2,1)],'terracotta')
    bases=[home+Vector(v) for v in [(0,0,.023),(19.4,19.4,.023),(0,38.8,.023),(-19.4,19.4,.023)]]
    B.mesh('infield_diamond',[tuple(v) for v in bases],[(0,1,2,3)],'grass')
    for p in bases:B.box('base',p+Vector((0,0,.009)),(.65,.65,.025),'ivory')
    B.rod('pitcher_mound',(0,-23.6,.025),(0,-23.6,.045),2.8,'terracotta',vertices=16)
    for sign in [-1,1]:
        end=boundary(sign*math.pi/4)
        B.rod('foul_line',home+Vector((0,0,.034)),end+Vector((0,0,.034)),.065,'ivory',vertices=4)
    B.join_meshes('playing_surface')
    B.PIECES.clear()
    # Faceted outfield perimeter; tall left-field wall and manual scoreboard.
    for i,(a,b) in enumerate(zip(wall,wall[1:])):
        h=9.14 if i<8 else 3.2
        verts=[tuple(a),tuple(b),tuple(b+Vector((0,0,h))),tuple(a+Vector((0,0,h)))]
        B.mesh('green_monster' if i<8 else 'outfield_wall',verts,[(0,1,2,3)],'pine')
        B.rod('wall_cap',a+Vector((0,0,h)),b+Vector((0,0,h)),.10,'forest',vertices=4)
    score_center=(wall[3]+wall[4])/2
    # Scoreboard oriented along its wall segment, facing inward.
    tangent=(wall[4]-wall[3]).normalized()
    normal=Vector((tangent.y,-tangent.x,0))
    center=score_center+normal*.10+Vector((0,0,4.3))
    board=B.box('manual_scoreboard',center,(11,.12,3.1),'black')
    board.rotation_euler.z=math.atan2(tangent.y,tangent.x)
    for row in range(2):
        for col in range(9):
            p=center+tangent*(col-4)*1.05+normal*.09+Vector((0,0,.7-row*1.4))
            square=B.box('score_digit',p,(.32,.05,.63),'ivory')
            square.rotation_euler.z=board.rotation_euler.z
    for end in [wall[0],wall[-1]]:
        B.rod('foul_pole',end,end+Vector((0,0,15)),.11,'yellow',vertices=6)
    # Grandstand wraps behind home plate, leaving the fair field unobstructed.
    for j in range(20):
        a0=math.radians(68+j*224/20);a1=math.radians(68+(j+1)*224/20)
        for row in range(8):
            r0=24+row*2.0;r1=r0+1.9
            z=.6+row*.62
            verts=[tuple(home+Vector((r*math.sin(a),r*math.cos(a),zz)))
                   for zz in [z-.58,z] for a in [a0,a1] for r in [r0,r1]]
            B.mesh('seating_tier',verts,[(4,5,7,6),(0,1,5,4),(2,6,7,3)],'forest' if row%2 else 'pine')
        arc_panel('brick_concourse',42,a0,a1,0,7,'brick',center=(home.x,home.y))
        if 3<=j<=16:
            verts=[tuple(home+Vector((r*math.sin(a),r*math.cos(a),z)))
                   for a in [a0,a1] for r,z in [(29,9),(44,10.5)]]
            B.mesh('grandstand_roof',verts,[(0,1,3,2)],'teal_dark')
    for a in [100,150,210,260]:
        rad=math.radians(a);p=home+Vector((44*math.sin(rad),44*math.cos(rad),0))
        B.rod('floodlight_mast',p,p+Vector((0,0,25)),.32,'silver',vertices=8)
        B.box('floodlight_rig',p+Vector((0,0,24.5)),(7,.6,2),'navy')
        for x in [-2.5,-1.25,0,1.25,2.5]:B.box('floodlight',p+Vector((x,.35,24.5)),(.85,.16,1.3),'cream')
    B.box('entry_sign',(0,-85,5.0),(24,.5,3),'brick_dark')
    # Sign front is outward toward -Y, so rotate its lettering in place.
    lettering=text_mesh('FLUOR FIELD',(0,-85.30,4.35),1.65,'ivory')
    lettering.rotation_euler.z=math.pi
    B.join_meshes('fluor_field_structure')
    B.PIECES.clear()
    B.mesh('field-colonly',fieldverts,[tuple(reversed(range(len(fieldverts))))],'grass')
    return save('fluor_field',{'footprint_m':[140,172],'playing_surface':'playing_surface',
        'collision':'field-colonly is a flat concave field collider; never convex-hull the stadium',
        'home_plate_godot_m':[0,0,43],'center_field_godot_m':[0,0,-85],
        'outfield_mini_game_spawn_godot_m':[0,0,-25],
        'left_field_wall_height_m':9.14,'center_field_distance_m':128,
        'scale_note':'Field distances inspired by official ballpark information; simplified stands and perimeter, no surveyed plan.',
        'references':['https://www.milb.com/greenville/ballpark']})


if __name__=='__main__':
    builders={'fluor_field':fluor_field,'hughes_main_library':hughes_main_library,'peace_center':peace_center}
    for name in sys.argv[sys.argv.index('--')+1:]:builders[name]()
