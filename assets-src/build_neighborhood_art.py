"""Original code-native mural compositions and fictional faded mill signs."""
from pathlib import Path
import json,math,random
import numpy as np
from PIL import Image,ImageDraw,ImageFont,ImageFilter
R=Path(__file__).resolve().parents[1];OUT=R/'game/assets/v2';FONT='/usr/share/fonts/google-noto-vf/NotoSans[wght].ttf'

def lettering(im,label,box,color):
 x,y,w,h=box;font=ImageFont.truetype(FONT,180);bb=font.getbbox(label);mask=Image.new('L',(bb[2]-bb[0]+4,bb[3]-bb[1]+4));ImageDraw.Draw(mask).text((2-bb[0],2-bb[1]),label,font=font,fill=255);ratio=min(w/mask.width,h/mask.height);mask=mask.resize((int(mask.width*ratio),int(mask.height*ratio)),Image.Resampling.LANCZOS);im.paste(color,(x+(w-mask.width)//2,y+(h-mask.height)//2),mask)
def save_atlas(im,folder,stem,cols,rows,cells):
 path=OUT/folder/(stem+'.png');im.save(path);spec={'schema_version':1,'atlas':path.name,'size_px':list(im.size),'grid':[cols,rows],'cell_uv_size':[1/cols,1/rows],'uv_origin':'top-left glTF/Godot','selection':'UV_selected = UV_default + selected.uv_offset - default.uv_offset; mesh default cell0, padded by 2px on each edge.','original_art':True,'cells':[dict(id=i,uv_offset=[(i%cols)/cols,(i//cols)/rows],uv_scale=[1/cols,1/rows],**cell) for i,cell in enumerate(cells)]};(path.with_suffix('.json')).write_text(json.dumps(spec,indent=2)+'\n')
def ghosts():
 im=Image.new('RGBA',(2048,2048),0);labels=['REEDY TEXTILE WORKS','WEST END STORAGE','PIEDMONT COTTON','RIVER CITY SUPPLY','VILLAGE MACHINE CO.','RAILSIDE WAREHOUSE','CAROLINA FEED & SEED','SWAMP RABBIT WORKS'];cells=[]
 for i,label in enumerate(labels):
  tile=Image.new('RGBA',(1024,512),(142,121,87,20));d=ImageDraw.Draw(tile);d.rectangle((25,25,999,486),outline=(225,212,168,175),width=8);words=label.rsplit(' ',1);lettering(tile,words[0],(45,60,934,180),(223,207,163,215));lettering(tile,words[-1],(65,260,894,150),(223,207,163,200));a=np.array(tile);rng=np.random.default_rng(328+i);noise=np.asarray(Image.fromarray(rng.integers(0,255,(64,128),dtype='uint8')).resize((1024,512),Image.Resampling.BICUBIC));a[:,:,3]=np.uint8(a[:,:,3].astype(float)*np.clip((noise.astype(float)-38)/170,0,1));im.paste(Image.fromarray(a),(i%2*1024,i//2*512));cells.append({'label':label,'fictional':True})
 save_atlas(im,'buildings','warehouse_ghost_signs_atlas',2,4,cells)
def murals():
 im=Image.new('RGB',(4096,3072));cells=[];labels=['Reedy currents','Bridge rhythm','Textile mosaic','Blue Ridge sunrise','Rabbit in clover','Bicycle circles','Heron at the falls','Community garden','Mill thread','Dogwood canopy','River stones','Village color blocks'];pal=[(25,72,81),(233,182,72),(200,90,66),(229,216,178),(65,131,126),(54,65,104)]
 for i,label in enumerate(labels):
  tile=Image.new('RGB',(1024,1024),pal[i%6]);d=ImageDraw.Draw(tile);rng=random.Random(430+i)
  if i in (0,2,8):
   for k in range(16):
    yy=k*76-50;pts=[(x,yy+45*math.sin(x/180+k*.55)) for x in range(-20,1060,12)];d.line(pts,fill=pal[(k+i+1)%6],width=32+(k%3)*12)
   if i in (2,8):
    for x in range(30,1024,85):d.line((x,0,x+190,1024),fill=pal[(x//85)%6],width=12)
  elif i in (1,3):
   d.ellipse((650,80,850,280),fill=pal[1]);d.polygon([(0,630),(210,270),(410,620),(640,310),(1024,670),(1024,1024),(0,1024)],fill=pal[5]);d.polygon([(0,800),(330,450),(650,740),(870,430),(1024,680),(1024,1024),(0,1024)],fill=pal[4])
   for yy in range(780,1010,55):d.line([(x,yy+18*math.sin(x/95)) for x in range(0,1024,10)],fill=pal[3],width=15)
   if i==1:
    d.arc((80,250,950,870),195,345,fill=pal[3],width=25);d.line((75,650,945,650),fill=pal[3],width=22)
    for x in range(160,950,100):d.line((x,490,x,650),fill=pal[3],width=8)
  elif i==4:
   for k in range(44):
    x,y=rng.randrange(1024),rng.randrange(1024);d.ellipse((x-40,y-30,x+40,y+30),fill=pal[4])
   d.ellipse((260,440,720,840),fill=pal[3]);d.ellipse((530,270,790,590),fill=pal[3]);d.ellipse((585,90,670,410),fill=pal[3]);d.ellipse((700,70,775,390),fill=pal[3]);d.ellipse((715,380,739,404),fill=pal[0]);d.ellipse((215,660,345,790),fill=pal[1])
  elif i==5:
   for x,y,r in [(280,680,220),(760,680,220),(480,310,160)]:d.ellipse((x-r,y-r,x+r,y+r),outline=pal[3],width=28)
   d.line([(280,680),(430,400),(575,680),(280,680),(470,535),(760,680),(635,365)],fill=pal[2],width=26);d.line((395,395,485,395),fill=pal[1],width=32)
  elif i==6:
   for y in range(630,1024,70):d.line([(x,y+30*math.sin(x/160)) for x in range(0,1024,12)],fill=pal[4],width=28)
   d.ellipse((300,450,670,660),fill=pal[3]);d.line([(600,560),(680,270),(760,220)],fill=pal[3],width=55);d.polygon([(750,208),(925,245),(750,250)],fill=pal[1]);d.line([(420,650),(405,880)],fill=pal[1],width=17);d.line([(560,650),(590,870)],fill=pal[1],width=17)
  elif i in (7,9):
   for k in range(18):
    x,y=rng.randrange(80,945),rng.randrange(80,945);r=rng.randrange(45,100);d.line((x,y,x+30,1024),fill=pal[4],width=15)
    for j in range(5):
     a=j*math.tau/5;xx=x+math.cos(a)*r*.65;yy=y+math.sin(a)*r*.65;d.ellipse((xx-r*.46,yy-r*.46,xx+r*.46,yy+r*.46),fill=pal[(k%2)+2])
    d.ellipse((x-18,y-18,x+18,y+18),fill=pal[1])
  elif i==10:
   for row in range(5):
    for col in range(5):
     x=col*240+(row%2)*80;y=row*215;d.rounded_rectangle((x-70,y-70,x+140,y+110),radius=72,fill=pal[(row+col)%6])
  else:
   for row in range(7):
    for col in range(7):
     x=col*160;y=row*160;d.rectangle((x+8,y+8,x+144,y+144),fill=pal[(row*3+col)%6]);d.arc((x+8,y+8,x+144,y+144),0,180,fill=pal[(row+col+2)%6],width=18)
  # Paint grain authored from seeded noise; no reference image pixels.
  a=np.asarray(tile).astype(float);noise=np.random.default_rng(220+i).normal(0,1.6,(1024,1024,1));tile=Image.fromarray(np.clip(a+noise,0,255).astype('uint8'));im.paste(tile,(i%4*1024,i//4*1024));cells.append({'title':label,'motif':label})
 save_atlas(im,'props','neighborhood_murals_atlas',4,3,cells)
if __name__=='__main__':ghosts();murals();print('ORIGINAL_NEIGHBORHOOD_ART_READY')
