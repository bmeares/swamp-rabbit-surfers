#!/usr/bin/env python3
"""Refresh release code/data while preserving the tested phone texture/audio caps."""
from pathlib import Path
import shutil
ROOT=Path(__file__).resolve().parents[1];SOURCE=ROOT/'game';STAGE=Path('/tmp/srs-b5-android-stage')
assert (STAGE/'project.godot').exists()
def copy(relative):
 src=SOURCE/relative;dst=STAGE/relative;dst.parent.mkdir(parents=True,exist_ok=True)
 if dst.exists():dst.unlink() # Never write through staging hard links.
 shutil.copy2(src,dst)
for src in SOURCE.rglob('*'):
 if not src.is_file() or '.godot' in src.parts:continue
 if src.suffix in ['.gd','.gdshader','.gdshaderinc','.tscn','.tres']:
  copy(src.relative_to(SOURCE))
for name in ['project.godot','export_presets.cfg','data/falls_district.json','data/lifestyle.json','data/community.json','data/unity_landscape.json','data/landmark_bounds.json','assets/v3/heroes/falls_tower.glb','assets/v2/buildings/rectangular_gazebo.glb']:
 if (SOURCE/name).exists():copy(Path(name))
for src in (SOURCE/'assets/v2/buildings').glob('house_craftsman_bungalow*'):
 if src.is_file() and src.suffix!='.import':copy(src.relative_to(SOURCE))
for src in (SOURCE/'assets/v3/heroes').glob('*.glb'):copy(src.relative_to(SOURCE))
for name in ['data/v3_hero_facades.json','assets/v2/buildings/house_catalog.json','assets/v2/landmarks/unity_park_bridge_west.glb','assets/v2/sky/cloud_deck.png','assets/v2/audio/manifest.json','assets/v2/audio/wind_light.ogg','assets/v2/audio/wind_mountain.ogg','assets/v2/audio/leaves_rustle_fall.ogg']:copy(Path(name))
for directory in ['data/bootstrap','ui/loading']:
 if directory=='data/bootstrap':
  for dst in (STAGE/directory).glob('*'):
   if dst.is_file() and not (SOURCE/directory/dst.name).exists():dst.unlink()
 for src in (SOURCE/directory).iterdir():
  if src.is_file() and src.suffix!='.import':copy(src.relative_to(SOURCE))
print('Refreshed Android stage; phone import caps and music retained.')
