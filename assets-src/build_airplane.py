"""Original 172-style high-wing trainer with specified runtime control pivots."""
from pathlib import Path
import sys,math
import bpy
from mathutils import Vector
sys.path.insert(0,str(Path(__file__).resolve().parent))
import pipeline as P
from geometry import Geometry,armature

def wing(g,x0,x1,leading,chord,z,region,bone,steps=20,chord_steps=24,thickness=.12,u0=0,u1=1,span_origin=None,span_length=None):
    # Symmetric thickness with mild camber; cross-section closes at trailing edge.
    rows=[]
    for j in range(steps+1):
        t=j/steps;x=x0+(x1-x0)*t;span_t=t if span_origin is None else (abs(x)-span_origin)/span_length;c=chord*(1-.12*span_t);lead=leading-.10*span_t;row=[]
        for k in range(chord_steps*2):
            side=1 if k<=chord_steps else -1;u=k/chord_steps if side==1 else 2-k/chord_steps
            u=u0+(u1-u0)*u
            yt=5*thickness*c*(.2969*math.sqrt(max(0,u))-.1260*u-.3516*u*u+.2843*u**3-.1036*u**4)
            camber=.015*c*math.sin(math.pi*u);row.append(g.vert((x,lead-u*c,z+side*yt+camber+abs(x)*.018),bone))
        rows.append(row)
    sides=chord_steps*2
    for j in range(steps):
        for k in range(sides):
            ids=(rows[j][k],rows[j+1][k],rows[j+1][(k+1)%sides],rows[j][(k+1)%sides])
            uv=[g.uv_at(region,j/steps,k/sides),g.uv_at(region,(j+1)/steps,k/sides),g.uv_at(region,(j+1)/steps,(k+1)/sides),g.uv_at(region,j/steps,(k+1)/sides)]
            if x1>x0:ids=tuple(reversed(ids));uv=list(reversed(uv))
            g.face(ids,uv)
    for r in [rows[0],list(reversed(rows[-1]))]:g.face(r,[g.uv_at(region,.5+.45*math.cos(k*math.tau/sides),.5+.45*math.sin(k*math.tau/sides)) for k in range(sides)])

def panel(g,verts,region,bone):
    ids=[g.vert(v,bone) for v in verts]
    g.face(ids,[g.uv_at(region,.05,.05),g.uv_at(region,.95,.05),g.uv_at(region,.95,.95),g.uv_at(region,.05,.95)][:len(ids)])

def text_geometry(g,text,pos,size,bone,rotation=(math.pi/2,0,math.pi),region='paint'):
    bpy.ops.object.text_add(location=pos,rotation=rotation);o=bpy.context.object;o.data.body=text;o.data.align_x='CENTER';o.data.size=size;o.data.extrude=.001;o.data.resolution_u=5
    bpy.ops.object.convert(target='MESH');start=len(g.v)
    for v in o.data.vertices:g.vert(o.matrix_world@v.co,bone)
    for f in o.data.polygons:g.face([start+i for i in f.vertices],[g.uv_at(region,.5,.5)]*len(f.vertices))
    bpy.data.objects.remove(o,do_unlink=True)

def main():
    P.reset();g=Geometry();bones={'airframe':((0,0,0),(0,0,.3),None),'prop':((0,4.06,1.43),(0,4.20,1.43),'airframe'),
        'elevator':((0,-3.42,1.44),(0,-3.42,1.60),'airframe'),'rudder':((0,-3.85,1.5),(0,-3.85,2.5),'airframe')}
    for side,sign in [('L',-1),('R',1)]:
        bones['aileron_'+side]=((sign*3.8,.649,2.284),(sign*3.8,.649,2.444),'airframe')
        bones['flap_'+side]=((sign*1.8,.635,2.248),(sign*1.8,.635,2.408),'airframe')
        bones['gear_'+side]=((sign*.44,.25,1.04),(sign*.44,.25,1.20),'airframe')
    bones['gear_nose']=((0,2.7,1.03),(0,2.7,1.19),'airframe');rig=armature('airplane_rig',bones)
    # Continuous fuselage loft, cowling and subtly raised tail cone.
    keys=[(-3.97,1.42,.07,.08),(-3.2,1.44,.16,.17),(-2.2,1.47,.26,.26),(-1,1.50,.42,.36),
          (0,1.50,.56,.48),(1.15,1.50,.62,.56),(1.85,1.43,.48,.52),(2.4,1.38,.39,.44),(3.45,1.40,.35,.37),(3.90,1.43,.19,.22)]
    ps=[];rs=[]
    for a,b in zip(keys,keys[1:]):
        for j in range(7):
            t=j/7;y,z,rz,rx=[a[k]*(1-t)+b[k]*t for k in range(4)];ps.append((0,y,z));rs.append((rz,rx))
    ps.append((0,keys[-1][0],keys[-1][1]));rs.append((keys[-1][2],keys[-1][3]));g.tube(ps,rs,'white','airframe',64)
    # Side cheatline and door/window frames track the cabin rather than decals.
    for sign in [-1,1]:
        side='L' if sign<0 else 'R'
        x=sign*.568
        panel(g,[(x,.0,1.61),(x,1.24,1.63),(sign*.46,1.69,1.95),(sign*.51,.12,2.01)],'glass','airframe')
        panel(g,[(sign*.51,-.73,1.60),(sign*.566,-.04,1.61),(sign*.51,.08,2.01),(sign*.39,-.75,1.93)],'glass','airframe')
        for a,b in [((x,0,1.61),(x,1.24,1.63)),((x,1.24,1.63),(sign*.46,1.69,1.95)),((sign*.46,1.69,1.95),(sign*.51,.12,2.01)),((sign*.51,.12,2.01),(x,0,1.61))]:g.rod(a,b,.015,'steel','airframe',12)
        g.rod((sign*.566,.02,1.07),(sign*.569,.0,1.62),.003,'dark_paint','airframe',8)
        g.rod((sign*.566,1.23,1.08),(sign*.57,1.24,1.63),.003,'dark_paint','airframe',8)
        g.rod((sign*.58,.85,1.50),(sign*.58,1.02,1.50),.012,'chrome','airframe',12)
        g.tube([(sign*.18,-3.0,1.50),(sign*.43,-1.15,1.42),(sign*.558,0,1.38),(sign*.52,1.38,1.30),(sign*.37,3.45,1.36)],[.022]*5,'paint','airframe',12)
        # Door steps and wing struts.
        g.rod((sign*.55,.45,1.02),(sign*.85,.45,.76),.018,'steel','airframe',16)
        g.box((sign*.85,.45,.76),(.30,.18,.032),'rubber','airframe',.01)
        g.rod((sign*.49,.42,1.04),(sign*3.38,.75,2.34),.022,'white','airframe',24,segments=6)
        wing(g,sign*.45,sign*5.50,1.78,1.52,2.20,'white','airframe',24,28,.105,u1=.76,span_origin=.45,span_length=5.05)
        # Separate rigidly skinned trailing surfaces at the hinge line.
        wing(g,sign*3.00,sign*5.40,1.78,1.52,2.20,'paint','aileron_'+side,12,12,.105,u0=.765,span_origin=.45,span_length=5.05)
        wing(g,sign*.70,sign*2.92,1.78,1.52,2.20,'white','flap_'+side,12,12,.105,u0=.765,span_origin=.45,span_length=5.05)
        g.ellipsoid((sign*5.43,.93,2.34),(.045,.18,.035),'red' if sign<0 else 'paint','airframe',20,12)
        # Horizontal stabilizer plus hinged elevator, visually separated.
        wing(g,sign*.08,sign*1.85,-2.88,.83,1.43,'white','airframe',12,16,.09)
        wing(g,sign*.08,sign*1.83,-3.53,.45,1.44,'paint','elevator',12,12,.07)
    panel(g,[(-.46,1.69,1.95),(.46,1.69,1.95),(.33,2.14,1.64),(-.33,2.14,1.64)],'glass','airframe')
    for x in [-.46,.46]:g.rod((x,1.69,1.95),(x*.72,2.14,1.64),.012,'white','airframe',12)
    g.rod((0,1.69,1.95),(0,2.14,1.64),.012,'white','airframe',12)
    # Swept fixed vertical fin and rudder, closed thin prism.
    for sign in [-1,1]:
        x=sign*.055
        panel(g,[(x,-3.83,1.42),(x,-2.66,1.52),(x,-3.30,2.68),(x,-3.81,2.72)],'white','airframe')
        panel(g,[(x,-3.83,1.42),(x,-4.14,1.42),(x,-4.02,2.65),(x,-3.81,2.72)],'paint','rudder')
    g.rod((0,-3.30,2.68),(0,-3.81,2.72),.056,'white','airframe',16)
    # Ground-contact wheels and fixed-gear style struts (arcade retract hinges).
    for side,sign in [('L',-1),('R',1)]:
        bone='gear_'+side;c=Vector((sign*1.12,.12,.25))
        g.rod((sign*.44,.25,1.04),c+Vector((0,0,.04)),.040,'white',bone,24,segments=8)
        g.torus(c,.19,.060,'rubber',bone,72,16);g.rod(c+Vector((-.075,0,0)),c+Vector((.075,0,0)),.085,'steel',bone,32)
        g.ellipsoid(c+Vector((0,0,.11)),(.10,.36,.15),'white',bone,32,16)
    c=Vector((0,2.70,.21));g.rod((0,2.70,1.03),c,.035,'steel','gear_nose',24,segments=6)
    g.torus(c,.155,.055,'rubber','gear_nose',72,16);g.rod(c+Vector((-.065,0,0)),c+Vector((.065,0,0)),.065,'steel','gear_nose',32)
    g.ellipsoid(c+Vector((0,.02,.075)),(.075,.28,.115),'white','gear_nose',32,16)
    # Spinner and two gently tapered propeller blades in the X/Z plane.
    g.rod((0,3.91,1.43),(0,4.14,1.43),.19,'steel','prop',48,radius2=.005,segments=12)
    for sign in [-1,1]:
        ps=[(sign*.12,4.06,1.43+sign*.07),(sign*.48,4.06,1.43+sign*.16),(sign*.94,4.045,1.43+sign*.30)]
        g.tube(ps,[(.015,.090),(.015,.12),(.005,.035)],'black','prop',24)
        g.ellipsoid(ps[-1],(.070,.018,.065),'white','prop',20,12)
    for sign in [-1,1]:
        g.ellipsoid((sign*.23,3.73,1.41),(.13,.02,.08),'black','airframe',24,12)
        g.rod((sign*.27,3.0,1.02),(sign*.27,3.0,.84),.018,'steel','airframe',16)
    g.rod((0,.5,2.22),(0,.35,2.53),.009,'white','airframe',12)
    for sign in [-1,1]:
        text_geometry(g,'SWAMP RABBIT',(sign*.58,.6,1.24),.10,'airframe',rotation=(math.pi/2,0,sign*math.pi/2),region='paint')
        g.ellipsoid((sign*.061,-3.47,2.34),(.006,.095,.065),'paint','airframe',16,8)
        for y in [-3.50,-3.43]:g.ellipsoid((sign*.063,y,2.44),(.006,.023,.085),'paint','airframe',16,8)
    # The label is original game livery; no manufacturer logo or real registration.
    g.object('airplane',P.material('vehicle_atlas',P.OUT/'vehicles','vehicle_atlas'),rig)
    seat=bpy.data.objects.new('seat',None);bpy.context.collection.objects.link(seat);seat.location=(-.26,.91,1.08)
    P.export('vehicles','airplane',{'style':'Original high-wing 172-style trainer, Swamp Rabbit livery; not a certified aircraft model',
        'reference':'https://cessna.txtav.com/-/media/cessna/files/product-cards/piston/skyhawk_product_card.pdf',
        'double_sided':True,'nominal_dimensions_m':{'span':11,'length':8.28,'height':2.72},'seat_godot_m':[-.26,1.08,-.91],
        'axes':{'prop':'local Y = forward -Z','aileron_L/R':'local X = world X','elevator':'local X = world X','gear_nose/L/R':'local X = world X; arcade +90 degree retract','rudder':'local Y = world vertical','flap_L/R':'local X = world X'},
        'pilot_fit':'Rider sit hip at Y0.58, so subtract (0,.58,0) from seat when placing rider root'},rig=rig,texture_stem='vehicle_atlas')
if __name__=='__main__':main()
