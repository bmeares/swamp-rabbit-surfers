"""Record selected versus stored mesh budgets from the actual delivered library bytes."""
from pathlib import Path
import json,sys
from validate_assets import read_glb
root=Path(__file__).resolve().parents[1]/'game/assets/v2/npc'
def refresh(name):
    doc,_=read_glb(root/(name+'.glb'));counts={n['name']:sum(doc['accessors'][p['indices']]['count']//3 for p in doc['meshes'][n['mesh']]['primitives']) for n in doc['nodes'] if 'mesh'in n};path=root/(name+'.json');meta=json.loads(path.read_text());defaults=meta['defaults']
    meta['component_triangles']=counts;meta['max_visible_triangles']=counts['body']+sum(max(v for k,v in counts.items() if k.startswith(pre)) for pre in ['face_','hair_','outfit_']);meta['default_visible_triangles']=counts['body']+sum(counts[v] for v in defaults.values());path.write_text(json.dumps(meta,indent=2)+'\n')
if __name__=='__main__':
    for name in sys.argv[1:]:refresh(name)
