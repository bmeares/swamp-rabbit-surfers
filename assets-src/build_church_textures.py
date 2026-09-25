"""Original leaded stained glass on authored regional architectural materials."""
from pathlib import Path
import shutil,random
import numpy as np
from PIL import Image,ImageDraw
O=Path(__file__).resolve().parents[1]/'game/assets/v2/buildings'
for name,base in [('church_brick_gothic','mill_brick_atlas'),('church_white_clapboard','house_cape_cod'),('church_stone','storefront_stone_atlas')]:
 for suffix in ['albedo','normal','orm','emissive']:shutil.copyfile(O/f'{base}_{suffix}.png',O/f'{name}_{suffix}.png')
 im=Image.open(O/f'{name}_albedo.png').convert('RGB');glass=Image.new('RGB',(512,512),(18,23,29));d=ImageDraw.Draw(glass);colors=[(155,46,43),(36,89,153),(214,164,53),(49,131,99),(152,80,138),(182,199,182)]
 for row in range(7):
  for col in range(6):
   x=col*86;y=row*74;d.polygon([(x+4,y+4),(x+81,y+4),(x+81,y+69)],fill=colors[(row+col)%6]);d.polygon([(x+4,y+4),(x+4,y+69),(x+81,y+69)],fill=colors[(row*3+col+2)%6])
 for r in [150,125]:d.ellipse((256-r,256-r,256+r,256+r),outline=(18,23,29),width=9)
 d.ellipse((215,215,297,297),fill=(219,175,64),outline=(18,23,29),width=8);im.paste(glass,(1536,1024))
 if name=='church_white_clapboard':
  a=np.array(im);cell=a[:512,:512].astype(float);a[:512,:512]=np.clip(cell+np.array([224,221,207])-cell.mean((0,1)),0,255);im=Image.fromarray(a)
 im.save(O/f'{name}_albedo.png');em=Image.open(O/f'{name}_emissive.png');em.paste(Image.fromarray(np.uint8(np.array(glass)*.40)),(1536,1024));em.save(O/f'{name}_emissive.png')
 for suffix,color in [('normal',(128,128,255)),('orm',(255,70,0))]:
  im=Image.open(O/f'{name}_{suffix}.png');ImageDraw.Draw(im).rectangle((1536,1024,2047,1535),fill=color);im.save(O/f'{name}_{suffix}.png')
print('CHURCH_TEXTURES_READY')
