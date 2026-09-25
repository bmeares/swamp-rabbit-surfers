"""Eight metre-scale sample decals from the leaf_litter atlas."""
from pathlib import Path
import sys,bpy
sys.path.insert(0,str(Path(__file__).resolve().parent));import pipeline as P
for cell in range(8):
 P.reset();name='leaf_litter'+('' if cell==0 else '_'+str(cell));u=cell%4/4;v=cell//4/2
 # Blender V is opposite glTF image-origin V.
 uv=[(u,1-v-.5),(u+.25,1-v-.5),(u+.25,1-v),(u,1-v)]
 obj=P.mesh(name,[(-1,-1,0),(1,-1,0),(1,1,0),(-1,1,0)],[(0,1,2,3)],[uv]);obj.data.materials.append(P.material(name,P.OUT/'roads','leaf_litter',True))
 P.export('roads',name,{'atlas_cell':cell,'decal_size_m':[2,2],'surface_offset_m':.008,'collision':'None; engine may use the alpha atlas directly as terrain decals.'},texture_stem='leaf_litter',masked=True)
