"""Original feather/fur palette and hand-drawn butterfly wing cards; no photo pixels."""
from pathlib import Path
from PIL import Image,ImageDraw
import numpy as np,json,math
O=Path(__file__).resolve().parents[1]/'game/assets/v2/wildlife';O.mkdir(parents=True,exist_ok=True)
N=2048;S=N//4;rng=np.random.default_rng(713);yy,xx=np.mgrid[:S,:S]
colors=[(180,39,34),(23,25,29),(124,135,143),(49,116,177),(216,210,185),(227,135,39),(26,89,65),(112,65,48),(94,110,123),(60,126,181),(142,38,36),(226,228,217),(209,176,67),(106,80,55),(126,119,105),(122,82,51)]
a=np.zeros((N,N,4),dtype=np.uint8);a[:,:,3]=255
for i,c in enumerate(colors):
 row,col=divmod(i,4);noise=rng.normal(0,2,(S,S));shaft=np.sin(xx*.13+np.sin(yy*.012)*2)*2+np.sin(xx*.6+yy*.13)*1.5
 if i in (8,9,10):
  shaft+=np.where((yy%100)<5,-15,0)+np.sin((xx-256)*.15+yy*.27)*4
 if i==9:shaft+=np.where((yy%130)<24,-65,0)
 if i==13:shaft=np.sin(xx*.09+np.sin(yy*.016)*3)*12+np.sin(xx*.5+yy*.009)*5
 if i==14:shaft=np.sin(xx*.7+np.sin(yy*.021))*8
 a[row*S:(row+1)*S,col*S:(col+1)*S,:3]=np.uint8(np.clip(np.array(c)+noise[:,:,None]+shaft[:,:,None],0,255))
Image.fromarray(a).save(O/'bird_atlas_albedo.png');Image.new('RGB',(N,N),(128,128,255)).save(O/'bird_atlas_normal.png');Image.new('RGB',(N,N),(255,205,0)).save(O/'bird_atlas_orm.png')
(O/'bird_atlas_layout.json').write_text(json.dumps({'grid':[4,4],'cells':['red','black','gray','blue','cream','orange','green','chestnut','gray_feather','blue_feather','red_feather','white','yellow','bark','fur','brown'],'authorship':'Original procedural pigments and feather/fur strokes. Shared by five birds and mammals/turtle.'},indent=2)+'\n')
for kind in ['monarch','swallowtail']:
 im=Image.new('RGBA',(1024,1024));d=ImageDraw.Draw(im)
 for sign in [-1,1]:
  def pts(values):return [(512+sign*x,y) for x,y in values]
  fore=[(14,500),(65,326),(158,136),(306,49),(399,83),(460,236),(423,391),(246,566),(60,567)]
  hind=[(35,518),(225,468),(370,555),(379,674),(325,784),(233,813),(138,758),(67,661)]
  if kind=='swallowtail':hind=[(35,518),(225,468),(370,555),(379,674),(325,784),(292,968),(271,962),(262,791),(233,813),(138,758),(67,661)]
  color=(229,124,25,255) if kind=='monarch' else (236,218,109,255)
  d.polygon(pts(fore),fill=color);d.polygon(pts(hind),fill=color);d.line(pts(fore+[fore[0]]),fill=(17,20,23),width=30,joint='curve');d.line(pts(hind+[hind[0]]),fill=(17,20,23),width=26,joint='curve')
  for end in [(158,136),(306,49),(399,83),(460,236),(423,391),(370,555),(379,674),(325,784),(233,813),(138,758)]:d.line(pts([(24,530),end]),fill=(21,23,23),width=10 if kind=='monarch' else 6)
  for x,y in [(180,144),(259,96),(333,91),(383,148),(416,231),(399,333),(347,415),(326,657),(299,733),(217,754),(148,700)]:
   cx=512+sign*x;d.ellipse((cx-7,y-7,cx+7,y+7),fill=(246,242,221))
  if kind=='swallowtail':
   for x,y in [(145,206),(215,167),(283,143),(322,250)]:d.line(pts([(x,y),(x-55,y+175)]),fill=(24,26,25),width=31)
   for x,y in [(150,695),(205,740),(262,751),(307,706)]:
    cx=512+sign*x;d.ellipse((cx-16,y-13,cx+16,y+13),fill=(72,139,185))
   cx=512+sign*305;d.ellipse((cx-14,744,cx+14,770),fill=(227,109,39))
 d.ellipse((500,300,524,708),fill=(22,23,22));d.line([(508,323),(481,249),(470,237)],fill=(26,25,24),width=5);d.line([(516,323),(543,249),(554,237)],fill=(26,25,24),width=5)
 stem='butterfly_'+kind;im.save(O/(stem+'_albedo.png'));Image.new('RGB',im.size,(128,128,255)).save(O/(stem+'_normal.png'));Image.new('RGB',im.size,(255,220,0)).save(O/(stem+'_orm.png'))
print('WILDLIFE_TEXTURES_READY')
