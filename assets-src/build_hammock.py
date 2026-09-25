"""Four-meter tree-to-tree cloth hammock with explicit attachment and lying targets."""
from pathlib import Path
import sys,math,bpy
from mathutils import Vector
sys.path.insert(0,str(Path(__file__).resolve().parent))
import pipeline as P
from geometry import Geometry

def cloth_point(t,u):
    x=t*1.65;width=.20+.48*(1-abs(t)**2);z=.78*abs(t)**4+.12*u*u*(1-.6*abs(t))
    z+=.012*math.sin(t*math.pi*10)*u*u*(1-t*t)
    return (x,u*width,z)
def main():
    P.reset();g=Geometry();n=100;m=24;rows=[]
    for j in range(n+1):
        t=-1+2*j/n;rows.append([g.vert(cloth_point(t,-1+2*i/m)) for i in range(m+1)])
        if j:
            for i in range(m):g.face((rows[j-1][i],rows[j][i],rows[j][i+1],rows[j-1][i+1]),[g.uv_at('cloth',(j-1)/n,i/m),g.uv_at('cloth',j/n,i/m),g.uv_at('cloth',j/n,(i+1)/m),g.uv_at('cloth',(j-1)/n,(i+1)/m)])
    for side in [-1,1]:g.tube([cloth_point(-1+2*j/n,side) for j in range(n+1)],[.009]*(n+1),'white',None,8)
    for sign in [-1,1]:
        anchor=Vector((sign*2,0,1.10));o=bpy.data.objects.new('attach_a' if sign<0 else 'attach_b',None);bpy.context.collection.objects.link(o);o.location=anchor
        for i in range(9):
            p=Vector(cloth_point(sign,-1+2*i/8));mid=p.lerp(anchor,.5)+Vector((0,0,-.025));g.tube([p,mid,anchor],[.006]*3,'wood',None,6)
        g.rod((sign*1.65,-.21,.80),(sign*1.65,.21,.80),.018,'wood',None,12,segments=3)
        g.torus(anchor,.028,.007,'white',None,24,8,axis='X')
    obj=g.object('hammock',P.material('props_atlas',P.OUT/'props'))
    verts=[cloth_point(-1+2*j/20,-1+2*i/6) for j in range(21) for i in range(7)]
    faces=[(j*7+i,(j+1)*7+i,(j+1)*7+i+1,j*7+i+1) for j in range(20) for i in range(6)]
    P.mesh('cloth-colonly',verts,faces,[[(0,0),(1,0),(1,1),(0,1)]]*len(faces))
    marker=bpy.data.objects.new('lie_target',None);bpy.context.collection.objects.link(marker);marker.location=(0,0,.13);marker.rotation_euler.z=math.pi/2
    P.export('props','hammock',{'anchor_distance_m':4,'anchors_godot':{'attach_a':[-2,1.1,0],'attach_b':[2,1.1,0]},
        'origin':'Lowest cloth point at Y=0; lift root to desired ground clearance, e.g. 0.65 m gives anchor height 1.75 m',
        'lie_target_godot_m':[0,.13,0],'rider_fit':'Rotate rider yaw +90 degrees to align lie clip with X; rider root local Y=-.29 puts its .42 m lying hips at target .13 m. Inspect character contact in game.',
        'collision':'Continuous cloth-colonly; anchors and ropes have no collision','double_sided':True},texture_stem='props_atlas')
if __name__=='__main__':main()
