"""Continuous voxel-unioned anatomy with geodesically smoothed surface weights."""
import math
import bpy,bmesh,numpy as np
from mathutils import Vector
from mathutils.bvhtree import BVHTree
from geometry import Geometry

def smoothstep(a,b,x):
    t=max(0,min(1,(x-a)/(b-a)));return t*t*(3-2*t)

def unified(g,mat,rig,name,target=29000):
    o=g.object(name+'_sculpt',mat)
    source_vertices=[v.co.copy() for v in o.data.vertices];source_faces=[tuple(p.vertices) for p in o.data.polygons]
    source_uv=[o.data.uv_layers.active.data[p.loop_start].uv.copy() for p in o.data.polygons]
    labels=list(rig.data.bones.keys());label_index={n:i for i,n in enumerate(labels)}
    source_weights=np.zeros((len(g.v),len(labels)),dtype=np.float32)
    for i,w in enumerate(g.weights):
        for n,value in w.items():source_weights[i,label_index[n]]=value
    face_weights=np.array([source_weights[list(face)].mean(axis=0) for face in source_faces])
    bvh=BVHTree.FromPolygons(source_vertices,source_faces,all_triangles=True)
    bpy.ops.object.select_all(action='DESELECT');o.select_set(True);bpy.context.view_layer.objects.active=o
    m=o.modifiers.new('continuous_surface','REMESH');m.mode='VOXEL';m.voxel_size=.0035;m.use_smooth_shade=True;bpy.ops.object.modifier_apply(modifier=m.name)
    m=o.modifiers.new('sculpt_blend','SMOOTH');m.factor=.9;m.iterations=14;bpy.ops.object.modifier_apply(modifier=m.name)
    o.data.calc_loop_triangles();m=o.modifiers.new('adaptive_surface','DECIMATE');m.ratio=min(1,target/len(o.data.loop_triangles));bpy.ops.object.modifier_apply(modifier=m.name)
    bm=bmesh.new();bm.from_mesh(o.data);bmesh.ops.triangulate(bm,faces=list(bm.faces));bmesh.ops.recalc_face_normals(bm,faces=list(bm.faces));bm.to_mesh(o.data);bm.free()
    uv=o.data.uv_layers.active or o.data.uv_layers.new(name='UVMap')
    for face in o.data.polygons:
        center=sum((o.data.vertices[i].co for i in face.vertices),Vector())/len(face.vertices)
        _,_,idx,_=bvh.find_nearest(center);ref=source_uv[idx];col=min(3,int(ref.x*4));row=min(3,int((1-ref.y)*4))
        for li in face.loop_indices:
            p=o.data.vertices[o.data.loops[li].vertex_index].co
            u=(math.atan2(p.y,p.x)/math.tau+.5)*.96+.02;v=(p.z/1.85)*.96+.02
            uv.data[li].uv=((col+u)/4,1-(row+v)/4)
        face.use_smooth=True
    # Nearest sculpt surface transfers ownership, then diffuse along mesh edges.
    # Geodesic smoothing cannot accidentally mix a hand with the adjacent thigh.
    weights=np.array([face_weights[bvh.find_nearest(v.co)[2]] for v in o.data.vertices])
    edges=np.array([e.vertices[:] for e in o.data.edges]);degree=np.bincount(edges.ravel(),minlength=len(weights)).astype(np.float32)
    for iteration in range(80):
        accum=np.zeros_like(weights);np.add.at(accum,edges[:,0],weights[edges[:,1]]);np.add.at(accum,edges[:,1],weights[edges[:,0]])
        weights=.45*weights+.55*accum/np.maximum(degree[:,None],1)
    groups={b.name:o.vertex_groups.new(name=b.name) for b in rig.data.bones}
    for i,w in enumerate(weights):
        strongest=np.argsort(w)[-4:];total=float(sum(w[j] for j in strongest))
        assert total>.001,('unweighted vertex',i)
        for j in strongest:
            if w[j]>.00001:groups[labels[j]].add([i],float(w[j]/total),'REPLACE')
    o.name=name;o.parent=rig;m=o.modifiers.new('skin','ARMATURE');m.object=rig;m.use_deform_preserve_volume=True
    return o

def anatomy(outfit,bones):
    g=Geometry();cycle=outfit=='cycling';hood=outfit=='furman'
    # One closed union spans the pelvis, torso, neck, limbs, hands and head.
    ps=[];rs=[]
    for j in range(41):
        t=j/40;z=.96+t*.50
        rx=.155+.055*smoothstep(1.10,1.43,z);ry=.100+.016*math.sin(t*math.pi)
        fold=(.004 if hood else .0015)*math.sin(j*1.3)*(1-t)
        ps.append((0,-.005,z));rs.append((rx+fold,ry+fold))
    g.tube(ps,rs,'cloth','spine',48)
    g.ellipsoid((0,-.007,.98),(.174,.112,.13),'pants','hips',40,20)
    for sign in [-1,1]:g.ellipsoid((sign*.115,-.003,1.439),(.133,.093,.047),'cloth','spine',32,16)
    # Trapezius slopes into a raised collar instead of a flat shoulder shelf.
    g.tube([(0,-.007,z) for z in [1.41,1.44,1.465,1.485,1.501]],[(.205,.105),(.197,.102),(.155,.090),(.097,.068),(.058,.052)],'cloth','spine',48)
    neck_z=[1.478,1.495,1.516,1.538,1.561,1.586]
    g.tube([(0,-.004,z) for z in neck_z],[(.065,.052),(.055,.047),(.046,.042),(.044,.041),(.048,.046),(.052,.050)],'skin','neck',40)
    # Sculpted head with a narrower jaw, eye sockets, brow ridges and nose bridge.
    rings=[];segments=64
    for j in range(41):
        t=j/40;z=1.555+t*.245
        knots=[(1.555,.035,.043),(1.568,.059,.060),(1.59,.074,.073),(1.62,.080,.080),(1.67,.088,.084),(1.72,.088,.085),(1.76,.081,.079),(1.787,.053,.055),(1.800,.002,.002)]
        for (z0,x0,y0),(z1,x1,y1) in zip(knots,knots[1:]):
            if z0<=z<=z1:
                f=smoothstep(z0,z1,z);width=x0+(x1-x0)*f;depth=y0+(y1-y0)*f;break
        row=[]
        for k in range(segments):
            a=k*math.tau/segments;x=width*math.cos(a);y=.004+depth*math.sin(a)
            front=max(0,math.sin(a))**4
            socket=sum(math.exp(-((x-sign*.038)/.026)**2-((z-1.702)/.013)**2) for sign in [-1,1])
            brow=sum(math.exp(-((x-sign*.039)/.030)**2-((z-1.719)/.008)**2) for sign in [-1,1])
            nose=math.exp(-(x/.012)**2)*(.026*math.exp(-((z-1.676)/.035)**2)+.019*math.exp(-((z-1.658)/.011)**2))
            cheek=sum(math.exp(-((x-sign*.047)/.028)**2-((z-1.676)/.020)**2) for sign in [-1,1])
            chin=.014*math.exp(-(x/.033)**2-((z-1.577)/.014)**2)
            lips=.007*math.exp(-(x/.027)**4-((z-1.620)/.013)**2)
            philtrum=-.003*math.exp(-(x/.004)**2-((z-1.640)/.008)**2)
            y+=front*(-.010*socket+.010*brow+nose+.012*cheek+chin+lips+philtrum)
            row.append(g.vert((x,y,z),'head'))
        rings.append(row)
        if j:
            for k in range(segments):g.face((rings[j-1][k],rings[j-1][(k+1)%segments],row[(k+1)%segments],row[k]),[g.uv_at('skin',k/segments,(j-1)/40),g.uv_at('skin',(k+1)/segments,(j-1)/40),g.uv_at('skin',(k+1)/segments,j/40),g.uv_at('skin',k/segments,j/40)])
    for row in [list(reversed(rings[0])),rings[-1]]:g.face(row,[g.uv_at('skin',.5,.5)]*len(row))
    for sign in [-1,1]:g.ellipsoid((sign*.085,.001,1.680),(.015,.023,.030),'skin','head',24,14)
    for side,sign in [('L',1),('R',-1)]:
        x=sign*.145
        for part,base,region in [('upper_arm',.061,'cloth'),('forearm',.046,'skin' if cycle else 'cloth'),('thigh',.088,'pants'),('shin',.054,'skin' if cycle else 'pants')]:
            a,b,_=bones[part+'.'+side];a,b=Vector(a),Vector(b);ps=[];rs=[]
            for j in range(25):
                t=j/24;ps.append(a.lerp(b,t))
                if part=='upper_arm':r=base*(.88-.16*t+.12*math.sin(math.pi*t))
                elif part=='forearm':r=base*(1.05-.40*t+.12*math.sin(math.pi*t))
                elif part=='thigh':r=base*(1.12-.43*t)
                else:r=base*(.99-.43*t+.22*math.sin(math.pi*t))
                rs.append((r,r*.93))
            g.tube(ps,rs,region,part+'.'+side,32)
        # Fill joint volumes for remeshing; no visible separate caps survive.
        for p,r,region in [('forearm',.045,'skin' if cycle else 'cloth'),('shin',.058,'skin' if cycle else 'pants')]:g.ellipsoid(bones[p+'.'+side][0],(r,r*.94,r),'skin' if p=='shin' and cycle else region,p+'.'+side,24,12)
        w=Vector(bones['hand.'+side][0]);g.ellipsoid(w+Vector((0,.01,-.034)),(.034,.022,.049),'skin','hand.'+side,32,16)
        for i in range(4):
            b=w+Vector(((i-1.5)*.016,.013,-.06));length=[.047,.058,.054,.039][i]
            g.rod(b,b+Vector((0,.008,-length)),.0065,'skin','hand.'+side,12,radius2=.005,segments=6)
            g.ellipsoid(b+Vector((0,.008,-length)),(.005,.005,.005),'skin','hand.'+side,12,8)
        b=w+Vector((-sign*.027,.006,-.015));tip=b+Vector((-sign*.026,.023,-.038));g.rod(b,tip,.009,'skin','hand.'+side,16,radius2=.006,segments=5);g.ellipsoid(tip,(.007,.007,.008),'skin','hand.'+side,16,8)
        g.rod((x,0,.10),(x,0,.23),.040,'white' if cycle else 'pants','shin.'+side,24,segments=6)
        g.ellipsoid((x,.075,.066),(.066,.143,.058),'white','foot.'+side,36,20)
    return g
