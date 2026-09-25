"""Original regional house palettes on a shared authored material layout."""
from pathlib import Path
import shutil,sys,numpy as np
from PIL import Image
sys.path.insert(0,str(Path(__file__).resolve().parent))
from build_kit_textures import generate,OUT
PALETTES={'craftsman':[(112,137,107),(167,137,80)],'shotgun':[(206,196,161),(120,139,171)],'ranch':[(139,70,49),(176,151,112)],'victorian':[(103,135,150),(159,109,117)]}
def main():
 generate('house_brick_atlas')
 for style,variants in PALETTES.items():
  for alt,color in enumerate(variants):
   name=f'house_{style}'+('_alt' if alt else '')
   for suffix in ['albedo','normal','orm','emissive']:shutil.copyfile(OUT/f'house_brick_atlas_{suffix}.png',OUT/f'{name}_{suffix}.png')
   p=OUT/f'{name}_albedo.png';a=np.array(Image.open(p));cell=512
   for index in ([0,1] if style=='ranch' else [0]):
    row,col=divmod(index,4);sl=np.s_[row*cell:(row+1)*cell,col*cell:(col+1)*cell];data=a[sl][:,:,:3].astype(float);base=np.mean(data,axis=(0,1));a[sl][:,:,:3]=np.uint8(np.clip(data+np.asarray(color)-base,0,255))
   # Warm ivory trim remains legible against all body colors.
   a[cell:2*cell,3*cell:4*cell,:3]=np.clip(a[cell:2*cell,3*cell:4*cell,:3].astype(float)+np.array([6,5,6]),0,255).astype(np.uint8)
   Image.fromarray(a).save(p)
if __name__=='__main__':main()
