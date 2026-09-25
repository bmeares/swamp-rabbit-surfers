"""Original airport stucco/metal, glazing, windsock fabric and lamp maps."""
from pathlib import Path
import sys,numpy as np
from PIL import Image
from surface_atlas import build
ROOT=Path(__file__).resolve().parents[1]
for name in sys.argv[1:]:
 building=name.startswith('kgmu_');folder=ROOT/'game/assets/v2'/('landmarks' if building else 'props');size=4096 if building else 2048;cell=size//4
 palette={'paint':(205,209,198),'dark_paint':(32,62,84),'rubber':(38,43,42),'steel':(137,146,145),'chrome':(190,197,191),'skin':(153,150,135),'hair':(54,81,40),'white':(225,223,202),'cloth':(209,90,35),'pants':(56,88,111),'gold':(245,222,167),'glass':(49,83,84),'leather':(121,111,86),'red':(190,49,32),'wood':(116,94,64),'black':(18,28,30)}
 if name=='taxiway_edge_light':palette['gold']=(45,83,234)
 build(folder,name,size,palette);a=np.array(Image.open(folder/(name+'_albedo.png')));n=np.array(Image.open(folder/(name+'_normal.png')));o=np.array(Image.open(folder/(name+'_orm.png')));e=np.zeros((size,size,3),np.uint8);rng=np.random.default_rng(684);yy,xx=np.mgrid[:cell,:cell]
 for i in [0,5]:
  row,col=divmod(i,4);sl=np.s_[row*cell:(row+1)*cell,col*cell:(col+1)*cell];noise=rng.normal(0,1.7,(cell,cell));a[sl][:,:,:3]=np.clip(a[sl][:,:,:3]+noise[:,:,None],0,255);h=rng.normal(0,.008,(cell,cell));dy,dx=np.gradient(h);v=np.stack((-dx,dy,np.ones_like(dx)),axis=-1);v/=np.linalg.norm(v,axis=-1,keepdims=True);n[sl]=np.uint8((v*.5+.5)*255);o[sl]=[250,205,0]
 e[2*cell:3*cell,2*cell:3*cell]=[25,65,255] if name=='taxiway_edge_light' else [255,238,194]
 if building:e[2*cell:3*cell,3*cell:4*cell]=[35,27,17];e[3*cell:4*cell,cell:2*cell]=[240,18,8]
 for suffix,arr in [('albedo',a),('normal',n),('orm',o),('emissive',e)]:Image.fromarray(arr).save(folder/(name+'_'+suffix+'.png'))
