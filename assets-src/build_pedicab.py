"""Greenville Bike Taxi pedicab (low-poly): rider on a bicycle front half with ONE front wheel, passenger bench and
canopy over TWO REAR wheels. Bones: frame, handlebar, crank, wheel_front (child of handlebar), wheel_L, wheel_R.
Marker `seat` (passenger pelvis). Front is Blender +Y / Godot -Z. Trishaw (two front wheels) stays build_vehicles.py.
Run: blender -b -P assets-src/build_pedicab.py"""
from pathlib import Path
import sys,math
import bpy
from mathutils import Vector
sys.path.insert(0,str(Path(__file__).resolve().parent))
import pipeline as P
from geometry import Geometry,armature
from build_vehicles import finish

def wheel(g,c,r,bone,spokes=8):
    c=Vector(c);g.torus(c,r-.03,.03,'rubber',bone,28,6)
    g.rod(c+Vector((-.03,0,0)),c+Vector((.03,0,0)),.028,'steel',bone,8)
    for i in range(spokes):
        a=i*math.tau/spokes;g.rod(c,c+Vector((0,math.sin(a)*(r-.05),math.cos(a)*(r-.05))),.005,'chrome',bone,4)

def build():
    P.reset();g=Geometry()
    axle_y=-1.12;wx=.62;rr=.30;fr=.34
    front=Vector((0,.67,fr));crank=Vector((0,.02,.36));saddle=Vector((0,-.18,1.04));head=Vector((0,.42,.98));handle=Vector((0,.46,1.12))
    bones={'frame':((0,0,0),(0,0,.3),None),'handlebar':(tuple(head),tuple(head+Vector((0,0,.15))),'frame'),
      'crank':((-.06,.02,.36),(.06,.02,.36),'frame'),'wheel_front':((-.03,.67,fr),(.03,.67,fr),'handlebar'),
      'wheel_L':((wx-.03,axle_y,rr),(wx+.03,axle_y,rr),'frame'),'wheel_R':((-wx-.03,axle_y,rr),(-wx+.03,axle_y,rr),'frame')}
    rig=armature('pedicab_rig',bones)
    wheel(g,front,fr,'wheel_front',10)
    for side,x in [('L',wx),('R',-wx)]:wheel(g,(x,axle_y,rr),rr,'wheel_'+side)
    # bicycle front half
    for a,b,r in [(crank,saddle-Vector((0,0,.06)),.024),(crank,head-Vector((0,0,.12)),.028),(saddle-Vector((0,0,.10)),head-Vector((0,0,.03)),.024)]:g.rod(a,b,r,'paint','frame',8)
    for s in [-1,1]:g.rod(head+Vector((s*.045,0,-.05)),front+Vector((s*.048,0,0)),.016,'paint','handlebar',6)
    g.rod(head-Vector((0,0,.14)),head+Vector((0,0,.03)),.03,'steel','frame',8)
    g.rod(saddle-Vector((0,0,.18)),saddle,.013,'steel','frame',6)
    g.ellipsoid(saddle+Vector((0,.025,.018)),(.09,.15,.035),'leather','frame',12,6)
    g.rod(head,handle,.015,'steel','handlebar',6)
    g.tube([(-.30,.46,1.12),(-.19,.49,1.11),(0,.46,1.12),(.19,.49,1.11),(.30,.46,1.12)],[.013]*5,'steel','handlebar',6)
    for s in [-1,1]:
        pedal=crank+Vector((s*.145,0,s*.165));g.rod(crank+Vector((s*.065,0,0)),pedal,.013,'steel','crank',6);g.box(pedal,(.11,.085,.02),'rubber','crank')
    g.ellipsoid((0,.51,1.03),(.03,.04,.03),'dark_paint','frame',8,5)
    # long rear frame: chain stays out to a wide axle, twin stays to the wheels
    g.rod(crank,Vector((0,axle_y+.05,.42)),.03,'paint','frame',8,segments=2)
    g.rod((-wx,axle_y,rr),(wx,axle_y,rr),.026,'steel','frame',8)
    for s in [-1,1]:
        g.rod(Vector((s*.05,-.30,.40)),Vector((s*wx*.9,axle_y,rr+.02)),.018,'paint','frame',6)
        g.rod(Vector((s*.5,-.72,.48)),Vector((s*wx,axle_y,rr)),.018,'paint','frame',6)
        g.box((s*wx,axle_y,rr+.25),(.09,.62,.02),'dark_paint','frame')  # fenders
    # passenger bench, backrest, footrest
    g.box((0,-1.04,.44),(1.02,.60,.12),'leather','frame',.03)
    g.box((0,-1.34,.78),(1.02,.10,.58),'leather','frame',.03)
    g.box((0,-.66,.20),(.92,.22,.03),'steel','frame')
    for s in [-1,1]:g.box((s*.52,-1.04,.30),(.03,.62,.36),'dark_paint','frame')
    # canopy: four posts and a slightly raked fabric roof
    for x in [-.55,.55]:
        g.rod((x,-.76,.50),(x,-.76,1.62),.02,'paint','frame',6)
        g.rod((x,-1.36,.50),(x,-1.36,1.52),.02,'paint','frame',6)
    g.box((0,-1.06,1.60),(1.36,.98,.05),'red','frame',.02)
    g.box((0,-.56,1.57),(1.36,.06,.16),'red','frame')
    g.box((0,-1.58,1.50),(1.36,.06,.12),'red','frame')
    g.box((0,-1.42,.38),(.5,.06,.16),'white','frame')  # taxi plate on the back
    seat=bpy.data.objects.new('seat',None);bpy.context.collection.objects.link(seat);seat.location=(0,-1.04,.56)
    return finish('pedicab',g,rig,{'wheel_spin_axis':'bone-local Y, skeleton X','wheel_radius_m':fr,'rear_wheel_radius_m':rr,'rider_offset_godot_m':[0,0,0],
        'pedal_radius_m':.165,'crank_phase':'local Y = -2*pi*pedal_clip_time; coast -pi/2',
        'event_markers':{'positions_godot_m':{'seat':[0,.56,1.04]},'meaning':'Passenger pelvis centred over the rear bench'},
        'layout':'rider on a bicycle front (one front wheel), passengers over two rear wheels (Greenville Bike Taxi)'})
if __name__=='__main__':build()
