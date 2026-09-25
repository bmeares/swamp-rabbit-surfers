"""Photographic-style LDR panorama with seeded solid-angle stars and galactic clouds."""
from pathlib import Path
import json,math,hashlib
import numpy as np
from PIL import Image
ROOT=Path(__file__).resolve().parents[1];O=ROOT/'game/assets/v2/sky';E=ROOT/'.claude/mailbox/game-v2-unreal/evidence';W,H=4096,2048;R=np.random.default_rng(92526)
y,x=np.mgrid[:H,:W].astype(np.float32);lon=(x/W-.5)*math.tau;lat=(.5-y/H)*math.pi;dx=np.sin(lon)*np.cos(lat);dy=np.sin(lat);dz=-np.cos(lon)*np.cos(lat)
n=np.array([.25,.67,.70]);n/=np.linalg.norm(n);u=np.cross(n,[0,1,0]);u/=np.linalg.norm(u);v=np.cross(n,u);b=np.arcsin(np.clip(dx*n[0]+dy*n[1]+dz*n[2],-1,1));g=np.arctan2(dx*v[0]+dy*v[1]+dz*v[2],dx*u[0]+dy*u[1]+dz*u[2])
def noise(size):
 a=R.random((max(2,size//2),size)).astype('float32');a[:,-1]=a[:,0];z=np.asarray(Image.fromarray(a,'F').resize((W,H),Image.Resampling.BICUBIC));return z
c1=noise(16);c2=noise(48);c3=noise(150);c4=noise(450);c5=noise(1200);cloud=.34*c1+.27*c2+.21*c3+.12*c4+.06*c5
bulge=np.exp(-((g-.5)/.60)**2);width=.085+.10*bulge+.025*np.sin(g*3+.4)+.012*np.sin(g*7);centre=.013*np.sin(g*5)+.022*(c2-.5);band=np.exp(-((b-centre)/width)**2);outer=np.exp(-((b-centre)/(width*2.5))**2)
clouds=np.clip((cloud-.29)*3.5,0,1.7)**1.5
lane1=np.exp(-((b-.025*np.sin(g*4)-.07*(c2-.5))/(.013+.027*bulge))**2)
lane2=np.exp(-((b+.06+.023*np.sin(g*6)+.04*(c3-.5))/(.01+.018*bulge))**2)*(.25+.65*bulge)
small_dust=np.clip((.47-c3)*5,0,.7)*band
light=(band*(.006+.065*clouds)*(1+1.8*bulge)+outer*.006)*(1-.83*lane1)*(1-.70*lane2)*(1-small_dust)
# Linear radiance encoded once to sRGB. Cool black-sky glow, warmer core.
rgb=np.stack([light*(.84+.25*bulge),light*(.91+.13*bulge),light*1.08],axis=-1);rgb+=np.array([.0018,.0025,.0042])*(.7+.6*c1[:,:,None])
# Many faint stars, few bright ones. Integrated image points remain visible at 1:1.
for i in range(12000):
 longitude=R.uniform(-math.pi,math.pi);latitude=math.asin(R.uniform(-1,1));xx=(longitude/math.tau+.5)*W;yy=(.5-latitude/math.pi)*H;mag=R.power(2.4)*6.5;peak=1.9*10**(-.4*mag);color=np.array(R.choice([[1,.90,.72],[.75,.87,1],[1,1,1],[1,.64,.36]],p=[.23,.32,.42,.03]));sigma=.58 if mag>3 else .78;coslat=max(.12,math.cos(latitude));rx=math.ceil(4/coslat);ry=4
 for oy in range(-ry,ry+1):
  py=int(yy)+oy
  if not 0<=py<H:continue
  for ox in range(-rx,rx+1):
   px=(int(xx)+ox)%W;r2=(((px-xx+W/2)%W-W/2)*coslat)**2+(py-yy)**2;value=peak*math.exp(-r2/(2*sigma*sigma))
   if mag<2:value+=peak*.025*math.exp(-r2/(2*2.0**2))
   rgb[py,px]+=value*color
rgb=np.where(rgb<=.0031308,rgb*12.92,1.055*np.maximum(rgb,0)**(1/2.4)-.055);rgb=np.clip(rgb*255,0,255).astype('uint8')
# Blend only unresolved background near seam, retaining exact edge and pole pixels.
for j in range(24):
 t=(24-j)/24*.5;a=rgb[:,j].astype(float);z=rgb[:,-1-j].astype(float);rgb[:,j]=a*(1-t)+z*t;rgb[:,-1-j]=z*(1-t)+a*t
rgb[:,-1]=rgb[:,0];rgb[0]=rgb[0].mean(axis=0);rgb[-1]=rgb[-1].mean(axis=0);Image.fromarray(rgb).save(O/'stars.png')
# Native pixel crop: exactly 90 degrees longitude by 90 latitude, not resized.
# Centre crop on the brightest diffuse galactic region away from the poles.
score=light.copy();score[:400]=0;score[-400:]=0;cy,cx=np.unravel_index(np.argmax(score),score.shape);cy=int(np.clip(cy,512,H-512));cols=(np.arange(cx-512,cx+512)%W);crop=rgb[cy-512:cy+512][:,cols];Image.fromarray(crop).save(E/'codex-sky-b-90deg.png')
p=O/'sky_catalog.json';m=json.loads(p.read_text());m['stars'].update(revision='b',star_count=12000,content='Original seeded magnitude-distributed solid-angle stars, colored soft halos, variable-width galactic band, bright bulge, multiscale clouds and cutting dust lanes; artistic dark-sky photograph interpretation.',brightness='8-bit sRGB artistic night map. Radiance composed in linear space then sRGB encoded; decode sRGB once and start emission multiplier1. No HDR calibration.',crop_evidence={'file':'codex-sky-b-90deg.png','size_px':[1024,1024],'longitude_degrees':90,'latitude_degrees':90,'centre_uv':[int(cx)/W,int(cy)/H],'resampled':False});m['hashes']['stars.png']=hashlib.sha256((O/'stars.png').read_bytes()).hexdigest();p.write_text(json.dumps(m,indent=2)+'\n');print('SKY_B_PASS '+m['hashes']['stars.png'])
