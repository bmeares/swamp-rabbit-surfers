"""Original seamless star/Milky Way panorama and authored lunar disk maps."""
from pathlib import Path
import math,json,hashlib
import numpy as np
from PIL import Image,ImageFilter
ROOT=Path(__file__).resolve().parents[1];OUT=ROOT/'game/assets/v2/sky';OUT.mkdir(parents=True,exist_ok=True);R=np.random.default_rng(244197)
W,H=4096,2048
def noise(w,h,scales):
 a=np.zeros((h,w),np.float32)
 for size,weight in scales:
  small=R.random((max(2,int(size*h/w)),size),dtype=np.float32);im=Image.fromarray(small,'F').resize((w,h),Image.Resampling.BICUBIC);a+=np.asarray(im)*weight
 return a/sum(x[1] for x in scales)
y,x=np.mgrid[0:H,0:W].astype(np.float32);lon=(x/W-.5)*2*np.pi;lat=(.5-y/H)*np.pi;dx=np.sin(lon)*np.cos(lat);dy=np.sin(lat);dz=-np.cos(lon)*np.cos(lat)
normal=np.array([.45,.45,.77]);normal/=np.linalg.norm(normal);u=np.cross(normal,[0,1,0]);u/=np.linalg.norm(u);v=np.cross(normal,u);belt=dx*normal[0]+dy*normal[1]+dz*normal[2];gal_lon=np.arctan2(dx*v[0]+dy*v[1]+dz*v[2],dx*u[0]+dy*u[1]+dz*u[2]);cloud=noise(W,H,[(24,4),(70,3),(200,2),(700,1)])
# Match longitude boundaries; blended noise still carries fine cloud structure.
fade=np.clip(np.minimum(x,W-1-x)/100,0,1);edge=(cloud[:,0]+cloud[:,-1])[:,None]/2;cloud=cloud*fade+edge*(1-fade)
broad=np.exp(-(belt/.14)**2);core=np.exp(-(gal_lon/.60)**2);filaments=np.clip((cloud-.28)*2.1,0,1);dust=np.exp(-((belt+.023*np.sin(gal_lon*7)+.10*(cloud-.5))/.025)**2)*(.55+.4*cloud)
lum=(broad*(7+25*filaments)*(1+.8*core))*(1-.62*dust*(.25+.85*np.clip((cloud-.38)*4,0,1)));rgb=np.stack([lum*.91,lum*.96,lum*1.12],axis=-1)+np.array([.4,.55,.85]);rgb=rgb.astype(np.float32)
# Uniform solid-angle points, plus denser faint galactic-plane stars.
for i in range(10500):
 longitude=R.uniform(-math.pi,math.pi);latitude=math.asin(R.uniform(-1,1));xx=(longitude/(2*math.pi)+.5)*W;yy=(.5-latitude/math.pi)*H
 brightness=R.choice([22,34,53,85,135,220,255],p=[.28,.25,.22,.15,.065,.025,.01]);color=np.array(R.choice([[1,.91,.77],[.87,.93,1],[1,1,1],[1,.76,.56]],p=[.20,.30,.46,.04]));sigma=.35 if brightness<100 else .6 if brightness<200 else .85
 rx=max(2,int(3*sigma/max(.12,math.cos(latitude))));ry=max(2,int(3*sigma))
 for oy in range(-ry,ry+1):
  py=int(yy)+oy
  if not 0<=py<H:continue
  for ox in range(-rx,rx+1):
   px=(int(xx)+ox)%W;r2=((px-xx+W/2)%W-W/2)**2*max(.12,math.cos(latitude))**2+(py-yy)**2;rgb[py,px]+=color*brightness*math.exp(-r2/(2*sigma*sigma))
# An exact seam and constant pole row prevent panorama sampling seams.
rgb[:,-1]=rgb[:,0];rgb[0]=rgb[0].mean(axis=0);rgb[-1]=rgb[-1].mean(axis=0)
Image.fromarray(np.clip(rgb,0,255).astype(np.uint8)).save(OUT/'stars.png')
N=2048;yy,xx=np.mgrid[0:N,0:N].astype(np.float32);sx=(xx/(N-1)-.5)*2;sy=(.5-yy/(N-1))*2;r2=sx*sx+sy*sy;mask=r2<=1;sz=np.sqrt(np.maximum(0,1-r2));terrain=noise(N,N,[(18,3),(70,2),(220,1),(900,.5)]);albedo=176+(terrain-.5)*52;maria=np.zeros((N,N),np.float32);height=np.zeros((N,N),np.float32)
for cx,cy,rx,ry,strength in [(-.34,.32,.31,.35,74),(-.02,.43,.28,.20,65),(.31,.35,.33,.22,70),(.42,.0,.25,.34,65),(.05,.01,.22,.18,59),(-.45,-.02,.21,.24,55),(.65,.49,.12,.16,72),(-.20,.66,.25,.14,44)]:
 shape=((sx-cx)/rx)**2+((sy-cy)/ry)**2;edge=np.clip((1.17-shape+(.5-terrain)*.45)*4,0,1);maria=np.maximum(maria,edge*strength);height-=edge*.0002
albedo-=maria
for i in range(2100):
 cx,cy=R.uniform(-1,1,2)
 if cx*cx+cy*cy>.98:continue
 radius=R.uniform(.0015,.010) if i>90 else R.uniform(.010,.036);ix=int((cx*.5+.5)*(N-1));iy=int((.5-cy*.5)*(N-1));rad=int(radius*N*.7)+3;x0=max(0,ix-rad);x1=min(N,ix+rad+1);y0=max(0,iy-rad);y1=min(N,iy+rad+1);qx=sx[y0:y1,x0:x1]-cx;qy=sy[y0:y1,x0:x1]-cy;az=math.atan2(cy,cx);radial=(qx*math.cos(az)+qy*math.sin(az))/max(.18,math.sqrt(max(.01,1-cx*cx-cy*cy)));tangent=-qx*math.sin(az)+qy*math.cos(az);rr=np.sqrt(radial*radial+tangent*tangent)/radius;rim=np.exp(-((rr-1)/.13)**2);bowl=np.maximum(0,1-rr*rr);height[y0:y1,x0:x1]+=(rim*.08-bowl*.12)*radius;albedo[y0:y1,x0:x1]+=rim*R.uniform(1,8)-bowl*R.uniform(0,4)
# Subtle bright ray fan, authored placement, no borrowed lunar photograph.
cx,cy=-.17,-.55;angle=np.arctan2(sy-cy,sx-cx);dist=np.sqrt((sx-cx)**2+(sy-cy)**2);rays=np.maximum(0,np.cos(angle*17+np.sin(angle*5)))**45*np.exp(-dist/ .5)*np.minimum(1,dist/.07);albedo+=rays*9*(.4+terrain)
rgba=np.empty((N,N,4),np.uint8)
for c,f in enumerate([1.0,.98,.94]):rgba[:,:,c]=np.clip(albedo*f,0,255)
rgba[:,:,3]=mask.astype(np.uint8)*255;rgba[~mask,:3]=0;Image.fromarray(rgba).save(OUT/'moon_albedo.png')
gy,gx=np.gradient(height,2/(N-1));norm=np.stack([sx-gx*.4,sy+gy*.4,sz],axis=-1);norm/=np.maximum(np.linalg.norm(norm,axis=-1)[:,:,None],1e-6);nm=np.clip((norm*.5+.5)*255,0,255).astype(np.uint8);nm[~mask]=[128,128,255];Image.fromarray(nm).save(OUT/'moon_normal.png');Image.new('RGB',(N,N),(255,240,0)).save(OUT/'moon_orm.png')
meta={'stars':{'size_px':[W,H],'projection':'equirectangular RGB sRGB','direction_formula':'lon=2*pi*(u-.5), lat=pi*(.5-v); Godot direction=(sin(lon)*cos(lat),sin(lat),-cos(lon)*cos(lat))','orientation':'Image top=zenith/+Y; bottom=-Y. Centre u=.5,v=.5 looks north/-Z; u=.75 looks east/+X. No horizon, sun, moon or foreground baked. Rotate azimuth in engine as desired.','brightness':'8-bit artistic night map; decode sRGB, use as emission. Start exposure multiplier 1, blend only at night; brighter stars clip at1. Not an HDR radiance calibration.','content':'Original seeded stars and continuous inclined Milky Way with broad dust lane; plausible artistic sky, not an astronomical catalog.'},'moon':{'size_px':[N,N],'content':'Original grayscale maria/crater interpretation; not a scientific lunar map or photo.','albedo':'sRGB RGBA, unlit/no baked terminator; alpha masks disk.','normal':'linear RGB tangent-space hemisphere plus crater relief. Decode normalize(rgb*2-1). +X right,+Y up,+Z toward viewer.','phase':'Multiply albedo by max(dot(decoded_normal, sun_direction_in_disk_tangent_space),0). Sun=(0,0,1) full; (1,0,0) half; (0,0,-1) new. Optional faint earthshine belongs to engine.','mesh':'Unit-radius disk centred at origin, front Godot -Z, vertical +Y. Diameter2m; billboard/scale at celestial distance. 128 triangles, no collision. Approximate angular diameter .5 degrees: radius=distance*tan(.25deg).'}}
meta['hashes']={p.name:hashlib.sha256(p.read_bytes()).hexdigest() for p in OUT.glob('*.png')};(OUT/'sky_catalog.json').write_text(json.dumps(meta,indent=2)+'\n');print('SKY_TEXTURES_PASS')
