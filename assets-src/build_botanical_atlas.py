"""Original botanical card maps plus attributed CC0 bark; deterministic 4K atlas.
Python/Pillow/Numpy source maps are baked by bake_atlas.py before delivery.
"""
from pathlib import Path
import math,json,random,time
import numpy as np
from PIL import Image,ImageDraw,ImageFilter
ROOT=Path(__file__).resolve().parents[1];DEST=ROOT/'assets-src/foliage/atlas-source';DEST.mkdir(parents=True,exist_ok=True)
N=1024;SIZE=N*4
CELLS={'willow':(0,0),'magnolia':(1,0),'pine':(2,0),'maple':(3,0),'myrtle':(0,1),'blossom':(1,1),'grass':(2,1),'fern':(3,1),'susan':(0,2),'coneflower':(1,2),'kudzu':(2,2),'cane':(3,2),'bark':(0,3),'smooth_bark':(1,3),'magnolia_back':(2,3),'twig':(3,3)}
R=random.Random(39247)

def make_leaf(draw,height,p0,tip,width,color,kind='oval'):
    p0=np.array(p0,float);tip=np.array(tip,float);d=tip-p0;perp=np.array([-d[1],d[0]]);perp/=np.linalg.norm(perp)
    points=[]
    for side in [-1,1]:
        ts=np.linspace(0,1,35) if side<0 else np.linspace(1,0,35)
        for t in ts:
            profile=math.sin(math.pi*t)**.85
            if kind=='maple':profile*=.63+.37*math.cos(t*math.pi*7)**2
            if kind=='kudzu':profile=math.sin(math.pi*t)**.65*(1+.15*math.sin(t*math.pi*6))
            p=p0+d*t+perp*side*width*profile;points.append(tuple(p))
    if kind=='maple':
        # Palmate five-lobed silhouette, rather than an elongated serrated leaf.
        outline=[(0,0),(-.30,.20),(-.85,.25),(-.65,.42),(-1,.58),(-.40,.56),(-.48,.87),(-.20,.78),(0,1.08),(.20,.78),(.48,.87),(.40,.56),(1,.58),(.65,.42),(.85,.25),(.30,.20)]
        points=[tuple(p0+d*t+perp*x*width) for x,t in outline]
    draw.polygon(points,fill=color);height.polygon(points,fill=115)
    mid=tuple(p0+d*.93);draw.line([tuple(p0),mid],fill=tuple(min(255,int(c*1.35)) for c in color[:3])+(255,),width=3)
    height.line([tuple(p0),mid],fill=200,width=5)
    for t in np.linspace(.15,.83,9):
        c=p0+d*t
        for side in [-1,1]:
            edge=p0+d*min(.99,t+.10)+perp*side*width*.80*math.sin(math.pi*t)**.85
            height.line([tuple(c),tuple(edge)],fill=145,width=2)

def leaf_spray(kind):
    im=Image.new('RGBA',(N,N),(42,64,23,0));dr=ImageDraw.Draw(im)
    h=Image.new('L',(N,N),0);hd=ImageDraw.Draw(h)
    dr.line([(505,955),(497,430),(520,90)],fill=(90,91,40,255),width=10);hd.line([(505,955),(520,90)],fill=100,width=8)
    palettes={'willow':(87,116,45,255),'magnolia':(40,78,36,255),'magnolia_back':(116,84,38,255),'myrtle':(65,106,41,255),'maple':(89,121,41,255),'kudzu':(58,110,42,255),'cane':(86,128,45,255),'twig':(54,93,33,255)}
    count=4 if kind in ('willow','cane','myrtle','twig') else 3
    for i in range(count):
        y=820-i*(610/max(1,count-1))
        for side in [-1,1]:
            base=(505,y);tip=(505+side*(R.uniform(260,365)),y-R.uniform(50,135))
            width={'willow':38,'magnolia':94,'magnolia_back':94,'myrtle':67,'maple':106,'kudzu':120,'cane':29,'twig':55}[kind]
            c=tuple(max(0,min(255,int(v*R.uniform(.90,1.12)))) for v in palettes[kind][:3])+(255,)
            make_leaf(dr,hd,base,tip,width,c,kind)
    make_leaf(dr,hd,(510,220),(525,45),48,palettes[kind],kind)
    return im,h

def willow_cluster():
    im=Image.new('RGBA',(N,N),(65,99,34,0));dr=ImageDraw.Draw(im);h=Image.new('L',(N,N),0);hd=ImageDraw.Draw(h)
    dr.line([(512,970),(500,70)],fill=(102,100,49,255),width=7)
    for j in range(8):
        side=-1 if j%2 else 1;base=np.array([510,880-j*90],float);end=base+np.array([side*330,-140],float)
        dr.line([tuple(base),tuple(end)],fill=(94,100,44,255),width=4)
        d=end-base;perp=np.array([-d[1],d[0]]);perp/=np.linalg.norm(perp)
        for k in range(5):
            root=base+d*(.12+k*.17)
            for sign in [-1,1]:
                tip=root+d*.18+perp*sign*R.uniform(80,125)
                make_leaf(dr,hd,root,tip,16,(76+R.randrange(25),104+R.randrange(25),35+R.randrange(14),255))
    return im,h

def pine():
    im=Image.new('RGBA',(N,N),(65,94,31,0));dr=ImageDraw.Draw(im);h=Image.new('L',(N,N),0);hd=ImageDraw.Draw(h)
    dr.line([(505,950),(515,120)],fill=(93,70,35,255),width=12)
    for y in range(180,900,24):
        for j in range(22):
            side=R.choice([-1,1]);tip=(510+side*R.uniform(70,360),y-R.uniform(50,240));base=(510,y)
            c=(R.randint(44,86),R.randint(74,126),R.randint(26,54),255)
            dr.line([base,tip],fill=c,width=R.choice([3,4,5]));hd.line([base,tip],fill=140,width=4)
    return im,h

def blossom():
    im,h=leaf_spray('myrtle');dr=ImageDraw.Draw(im);hd=ImageDraw.Draw(h)
    for j in range(100):
        a=R.random()*math.tau;r=math.sqrt(R.random())*300;cx=512+math.cos(a)*r;cy=410+math.sin(a)*r
        for k in range(5):
            x=cx+math.cos(k*math.tau/5)*16;y=cy+math.sin(k*math.tau/5)*16
            dr.ellipse((x-15,y-17,x+15,y+17),fill=(R.randint(180,236),R.randint(45,120),R.randint(116,184),255));hd.ellipse((x-15,y-17,x+15,y+17),fill=160)
        dr.ellipse((cx-4,cy-4,cx+4,cy+4),fill=(226,188,116,255))
    return im,h

def grass():
    im=Image.new('RGBA',(N,N),(62,91,29,0));dr=ImageDraw.Draw(im);h=Image.new('L',(N,N),0);hd=ImageDraw.Draw(h)
    for j in range(44):
        x=R.uniform(160,860);tx=x+R.uniform(-150,150);ty=R.uniform(50,650);w=R.uniform(6,16)
        poly=[(x-w,985),(x+w,985),(tx+10,ty+60),(tx,ty)]
        dr.polygon(poly,fill=(R.randint(60,122),R.randint(95,145),R.randint(27,58),255));hd.polygon(poly,fill=R.randint(90,180))
    return im,h

def fern():
    im=Image.new('RGBA',(N,N),(38,83,29,0));dr=ImageDraw.Draw(im);h=Image.new('L',(N,N),0);hd=ImageDraw.Draw(h)
    dr.line([(510,960),(512,60)],fill=(81,116,38,255),width=8)
    for i in range(17):
        y=880-i*47;length=300*math.sin((i+2)/20*math.pi)**.7
        for side in [-1,1]:
            make_leaf(dr,hd,(512,y),(512+side*length,y-70),13,(60+R.randrange(25),108+R.randrange(25),40,255))
    return im,h

def flower(kind):
    im=Image.new('RGBA',(N,N),(61,90,31,0));dr=ImageDraw.Draw(im);h=Image.new('L',(N,N),0);hd=ImageDraw.Draw(h)
    dr.line([(520,980),(505,330)],fill=(74,110,35,255),width=12)
    for side in [-1,1]:make_leaf(dr,hd,(516,780),(516+side*200,625),46,(74,119,34,255))
    cx=505;cy=315
    for k in range(14):
        a=k*math.tau/14;start=(cx+math.cos(a)*67,cy+math.sin(a)*67);tip=(cx+math.cos(a)*265,cy+math.sin(a)*230)
        color=(231,174+R.randrange(30),28,255) if kind=='susan' else (194+R.randrange(25),91+R.randrange(35),145+R.randrange(20),255)
        make_leaf(dr,hd,start,tip,36,color)
    dr.ellipse((cx-87,cy-82,cx+87,cy+82),fill=(60,39,18,255) if kind=='susan' else (139,75,30,255));hd.ellipse((cx-87,cy-82,cx+87,cy+82),fill=220)
    for j in range(180):
        a=R.random()*math.tau;r=math.sqrt(R.random())*78;x=cx+math.cos(a)*r;y=cy+math.sin(a)*r
        dr.ellipse((x-2,y-2,x+2,y+2),fill=(111,75,29,255))
    return im,h

albedo=Image.new('RGBA',(SIZE,SIZE),(45,75,28,0));normal=Image.new('RGB',(SIZE,SIZE),(128,128,255));orm=Image.new('RGB',(SIZE,SIZE),(255,170,0))
start=time.perf_counter()
for kind,(cx,cy) in CELLS.items():
    if kind=='bark':
        root=ROOT/'assets-src/textures/cc0/bark_willow_02'
        a=Image.open(root/'bark_willow_02_diff_2k.png').convert('RGBA').resize((N,N),Image.Resampling.LANCZOS)
        n=Image.open(root/'bark_willow_02_nor_gl_2k.png').convert('RGB').resize((N,N),Image.Resampling.LANCZOS)
        o=Image.open(root/'bark_willow_02_arm_2k.png').convert('RGB').resize((N,N),Image.Resampling.LANCZOS)
    elif kind=='smooth_bark':
        yy,xx=np.mgrid[0:N,0:N];v=(np.sin(xx*.021+np.sin(yy*.012)*2)+np.sin(xx*.045+yy*.004))
        a=np.empty((N,N,4),np.uint8)
        for i,c in enumerate([152,134,104]):a[:,:,i]=np.clip(c+v*13,0,255)
        a[:,:,3]=255;a=Image.fromarray(a);n=Image.new('RGB',(N,N),(128,128,255));o=Image.new('RGB',(N,N),(245,165,0))
    else:
        if kind=='willow':a,height=willow_cluster()
        elif kind=='pine':a,height=pine()
        elif kind=='blossom':a,height=blossom()
        elif kind=='grass':a,height=grass()
        elif kind=='fern':a,height=fern()
        elif kind in ('susan','coneflower'):a,height=flower(kind)
        else:a,height=leaf_spray(kind)
        # Fine surface variation and raised veins, not lighting painted into albedo.
        arr=np.asarray(a).copy();rng=np.random.default_rng(900+cy*4+cx)
        noise=rng.normal(0,2,(N,N))
        low=Image.fromarray(rng.integers(0,255,(32,32),dtype=np.uint8)).resize((N,N),Image.Resampling.BICUBIC)
        variation=(np.asarray(low,dtype=float)/255-.5)*.30
        for ch in range(3):arr[:,:,ch]=np.clip(arr[:,:,ch].astype(float)*(1+variation)+noise,0,255).astype(np.uint8)
        a=Image.fromarray(arr)
        h=np.asarray(height.filter(ImageFilter.GaussianBlur(1.3)),dtype=float)/255
        dy,dx=np.gradient(h);vec=np.stack((-dx*3,dy*3,np.ones_like(h)),axis=-1);vec/=np.linalg.norm(vec,axis=2)[:,:,None]
        n=Image.fromarray(np.clip((vec*.5+.5)*255,0,255).astype(np.uint8))
        o=Image.new('RGB',(N,N),(250,110 if kind=='magnolia' else 175,0))
    # Six-pixel padded gutter prevents neighboring cells bleeding into card UVs.
    for target,tile in [(albedo,a),(normal,n),(orm,o)]:target.paste(tile.resize((N-16,N-16),Image.Resampling.LANCZOS),(cx*N+8,cy*N+8))
for suffix,image in [('albedo',albedo),('normal',normal),('orm',orm)]:image.save(DEST/f'foliage_atlas_{suffix}.png')
(DEST/'layout.json').write_text(json.dumps({'size':SIZE,'cell_size':N,'cells_top_left':CELLS,'uv_inset_px':10,'original_art':'Procedural card silhouettes/veins by Codex; CC0 bark per textures/cc0/bark_willow_02/SOURCE.json'},indent=2)+'\n')
print('ATLAS_SOURCE_SECONDS',round(time.perf_counter()-start,3))
