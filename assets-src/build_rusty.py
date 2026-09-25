"""Faceted corten-steel rabbit with modeled plate seams and cupped ears."""
from pathlib import Path
import sys,math,bpy,bmesh
from mathutils import Vector
sys.path.insert(0,str(Path(__file__).resolve().parent))
import pipeline as P
from geometry import Geometry

def main():
    P.reset();g=Geometry()
    g.ellipsoid((0,-.30,1.26),(.69,.63,.76),'paint',None,12,8)
    ps=[(0,-.02,.77),(0,.04,1.34),(0,.14,1.90),(0,.21,2.35),(0,.27,2.62)]
    g.tube(ps,[(.38,.36),(.47,.43),(.38,.32),(.19,.22),(.24,.22)],'paint',None,12)
    g.ellipsoid((0,.31,2.72),(.47,.40,.38),'paint',None,12,8)
    g.ellipsoid((0,.68,2.55),(.33,.25,.23),'gold',None,10,6)
    g.ellipsoid((0,.88,2.66),(.11,.07,.09),'dark_paint',None,8,4)
    g.ellipsoid((0,-.83,1.32),(.25,.24,.27),'paint',None,10,6)
    for sign in [-1,1]:
        g.ellipsoid((sign*.51,-.26,1.02),(.30,.33,.43),'paint',None,10,6)
        g.rod((sign*.53,-.25,.88),(sign*.51,-.23,.28),.12,'paint',None,6,radius2=.075,segments=3)
        g.ellipsoid((sign*.50,.0,.22),(.23,.35,.14),'gold',None,10,6)
        g.rod((sign*.24,.32,1.52),(sign*.26,.63,.29),.118,'paint',None,6,radius2=.080,segments=4)
        g.ellipsoid((sign*.26,.61,.43),(.13,.14,.17),'gold',None,8,6)
        for toe in [-1,0,1]:g.box((sign*.26+toe*.09,.80,.21),(.084,.36-.04*abs(toe),.18),'paint',None,.012)
        base=Vector((sign*.25,.23,2.95));tip=Vector((sign*(1.03 if sign>0 else .70),.10,3.40 if sign>0 else 3.67))
        along=(tip-base).normalized();across=Vector((along.z,0,-along.x)).normalized();mid=(base+tip)/2
        rows=[];n=16
        for r in [.04,.25,.50,.75,1]:
            row=[]
            for i in range(n):
                a=i*math.tau/n;p=mid+along*(tip-base).length*.59*math.cos(a)*r+across*.29*math.sin(a)*r+Vector((0,-.18*(1-r*r),0));row.append(g.vert(p))
            rows.append(row)
        for j in range(4):
            for i in range(n):g.face((rows[j][i],rows[j][(i+1)%n],rows[j+1][(i+1)%n],rows[j+1][i]),[g.uv_at('dark_paint' if j<3 else 'gold',u,v) for u,v in [(0,0),(1,0),(1,1),(0,1)]])
        # Backing skin makes the thin shell readable from all directions.
        back=[]
        for i in range(n):back.append(g.vert(Vector(g.v[rows[-1][i]])+Vector((0,-.035,0))))
        center=g.vert(mid+Vector((0,-.22,0)))
        for i in range(n):
            j=(i+1)%n;g.face((back[j],back[i],center),[g.uv_at('paint',.1,.1),g.uv_at('paint',.9,.1),g.uv_at('paint',.5,.9)])
            g.face((rows[-1][i],rows[-1][j],back[j],back[i]),[g.uv_at('gold',u,v) for u,v in [(0,0),(1,0),(1,1),(0,1)]])
        # Angular eye recess and brow lip, as folded steel rather than round eyes.
        pts=[(sign*.19,.61,2.86),(sign*.39,.47,2.88),(sign*.32,.55,2.99)]
        ids=[g.vert(p) for p in pts];g.face(ids,[g.uv_at('dark_paint',0,0),g.uv_at('dark_paint',1,0),g.uv_at('dark_paint',.5,1)])
        g.rod(pts[1],pts[2],.009,'gold',None,6)
        g.box((sign*.045,.850,2.40),(.084,.07,.14),'white',None,.006)
    # Weld beads follow plate edges; this detail survives close inspection.
    seams=Geometry();seen=set()
    for face in g.f:
        for i,a in enumerate(face):
            b=face[(i+1)%len(face)];p,q=Vector(g.v[a]),Vector(g.v[b]);key=tuple(sorted((tuple(round(v,5) for v in p),tuple(round(v,5) for v in q))))
            if key in seen or (p-q).length<.04:continue
            seen.add(key);seams.rod(p,q,.0018,'gold',None,6,segments=1)
    # Plinth gives a stable ground contact without lifting the sculpture origin.
    g.rod((0,0,0),(0,0,.10),1.25,'skin',None,96,segments=2)
    mat=P.material('rusty_the_rabbit',P.OUT/'landmarks');obj=g.object('rusty_the_rabbit',mat)
    for face in obj.data.polygons:face.use_smooth=False
    bpy.context.view_layer.objects.active=obj;bpy.ops.object.select_all(action='DESELECT');obj.select_set(True)
    mod=obj.modifiers.new('soft_plate_edges','BEVEL');mod.width=.0035;mod.segments=2;mod.limit_method='ANGLE';mod.angle_limit=math.radians(12);bpy.ops.object.modifier_apply(modifier=mod.name)
    seam_obj=seams.object('welds',mat);bpy.ops.object.select_all(action='DESELECT');obj.select_set(True);seam_obj.select_set(True);bpy.context.view_layer.objects.active=obj;bpy.ops.object.join()
    bm=bmesh.new();bm.from_mesh(obj.data);bmesh.ops.triangulate(bm,faces=list(bm.faces));bmesh.ops.recalc_face_normals(bm,faces=list(bm.faces));bm.to_mesh(obj.data);bm.free()
    top=max(v.co.z for v in obj.data.vertices);scale=3.7/top
    for v in obj.data.vertices:v.co.z*=scale
    col=Geometry();col.rod((0,0,0),(0,0,.10*scale),1.25,'skin',None,24);col.object('plinth-colonly',mat)
    P.export('landmarks','rusty_the_rabbit',{'height_m':3.7,'style':'Authored interpretation of Dale Rogers corten-steel rabbit, broad cupped ears and folded plate anatomy; beveled edges and weld beads',
        'reference':['https://dalerogersstudio.com/pages/public-corporate-installations','https://www.greenvillesc.gov/2076/Rusty-the-Rabbit'],
        'scale_limit':'Requested game height; not a surveyed sculpture dimension','collision':'Walkable plinth-colonly; add simple nonrideable sculpture collision in world if needed.'})
if __name__=='__main__':main()
