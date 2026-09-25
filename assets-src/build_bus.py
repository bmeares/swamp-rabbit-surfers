"""Greenlink-inspired twelve-meter transit bus, with runtime wheel/steering/door pivots."""
from pathlib import Path
import sys,math,bpy
from mathutils import Vector
sys.path.insert(0,str(Path(__file__).resolve().parent))
import pipeline as P
from geometry import Geometry,armature
from build_airplane import text_geometry

def quad(g,points,region,bone='chassis'):
    ids=[g.vert(p,bone) for p in points];g.face(ids,[g.uv_at(region,u,v) for u,v in [(0,0),(1,0),(1,1),(0,1)]])
def main():
    P.reset();g=Geometry();bones={'chassis':((0,0,0),(0,0,.3),None)}
    for axle,y in [('front',3.85),('rear',-3.55)]:
        for side,sign in [('L',-1),('R',1)]:
            c=(sign*1.16,y,.48);parent='chassis'
            if axle=='front':
                parent='steer_front_'+side;bones[parent]=(c,(c[0],c[1],c[2]+.25),'chassis')
            bones['wheel_'+axle+'_'+side]=(c,(c[0]+.25,c[1],c[2]),parent)
    bones['door_front']=((1.276,5.25,.60),(1.276,5.25,.90),'chassis')
    bones['door_rear']=((1.276,.15,.60),(1.276,.15,.90),'chassis');rig=armature('greenlink_bus_rig',bones)
    g.box((0,0,.77),(2.20,11.80,.30),'rubber','chassis',.08)
    g.box((0,0,2.93),(2.55,11.95,.42),'white','chassis',.16)
    # Thin side panels have actual wheel-arch cutouts and door openings.
    for sign in [-1,1]:
        x=sign*1.265
        for j in range(120):
            y0=-6+j*.10;y1=y0+.10;yc=(y0+y1)/2
            if sign>0 and (4.20<yc<5.25 or -1.05<yc<.15):continue
            def bottom(y):
                h=.38
                for axle in [3.85,-3.55]:
                    d=abs(y-axle)
                    if d<.53:h=max(h,.48+math.sqrt(.53**2-d*d))
                return h
            pts=[(x,y0,bottom(y0)),(x,y1,bottom(y1)),(x,y1,1.49),(x,y0,1.49)]
            if sign<0:pts.reverse()
            quad(g,pts,'paint')
        # Dark glazing, fine seals and structural pillars above the waist.
        intervals=[(-5.95,-1.05),(.15,4.20),(5.25,5.95)] if sign>0 else [(-5.95,5.95)]
        for start,end in intervals:
            count=max(1,round((end-start)/1.2));width=(end-start)/count
            for j in range(count):
                yc=start+(j+.5)*width
                g.box((x,yc,2.08),(.030,width-.02,1.14),'rubber','chassis',.018)
                g.box((x+sign*.018,yc,2.09),(.018,width-.10,1.04),'glass','chassis',.018)
                g.rod((x+sign*.03,yc-width/2+.05,2.38),(x+sign*.03,yc+width/2-.05,2.38),.009,'steel','chassis',8)
            for j in range(count+1):
                g.box((sign*1.245,start+j*width,2.1),(.065,.055,1.30),'white','chassis',.008)
        g.box((sign*1.245,0,2.65),(.065,11.95,.17),'white','chassis',.012)
        # White sweep and protective rub rail establish the green/white livery.
        for y0,y1 in [(-5.95,-1.1),(.20,4.18),(5.30,5.95)] if sign>0 else [(-5.95,5.95)]:
            g.rod((x+sign*.02,y0,1.45),(x+sign*.02,y1,1.45),.032,'white','chassis',12)
            g.rod((x+sign*.02,y0,.62),(x+sign*.02,y1,.62),.028,'rubber','chassis',10)
        for y in [-5.7,-2,1.7,5.7]:g.ellipsoid((sign*1.29,y,1.10),(.012,.060,.027),'gold','chassis',16,8)
        # Exposed arch lip follows the wheel opening instead of covering the tire.
        for y in [3.85,-3.55]:
            ps=[(sign*1.28,y+.535*math.cos(a),.48+.535*math.sin(a)) for a in [math.pi*j/48 for j in range(49)]]
            g.tube(ps,[.021]*len(ps),'white','chassis',10)
    # Front and rear panels, split windshield, destination display, lights and wipers.
    g.box((0,5.94,.95),(2.50,.12,1.12),'paint','chassis',.09)
    g.box((0,-5.94,1.22),(2.50,.12,1.72),'paint','chassis',.07)
    g.box((0,-5.975,2.27),(2.23,.07,.85),'glass','chassis',.06)
    for x in [-.60,.60]:
        g.box((x,5.976,2.02),(1.15,.065,1.28),'rubber','chassis',.05)
        g.box((x,6.018,2.03),(1.075,.020,1.16),'glass','chassis',.045)
        g.rod((x-.25,6.04,1.50),(x+.18,6.05,2.11),.012,'rubber','chassis',10)
        g.box((x*1.55,6.025,1.0),(.34,.045,.22),'white','chassis',.055)
        g.box((x*1.78,-6.02,1.04),(.15,.04,.40),'red','chassis',.03)
    g.box((0,6.016,2.75),(2.24,.04,.29),'black','chassis',.025)
    text_geometry(g,'GREENLINK',(0,6.045,2.66),.255,'chassis',region='gold')
    g.box((0,6.04,.45),(2.52,.17,.22),'rubber','chassis',.08)
    g.box((0,-6.04,.45),(2.52,.17,.22),'rubber','chassis',.07)
    # Door panels are independently skinned and open outward around vertical hinges.
    for name,front,width in [('door_front',5.25,1.05),('door_rear',.15,1.20)]:
        cy=front-width/2
        g.box((1.283,cy,1.48),(.045,width-.035,2.03),'rubber',name,.018)
        g.box((1.312,cy,1.02),(.022,width-.10,.65),'paint',name,.014)
        g.box((1.312,cy,1.98),(.022,width-.13,1.11),'glass',name,.015)
        g.rod((1.336,cy,.58),(1.336,cy,2.47),.012,'white',name,10)
        g.box((1.13,cy,.40),(.28,width,.08),'steel','chassis',.012)
        g.box((.93,cy,.53),(.26,width,.08),'rubber','chassis',.012)
    # Real treaded tires, rims, hubs, lug nuts and valve stems.
    for axle,y in [('front',3.85),('rear',-3.55)]:
        for side,sign in [('L',-1),('R',1)]:
            name='wheel_'+axle+'_'+side;c=Vector((sign*1.16,y,.48))
            g.torus(c,.355,.125,'rubber',name,72,16)
            g.rod(c+Vector((sign*.105,0,0)),c+Vector((sign*.140,0,0)),.285,'steel',name,48,segments=3)
            g.rod(c+Vector((sign*.135,0,0)),c+Vector((sign*.180,0,0)),.09,'chrome',name,32,segments=3)
            for j in range(10):
                a=j*math.tau/10;at=c+Vector((sign*.16,.20*math.sin(a),.20*math.cos(a)));g.rod(at,at+Vector((sign*.025,0,0)),.016,'chrome',name,10)
            for j in range(60):
                a=j*math.tau/60;at=c+Vector((0,.470*math.sin(a),.470*math.cos(a)));g.rod(at+Vector((-.080,0,0)),at+Vector((.080,0,0)),.008,'dark_paint',name,6)
    # Cabin seating and farebox, seen when doors open; driver marker is available.
    for y in [-4.55,-3.15,-1.75,.60,2.0,3.35]:
        for sign in [-1,1]:
            x=sign*.82;g.box((x,y,1.07),(.62,.56,.12),'cloth','chassis',.055)
            g.box((x,y-.25,1.42),(.62,.12,.66),'cloth','chassis',.045)
            g.rod((x,y,.85),(x,y,1.05),.045,'steel','chassis',12)
    g.box((-.70,4.8,1.22),(.58,.61,.12),'rubber','chassis',.04)
    g.box((-.70,4.55,1.56),(.58,.12,.66),'rubber','chassis',.04)
    g.torus((-.70,5.35,1.58),.20,.016,'rubber','chassis',40,10,axis='Z')
    g.box((.42,5.17,1.07),(.30,.35,.8),'steel','chassis',.03)
    for y in [4.10,-1.13]:g.rod((1.04,y,.48),(1.04,y,2.64),.019,'gold','chassis',12)
    # Roof equipment, radiator louvers, mirrors and the front two-bike carrier.
    g.box((0,-2.6,3.21),(1.80,4.2,.30),'white','chassis',.12)
    for j in range(20):g.box((0,-4.2+j*.16,3.375),(1.45,.025,.012),'dark_paint','chassis',.003)
    for j in range(16):g.box((0,-6.02,.91+j*.045),(1.32,.045,.014),'dark_paint','chassis',.005)
    for sign in [-1,1]:
        g.rod((sign*1.18,5.4,2.62),(sign*1.50,5.6,2.48),.022,'rubber','chassis',12)
        g.box((sign*1.52,5.58,2.32),(.09,.22,.39),'rubber','chassis',.035)
        g.box((sign*1.565,5.58,2.32),(.008,.17,.31),'chrome','chassis',.018)
    for x in [-.85,.85]:g.rod((x,6.11,.52),(x,6.60,.60),.023,'steel','chassis',12)
    for y in [6.30,6.60]:g.rod((-.9,y,.60),(.9,y,.60),.022,'steel','chassis',12)
    for x in [-.45,.45]:g.rod((x,6.30,.60),(x,6.55,1.0),.018,'steel','chassis',12)
    for sign in [-1,1]:text_geometry(g,'greenlink',(sign*1.298,2.0 if sign>0 else .4,1.13),.42,'chassis',rotation=(math.pi/2,0,sign*math.pi/2),region='white')
    text_geometry(g,'GREENLINK',(0,-6.021,2.05),.23,'chassis',rotation=(math.pi/2,0,0),region='white')
    g.object('greenlink_bus',P.material('greenlink_bus',P.OUT/'vehicles'),rig)
    for name,p in [('driver_seat',(-.70,4.8,1.18)),('board_point',(1.9,4.7,.10))]:
        o=bpy.data.objects.new(name,None);bpy.context.collection.objects.link(o);o.location=p
    P.export('vehicles','greenlink_bus',{'body_length_m':12,'body_width_m':2.55,'wheel_radius_m':.48,
        'rig':'chassis; steer_front_L/R parents of wheel_front_L/R; wheel_rear_L/R; door_front/rear',
        'axes':'Wheels local Y = world X; rotate -distance/.48 for forward -Z. Steering and door local Y = up. Positive door Y opens outward on right (+X).',
        'style':'Original Greenlink-inspired green-and-white transit livery, twelve-meter low-floor bus with bike rack; not manufacturer CAD or an exact fleet replica',
        'reference':'https://connections.greenvillesc.gov/152/About','collision':'Runtime vehicle/controller collision; no static skinned trimesh','double_sided':True},rig=rig)
if __name__=='__main__':main()
