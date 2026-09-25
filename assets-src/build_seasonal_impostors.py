"""Plan exact reuse and actual Cycles captures for all seasonal impostors."""
from pathlib import Path
import json,hashlib,subprocess,sys,os
ROOT=Path(__file__).resolve().parents[1];OUT=ROOT/'game/assets/v2/foliage';E=ROOT/'.claude/mailbox/game-v2-unreal/evidence';FRAMES=E/'codex-impostor-frames'
SPECIES=['willow_oak','southern_magnolia','loblolly_pine','crepe_myrtle','red_maple','dogwood'];AGES=['young','medium','mature'];SEASONS=['spring','summer','fall','winter']
plan=[]
for sp in SPECIES:
 for age in AGES:
  base=sp+'_'+age
  for season in SEASONS:
   name=base+'_'+season
   # Evergreen summer/fall/winter cells are pixel-identical to accepted atlas.
   # Oak/maple summer also retain every sampled pixel of the accepted atlas.
   color_source=base if (sp in ['southern_magnolia','loblolly_pine'] and season!='spring') or (sp in ['willow_oak','red_maple'] and season=='summer') else name
   # Same geometry and alpha silhouette imply the same normal capture.
   normal_source=base if sp in ['willow_oak','red_maple','southern_magnolia','loblolly_pine'] and not (season=='winter' and sp in ['willow_oak','red_maple']) else base if sp=='crepe_myrtle' and season=='spring' else base+'_summer' if sp in ['crepe_myrtle','dogwood'] and season=='fall' else name
   plan.append({'name':name,'albedo_source':color_source,'normal_source':normal_source})
(E/'codex-seasonal-impostor-plan.json').write_text(json.dumps(plan,indent=2)+'\n')
if len(sys.argv)>1 and sys.argv[1]=='render':
 worker=int(sys.argv[2]);total=int(sys.argv[3]);jobs=[]
 for item in plan:
  if item['albedo_source']==item['name']:jobs.append((item['name'],False))
  if item['normal_source']==item['name']:jobs.append((item['name'],True))
 for i,(name,normal) in enumerate(jobs):
  if i%total!=worker:continue
  dest=FRAMES/(name+'_1_7'+('_normal' if normal else '')+'.png')
  if dest.exists():continue
  cmd=['blender','-b','-t','12','--python-exit-code','1','--python',str(ROOT/'assets-src/render_tree_impostors.py'),'--',name]+(['--normal'] if normal else [])
  with (E/(f'codex-seasonal-impostor-{name}'+('-normal' if normal else '')+'.log')).open('w') as log:subprocess.run(cmd,cwd=ROOT,env={**os.environ,'OCIO':str(ROOT/'assets-src/preview.ocio')},stdout=log,stderr=subprocess.STDOUT,check=True)
  print('CAPTURE_DONE',name,'normal' if normal else 'albedo',flush=True)
else:print('IMPOSTOR_PLAN',len(plan),'trees',sum(p['albedo_source']==p['name'] for p in plan),'albedo captures',sum(p['normal_source']==p['name'] for p in plan),'normal captures')
