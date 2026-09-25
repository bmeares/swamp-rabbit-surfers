"""Sample step/landing support for every civic entry approach."""
from pathlib import Path
import sys,json
from validate_assets import read_glb,accessor
R=Path(__file__).resolve().parents[1];E=R/'.claude/mailbox/game-v2-unreal/evidence'
def height(tri,x,z):
 a,b,c=tri;den=(b[2]-c[2])*(a[0]-c[0])+(c[0]-b[0])*(a[2]-c[2])
 if abs(den)<1e-10:return None
 u=((b[2]-c[2])*(x-c[0])+(c[0]-b[0])*(z-c[2]))/den;v=((c[2]-a[2])*(x-c[0])+(a[0]-c[0])*(z-c[2]))/den;w=1-u-v
 return u*a[1]+v*b[1]+w*c[1] if min(u,v,w)>-1e-6 else None
reports=[]
for name in sys.argv[1:]:
 path=R/'game/assets/v2/buildings'/(name+'.glb');d,b=read_glb(path);meta=json.loads((E/f'codex-{name}.json').read_text())['metadata'];depth=meta['footprint_m'][1];n=next(n for n in d['nodes'] if n.get('name')=='entry-colonly');tris=[]
 for p in d['meshes'][n['mesh']]['primitives']:
  vs=accessor(d,b,p['attributes']['POSITION']);ix=[i[0] for i in accessor(d,b,p['indices'])];tris += [[vs[j] for j in ix[i:i+3]] for i in range(0,len(ix),3)]
 count=0;error=0
 for x in [-.8,0,.8]:
  for i in range(44):
   dist=.4+i*.05
   if min(abs(dist-v) for v in [1.8,2.2])<.001:continue
   expected=.45 if dist<1.8 else .3 if dist<2.2 else .15;found=[v for t in tris if (v:=height(t,x,-depth/2-dist)) is not None];assert found,(name,x,dist,'unsupported');err=abs(max(found)-expected);assert err<1e-6,(name,x,dist,found);error=max(error,err);count+=1
 reports.append({'name':name,'supported_samples':count,'max_height_error_m':error})
(E/'codex-neighborhood-civic-entry-check.json').write_text(json.dumps({'status':'PASS','assets':reports},indent=2)+'\n');print('CIVIC_ENTRY_PASS',reports)
