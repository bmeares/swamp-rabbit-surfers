"""Sirrine Stadium: three open arches, curved bleachers and a playable field."""
from pathlib import Path
import sys,math,json
import bpy
from mathutils import Vector
sys.path.insert(0,str(Path(__file__).resolve().parent))
import pipeline as P
from geometry import Geometry
from build_cafe import box,append_text
from build_civic_v2 import quad,marker,collision_box
P.EVIDENCE=P.ROOT/'.claude/mailbox/game-v2-polish/evidence';NAME='sirrine_stadium'

def floor(g,c,pts,region='skin'):
    if (Vector(pts[1])-Vector(pts[0])).cross(Vector(pts[2])-Vector(pts[0])).z<0:pts=list(reversed(pts))
    quad(g,pts,region)
    if c is not None:quad(c,pts,region)

def build(low=False):
    P.reset();g=Geometry();walk=Geometry();name=NAME+('_lod1' if low else '')
    def edge(c,s,region='skin'):
        if low:box(g,c,s,region)
        else:g.box(c,s,region,bevel=.012,bevel_segments=1)
    def label(text,where,size,region):
        if not low:
            append_text(g,text,where,size,region)
            return
        bpy.ops.object.text_add(location=where,rotation=(math.pi/2,0,math.pi))
        obj=bpy.context.object;obj.data.body=text;obj.data.align_x='CENTER';obj.data.size=size
        obj.data.resolution_u=2;obj.data.extrude=0;obj.data.bevel_depth=0
        bpy.ops.object.convert(target='MESH');start=len(g.v)
        for v in obj.data.vertices:g.vert(obj.matrix_world@v.co)
        for f in obj.data.polygons:g.face([start+i for i in f.vertices],[g.uv_at(region,.5,.5)]*len(f.vertices))
        bpy.data.objects.remove(obj,do_unlink=True)
    def stone(a,b,z0,z1,region='dark_paint'):
        a,b=Vector(a),Vector(b);length=(b-a).length
        nx=max(1,math.ceil(length/2.56));nz=max(1,math.ceil((z1-z0)/3.4))
        for i in range(nx):
            p=a.lerp(b,i/nx);q=a.lerp(b,(i+1)/nx)
            for j in range(nz):
                za=z0+(z1-z0)*j/nz;zb=z0+(z1-z0)*(j+1)/nz
                quad(g,[(p.x,p.y,za),(q.x,q.y,za),(q.x,q.y,zb),(p.x,p.y,zb)],region,
                     [(0,0),(length/nx/2.56,0),(length/nx/2.56,(zb-za)/3.4),(0,(zb-za)/3.4)])
    # Terrain remains visible outside the field and narrow paved circulation strips.
    floor(Geometry(),walk,[(-26,-57,0),(26,-57,0),(26,57,0),(-26,57,0)])
    for xa,xb,ya,yb in [(-60,-53,-64,64),(53,60,-64,64),(-60,60,62,68),
                        (-23,23,72,88),(-4,4,57,72)]:
        floor(g,walk,[(xa,ya,0),(xb,ya,0),(xb,yb,0),(xa,yb,0)],'rubber')
    # Continuous play surface, with correctly proportioned American football markings.
    for j in range(24):
        y=-54.864+j*4.572
        floor(g,None,[(-24.384,y,.008),(24.384,y,.008),(24.384,y+4.572,.008),(-24.384,y+4.572,.008)],'cloth' if j%2==0 else 'pants')
    for x in [-24.384,24.384]:box(g,(x,0,.012),(.12,109.848,.008),'white')
    for y in [-54.864,54.864]+[-45.72+j*4.572 for j in range(21)]:
        box(g,(0,y,.014),(48.888,.10,.008),'white')
    for j in range(101):
        y=-45.72+j*.9144
        for x in [-23.5,-8.128,8.128,23.5]:box(g,(x,y,.015),(.56,.065,.008),'white')
    # Numbers are native curve-derived geometry, rotated flat onto the field.
    for j in range(1,10):
        y=-45.72+j*9.144;field_label=str(min(j,10-j)*10)
        for side in [-1,1]:
            bpy.ops.object.text_add(location=(side*20.3,y,.022),rotation=(0,0,-side*math.pi/2))
            obj=bpy.context.object;obj.data.body=field_label;obj.data.align_x='CENTER';obj.data.align_y='CENTER'
            obj.data.size=1.65;obj.data.resolution_u=2 if low else 5
            bpy.ops.object.convert(target='MESH');start=len(g.v)
            for v in obj.data.vertices:g.vert(obj.matrix_world@v.co)
            for f in obj.data.polygons:g.face([start+i for i in f.vertices],[g.uv_at('white',.5,.5)]*len(f.vertices))
            bpy.data.objects.remove(obj,do_unlink=True)
    for side in [-1,1]:
        y=side*56.5
        g.rod((0,y,0),(0,y,3.05),.10,'leather',sides=8 if low else 16)
        g.rod((-2.82,y,3.05),(2.82,y,3.05),.07,'leather',sides=8 if low else 16)
        for x in [-2.82,2.82]:g.rod((x,y,3.05),(x,y,8.3),.065,'leather',sides=8 if low else 16)
        marker('goal_'+str(side),(0,y,3.05))
    # Curved opposing stands with three actual access cuts per side.
    rows=28
    ys=sorted(set([-60+i*5 for i in range(25)]+[-31.5,-28.5,-1.5,1.5,28.5,31.5]))
    def sx(row,y,side):return side*(29.5+row*.78+5*(y/60)**2)
    for side in [-1,1]:
        for row in range(rows):
            z=.22+row*.32
            for ya,yb in zip(ys,ys[1:]):
                aisle=any(abs((ya+yb)/2-c)<1.5 for c in [-30,0,30])
                if aisle and row>=15:continue
                pts=[(sx(row,ya,side),ya,z),(sx(row+1,ya,side),ya,z),
                     (sx(row+1,yb,side),yb,z),(sx(row,yb,side),yb,z)]
                floor(g,None,pts,'skin')
                # Riser closes the stepped exterior silhouette.
                quad(g,[(sx(row,ya,side),ya,max(0,z-.32)),(sx(row,yb,side),yb,max(0,z-.32)),
                        (sx(row,yb,side),yb,z),(sx(row,ya,side),ya,z)],'skin')
                if not aisle:
                    a=(sx(row+.65,ya,side),ya,z+.42);b=(sx(row+.65,yb,side),yb,z+.42)
                    # Bench plank top and sides. LOD keeps the visible continuous plank.
                    quad(g,[(a[0]-.23,ya,a[2]),(a[0]+.23,ya,a[2]),(b[0]+.23,yb,b[2]),(b[0]-.23,yb,b[2])],'chrome')
                    if not low:
                        for delta in [-.23,.23]:quad(g,[(a[0]+delta,ya,a[2]-.055),(b[0]+delta,yb,b[2]-.055),
                                                       (b[0]+delta,yb,b[2]),(a[0]+delta,ya,a[2])],'steel')
                        for yy in [ya+.6,yb-.6]:
                            x=sx(row+.65,yy,side);g.rod((x,yy,z),(x,yy,z+.42),.026,'steel',sides=4)
                else:
                    floor(g,None,[(sx(row,ya,side),ya,z+.009),(sx(row+.12,ya,side),ya,z+.009),
                                  (sx(row+.12,yb,side),yb,z+.009),(sx(row,yb,side),yb,z+.009)],'white')
                # Smooth support surface beneath all seats gives continuous walkable tiers.
                floor(Geometry(),walk,[(sx(row,ya,side),ya,z),(sx(row+1,ya,side),ya,z+.32),
                                       (sx(row+1,yb,side),yb,z+.32),(sx(row,yb,side),yb,z)],'skin')
        # Low WPA stone plinth, concrete cap, and exposed grey rakers/columns above it.
        for ya,yb in zip(ys,ys[1:]):
            a=(sx(28,ya,side),ya,9.18);b=(sx(28,yb,side),yb,9.18)
            opening=any(abs((ya+yb)/2-c)<1.5 for c in [-30,0,30])
            if opening:continue
            stone((a[0],ya,0),(b[0],yb,0),0,1.35)
            g.rod((a[0],ya,1.38),(b[0],yb,1.38),.12,'skin',sides=4)
            yy=(ya+yb)/2;xx=sx(28,yy,side)
            g.rod((xx,yy,0),(xx,yy,9.18),.17,'steel',sides=4 if low else 8)
            g.rod((sx(0,yy,side),yy,.22),(xx,yy,9.02),.20,'steel',sides=4)
            g.rod(a,b,.18,'skin',sides=4)
            g.rod((a[0],ya,10.2),(b[0],yb,10.2),.035,'steel',sides=4 if low else 8)
            for t in ([0,.5] if low else [0,.25,.5,.75]):
                yy=ya+t*(yb-ya);x=sx(28,yy,side);g.rod((x,yy,9.18),(x,yy,10.2),.025,'steel',sides=4)
        # Ground-level front retaining curb, in the school's red.
        for j in range(24):
            ya=-60+j*5;yb=ya+5
            quad(g,[(sx(0,ya,side),ya,.02),(sx(0,yb,side),yb,.02),
                    (sx(0,yb,side),yb,.55),(sx(0,ya,side),ya,.55)],'red')
        for yy in [-30,0,30]:
            for dy in [-1.55,1.55]:
                a=(sx(0,yy+dy,side),yy+dy,1.0);b=(sx(15,yy+dy,side),yy+dy,6.0)
                g.rod(a,b,.032,'steel',sides=4 if low else 8)
                a=(sx(15,yy+dy,side),yy+dy,6.0);b=(sx(28,yy+dy,side),yy+dy,10.0)
                g.rod(a,b,.032,'steel',sides=4 if low else 8)
            floor(g,walk,[(sx(28,yy-1.5,side),yy-1.5,0),(sx(15,yy-1.5,side),yy-1.5,5.02),
                          (sx(15,yy+1.5,side),yy+1.5,5.02),(sx(28,yy+1.5,side),yy+1.5,0)],'rubber')
            outer=sx(28,yy,side)
            for dy in [-1.8,1.8]:
                edge((outer,yy+dy,1.6),(.7,.6,3.2),'dark_paint')
                collision_box(f'access_pier_{side}_{yy}_{dy}-colonly',(outer,yy+dy,1.6),(.7,.6,3.2))
            edge((outer,yy,3.45),(.85,4.2,.5),'skin')
            collision_box(f'access_lintel_{side}_{yy}-colonly',(outer,yy,3.45),(.85,4.2,.5))
            marker(f'stand_entry_{side}_{yy}',(outer+side*.8,yy,0))
        for yy in [-60,60]:
            for row in range(28):
                stone((sx(row,yy,side),yy,0),(sx(row+1,yy,side),yy,0),0,.22+(row+1)*.32)
                g.rod((sx(row,yy,side),yy,.22+row*.32),(sx(row+1,yy,side),yy,.22+(row+1)*.32),.10,'skin',sides=4)
    # Fieldstone retaining returns flank the gateway approach.
    for side in [-1,1]:
        a=(side*22,79,0);b=(side*55,63,0);stone(a,b,0,1.35)
        g.rod((a[0],a[1],1.4),(b[0],b[1],1.4),.12,'skin',sides=4)
    # Fine alpha-cut chain-link with actual posts/rails and a six-metre entrance gap.
    fencecol=Geometry()
    def fence(a,b):
        a,b=Vector(a),Vector(b);length=(b-a).length;steps=math.ceil(length/3)
        for i in range(steps):
            p=a.lerp(b,i/steps);q=a.lerp(b,(i+1)/steps)
            ps=[(p.x,p.y,.02),(q.x,q.y,.02),(q.x,q.y,1.52),(p.x,p.y,1.52)]
            quad(g,ps,'hair');quad(fencecol,ps,'hair')
            g.rod((p.x,p.y,0),(p.x,p.y,1.6),.030,'steel',sides=4 if low else 8)
            g.rod((p.x,p.y,1.55),(q.x,q.y,1.55),.023,'steel',sides=4 if low else 6)
    for x in [-26.5,26.5]:fence((x,-60,0),(x,60,0))
    fence((-26.5,-60,0),(26.5,-60,0));fence((-26.5,60,0),(-3,60,0));fence((3,60,0),(26.5,60,0))
    P.mesh('fence-colonly',fencecol.v,fencecol.f)
    # West press box with a long glazed front.
    edge((-52,0,11),(7,22,4),'paint');collision_box('press_box-colonly',(-52,0,11),(7,22,4))
    box(g,(-48.45,0,11.5),(.08,20,1.5),'glass');edge((-52,0,13.15),(7.5,22.5,.3),'rubber')
    for y in range(-10,11,2):box(g,(-48.36,y,11.5),(.10,.05,1.55),'chrome')
    # Small brick service/restroom block behind the home stands.
    box(g,(-52,-72,1.65),(10,8,3.3),'wood');collision_box('field_house-colonly',(-52,-72,1.65),(10,8,3.3))
    for a,b in [((-57,-76.01,0),(-47,-76.01,0)),((-47,-76,0),(-47,-68,0)),
                ((-47,-67.99,0),(-57,-67.99,0)),((-57.01,-68,0),(-57.01,-76,0))]:stone(a,b,0,3.3,'wood')
    edge((-52,-72,3.42),(10.4,8.4,.24),'skin')
    box(g,(-52,-67.92,1.30),(1.6,.10,2.6),'steel');box(g,(-49,-67.92,2.2),(1.2,.08,.65),'glass')
    floor(g,walk,[(-58,-78,0),(-46,-78,0),(-46,-64,0),(-58,-64,0)],'rubber')
    marker('restroom_entry',(-52,-67.5,0))
    # Floodlight clusters: isolated emission, four matching engine anchors.
    for x in [-56,56]:
        for y in [-54,54]:
            g.rod((x,y,0),(x,y,25),.30,'steel',sides=8 if low else 20,radius2=.17)
            for z in [24,25.4]:
                g.rod((x,y-2.2,z),(x,y+2.2,z),.07,'steel',sides=6)
                for j in range(5):
                    yy=y-1.8+j*.9
                    edge((x,yy,z),(.40,.70,.58),'steel')
                    box(g,(x+(.22 if x<0 else -.22),yy,z),(.025,.55,.42),'gold')
            marker('light_'+str(x)+'_'+str(y),(x,y,24.7))
    # Genuine triple arch entrance; all openings remain traversable at grade.
    for x in [-8.1,-2.7,2.7,8.1]:
        edge((x,82,3.2),(1.4,1.2,6.4),'paint')
        collision_box('gate_pier_'+str(x)+'-colonly',(x,82,3.2),(1.4,1.2,6.4))
    archcol=Geometry()
    for cx in [-5.4,0,5.4]:
        for j in range(40):
            xa=cx-2+4*j/40;xb=cx-2+4*(j+1)/40
            za=3.2+math.sqrt(max(0,4-(xa-cx)**2));zb=3.2+math.sqrt(max(0,4-(xb-cx)**2))
            for target in [g,archcol]:
                for y in [81.4,82.6]:quad(target,[(xa,y,za),(xb,y,zb),(xb,y,6.4),(xa,y,6.4)],'paint')
                quad(target,[(xa,81.4,za),(xa,82.6,za),(xb,82.6,zb),(xb,81.4,zb)],'paint')
                quad(target,[(xa,81.4,6.4),(xb,81.4,6.4),(xb,82.6,6.4),(xa,82.6,6.4)],'paint')
    P.mesh('gate_arch-colonly',archcol.v,archcol.f)
    edge((0,82,6.8),(17.6,1.2,.8),'paint');collision_box('gate_lintel-colonly',(0,82,6.8),(17.6,1.2,.8))
    edge((0,82,7.25),(18,1.5,.16),'skin')
    label('S I R R I N E  S T A D I U M',(0,82.67,5.82),.46,'wood')
    # Low ticket buildings flank the portal, with standing-seam hipped roofs.
    for side in [-1,1]:
        x=side*14.8;edge((x,78,1.65),(10.6,9,3.3),'paint')
        collision_box('ticket_'+str(side)+'-colonly',(x,78,1.65),(10.6,9,3.3))
        for dx in [-3,0,3]:
            box(g,(x+dx,82.56,1.8),(1.8,.12,1.6),'glass')
            if not low:
                for z in [1.0,2.6]:edge((x+dx,82.63,z),(2,.16,.10),'skin')
        for ya,yb in [(73.2,78),(82.8,78)]:
            quad(g,[(x-5.6,ya,3.3),(x+5.6,ya,3.3),(x+3.8,yb,5),(x-3.8,yb,5)],'rubber')
        for s in [-1,1]:
            ids=[g.vert(p) for p in [(x+s*5.6,73.2,3.3),(x+s*5.6,82.8,3.3),(x+s*3.8,78,5)]]
            g.face(ids,[g.uv_at('rubber',u,v) for u,v in [(0,0),(1,0),(.5,1)]])
    # Perimeter rail leaves the full entrance corridor open.
    for side in [-1,1]:
        x=side*58.5
        for y in range(-73,74,3):
            g.rod((x,y,0),(x,y,1.7),.032,'steel',sides=4 if low else 8)
            for z in [.2,1,1.7]:g.rod((x,y,z),(x,min(y+3,75),z),.020,'steel',sides=4)
    edge((0,-74,5.6),(13,.8,6),'red');collision_box('scoreboard-colonly',(0,-74,5.6),(13,.8,6))
    for x in [-4,4]:g.rod((x,-74,0),(x,-74,3.0),.16,'steel',sides=8 if low else 16)
    label('GREENVILLE',(0,-73.56,7.2),.8,'white')
    label('RED RAIDERS',(0,-73.56,3.3),.7,'white')
    box(g,(0,-73.55,5.6),(10,.05,1.7),'black');marker('scoreboard',(0,-73.5,5.6))
    P.mesh('field-colonly',walk.v,walk.f)
    marker('entrance',(0,84,0));marker('field_center',(0,0,.008));marker('light',(0,0,24.7))
    marker('home_goal',(0,45.72,0));marker('away_goal',(0,-45.72,0))
    marker('seat_home',(-39,0,4.5));marker('seat_away',(39,0,4.5))
    mat=P.material(NAME,P.OUT/'landmarks',masked=True);obj=g.object(name,mat);obj.data.set_sharp_from_angle(angle=math.radians(40))
    return P.export('landmarks',name,{'family':NAME,'lod':int(low),'footprint_m':[120,180],
        'entrance_godot_m':[0,0,-84],'field_m':[48.768,109.728],'double_sided':True,
        'references':['https://greenville.k12.sc.us/gvilleh/facilities','https://www.npsl.com/10019/',
                      'https://sc.reel-scout.com/up_images/8/132838.jpg'],
        'reference_status':'Photo-informed triple stucco arch and curved open bleachers. Dimensions/terrain, furniture and rear elevations modeled, not surveyed.',
        'grade_note':'Field and main entrance flattened to ground grade for placement; actual site descends behind the street entrance.',
        'revision':'b: fieldstone, open undersides, access portals and terrain integration',
        'terrain_flat_pad_godot_m':{'min':[-26,0,-57],'max':[26,0,57]},
        'collision':'Open three-arch portal, continuous field and stand slopes with six access ramps, solid ticket/service buildings, press box and fence with front gap. Seat planks visual only.',
        'emission':'Floodlight lenses only. Engine supplies actual illumination; goalposts are painted, not luminous.'},texture_stem=NAME,masked=True)

if __name__=='__main__':
    # Yellow goalpost palette is separate from emissive fixture lenses.
    reports=[build(),build(True)]
    path=P.OUT/'landmarks/polish_catalog.json';cat=json.loads(path.read_text())
    cat['modules']=[m for m in cat['modules'] if m['name']!=NAME];a,b=reports
    cat['modules'].append({'name':NAME,'path':a['asset'],'sha256':a['sha256'],'triangles':a['triangles'],
        'lod1':{'path':b['asset'],'sha256':b['sha256'],'triangles':b['triangles']},'textures':a['textures'],'metadata':a['metadata']})
    path.write_text(json.dumps(cat,indent=2)+'\n')
    layout=P.OUT/'landmarks/sirrine_stadium_layout.json';data=json.loads(layout.read_text())
    data['terrain_flat_pad_godot_m']={'min':[-26,0,-57],'max':[26,0,57]}
    data['terrain_note']='Flatten the field pad to asset Y0. Outside field/concourse meshes, leave existing grass/terrain visible; no full-footprint visual slab.'
    layout.write_text(json.dumps(data,indent=2)+'\n')
