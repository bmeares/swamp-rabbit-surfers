"""Recapture winter-b images without rerendering accepted nonwinter atlases."""
from pathlib import Path
import json,sys,subprocess,os
ROOT=Path(__file__).resolve().parents[1];E=ROOT/'.claude/mailbox/game-v2-unreal/evidence';worker=int(sys.argv[1]);total=int(sys.argv[2]);mods=json.loads((ROOT/'game/assets/v2/foliage/seasonal_catalog.json').read_text())['modules'];jobs=[(m['name'],normal) for m in mods if m['bare'] and m['lod']==0 for normal in [False,True]]
for i,(name,normal) in enumerate(jobs):
 if i%total!=worker:continue
 cmd=['blender','-b','-t','12','--python-exit-code','1','--python',str(ROOT/'assets-src/render_tree_impostors.py'),'--',name]+(['--normal'] if normal else [])
 with (E/(f'codex-winter-b-impostor-{name}'+('-normal' if normal else '')+'.log')).open('w') as log:subprocess.run(cmd,cwd=ROOT,env={**os.environ,'OCIO':str(ROOT/'assets-src/preview.ocio')},stdout=log,stderr=subprocess.STDOUT,check=True)
 print('WINTER_B_CAPTURE_DONE',name,normal,flush=True)
