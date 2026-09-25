"""Original Hyatt PBR atlas: ribbed concrete, pavers, glass and isolated lighting."""
from pathlib import Path
import subprocess
import numpy as np
from PIL import Image, ImageDraw, ImageFont
from surface_atlas import build

OUT = Path(__file__).resolve().parents[1] / 'game/assets/v2/landmarks'
NAME = 'hyatt_regency'
build(OUT, NAME, 4096, {'paint':(218,223,220), 'dark_paint':(145,137,118),
    'skin':(216,220,214), 'steel':(113,128,129), 'chrome':(218,224,223),
    'cloth':(55,65,65), 'pants':(139,143,157), 'glass':(46,65,72),
    'gold':(243,213,158), 'hair':(61,84,43), 'wood':(100,72,46),
    'red':(28,34,38), 'leather':(58,79,38), 'white':(231,236,233), 'black':(22,27,29)})
a = np.array(Image.open(OUT / f'{NAME}_albedo.png'))
n = np.array(Image.open(OUT / f'{NAME}_normal.png'))
o = np.array(Image.open(OUT / f'{NAME}_orm.png'))
e = np.zeros((4096,4096,3),np.uint8)
rng = np.random.default_rng(92526)
yy,xx = np.mgrid[:1024,:1024]
noise = rng.normal(0,1.4,(1024,1024))

def cell(i):
    row,col=divmod(i,4)
    return np.s_[row*1024:(row+1)*1024,col*1024:(col+1)*1024]

def relief(i,h):
    dy,dx=np.gradient(h)
    v=np.stack((-dx,dy,np.ones_like(dx)),axis=-1)
    v/=np.linalg.norm(v,axis=-1,keepdims=True)
    n[cell(i)]=np.uint8((v*.5+.5)*255)

# Fine horizontal ribbing is normal relief, not thousands of tiny meshes.
flute=np.cos(yy*2*np.pi/13)
a[cell(0)][:,:,:3]=np.clip(a[cell(0)][:,:,:3].astype(float)+flute[:,:,None]*7,0,255)
relief(0,flute*.20)
o[cell(0)]=[255,195,0]
# Running-bond plaza paver tile. One cell covers 3.2 by 3.2 model metres.
row=yy//64; bx=(xx+(row%2)*64)%128; mortar=(bx<4)|(yy%64<4)
tone=((row*11+(xx+(row%2)*64)//128*7)%17-8)*1.8
a[cell(1)][:,:,:3]=np.clip(np.array([151,141,120])+tone[:,:,None]+noise[:,:,None]-mortar[:,:,None]*31,0,255)
relief(1,-mortar.astype(float)*.5+noise*.015)
o[cell(1)]=[245,210,0]
# Room glazing: gradient, curtains at the edges, subtle interior warm rectangles.
curtain=(xx<160)|(xx>850)
glass=np.array([35,52,60])+((1-yy/1024)*17)[:,:,None]+noise[:,:,None]
glass+=curtain[:,:,None]*(np.cos(xx*.11)*5+9)[:,:,None]
a[cell(11)][:,:,:3]=np.clip(glass,0,255)
o[cell(11)]=[255,60,90]; n[cell(11)]=[128,128,255]
# Atrium background reads as recessed balcony interiors behind the structural grid.
floor=yy%128
interior=np.zeros((1024,1024,3))+[30,42,43]
interior[(floor>100)&(floor<111)]=[70,72,66]
interior[(xx%160<15)&(floor<100)]=[23,27,26]
interior+=noise[:,:,None]
a[cell(8)][:,:,:3]=np.clip(interior,0,255)
glow=np.zeros((1024,1024,3))
glow[(floor>111)&(floor<116)]=[215,169,106]
glow[yy>875]=[185,140,78]
e[cell(8)]=np.uint8(glow)
o[cell(8)]=[255,85,30]; n[cell(8)]=[128,128,255]
e[cell(9)]=[190,145,255]  # Only narrow atrium LED strips use this region.
e[cell(10)]=[250,205,140]
o[cell(10)]=[255,112,0]
# Separate lit-room swatch, leaving most windows dark.
a[cell(6)][:,:,:3]=np.clip(glass+np.array([30,19,0]),0,255)
e[cell(6)]=[125,90,47];o[cell(6)]=[255,70,40]
# Original typographic sign. No downloaded photograph is used in the game maps.
sign=Image.new('RGB',(1024,1024),(25,31,35));d=ImageDraw.Draw(sign)
font=subprocess.check_output(['fc-match','-f','%{file}','sans-serif'],text=True).strip()
for text,y,size in [('HYATT',315,150),('REGENCY',505,106),('GREENVILLE',660,56)]:
    f=ImageFont.truetype(font,size)
    d.text((512,y),text,font=f,anchor='mt',fill=(233,227,206),stroke_width=0)
a[cell(13)][:,:,:3]=np.array(sign);n[cell(13)]=[128,128,255];o[cell(13)]=[255,140,0]
mask=np.array(sign)[:,:,0]>200;e[cell(13)][mask]=[95,83,60]
for suffix,arr in [('albedo',a),('normal',n),('orm',o),('emissive',e)]:
    Image.fromarray(arr).save(OUT / f'{NAME}_{suffix}.png')
