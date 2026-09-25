"""Compare projected alpha masks, including area, overlap and symmetric difference."""
from pathlib import Path
from PIL import Image
import numpy as np,json,sys
root=Path(__file__).resolve().parents[1];folder=root/'.claude/mailbox/game-v2-unreal/evidence/codex-impostor-frames';results=[]
for name in sys.argv[1:]:
    for view in range(8):
        masks=[np.array(Image.open(folder/(name+suffix+f'_0_{view}_check.png')))[:,:,3]>=128 for suffix in ['', '_lod1']];a,b=masks
        area=abs(int(b.sum())-int(a.sum()))/max(1,a.sum());iou=(a&b).sum()/max(1,(a|b).sum());difference=(a^b).sum()/max(1,a.sum())
        results.append({'tree':name,'azimuth':view*45,'lod0_coverage':int(a.sum()),'lod1_coverage':int(b.sum()),'area_error':float(area),'iou':float(iou),'symmetric_difference':float(difference)})
print(json.dumps(results,indent=2));(folder.parent/'codex-tree-silhouette-validation.json').write_text(json.dumps(results,indent=2))
assert all(r['area_error']<=.15 for r in results),'Projected alpha area differs by more than 15%'
