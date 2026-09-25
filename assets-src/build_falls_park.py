"""Authored eight-meter Reedy River gorge, bank terraces and garden landscape."""
from pathlib import Path
import sys,math,random,bpy
from mathutils import Vector
sys.path.insert(0,str(Path(__file__).resolve().parent))
import pipeline as P
from geometry import Geometry
import falls_bank_fit as BANK
RNG=random.Random(741)
# Uneven sheet lips with two principal drops and three shallow transitions.
DROPS=[(-32,.60,1.2),(-27,2.70,1.6),(-21,.80,1.3),(-16,2.90,1.8),(-10,1.0,1.2)]
PROFILE=[(-40,-.5),(-33,-.5),(-29,-1.1),(-26,-3.8),(-22,-3.8),(-19,-4.6),(-15,-7.5),(-11,-7.5),(-8,-8.5),(40,-8.5)]
def lip(x,index):
    return DROPS[index][0]+.90*math.sin(x*.31+index*1.9)+.48*math.sin(x*.83-index*.7)+.25*math.sin(x*1.63+index)
def river_z(y,x=0):
    z=-.5
    for i,(_,drop,width) in enumerate(DROPS):
        t=max(0,min(1,(y-lip(x,i))/width));t=t*t*(3-2*t)
        z-=drop*t
    return z
def river_width(y):return 10+8*max(0,min(1,(y+24)/30))
def terrain_z(x,y):
    width=river_width(y);f=max(0,min(1,(abs(x)-width)/10));f=f*f*(3-2*f)
    bank=.10*math.sin(y*.12)+.10*math.cos(x*.15)
    z=(river_z(y,x)-.55)*(1-f)+bank*f
    if x<-26:
        d=math.hypot(x+43,y-15)
        if d<16:z=min(z,-1.10+1.50*(d/16)**1.6)
    return z+BANK.offset(x,y,z,width)

def block(g,c,size,region='steel'):
    x,y,z=c;dx,dy,dz=[v/2 for v in size];ids=[g.vert((x+sx*dx,y+sy*dy,z+sz*dz)) for sz in [-1,1] for sy in [-1,1] for sx in [-1,1]]
    for face in [(0,2,3,1),(4,5,7,6),(0,1,5,4),(2,6,7,3),(0,4,6,2),(1,3,7,5)]:g.face([ids[i] for i in face],[g.uv_at(region,u,v) for u,v in [(0,0),(1,0),(1,1),(0,1)]])
def rock(g,c,scale,sub=3):
    bpy.ops.mesh.primitive_ico_sphere_add(subdivisions=sub+1,radius=1);o=bpy.context.object
    for v in o.data.vertices:
        p=v.co.copy();round_side=max(0,min(1,.5-p.x*(1 if c[0]>0 else -1)*.5))
        # Water-facing rock is softly eroded; outer faces retain softened fracture planes.
        power=.68+.25*round_side
        q=Vector([math.copysign(abs(t)**power,t) for t in p])
        variation=1+.045*math.sin(p.x*5+p.y*3)+.035*math.cos(p.z*7-p.y*4)
        q.x*=variation;q.y*=variation
        for seam in [-.30,.18,.57]:
            recess=.045*math.exp(-((q.z-seam-.018*math.sin(q.x*8))/.025)**2)
            q.x*=1-recess;q.y*=1-recess
        if q.z>.55:q.z=.55+(q.z-.55)*(.72+.28*round_side)
        v.co=Vector((q.x*scale[0],q.y*scale[1],q.z*scale[2]))
    mod=o.modifiers.new('silhouette_budget','DECIMATE');mod.ratio=.8 if sub==3 else .6;bpy.ops.object.modifier_apply(modifier=mod.name)
    start=len(g.v)
    for v in o.data.vertices:g.vert(Vector(c)+v.co)
    for f in o.data.polygons:
        world_z=c[2]+sum(o.data.vertices[i].co.z for i in f.vertices)/len(f.vertices)
        region='black'
        # Dominant-plane projection keeps granite grain at comparable scale on steep and top faces.
        axes=(0,1) if abs(f.normal.z)>.55 else (0,2) if abs(f.normal.y)>.55 else (1,2)
        coords=[]
        for i in f.vertices:
            p=o.data.vertices[i].co;q=Vector((p.x/scale[0],p.y/scale[1],p.z/scale[2]));q/=abs(q.x)+abs(q.y)+abs(q.z)
            # Octahedral coordinates have no longitude singularity on visible rock tops.
            u,v=q.x,q.y
            if q.z<0:u,v=math.copysign(1-abs(v),u),math.copysign(1-abs(u),v)
            coords.append((.5+.48*u,.5+.48*v))
        coords=[g.uv_at(region,u,v) for u,v in coords]
        g.face([start+i for i in f.vertices],coords)
    bpy.data.objects.remove(o,do_unlink=True)
def ground(g,step=1,collider=False):
    nx=round(124/step);ny=round(80/step);verts=[];faces=[];uv=[]
    for j in range(ny+1):
        y=-40+80*j/ny
        for i in range(nx+1):
            x=-62+124*i/nx;verts.append((x,y,terrain_z(x,y)))
    for j in range(ny):
        for i in range(nx):
            a=j*(nx+1)+i;f=(a,a+1,a+nx+2,a+nx+1);faces.append(f)
            x,y,_=verts[a];w=river_width(y);distance=abs(x)-w
            region='rubber' if distance<0 else 'steel' if distance<5 else 'paint'
            if math.hypot(x+43,y-15)<16:region='dark_paint'
            coords=[g.uv_at(region,(verts[k][0]/4)%1,(verts[k][1]/4)%1) for k in f];uv.append(coords)
    if collider:return P.mesh('terrain-colonly',verts,faces,uv)
    offset=len(g.v)
    for p in verts:g.vert(p)
    for f,coords in zip(faces,uv):g.face([i+offset for i in f],coords)
def main():
    P.reset();g=Geometry();ground(g,step=2)
    # Explicit curved walking ribbons avoid stair-step texture boundaries on the terrain grid.
    for sign in [-1,1]:
        for j in range(160):
            y0=-40+j*.5;y1=y0+.5
            ps=[(sign*(river_width(y)+12+side),y) for y,side in [(y0,-1.1),(y0,1.1),(y1,1.1),(y1,-1.1)]]
            ids=[g.vert((x,y,terrain_z(x,y)+.035)) for x,y in ps]
            if sign<0:ids.reverse()
            g.face(ids,[g.uv_at('skin',u,v) for u,v in [(0,0),(1,0),(1,1),(0,1)]])
    # Broad fractured shelves and boulders around the stepped cascade.
    for sign in [-1,1]:
        for j in range(12):
            y=-35+j*4.8;x=sign*(river_width(y)+RNG.uniform(-1.6,1.8));z=river_z(y,x)+RNG.uniform(-.4,.05)
            scale=(RNG.uniform(2.5,4.5),RNG.uniform(2.0,4),RNG.uniform(.8,2.3));rock(g,(x,y,z),scale,3)
            if sign==1 and j==3:
                marker=bpy.data.objects.new('rock_review',None);bpy.context.collection.objects.link(marker);marker.location=(x,y,z+scale[2]*.75)
        for j in range(45):
            y=RNG.uniform(-37,37);x=sign*(river_width(y)+RNG.uniform(-1,5));z=terrain_z(x,y)
            rock(g,(x,y,z),(RNG.uniform(.25,.8),RNG.uniform(.25,.85),RNG.uniform(.2,.55)),2)
        # Staggered stone courses and flat coping stones beside the river walks.
        for j in range(70):
            y=-34+j;w=river_width(y);x=sign*(w+8);top=terrain_z(x,y)+.2
            for course in range(3):block(g,(x,y+(course%2)*.45,top-.72+course*.24),(.78,.96,.23),'steel')
            block(g,(x,y,top+.035),(.96,.97,.12),'white')
    for y,z in PROFILE[1:-2]:
        for x in [-7,-2.5,3,7.5]:rock(g,(x,y+.65*math.sin(x*.7+y),river_z(y,x)-.35),(RNG.uniform(1.8,3),RNG.uniform(1.1,1.8),RNG.uniform(.30,.65)),3)
    # Amphitheater lawn bowl with low concentric stone risers and a small stage.
    for radius in [6,10,14]:
        for j in range(80):
            a0=-math.pi*.1+math.pi*1.65*j/80;a1=-math.pi*.1+math.pi*1.65*(j+1)/80
            x0,y0=-43+radius*math.cos(a0),15+radius*math.sin(a0);x1,y1=-43+radius*math.cos(a1),15+radius*math.sin(a1)
            z0=terrain_z(x0,y0);z1=terrain_z(x1,y1)
            g.rod((x0,y0,z0),(x1,y1,z1),.12,'steel',None,6)
    block(g,(-43,15,terrain_z(-43,15)+.07),(5,3,.20),'skin')
    # Six planting beds with stone edging, low original flowers, and scatter anchors.
    gardens=[(-39,-25),(-49,-9),(-33,32),(37,-28),(46,-9),(42,24)]
    for j,(cx,cy) in enumerate(gardens):
        garden_start=len(g.v);z=terrain_z(cx,cy);g.ellipsoid((cx,cy,z), (4.2,2.8,.18),'hair',None,40,12)
        for k in range(52):
            a=k*math.tau/52;block(g,(cx+4.3*math.cos(a),cy+2.9*math.sin(a),z+.12),(.40,.32,.24),'steel')
        for k in range(80):
            a=RNG.uniform(0,math.tau);r=math.sqrt(RNG.random());x=cx+3.8*r*math.cos(a);y=cy+2.4*r*math.sin(a);h=RNG.uniform(.18,.48)
            g.rod((x,y,z+.08),(x,y,z+h),.009,'pants',None,4)
            for petal in range(5):
                a=petal*math.tau/5;p=Vector((x,y,z+h));direction=Vector((math.cos(a),math.sin(a),0));side=Vector((-math.sin(a),math.cos(a),0))
                ids=[g.vert(v) for v in [p,p+direction*.12+side*.045,p+direction*.18,p+direction*.12-side*.045]]
                g.face(ids,[g.uv_at('gold' if j%2 else 'cloth',u,v) for u,v in [(0,.5),(.7,1),(1,.5),(.7,0)]])
        for vi in range(garden_start,len(g.v)):
            x,y,zz=g.v[vi];g.v[vi]=(x,y,zz+terrain_z(x,y)-z)
        marker=bpy.data.objects.new('garden_'+str(j+1),None);bpy.context.collection.objects.link(marker);marker.location=(cx,cy,z+.2)
    # Warm downward-shielded bollards follow the newly fitted walking ribbons.
    for sign in [-1,1]:
        for j in range(10):
            y=-36+j*8;x=sign*(river_width(y)+13.8);z=terrain_z(x,y)
            block(g,(x,y,z+.39),(.16,.16,.78),'rubber')
            block(g,(x,y,z+.77),(.22,.22,.06),'red')
            block(g,(x,y,z+.835),(.28,.28,.07),'rubber')
            marker=bpy.data.objects.new('path_light_'+str(sign)+'_'+str(j),None);bpy.context.collection.objects.link(marker);marker.location=(x,y,z+.77)
    mat=P.material('falls_park',P.OUT/'landmarks');terrain=g.object('falls_park_terrain',mat)
    terrain.data.set_sharp_from_angle(angle=math.radians(38))
    ground(Geometry(),step=2,collider=True)
    # Continuous water strip. Engine swaps only this mesh to its animated water material.
    water=Geometry();nx=64;ny=240
    def water_z(x,y):return river_z(y,x)+.06+.018*math.sin(x*1.5+y*.9)*math.sin(y*.4)
    for j in range(ny+1):
        y=-40+80*j/ny;w=river_width(y)
        for i in range(nx+1):
            x=-w+2*w*i/nx;water.vert((x,y,water_z(x,y)))
    for j in range(ny):
        for i in range(nx):
            a=j*(nx+1)+i;ids=(a,a+1,a+nx+2,a+nx+1)
            water.face(ids,[water.uv_at('glass',u,v) for u,v in [(i/nx,j/ny),((i+1)/nx,j/ny),((i+1)/nx,(j+1)/ny),(i/nx,(j+1)/ny)]])
    # Narrow broken sheets and irregular foam rafts replace the old face checkerboard.
    for index,(_,drop,width) in enumerate(DROPS):
        extent=river_width(DROPS[index][0])-.4
        for strip in range(29):
            x0=-extent+2*extent*(strip+.5)/29+.32*math.sin(strip*6.13+index*3.4)
            if math.sin(strip*2.4+index)>.75:continue
            rows=[]
            for j in range(13):
                t=j/12;x=x0+.16*math.sin(t*7+strip);y=lip(x,index)+width*(.06+.88*t)
                half=(.018+.07*(.5+.5*math.sin(strip*1.7+index)))*(.35+.65*math.sin(t*math.pi)**2)*(.8+.2*math.sin(t*21+strip))
                rows.append([water.vert((xx,y,water_z(xx,y)+.015)) for xx in [x-half,x+half]])
                if j and math.sin(strip*3.2+j*.9+index)<.9:water.face((rows[j-1][0],rows[j-1][1],rows[j][1],rows[j][0]),[water.uv_at('leather',u,v) for u,v in [(0,0),(1,0),(1,1),(0,1)]])
        for patch in range(32):
            x=-extent+2*extent*(patch+.5)/32+.28*math.sin(patch*5.7)
            y=lip(x,index)+width+.35+1.65*(.5+.5*math.sin(patch*8.31+index))
            rx=.16+.42*(.5+.5*math.sin(patch*4.7));ry=.09+.25*(.5+.5*math.sin(patch*3.1+index));ids=[]
            for k in range(14):
                a=k*math.tau/14;r=1+.24*math.sin(k*2.3+patch);xx=x+rx*math.cos(a)*r;yy=y+ry*math.sin(a)*r
                ids.append(water.vert((xx,yy,water_z(xx,yy)+.020)))
            water.face(ids,[water.uv_at('leather',.5+.45*math.cos(k*math.tau/14),.5+.45*math.sin(k*math.tau/14)) for k in range(14)])
    w=water.object('water',mat);w['shader_swap_target']=True
    P.export('landmarks','falls_park',{'footprint_m':[124,80],'origin':'Same deck-midpoint origin and heading as liberty_bridge; banks fitted in the supplied local model frame.',
        'emission':'falls_park_emissive.png, warm lenses on twenty path bollards; path_light_* empties locate optional engine lights.',
        'revision':'2d','bank_grid':str(BANK.PATH.relative_to(P.ROOT)),'bank_grid_sha256':BANK.SHA256,'bank_fit':'Outer 12m smoothly blends to local-frame terrain; exact bank perimeter grid interpolation, constrained two-meter end strips and supplied corner heights. River channels retain accepted 2c water profile.','rock_surface':'Smooth eroded water-facing forms, softened fractured bank faces, horizontal joint recesses, original granite grain normals and shaded moss/lichen albedo. Flat bank mesh budget transferred to rocks.','cascade':'Five offset irregular granite sheets: .6, 2.7, .8, 2.9 and 1 m drops with pooling foam at every base; wet-rock atlas region darkens and lowers roughness near the waterline','water_node':'water','water_drop_m':8,'upper_water_godot_y_m':-.44,'lower_water_godot_y_m':-8.44,'flow_godot':'-Z, cascade on concave +Z bridge side',
        'collision':'terrain-colonly is a reduced continuous concave grid; water has no collision. Outcrop decorations require optional local simple colliders.',
        'gardens':'Six garden_N empties mark planting beds for additional approved foliage scatter. Trees remain instanced by world builder.',
        'reference':'https://www.greenvillesc.gov/167/Falls-Park','modeled_limit':'Eight-meter requested drop, sculpted granite, walls and lawn bowl are authored approximations rather than surveyed terrain; remove overlapping procedural terrain/river.'})
if __name__=='__main__':main()
