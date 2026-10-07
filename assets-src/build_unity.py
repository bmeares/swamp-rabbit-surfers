"""Unity Park bridge and Honor Tower interpretations, based on built photographs."""
from pathlib import Path
import sys,math,bpy
from mathutils import Vector
sys.path.insert(0,str(Path(__file__).resolve().parent))
import pipeline as P
from geometry import Geometry

def beam(g,a,b,width,depth,region='paint'):
    a,b=Vector(a),Vector(b);axis=(b-a).normalized();u=axis.cross(Vector((0,0,1)))
    if u.length<.01:u=Vector((1,0,0))
    u.normalize();v=axis.cross(u).normalized();ids=[]
    for c in [a,b]:
        for su,sv in [(-1,-1),(1,-1),(1,1),(-1,1)]:ids.append(g.vert(c+u*su*width/2+v*sv*depth/2))
    for f in [(3,2,1,0),(4,5,6,7),(0,1,5,4),(1,2,6,5),(2,3,7,6),(3,0,4,7)]:g.face([ids[i] for i in f],[g.uv_at(region,u,v) for u,v in [(0,0),(1,0),(1,1),(0,1)]])

def finish(g,name,meta):
    o=g.object(name,P.material('unity_atlas',P.OUT/'landmarks'))
    return P.export('landmarks',name,meta,texture_stem='unity_atlas')

def bridge(west=False):
    P.reset();g=Geometry();length=34 if west else 51;width=4;name='unity_park_bridge_west' if west else 'unity_park_bridge';n=170 if west else 255
    def z(x):return -.35*(x/(length/2))**2
    # Individual eased timber planks, plus continuous physics ribbon below.
    for i in range(n):
        x=-length/2+(i+.5)*length/n;g.box((x,0,z(x)-.07),(length/n-.005,width,.14),'wood',None,.005)
        if i%5==0:
            for y in [-1.65,1.65]:g.rod((x,y,z(x)),(x,y,z(x)+.004),.011,'steel',None,12)
    segments=102 if not west else 68
    for side in [-1,1]:
        y=side*2.08
        for i in range(segments):
            x0=-length/2+length*i/segments;x1=-length/2+length*(i+1)/segments
            if west and (x0 < -length/2+3 or x1 > length/2-3):continue
            beam(g,(x0,y,z(x0)+1.28),(x1,y,z(x1)+1.28),.12,.13)
            beam(g,(x0,y,z(x0)-.26),(x1,y,z(x1)-.26),.18,.28,'dark_paint')
            if west:
                for j in range(1,10):beam(g,(x0,y,z(x0)+j*.116),(x1,y,z(x1)+j*.116),.035,.037,'dark_paint')
            else:
                for j in range(1,11):g.rod((x0,y,z(x0)+j*.108),(x1,y,z(x1)+j*.108),.006,'steel',None,6)
            if i%3==0:beam(g,(x0,y,z(x0)),(x0,y,z(x0)+1.28),.065,.075)
        if not west:
            for i in range(511):
                x=-length/2+length*i/510;g.rod((x,y,z(x)+.10),(x,y,z(x)+1.19),.006,'steel',None,6)
        else:
            for i in range(2,15):
                x0=-length/2+i*2;x1=x0+2;beam(g,(x0,y,z(x0)+(.12 if i%2==0 else 1.2)),(x1,y,z(x1)+(1.2 if i%2==0 else .12)),.12,.15)
    for i in range(26 if not west else 18):
        x=-length/2+i*length/(25 if not west else 17);beam(g,(x,-2.08,z(x)-.17),(x,2.08,z(x)-.17),.15,.18,'dark_paint')
    if not west:
        for x in [-16,16]:
            for side in [-1,1]:
                y=side*2.6
                # Twin flange/web construction preserves the open steel-column profile.
                for dx in [-.18,.18]:g.box((x+dx,y,3.9),(.07,.48,12.2),'paint',None,.01)
                g.box((x,y,3.9),(.32,.065,12.2),'paint',None,.008)
                g.box((x,y,-2.17),(.8,.9,.15),'dark_paint',None,.018)
                for dx in [-.25,.25]:
                    for dy in [-.3,.3]:g.rod((x+dx,y+dy,-2.09),(x+dx,y+dy,-2.04),.035,'steel',None,12)
            beam(g,(x,-2.8,8.75),(x,2.8,8.75),.30,.32)
            for side in [-1,1]:beam(g,(x,side*2.6,9.65),(x,0,8.80),.24,.24)
        for side in [-1,1]:
            y=side*2.6
            def cable(x):return Vector((x,y,2.05+7.6*(x/16)**2))
            for i in range(96):
                x0=-16+i/3;x1=x0+1/3;g.rod(cable(x0),cable(x1),.044,'steel',None,12)
                if i%6==0:g.rod(cable(x0),(x0,side*2.08,z(x0)+.05),.018,'steel',None,12,segments=6)
            for sign in [-1,1]:g.rod(cable(sign*16),(sign*length/2,y,z(length/2)),.044,'steel',None,12,segments=16)
    mat=P.material('unity_atlas',P.OUT/'landmarks');g.object(name,mat)
    ncol=100;verts=[(x,y,z(x)) for x in [-length/2+i*length/ncol for i in range(ncol+1)] for y in [-2,2]]
    faces=[(2*i,2*i+2,2*i+3,2*i+1) for i in range(ncol)];uv=[[(0,0),(1,0),(1,1),(0,1)]]*ncol;P.mesh('deck-colonly',verts,faces,uv)
    P.export('landmarks',name,{'length_m':length,'deck_width_m':width,'origin':'Deck midpoint Y=0, span X; endpoints Y=-.35 m',
        'style':'Spinks Family Bridge, low Warren side truss and horizontal rails' if west else 'Auro Bridge, weathering-steel portals and paired suspension cables; no invented arch',
        'references':['https://www.greenvillesc.gov/1875/Trails-Bridges','https://www.wyff4.com/article/spinks-bridge-opens-early-at-unity-park/38058519'] if west else ['https://www.visitgreenvillesc.com/things-to-do/outdoor-activities/swamp-rabbit-trail/'],
        'collision':'Continuous deck-colonly, open under span; world builder supplies simple side-rail collision. Authored requested dimensions.'},texture_stem='unity_atlas')

def tower():
    P.reset();g=Geometry();height=38.1;deck=30.18
    g.rod((0,0,0),(0,0,.10),8,'skin',None,128,segments=2)
    g.box((0,0,deck/2),(1.55,1.55,deck),'glass',None,.025)
    for x in [-.82,.82]:
        for y in [-.82,.82]:beam(g,(x,y,0),(x,y,deck),.06,.06,'steel')
    def p(a,z):
        radius=3.70+.40*math.sin(math.pi*z/height);twist=z/height*math.pi*.6
        return Vector((radius*math.cos(a+twist),radius*math.sin(a+twist),z))
    for corner in range(6):
        a=corner*math.pi/3
        for i in range(60):g.rod(p(a,height*i/60),p(a,height*(i+1)/60),.085,'dark_paint',None,12)
    for i in range(190):
        z=.25+(height-.40)*i/189
        if deck+.02<z<deck+2.15:continue
        for corner in range(6):
            a=corner*math.pi/3;beam(g,p(a,z),p(a+math.pi/3,z),.11,.15,'paint' if i%3 else 'gold')  # b39: 15 cm louvers (was 7): the DJI footage reads a near-solid copper shell, not an open lattice
    # Individually modeled stair treads, helical rails and vertical balusters.
    for i in range(168):
        a=i*math.pi*8/168;z=.16+(deck-.16)*i/168;c=Vector((2.08*math.cos(a),2.08*math.sin(a),z))
        before=len(g.v);g.box(c,(1.45,.60,.115),'steel',None,.015)
        for j in range(before,len(g.v)):
            q=Vector(g.v[j])-c;g.v[j]=tuple(c+Vector((q.x*math.cos(a)-q.y*math.sin(a),q.x*math.sin(a)+q.y*math.cos(a),q.z)))
        for r in [1.38,2.80]:
            a1=(i+1)*math.pi*8/168;g.rod((r*math.cos(a),r*math.sin(a),z+1.05),(r*math.cos(a1),r*math.sin(a1),deck*(i+1)/168+1.05),.025,'steel',None,10)
            if i%2==0:g.rod((r*math.cos(a),r*math.sin(a),z),(r*math.cos(a),r*math.sin(a),z+1.05),.015,'steel',None,8)
    g.rod((0,0,deck-.18),(0,0,deck),3.78,'skin',None,96,segments=2)
    for i in range(96):
        a=i*math.tau/96;b=(i+1)*math.tau/96
        g.rod((3.75*math.cos(a),3.75*math.sin(a),deck+1.2),(3.75*math.cos(b),3.75*math.sin(b),deck+1.2),.025,'steel',None,10)
        g.rod((3.75*math.cos(a),3.75*math.sin(a),deck),(3.75*math.cos(a),3.75*math.sin(a),deck+1.2),.012,'steel',None,8)
    g.rod((0,0,height-.10),(0,0,height),3.68,'dark_paint',None,6)
    g.v=[(x,y,min(height,max(0,z))) for x,y,z in g.v]
    mat=P.material('unity_atlas',P.OUT/'landmarks');g.object('unity_park_observation_tower',mat)
    for name,z,r in [('plaza-colonly',.1,8),('observation_deck-colonly',deck,3.78)]:
        verts=[(r*math.cos(i*math.tau/96),r*math.sin(i*math.tau/96),z) for i in range(96)];P.mesh(name,verts,[tuple(range(96))],[[((v[0]/r+1)/2,(v[1]/r+1)/2) for v in verts]])
    anchor=bpy.data.objects.new('viewpoint',None);bpy.context.collection.objects.link(anchor);anchor.location=(2,0,deck)
    P.export('landmarks','unity_park_observation_tower',{'height_m':height,'deck_height_m':deck,'viewpoint_godot_m':[2,deck,0],
        'style':'Twisting six-sided weathering-steel louver shell, open observation band, elevator core and spiral stair',
        'reference':'https://www.endrestudio.com/project-uptower.html','collision':'Plaza and observation deck only. Stairs are visual; use an elevator interaction for viewpoint access. Authored interpretation, not structural plans.'},texture_stem='unity_atlas')
if __name__=='__main__':
    for name in sys.argv[sys.argv.index('--')+1:]:
        if name=='auro':bridge(False)
        elif name=='spinks':bridge(True)
        elif name=='tower':tower()
