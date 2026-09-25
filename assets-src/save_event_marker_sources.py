"""Add the same markers to native source scenes without re-exporting accepted GLBs."""
from pathlib import Path
import sys,json,bpy
sys.path.insert(0,str(Path(__file__).resolve().parent));import pipeline as P
from build_civic_v2 import marker
report=json.loads((P.EVIDENCE/'codex-event-markers.json').read_text())
for item in report['reports']:
 name=Path(item['asset']).stem;category='vehicles' if name=='trishaw' else 'landmarks';source=P.SOURCE/category/(name+'.blend');bpy.ops.wm.open_mainfile(filepath=str(source));bpy.context.preferences.filepaths.save_version=0
 for key,(x,y,z) in item['markers']['positions_godot_m'].items():
  if not bpy.data.objects.get(key):marker(key,(x,-z,y))
 bpy.ops.wm.save_as_mainfile(filepath=str(source))
