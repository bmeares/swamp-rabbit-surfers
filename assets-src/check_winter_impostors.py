"""Confirm added twig visibility and unchanged accepted nonwinter distant views."""
from pathlib import Path
import json
ROOT=Path(__file__).resolve().parents[1];E=ROOT/'.claude/mailbox/game-v2-unreal/evidence';old={m['name']:m for m in json.loads((E/'codex-seasonal-impostor-manifest-before-winter-b.json').read_text())};new=json.loads((E/'codex-seasonal-impostor-manifest.json').read_text());before={m['name']:m for m in json.loads((E/'codex-seasonal-impostor-check-before-winter-b.json').read_text())['results']};after={m['name']:m for m in json.loads((E/'codex-seasonal-impostor-check.json').read_text())['results']};changed=[];same=0
for m in new:
 name=m['name'];iswinter=name.endswith('_winter') and not name.startswith(('southern_magnolia','loblolly_pine'))
 if not iswinter:
  for suffix in ['albedo','normal']:assert m['textures'][suffix]['sha256']==old[name]['textures'][suffix]['sha256'],(name,suffix)
  same+=1;continue
 b=sum(before[name]['opaque_pixels_per_frame']);a=sum(after[name]['opaque_pixels_per_frame']);assert a>b*1.15,(name,'no visible twig haze',a,b);changed.append({'name':name,'old_opaque_pixels':b,'new_opaque_pixels':a,'coverage_gain':a/b,'new_winter_summer_ratio':after[name]['winter_to_summer_pixel_ratio']})
r={'status':'PASS','unchanged_impostor_sets':same,'winter_sets_with_added_twigs':len(changed),'checks':changed};(E/'codex-winter-b-impostor-check.json').write_text(json.dumps(r,indent=2)+'\n');print('WINTER_B_IMPOSTOR_CHANGE_PASS',same,len(changed))
