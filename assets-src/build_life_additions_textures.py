"""Reproduce the two paraglider liveries and two extra rider palettes."""
from pathlib import Path
import numpy as np
from PIL import Image
from surface_atlas import build
O=Path(__file__).resolve().parents[1]/'game/assets/v2'
build(O/'vehicles','paraglider',overrides={'paint':(94,68,130),'dark_paint':(221,183,58),'white':(225,226,219),'cloth':(61,72,82)})
build(O/'vehicles','paraglider_swamp_rabbit',overrides={'paint':(57,123,73),'dark_paint':(230,190,53),'white':(228,227,207),'cloth':(61,72,82)})
for name,color in [('rider_jogger',(179,71,40)),('rider_skater',(35,133,119))]:
 for suffix in ['albedo','normal','orm']:(O/'rider'/f'{name}_{suffix}.png').write_bytes((O/'rider'/f'rider_cycling_{suffix}.png').read_bytes())
 p=O/'rider'/f'{name}_albedo.png';a=np.array(Image.open(p));sl=np.s_[1024:1536,:512,:3];x=a[sl].astype(float);a[sl]=np.uint8(np.clip(x+np.array(color)-x.mean((0,1)),0,255));Image.fromarray(a).save(p)
