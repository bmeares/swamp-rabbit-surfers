"""Four original mid-century material palettes on the common house layout."""
from pathlib import Path
import shutil,numpy as np
from PIL import Image
O=Path(__file__).resolve().parents[1]/'game/assets/v2/buildings'
for style,colors in [('brick_ranch_stone',[(153,83,61),(173,137,100)]),('contemporary_1970s',[(111,91,65),(97,115,101)])]:
 for alt,color in enumerate(colors):
  name='house_'+style+('_alt' if alt else '')
  for suffix in ['albedo','normal','orm','emissive']:shutil.copyfile(O/f'house_brick_atlas_{suffix}.png',O/f'{name}_{suffix}.png')
  p=O/f'{name}_albedo.png';a=np.array(Image.open(p))
  for cell in ([0,1] if style=='brick_ranch_stone' else [0]):
   row,col=divmod(cell,4);sl=np.s_[row*512:(row+1)*512,col*512:(col+1)*512,:3];x=a[sl].astype(float);a[sl]=np.uint8(np.clip(x+np.array(color)-x.mean((0,1)),0,255))
  if style=='contemporary_1970s':
   yy,xx=np.mgrid[:512,:512];grain=np.sin(xx*.37+np.sin(yy*.013)*2)*5+np.sin(xx*.15)*4;a[:512,:512,:3]=np.uint8(np.clip(a[:512,:512,:3].astype(float)+grain[:,:,None],0,255))
  Image.fromarray(a).save(p)
print('MIDCENTURY_TEXTURES_READY')
