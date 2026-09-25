"""Seasonal botanical cells retain accepted UVs, alpha silhouettes and bark."""
from pathlib import Path
import json,math,random
import numpy as np
from PIL import Image,ImageDraw,ImageFilter
ROOT=Path(__file__).resolve().parents[1];OUT=ROOT/'game/assets/v2/foliage';CELL=1024
CELLS=json.loads((ROOT/'assets-src/foliage/atlas-source/layout.json').read_text())['cells_top_left']
base=np.array(Image.open(OUT/'foliage_atlas_albedo.png').convert('RGBA'));reports=[]
def recolor(arr,cell,target):
 x,y=CELLS[cell];tile=arr[y*CELL:(y+1)*CELL,x*CELL:(x+1)*CELL];rgb=tile[:,:,:3].astype(float);alpha=tile[:,:,3]>0
 # Preserve local veins/variation; stems retain their original brown pixels.
 green=(rgb[:,:,1]>rgb[:,:,0]*.95)&(rgb[:,:,1]>rgb[:,:,2]*1.25)&alpha
 luma=rgb@np.array([.2126,.7152,.0722]);reference=np.median(luma[green]) if green.any() else 90
 colored=np.clip(np.array(target)*(luma[:,:,None]/max(1,reference)),0,255).astype(np.uint8);tile[:,:,:3][green]=colored[green]
def set_cell(arr,cell,rgba):
 x,y=CELLS[cell];arr[y*CELL:(y+1)*CELL,x*CELL:(x+1)*CELL]=rgba
# Original dogwood card: opposite leaves with arched veins, and four notched white bracts.
def dogwood_cell(bloom=False):
 im=Image.new('RGBA',(CELL,CELL),(52,91,35,0));d=ImageDraw.Draw(im)
 d.line([(512,970),(508,130)],fill=(101,88,46,255),width=9)
 for j in range(3):
  by=830-j*235
  for side in [-1,1]:
   tip=(512+side*340,by-170);pts=[]
   for sign in [-1,1]:
    ts=np.linspace(0,1,25) if sign<0 else np.linspace(1,0,25)
    for t in ts:pts.append((512+(tip[0]-512)*t+sign*85*math.sin(math.pi*t)*.45,by+(tip[1]-by)*t+sign*85*math.sin(math.pi*t)))
   d.polygon(pts,fill=(64+j*7,111+j*4,39,255));d.line([(512,by),tip],fill=(114,149,71,255),width=4)
   for t in [.2,.4,.6,.8]:
    root=(512+(tip[0]-512)*t,by+(tip[1]-by)*t)
    for sign in [-1,1]:
     curve=[(root[0]+(tip[0]-root[0])*.6*u+sign*48*math.sin(math.pi*u)*.4,root[1]+(tip[1]-root[1])*.6*u+sign*48*math.sin(math.pi*u)) for u in np.linspace(0,1,14)]
     d.line(curve,fill=(92,132,56,255),width=2)
 if bloom:
  for cx,cy,r in [(390,300,165),(675,570,150),(390,770,130)]:
   for k in range(4):
    a=k*math.pi/2;pts=[]
    for j in range(65):
     t=j*math.tau/64;u=r*.58*math.sin(t);v=r*(.6+.56*math.cos(t));v-=r*.12*math.exp(-(u/(r*.12))**2) if math.cos(t)>.7 else 0
     pts.append((cx+u*math.cos(a)-v*math.sin(a),cy+u*math.sin(a)+v*math.cos(a)))
    d.polygon(pts,fill=(238,239,217,255));d.line([(cx,cy),(cx-math.sin(a)*r*.85,cy+math.cos(a)*r*.85)],fill=(212,221,191,255),width=3)
   d.ellipse((cx-19,cy-19,cx+19,cy+19),fill=(130,151,52,255))
 return np.array(im)
for season in ['spring','summer','fall','winter']:
 arr=base.copy()
 if season=='spring':
  for cell in ['willow','maple','myrtle','magnolia','pine','grass','fern','kudzu','cane','twig']:recolor(arr,cell,(105,146,55) if cell not in ['pine','magnolia'] else (65,111,45))
 elif season=='fall':
  for cell,target in {'willow':(161,101,39),'maple':(187,42,27),'myrtle':(188,78,29)}.items():recolor(arr,cell,target)
 if season in ['summer','fall','winter']:
  # Myrtle blossom cards turn into leaf sprays after the requested spring bloom.
  x,y=CELLS['myrtle'];set_cell(arr,'blossom',arr[y*CELL:(y+1)*CELL,x*CELL:(x+1)*CELL].copy())
 if season in ['fall','winter']:
  for cell in ['grass','fern','kudzu','cane','susan','coneflower','twig']:recolor(arr,cell,(156,132,75) if season=='fall' else (133,117,90))
  # Dry flower heads, without pink/yellow petals surviving through winter.
  if season=='winter':
   for cell in ['susan','coneflower']:
    x,y=CELLS[cell];t=arr[y*CELL:(y+1)*CELL,x*CELL:(x+1)*CELL];lum=t[:,:,:3]@np.array([.2126,.7152,.0722]);t[:,:,:3]=np.clip(np.array([126,107,77])*lum[:,:,None]/120,0,255).astype(np.uint8)
 for dogwood in [False,True]:
  out=arr.copy();stem=('dogwood_atlas_' if dogwood else 'foliage_atlas_')+season
  if dogwood:
   set_cell(out,'twig',dogwood_cell());set_cell(out,'blossom',dogwood_cell(season=='spring'))
   for cell in ['twig','blossom']:
    if season=='spring':recolor(out,cell,(108,148,57))
    elif season=='fall':recolor(out,cell,(157,43,49))
  Image.fromarray(out).save(OUT/(stem+'_albedo.png'))
  for suffix in ['normal','orm']:
   image=Image.open(OUT/f'foliage_atlas_{suffix}.png').convert('RGB')
   if season!='spring':
    x,y=CELLS['myrtle'];tile=image.crop((x*CELL,y*CELL,(x+1)*CELL,(y+1)*CELL));x,y=CELLS['blossom'];image.paste(tile,(x*CELL,y*CELL))
   if dogwood:
    for cell in ['twig','blossom']:
     x,y=CELLS[cell];image.paste((128,128,255) if suffix=='normal' else (250,170,0),(x*CELL,y*CELL,(x+1)*CELL,(y+1)*CELL))
   image.save(OUT/(stem+'_'+suffix+'.png'))
  reports.append({'stem':stem,'season':season,'uv_layout':'Existing 4x4 botanical cells','bark':'Accepted bark/smooth_bark bytes unchanged','alpha':'Existing silhouette except blossom cell remapped after spring; original dogwood cards'})
(OUT/'seasonal_atlases.json').write_text(json.dumps(reports,indent=2)+'\n')
print('SEASONAL_ATLASES',len(reports))
