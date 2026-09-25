"""New original palettes, preserving every accepted house texture byte."""
from pathlib import Path
import shutil,numpy as np
from PIL import Image
from neighborhood_houses import STYLES
OUT=Path(__file__).resolve().parents[1]/'game/assets/v2/buildings'
for style,spec in STYLES.items():
 for alt,color in enumerate(spec['colors']):
  name='house_'+style+('_alt' if alt else '')
  for suffix in ('albedo','normal','orm','emissive'):shutil.copyfile(OUT/f'house_brick_atlas_{suffix}.png',OUT/f'{name}_{suffix}.png')
  p=OUT/f'{name}_albedo.png';a=np.array(Image.open(p));data=a[:512,:512,:3].astype(float);a[:512,:512,:3]=np.clip(data+np.array(color)-data.mean((0,1)),0,255).astype('uint8')
  # Consistent weathered timber for Tudor framing and recessed door panels.
  if style=='tudor_cottage':
   cell=a[1536:2048,1024:1536,:3].astype(float);a[1536:2048,1024:1536,:3]=np.clip(cell*.35,0,255).astype('uint8')
  # Muted complementary shutters, never emissive.
  a[1024:1536,:512,:3]=np.clip(np.array(color)*.47,0,255).astype('uint8')
  a[1024:1536,512:1024,:3]=np.clip(np.array(color)*.37,0,255).astype('uint8')
  Image.fromarray(a).save(p)
print('NEW_HOUSE_TEXTURES',len(STYLES)*2)
