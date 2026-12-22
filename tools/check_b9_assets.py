#!/usr/bin/env python3
"""Check b9's critical imported assets and exact native bootstrap inventory.
Usage: python3 tools/check_b9_assets.py GAME_DIRECTORY PACK_OR_APK
"""
import sys
from pathlib import Path
from pack_report import pck_entries, apk_entries
from check_pack_required import imported_sources

def main():
 game=Path(sys.argv[1]);pack=Path(sys.argv[2])
 mapping=imported_sources(game)
 entries=apk_entries(str(pack)) if pack.suffix=='.apk' else pck_entries(str(pack))
 present={mapping.get(path,path) for path,size in entries}
 species=['willow_oak','southern_magnolia','loblolly_pine','crepe_myrtle','red_maple','dogwood','river_birch']
 required={'assets/v2/foliage/'+s+'_'+age+'.glb' for s in species for age in ['young','medium','mature']}
 required|={'assets/v3/heroes/chamber_commerce.glb','assets/v3/heroes/m_judson.glb','assets/v3/december/falls_tower.glb','assets/v2/buildings/rectangular_gazebo.glb'}
 required|={'assets/v2/sky/cloud_deck.png'}
 required|={'ui/loading/b40_'+place+'.png' for place in ['falls','unity','liberty','main']}  # b40: the re-rendered loading stills (main: POLISH2)
 missing=required-present
 if missing:raise SystemExit('Missing critical assets: '+str(sorted(missing)))
 if 'web' not in str(pack):
  expected={'data/bootstrap/'+p.name for p in (game/'data/bootstrap').iterdir() if p.is_file()}
  actual={p for p in present if p.startswith('data/bootstrap/')}
  if actual!=expected:raise SystemExit('Bootstrap mismatch: missing='+str(sorted(expected-actual))+' stale='+str(sorted(actual-expected)))
 print('B9_ASSETS PASS',pack,'21 detailed trees, Tower, gazebo, 4 stills; exact native bootstrap inventory')
if __name__=='__main__':main()
