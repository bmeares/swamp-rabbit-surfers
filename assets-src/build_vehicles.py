"""Detailed rideable vehicles, independent axle pivots and rider mounts."""
from pathlib import Path
import sys,math
import bpy
from mathutils import Vector
sys.path.insert(0,str(Path(__file__).resolve().parent))
import pipeline as P
from geometry import Geometry,armature

def wheel(g,center,radius,bone,skate=False):
    c=Vector(center);tire=.022 if skate else .032
    g.torus(c,radius-tire,tire,'rubber',bone,64 if skate else 96,16)
    g.torus(c,radius-tire*2.05,.009 if skate else .013,'steel',bone,48 if skate else 96,10)
    g.rod(c+Vector((-.023,0,0)),c+Vector((.023,0,0)),.015 if skate else .029,'steel',bone,24)
    if not skate:
        for i in range(32):
            a=i*math.tau/32
            hub=c+Vector((.028 if i%2 else -.028,0,0));rim=c+Vector((0,math.sin(a)*(radius-.063),math.cos(a)*(radius-.063)))
            g.rod(hub,rim,.0017,'chrome',bone,6)
        for i in range(72):
            a=i*math.tau/72
            p=c+Vector((0,math.sin(a)*(radius-.001),math.cos(a)*(radius-.001)))
            # Short paired rubber ribs, aligned along the tread surface.
            tangent=Vector((0,math.cos(a),-math.sin(a)))
            for sign in [-1,1]:g.rod(p+Vector((sign*.012,0,0))-tangent*.009,p+Vector((sign*.012,0,0))+tangent*.009,.0026,'rubber',bone,6)
        # Disc rotor and caliper mount are visible through the spokes.
        g.torus(c+Vector((-.038,0,0)),radius*.27,.008,'steel',bone,48,8)
        for i in range(6):
            a=i*math.tau/6;g.rod(c+Vector((-.038,0,0)),c+Vector((-.038,math.sin(a)*radius*.26,math.cos(a)*radius*.26)),.003,'steel',bone,6)

def bike(kind):
    P.reset();trishaw=kind=='trishaw';g=Geometry()
    rear=Vector((0,-.68,.34));front=Vector((0,.67,.34));offset=-.22 if trishaw else 0
    saddle=Vector((0,-.18+offset,1.04));crank=Vector((0,.02+offset,.36));head=Vector((0,.42+offset,.98));handle=Vector((0,.46+offset,1.12))
    bones={'frame':((0,0,0),(0,0,.3),None),'handlebar':(tuple(head),tuple(head+Vector((0,0,.15))),'frame'),
      'crank':(tuple(crank-Vector((.06,0,0))),tuple(crank+Vector((.06,0,0))),'frame')}
    if trishaw:
        front=Vector((0,.86,.30))
        for side,x in [('L',.66),('R',-.66)]:bones['wheel_'+side]=((x-.03,.86,.30),(x+.03,.86,.30),'frame')
        bones['wheel_rear']=((-.03,-.68,.34),(.03,-.68,.34),'frame')
    else:
        bones['wheel_front']=((-.03,.67,.34),(.03,.67,.34),'handlebar')
        bones['wheel_rear']=((-.03,-.68,.34),(.03,-.68,.34),'frame')
    rig=armature(kind+'_rig',bones)
    wheel(g,rear,.34,'wheel_rear')
    if trishaw:
        for side,x in [('L',.66),('R',-.66)]:wheel(g,(x,.86,.30),.30,'wheel_'+side)
    else:wheel(g,front,.34,'wheel_front')
    tubes=[(crank,saddle-Vector((0,0,.06)),.022),(crank,head-Vector((0,0,.12)),.027),
           (saddle-Vector((0,0,.10)),head-Vector((0,0,.03)),.022)]
    for a,b,r in tubes:g.rod(a,b,r,'paint','frame',32,segments=3)
    for sign in [-1,1]:
        rearside=rear+Vector((sign*.06,0,0))
        for a,b in [(rearside,crank+Vector((sign*.055,0,0))),(rearside,saddle-Vector((0,0,.12)))]:g.rod(a,b,.012,'paint','frame',24,segments=3)
        if not trishaw:g.rod(head+Vector((sign*.045,0,-.05)),front+Vector((sign*.048,0,0)),.015,'paint','handlebar',24,segments=4)
    g.rod(head-Vector((0,0,.14)),head+Vector((0,0,.03)),.028,'steel','frame',32)
    g.rod(saddle-Vector((0,0,.18)),saddle,.012,'steel','frame',24)
    g.ellipsoid(saddle+Vector((0,.025,.018)),(.086,.145,.032),'leather','frame',40,20)
    g.rod(head,handle,.014,'steel','handlebar',24,segments=3)
    bar=[(-.295,.46+offset,1.12),(-.19,.49+offset,1.11),(0,.46+offset,1.12),(.19,.49+offset,1.11),(.295,.46+offset,1.12)]
    g.tube(bar,[.012]*5,'steel','handlebar',24)
    for sign in [-1,1]:
        g.rod((sign*.20,.46+offset,1.12),(sign*.295,.46+offset,1.12),.018,'rubber','handlebar',24,segments=3)
        g.rod((sign*.23,.455+offset,1.10),(sign*.27,.405+offset,1.08),.005,'steel','handlebar',12)
        g.tube([(sign*.20,.46+offset,1.11),(sign*.15,.36+offset,.98),(sign*.08,.47+offset,.75)],[.002]*3,'rubber','frame',8)
    # Crank arms and pedals match the rider's 0.165m pedal cycle.
    for sign in [-1,1]:
        pedal=crank+Vector((sign*.145,0,sign*.165))
        g.rod(crank+Vector((sign*.065,0,0)),pedal,.012,'steel','crank',24,segments=3)
        g.box(pedal,(.11,.085,.020),'rubber','crank',.006)
        for yy in [-.028,0,.028]:g.rod(pedal+Vector((-.048,yy,.012)),pedal+Vector((.048,yy,.012)),.0025,'steel','crank',8)
    chaincenter=crank+Vector((-.085,0,0));g.torus(chaincenter,.10,.005,'steel','crank',64,8)
    for i in range(40):
        a=i*math.tau/40;p=chaincenter+Vector((0,math.sin(a)*.10,math.cos(a)*.10))
        g.rod(p,p+Vector((0,math.sin(a)*.009,math.cos(a)*.009)),.004,'steel','crank',6)
    for i in range(7):g.torus(rear+Vector((-.043-i*.004,0,0)),.035+i*.004,.0025,'steel','wheel_rear',48,6)
    for sign in [-1,1]:
        for i in range(48):
            t=i/47;p=rear.lerp(crank,t)+Vector((-.09,0,sign*(.055+.045*t)))
            g.box(p,(.009,.011,.004),'steel','frame',0)
    g.rod(rear+Vector((-.10,0,-.05)),rear+Vector((-.10,.06,-.16)),.009,'steel','frame',16)
    g.torus(rear+Vector((-.105,.06,-.16)),.022,.005,'rubber','frame',32,8)
    # Bottle, cages, rear reflector and head lamp give useful close-up detail.
    g.rod((0,.10+offset,.56),(0,.24+offset,.73),.031,'white','frame',32,segments=5)
    g.rod((0,.24+offset,.73),(0,.26+offset,.76),.014,'dark_paint','frame',24)
    for sign in [-1,1]:g.rod((sign*.033,.1+offset,.55),(sign*.033,.24+offset,.73),.0025,'steel','frame',8)
    g.box((0,-.27+offset,.95),(.045,.017,.027),'red','frame',.005)
    g.ellipsoid((0,.51+offset,1.03),(.030,.04,.03),'dark_paint','frame',24,12)
    g.ellipsoid((0,.543+offset,1.03),(.024,.006,.024),'white','frame',24,12)
    if kind=='ebike':
        g.box((0,.19,.62),(.095,.26,.12),'dark_paint','frame',.025)
        g.ellipsoid(crank,(.10,.10,.085),'dark_paint','frame',32,16)
        g.box((0,.47,1.153),(.07,.055,.013),'glass','handlebar',.008)
    if trishaw:
        g.rod((-.67,.86,.30),(.67,.86,.30),.022,'steel','frame',32)
        for sign in [-1,1]:
            g.rod(crank,(sign*.48,.86,.37),.025,'paint','frame',32,segments=3)
            g.rod((sign*.56,.37,.39),(sign*.56,1.30,.39),.025,'paint','frame',32)
            g.rod((sign*.57,.37,.40),(sign*.57,.37,1.04),.025,'paint','frame',32)
            g.rod((sign*.57,.37,1.02),(sign*.57,1.23,1.02),.022,'paint','frame',32)
        g.box((0,.79,.53),(1.05,.71,.13),'leather','frame',.065)
        g.box((0,.43,.81),(1.05,.14,.62),'leather','frame',.065)
        g.box((0,1.23,.34),(1.04,.38,.055),'dark_paint','frame',.02)
        for x in [-.44,0,.44]:g.rod((x,1.05,.58),(x,1.28,.44),.014,'steel','frame',24)
        # Passenger lap belts lie over the bench, rather than rigid human models.
        for x in [-.26,.26]:g.box((x,.86,.61),(.042,.43,.006),'rubber','frame',.002)
    return finish(kind,g,rig,{'wheel_spin_axis':'bone-local Y, skeleton X','wheel_radius_m':.34,'front_wheel_radius_m':.30 if trishaw else .34,
        'rider_offset_godot_m':[0,0,.22 if trishaw else 0],'pedal_radius_m':.165,'crank_phase':'local Y = -2*pi*pedal_clip_time; coast -pi/2'})

def skates():
    P.reset();g=Geometry();bones={'root':((0,0,0),(0,0,.2),None),'foot.L':((.145,0,.12),(.145,.14,.075),'root'),'foot.R':((-.145,0,.12),(-.145,.14,.075),'root'),
        'wheel_front':((0,0,0),(.1,0,0),'root'),'wheel_rear':((0,0,0),(.1,0,0),'root'),'crank':((0,0,0),(.1,0,0),'root'),'handlebar':((0,0,0),(0,0,.1),'root')}
    rig=armature('skates_rig',bones)
    for side,x in [('L',.145),('R',-.145)]:
        bone='foot.'+side
        for y in [-.052,.030,.112,.194]:wheel(g,(x,y,.041),.041,bone,True)
        g.box((x,.070,.079),(.095,.31,.05),'steel',bone,.008)
        g.ellipsoid((x,.07,.16),(.074,.16,.087),'dark_paint',bone,40,24)
        g.rod((x,-.015,.15),(x,-.015,.31),.065,'paint',bone,32,segments=6)
        for z in [.18,.245,.30]:g.box((x,.048,z),(.14,.025,.025),'rubber',bone,.008)
        for y in [.055,.09,.125,.16]:g.rod((x-.042,y,.23),(x+.042,y+.012,.23),.0025,'white',bone,8)
        for sign in [-1,1]:
            for y in [-.052,.030,.112,.194]:g.rod((x+sign*.049,y,.04),(x+sign*.055,y,.04),.007,'chrome',bone,16)
    return finish('skates',g,rig,{'attach':'Copy foot.L/R global poses from rider in matching skeleton space','rider_lift_m':.08})

def jetpack():
    P.reset();g=Geometry();rig=armature('jetpack_rig',{'mount':((0,0,0),(0,0,.3),None),'thruster.L':((.16,0,.1),(.16,0,.2),'mount'),'thruster.R':((-.16,0,.1),(-.16,0,.2),'mount')})
    g.box((0,0,.30),(.38,.19,.51),'dark_paint','mount',.05)
    for side,x in [('L',.19),('R',-.19)]:
        bone='thruster.'+side
        g.ellipsoid((x,-.08,.35),(.12,.12,.31),'paint','mount',48,32)
        g.rod((x,-.08,.03),(x,-.08,.22),.092,'steel',bone,48,segments=12)
        for z in [.045,.08,.12,.17,.20]:g.torus((x,-.08,z),.090,.005,'chrome',bone,64,10,axis='Z')
        g.rod((x,-.08,.004),(x,-.08,.03),.074,'black',bone,48)
        for j in range(12):
            a=j*math.tau/12;g.rod((x+math.cos(a)*.074,-.08+math.sin(a)*.074,.04),(x+math.cos(a)*.10,-.08+math.sin(a)*.10,.16),.003,'steel',bone,8)
        g.tube([(x,.07,.48),(x,.16,.53),(x,.20,.20),(x,.09,.09)],[.023]*4,'rubber','mount',24)
    g.box((0,-.118,.34),(.11,.018,.16),'glass','mount',.014)
    g.box((0,-.130,.44),(.16,.012,.032),'gold','mount',.006)
    return finish('jetpack',g,rig,{'mount':'Back attachment: local root to rider spine at Godot (0,1.12,0.20); +Y vertical, front -Z','thrusters':'Named bones allow tilt; particles supplied by game'})

def finish(name,g,rig,metadata):
    floor=min(v[2] for v in g.v)
    # Preserve wheel pivots: geometry already rests on zero except finite precision.
    if floor<-.005:raise ValueError((name,'unexpected below-ground vertices',floor))
    g.v=[(x,y,max(0,z)) for x,y,z in g.v]
    g.object(name,P.material('vehicle_atlas',P.OUT/'vehicles','vehicle_atlas'),rig)
    return P.export('vehicles',name,metadata,rig=rig,texture_stem='vehicle_atlas')
if __name__=='__main__':
    for name in sys.argv[sys.argv.index('--')+1:]:
        if name=='skates':skates()
        elif name=='jetpack':jetpack()
        else:bike(name)
