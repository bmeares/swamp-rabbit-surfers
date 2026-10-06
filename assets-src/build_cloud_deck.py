"""Small seamless cloud density texture, reused by native sky and offline art."""
from pathlib import Path
import numpy as np
from scipy.ndimage import gaussian_filter
from PIL import Image
rng=np.random.default_rng(1869);size=512
field=sum(gaussian_filter(rng.normal(size=(size,size)),sigma,mode='wrap')*sigma*weight for sigma,weight in [(32,1),(15,.55),(6,.16)])
field=(field-field.min())/(field.max()-field.min())
# Broad cumulus clusters with soft contours and enough white at autumn cover.
field=np.clip(.12+field*.96,0,1)
p=Path(__file__).resolve().parents[1]/'game/assets/v2/sky/cloud_deck.png'
Image.fromarray((field*255).astype('uint8')).save(p)
print(p)
# Offline scene sky uses the same cloud-plane sampling as Godot's sky shader.
from scipy.ndimage import map_coordinates
w,h=2048,1024
v,u=np.mgrid[0:h,0:w];az=(u/w-.5)*2*np.pi;el=(.5-v/h)*np.pi
up=np.sin(el);dx=np.cos(el)*np.sin(az);dz=-np.cos(el)*np.cos(az)
px=dx/(np.maximum(up,0)+.1)*.14;py=dz/(np.maximum(up,0)+.1)*.14
n=map_coordinates(field,[np.mod(py,1)*511,np.mod(px,1)*511],order=1,mode='wrap')
cl=np.clip((n-.59)/.12,0,1);cl=cl*cl*(3-2*cl);cl*=np.clip(up/.12,0,1)
t=np.clip(up,0,1)[...,None]
blue=np.array([.62,.76,.9])*(1-t)+np.array([.14,.38,.72])*t
shade=np.clip((n-.68)/.28,0,1)[...,None]
white=np.array([.99,.97,.9])*(1-shade)+np.array([.72,.79,.86])*shade
sky=np.clip(blue*(1-cl[...,None])+white*cl[...,None],0,1)
Image.fromarray((sky*255).astype('uint8')).save(p.with_name('cloud_sky.png'))
