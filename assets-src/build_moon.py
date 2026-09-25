"""Unit-radius celestial disk with correct front-facing UVs and phase normals."""
from pathlib import Path
import sys,math,bpy
sys.path.insert(0,str(Path(__file__).resolve().parent));import pipeline as P
P.reset();v=[(0,0,0)]+[(math.cos(i*math.tau/128),0,math.sin(i*math.tau/128)) for i in range(128)];faces=[(0,1+(i+1)%128,1+i) for i in range(128)]
# Front is Blender +Y / Godot -Z. Viewed from front, +X is screen-left.
uv=[[(.5-p[0]/2,.5+p[2]/2) for p in [v[j] for j in f]] for f in faces];o=P.mesh('moon',v,faces,uv);o.data.materials.append(P.material('moon',P.OUT/'sky','moon',True));P.export('sky','moon',{'diameter_m':2,'origin':'Celestial disk centre; not a ground prop','front':'Godot -Z, up +Y','phase':'Use decoded hemisphere normal with a runtime tangent-space sun vector; albedo has no baked terminator. See sky_catalog.json.','collision':'None'},masked=True)
