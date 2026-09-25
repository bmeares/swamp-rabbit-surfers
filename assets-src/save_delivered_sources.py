"""Save final imported GLBs as reviewable Blender sources without re-exporting."""
from pathlib import Path
import sys,bpy
sys.path.insert(0,str(Path(__file__).resolve().parent));import pipeline as P
args=sys.argv[sys.argv.index('--')+1:]
for value in args:
 path=Path(value).resolve();P.reset();bpy.ops.import_scene.gltf(filepath=str(path));out=P.SOURCE/path.parent.name/(path.stem+'.blend');bpy.ops.wm.save_as_mainfile(filepath=str(out));print('SOURCE_SYNC',path.stem,flush=True)
