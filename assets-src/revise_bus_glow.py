"""Bus-b: a quarter-strength warm shared glazing cell; GLB remains exact."""
from pathlib import Path
import json,hashlib,fcntl
import numpy as np
from PIL import Image
ROOT=Path(__file__).resolve().parents[1];OUT=ROOT/'game/assets/v2/vehicles';E=ROOT/'.claude/mailbox/game-v2-unreal/evidence';p=OUT/'greenlink_bus_emissive.png';backup=E/'greenlink_bus-before-window-glow.png'
if not backup.exists():backup.write_bytes(p.read_bytes())
a=np.array(Image.open(backup));n=a.shape[0]//4;a[2*n:3*n,3*n:4*n]=[137,90,45];Image.fromarray(a).save(p)
old=np.array(Image.open(backup));mask=np.zeros(a.shape[:2],bool);mask[2*n:3*n,3*n:4*n]=True;assert np.array_equal(a[~mask],old[~mask]);rp=E/'codex-greenlink_bus.json';r=json.loads(rp.read_text());assert hashlib.sha256((OUT/'greenlink_bus.glb').read_bytes()).hexdigest()==r['sha256'];r['textures']['emissive']['sha256']=hashlib.sha256(p.read_bytes()).hexdigest();r['metadata']['window_emission_revision']='b';r['metadata']['window_emission_srgb']=[137,90,45];r['metadata']['window_emission_linear']=[round(((v/255+.055)/1.055)**2.4,5) for v in [137,90,45]];rp.write_text(json.dumps(r,indent=2)+'\n')
with (ROOT/'assets-src/asset_manifest.json').open('r+') as f:
 fcntl.flock(f,fcntl.LOCK_EX);items=json.load(f);items['vehicles/greenlink_bus']=r;f.seek(0);f.write(json.dumps(items,indent=2,sort_keys=True)+'\n');f.truncate()
report={'status':'PASS','glb_sha256_unchanged':r['sha256'],'emissive_sha256':r['textures']['emissive']['sha256'],'changed_cell':[3,2],'all_other_emission_pixels':'byte-identical','window_linear_rgb':r['metadata']['window_emission_linear'],'headlight_red_linear':1,'window_red_ratio':r['metadata']['window_emission_linear'][0]};(E/'codex-bus-b-emission-check.json').write_text(json.dumps(report,indent=2)+'\n');print(report)
