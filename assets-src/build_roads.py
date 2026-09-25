"""Material swatches and a separate paint decal in the agreed trail UV convention."""
from pathlib import Path
import sys,bpy
sys.path.insert(0,str(Path(__file__).resolve().parent))
import pipeline as P
NAMES=['srt_asphalt','trail_edge_line','main_st_brick_pavers','concrete_sidewalk','river_rock','mulch']
for name in NAMES:
    P.reset();decal=name=='trail_edge_line';halfwidth=.05 if decal else 2;halflength=2
    verts=[(-halfwidth,-halflength,0),(halfwidth,-halflength,0),(halfwidth,halflength,0),(-halfwidth,halflength,0)]
    # U follows +Y authoring length (-Z in Godot); V spans the width.
    uv=[(0,0),(0,1),(1,1),(1,0)];o=P.mesh(name,verts,[(0,1,2,3)],[uv]);o.data.materials.append(P.material(name,P.OUT/'roads',masked=decal))
    if not decal:P.mesh(name+'-col',verts,[(0,1,2,3)],[uv])
    P.export('roads',name,{'source':'Original seeded image-space PBR, no downloaded imagery','texture_repeat_m':[4,4] if not decal else [4,.1],
        'runtime_trail_UV':'U = length in meters, V = normalized width; material U scale .25 gives 4 m repeat. Preview swatch uses normalized U.',
        'srt_markings':'2 m yellow center dash + 2 m gap; edges are separate trail_edge_line decal at V .03/.97' if name=='srt_asphalt' else '',
        'double_sided':decal,'collision':'None for paint decal; flat continuous surface for swatch otherwise'},texture_stem=name,masked=decal)
