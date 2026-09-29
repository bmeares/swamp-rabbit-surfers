"""Authored branch simplification and spatial leaf-card selection; preserves LOD0 bounds."""
from pathlib import Path
import sys,math,random,json,bpy,bmesh
import numpy as np
from mathutils import Vector
sys.path.insert(0,str(Path(__file__).resolve().parent))
import pipeline as P
import build_foliage as F
Original=F.Geometry
LOW = '--low' in sys.argv
TARGET_TRIS = 1200 if LOW else 3900  # exporter adds the preserved branch/trunk faces: ~1,450 visual faces
SUFFIX = '_low' if LOW else '_lod1'
class LowGeometry(Original):
    def __init__(self):super().__init__();self.cards=[]
    def tube(self,points,radii,sides=8,cell='bark',wind=0):
        if LOW and len(points)==11: # preserve the trunk's bend with fewer rings
            use=[0,4,10];sides=6
        elif LOW and len(points)==6:
            use=[0,5];sides=4
        elif LOW and len(points)==2:
            use=[0,1];sides=5
        elif len(points)==11: # trunk silhouette matters most
            use=[0,2,4,6,8,10];sides=8
        elif len(points)==6:use=[0,2,5];sides=5
        elif len(points)==2:use=[0,1];sides=8
        else:use=[0,len(points)-1];sides=3
        super().tube([points[i] for i in use],[radii[i] for i in use],sides,cell,wind)
    def card(self,*args,**kw):self.cards.append((args,kw))
    def object(self,name):
        if not self.cards:return super().object(name)
        # F.tree already scales branch geometry before object(); recover its full card-space bounds
        # from a temporary original card cloud, then apply exactly the same scale to selected cards.
        full=Original()
        for args,kw in self.cards:Original.card(full,*args,**kw)
        species,age=NAME.rsplit('_',1);s=F.SPECS[species];scale={'young':.38,'medium':.68,'mature':1}[age];h=s['height']*scale
        zscale=h/max(v[2] for v in full.v+RAW_BRANCHES);radial=max(math.hypot(v[0],v[1]) for v in full.v+RAW_BRANCHES);xy=7.5*scale/radial if species=='willow_oak' else 1
        # The intercepted tree() normalized trunk-only coordinates; undo that and use full crown bounds.
        # Reconstruct branches with the known original normalizing factors supplied below.
        self.v=BRANCHES
        centers=np.array([a[0] for a,k in self.cards],float);n=len(centers)
        # Stratify in physical space so peripheral sprays survive instead of random decimation.
        count=min(n,max(180,(TARGET_TRIS-sum(max(0,len(f)-2) for f in self.f))//2))
        mins=centers.min(0);span=np.maximum(centers.max(0)-mins,.01)
        # Morton-like spatial ordering yields an even sample throughout the crown.
        cells=np.floor((centers-mins)/span*20).astype(int);keys=cells[:,0]+cells[:,1]*21+cells[:,2]*441
        order=np.lexsort((np.arange(n),keys));chosen=order[np.linspace(0,n-1,count,dtype=int)]
        enlargement=math.sqrt(n/count)*.98
        for ix in chosen:
            args,kw=self.cards[ix];center,width,height,cell,azimuth,tilt,*rest=args;weight=rest[0] if rest else kw.get('weight',1)
            c=Vector(center);right=Vector((math.cos(azimuth),math.sin(azimuth),0));up=Vector((-math.sin(azimuth)*math.sin(tilt),math.cos(azimuth)*math.sin(tilt),math.cos(tilt)))
            ids=[]
            for u,v in [(0,0),(1,0),(1,1),(0,1)]:
                p=c+right*(u-.5)*width*enlargement+up*(v-.5)*height*enlargement
                # Clamp to the source envelope to avoid inflated crown height/radius.
                p.x*=xy;p.y*=xy;p.z=max(0,min(h,p.z*zscale));ids.append(self.vertex(p,weight*(.45+.55*v)))
            self.face(ids,[self.atlas(cell,u,v) for u,v in [(0,0),(1,0),(1,1),(0,1)]])
        o=super().object(name)
        bm=bmesh.new();bm.from_mesh(o.data);bmesh.ops.triangulate(bm,faces=list(bm.faces));bm.to_mesh(o.data);bm.free()
        return o

def main(name):
    global NAME,BRANCHES
    NAME=name;species,age=name.rsplit('_',1);ai=['young','medium','mature'].index(age)
    # Run the original deterministic architecture with a capturing export. No accepted files written.
    saved_export=P.export;saved_geometry=F.Geometry
    def export(category,base,metadata,**kw):
        obj=bpy.data.objects.get(base)
        if obj:obj.name=name+SUFFIX
        metadata.update(revision='Hand Low tree: reduced branch tubes and stratified leaf cards' if LOW else 'Hand LOD1: reduced branch tubes and larger two-triangle cards',lod='Low ~1500-triangle near tier' if LOW else 'Hand-authored lower-detail branch tubes and stratified larger leaf sprays',source_lod0=name)
        return saved_export(category,name+SUFFIX,metadata,**kw)
    old_object=LowGeometry.object
    # A full geometry capture provides the exact branch positions before F.tree normalizes.
    class Capture(LowGeometry):
        def card(self,*args,**kw):
            global RAW_BRANCHES
            if not self.cards:RAW_BRANCHES=list(self.v)
            super().card(*args,**kw)
        def object(self,base):
            global BRANCHES
            if self.cards:
                full=Original()
                for args,kw in self.cards:Original.card(full,*args,**kw)
                scale=[.38,.68,1][ai];h=F.SPECS[species]['height']*scale;zscale=h/max(v[2] for v in full.v+RAW_BRANCHES);radial=max(math.hypot(v[0],v[1]) for v in full.v+RAW_BRANCHES);xy=7.5*scale/radial if species=='willow_oak' else 1
                BRANCHES=[(x*xy,y*xy,max(0,z*zscale)) for x,y,z in RAW_BRANCHES]
            return old_object(self,base)
    F.Geometry=Capture;P.export=export
    try:F.tree(species,ai)
    finally:F.Geometry=saved_geometry;P.export=saved_export
if __name__=='__main__':
    for name in [a for a in sys.argv[sys.argv.index('--')+1:] if a != '--low']:main(name)
