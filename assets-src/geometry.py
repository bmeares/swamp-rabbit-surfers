"""Smooth reusable authored geometry with region UVs and optional skin weights."""
import math
import bpy,bmesh
from mathutils import Vector,Matrix
import pipeline as P
REGIONS=['paint','dark_paint','rubber','steel','chrome','skin','hair','white','cloth','pants','gold','glass','leather','red','wood','black']
class Geometry:
    def __init__(self):self.v=[];self.f=[];self.uv=[];self.weights=[]
    def uv_at(self,region,u,v):
        i=REGIONS.index(region);return ((i%4+.01+u*.98)/4,1-(i//4+.01+(1-v)*.98)/4)
    def vert(self,p,bone=None):self.v.append(tuple(p));self.weights.append({bone:1} if isinstance(bone,str) else (bone or {}));return len(self.v)-1
    def face(self,ids,uv):self.f.append(tuple(ids));self.uv.append(uv)
    def tube(self,points,radii,region='paint',bone=None,sides=24):
        ps=[Vector(p) for p in points];rings=[]
        for j,p in enumerate(ps):
            tangent=(ps[min(j+1,len(ps)-1)]-ps[max(0,j-1)]).normalized();a=tangent.cross(Vector((0,1,0)))
            if a.length<.001:a=tangent.cross(Vector((1,0,0)))
            a.normalize();b=tangent.cross(a).normalized();r=radii[j];rx,ry=r if isinstance(r,tuple) else (r,r)
            rings.append([self.vert(p+a*math.cos(k*math.tau/sides)*rx+b*math.sin(k*math.tau/sides)*ry,bone(j/(len(ps)-1)) if callable(bone) else bone) for k in range(sides)])
            if j:
                for k in range(sides):self.face((rings[j-1][k],rings[j-1][(k+1)%sides],rings[j][(k+1)%sides],rings[j][k]),[self.uv_at(region,k/sides,(j-1)/(len(ps)-1)),self.uv_at(region,(k+1)/sides,(j-1)/(len(ps)-1)),self.uv_at(region,(k+1)/sides,j/(len(ps)-1)),self.uv_at(region,k/sides,j/(len(ps)-1))])
        for ring in [list(reversed(rings[0])),rings[-1]]:self.face(ring,[self.uv_at(region,.5+.48*math.cos(k*math.tau/sides),.5+.48*math.sin(k*math.tau/sides)) for k in range(sides)])
    def rod(self,a,b,radius,region='paint',bone=None,sides=24,radius2=None,segments=1):
        a=Vector(a);b=Vector(b);end=radius if radius2 is None else radius2
        self.tube([a.lerp(b,i/segments) for i in range(segments+1)],[radius+(end-radius)*i/segments for i in range(segments+1)],region,bone,sides)
    def ellipsoid(self,center,scale,region='skin',bone=None,segments=32,rings=16):
        center=Vector(center);grid=[]
        for j in range(rings+1):
            phi=.00001+(math.pi-.00002)*j/rings;row=[]
            for i in range(segments):
                a=i*math.tau/segments;row.append(self.vert(center+Vector((math.sin(phi)*math.cos(a)*scale[0],math.sin(phi)*math.sin(a)*scale[1],math.cos(phi)*scale[2])),bone))
            grid.append(row)
        for j in range(rings):
            for i in range(segments):self.face((grid[j][i],grid[j+1][i],grid[j+1][(i+1)%segments],grid[j][(i+1)%segments]),[self.uv_at(region,i/segments,1-j/rings),self.uv_at(region,i/segments,1-(j+1)/rings),self.uv_at(region,(i+1)/segments,1-(j+1)/rings),self.uv_at(region,(i+1)/segments,1-j/rings)])
    def box(self,center,size,region='paint',bone=None,bevel=0,bevel_segments=3):
        bpy.ops.mesh.primitive_cube_add(size=1,location=center);o=bpy.context.object;o.scale=size
        bpy.ops.object.transform_apply(location=False,rotation=False,scale=True)
        if bevel:
            m=o.modifiers.new('edge_radius','BEVEL');m.width=bevel;m.segments=bevel_segments;bpy.ops.object.modifier_apply(modifier=m.name)
        start=len(self.v)
        for v in o.data.vertices:self.vert(o.matrix_world@v.co,bone)
        for p in o.data.polygons:
            inds=list(p.vertices);coords=[]
            for j in range(len(inds)):
                a=j*math.tau/len(inds);coords.append(self.uv_at(region,.5+.45*math.cos(a),.5+.45*math.sin(a)))
            self.face([start+i for i in inds],coords)
        bpy.data.objects.remove(o,do_unlink=True)
    def torus(self,center,major,minor,region='rubber',bone=None,segments=64,sides=12,axis='X'):
        center=Vector(center);rows=[]
        for i in range(segments):
            a=i*math.tau/segments;row=[]
            for j in range(sides):
                b=j*math.tau/sides;r=major+minor*math.cos(b);p=Vector((minor*math.sin(b),r*math.sin(a),r*math.cos(a)))
                if axis=='Z':p=Vector((p.y,p.z,p.x))
                row.append(self.vert(center+p,bone))
            rows.append(row)
        for i in range(segments):
            for j in range(sides):self.face((rows[i][j],rows[i][(j+1)%sides],rows[(i+1)%segments][(j+1)%sides],rows[(i+1)%segments][j]),[self.uv_at(region,i/segments,j/sides),self.uv_at(region,i/segments,(j+1)/sides),self.uv_at(region,(i+1)/segments,(j+1)/sides),self.uv_at(region,(i+1)/segments,j/sides)])
    def object(self,name,mat,rig=None):
        o=P.mesh(name,self.v,self.f,self.uv);o.data.materials.append(mat)
        bm=bmesh.new();bm.from_mesh(o.data);bmesh.ops.triangulate(bm,faces=list(bm.faces));bmesh.ops.recalc_face_normals(bm,faces=list(bm.faces));bm.to_mesh(o.data);bm.free()
        for p in o.data.polygons:p.use_smooth=True
        if rig:
            groups={n:o.vertex_groups.new(name=n) for n in {k for weights in self.weights for k in weights}}
            for i,weights in enumerate(self.weights):
                for n,w in weights.items():groups[n].add([i],w,'REPLACE')
            o.parent=rig;m=o.modifiers.new('skin','ARMATURE');m.object=rig
        return o

def armature(name,bones):
    data=bpy.data.armatures.new(name);rig=bpy.data.objects.new(name,data);bpy.context.collection.objects.link(rig)
    bpy.context.view_layer.objects.active=rig;rig.select_set(True);bpy.ops.object.mode_set(mode='EDIT')
    for name,(head,tail,parent) in bones.items():
        b=data.edit_bones.new(name);b.head=head;b.tail=tail
        if parent:b.parent=data.edit_bones[parent]
    bpy.ops.object.mode_set(mode='OBJECT')
    for b in rig.pose.bones:b.rotation_mode='QUATERNION'
    return rig

def segment_pose(rig,name,head,tail):
    b=rig.pose.bones[name];rest=b.bone;delta=(rest.tail_local-rest.head_local).rotation_difference(Vector(tail)-Vector(head))
    b.matrix=Matrix.Translation(Vector(head))@(delta@rest.matrix_local.to_quaternion()).to_matrix().to_4x4();bpy.context.view_layer.update()

def solve_joint(a,b,l1,l2,bend):
    a,b,bend=Vector(a),Vector(b),Vector(bend);d=b-a;length=min(max(d.length,.001),l1+l2-.0001);direction=d.normalized()
    along=(l1*l1-l2*l2+length*length)/(2*length);perp=(bend-direction*bend.dot(direction)).normalized()
    return a+direction*along+perp*math.sqrt(max(0,l1*l1-along*along))
