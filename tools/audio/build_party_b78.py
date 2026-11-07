#!/usr/bin/env python3
"""Compose four original smooth Party loops; no borrowed songs, recordings or samples.
Run: uv run --with numpy --with scipy python tools/audio/build_party_b78.py --write
48 kHz stereo Vorbis at nominal 128 kbps. Fixed seeds, rounded additive/FM tones,
soft woodblock/cajon drums, restrained cymbal energy and a 5 kHz top rolloff.
"""
from pathlib import Path
import hashlib,json,subprocess,sys,os
import numpy as np
from scipy import signal
sys.path.insert(0,str(Path(__file__).resolve().parents[1]))
import srs_write_gate
import sampler as S
ROOT=Path(__file__).resolve().parents[2]
OUT=ROOT/'game/assets/v2/audio/party'
SR=48000
TRACKS={
 'boardwalk_bounce':dict(title='Boardwalk Bounce',bpm=112,root=62,mode=[0,2,4,5,7,9,11],seed=7801,
  progression=[0,5,3,4,0,5,1,4],
  phrases=[[2,.5,4,.5,5,1,4,.5,1,.5,0,1],[0,.75,2,.25,4,1,2,.5,1,.5,-1,1],[3,.5,5,.5,7,.75,5,.25,4,1,2,1],[1,.5,4,.5,3,1,1,.5,-1,.5,0,1]]),
 'alleycat_shuffle':dict(title='Alleycat Shuffle',bpm=106,root=57,mode=[0,2,3,5,7,8,10],seed=7802,
  progression=[0,3,5,4,0,6,3,4],
  phrases=[[0,.75,2,.25,4,.5,3,.5,2,1,0,1],[3,.5,5,.5,4,.75,2,.25,1,.5,0,.5,-1,1],[5,.75,4,.25,2,1,3,.5,2,.5,0,1],[4,.5,1,.5,-1,1,1,.5,2,.5,0,1]]),
 'cloud_candy':dict(title='Cloud Candy',bpm=104,root=64,mode=[0,2,4,6,7,9,11],seed=7803,
  progression=[0,3,1,4,0,5,3,4],
  phrases=[[4,1,2,.5,1,.5,0,1,2,1],[3,.75,5,.25,4,1,2,1,1,1],[1,.5,2,.5,4,1,5,.5,4,.5,2,1],[4,.75,2,.25,1,.5,-1,.5,0,2]]),
 'ballpark_soda':dict(title='Ballpark Soda',bpm=116,root=55,mode=[0,2,4,5,7,9,10],seed=7804,
  progression=[0,0,3,4,0,5,3,4],
  phrases=[[0,.5,2,.5,4,.75,5,.25,4,.5,2,.5,1,1],[2,.5,4,.5,6,.5,5,.5,4,1,2,1],[3,.75,5,.25,4,.5,3,.5,1,1,0,1],[4,.5,2,.5,1,.75,-1,.25,0,2]])
}

def midi(spec,degree,octave=0):
 return spec['root']+spec['mode'][degree%7]+12*(degree//7+octave)
def voice(note,duration,kind='lead'):
 n=round((duration+.26)*SR);t=np.arange(n)/SR; f=440*2**((note-69)/12)
 if kind=='bass':
  y=np.sin(2*np.pi*f*t)+.20*np.sin(2*np.pi*f*2*t)+.045*np.sin(2*np.pi*f*3*t)
  env=np.minimum(1,t/.013)*np.exp(-t*2.0)*np.minimum(1,np.maximum(0,duration+.08-t)/.08)
 elif kind=='chord':
  y=np.sin(2*np.pi*f*t+.55*np.sin(2*np.pi*f*2*t)*np.exp(-t*5))+.16*np.sin(2*np.pi*f*2*t)
  env=np.minimum(1,t/.015)*np.exp(-t*3.5)*np.minimum(1,np.maximum(0,duration+.2-t)/.2)
 elif kind=='bell':
  y=np.sin(2*np.pi*f*t)+.12*np.sin(2*np.pi*f*2*t)+.04*np.sin(2*np.pi*f*3*t)
  env=np.minimum(1,t/.009)*np.exp(-t*7.0)*np.minimum(1,np.maximum(0,duration+.2-t)/.2)
 else:
  # Smooth, pipe-like FM lead: no pulse, clipping, bit reduction or harsh high harmonics.
  y=np.sin(2*np.pi*f*t+.29*np.sin(2*np.pi*f*t)*np.exp(-t*3))+.12*np.sin(2*np.pi*f*2*t)+.025*np.sin(2*np.pi*f*3*t)
  env=np.minimum(1,t/.018)*np.exp(-t*.8)*np.minimum(1,np.maximum(0,duration+.12-t)/.12)
 return y*env*.28

def drum(kind,rng):
 duration={'kick':.28,'rim':.12,'brush':.13,'shaker':.07}[kind]
 t=np.arange(round(duration*SR))/SR
 noise=rng.normal(0,1,len(t))
 if kind=='kick':
  y=np.sin(2*np.pi*(47*t+2.2*(1-np.exp(-t/.027))))*np.exp(-t/.075)
 elif kind=='rim':
  y=(np.sin(2*np.pi*410*t)+.34*np.sin(2*np.pi*675*t))*np.exp(-t/.018)
 elif kind=='brush':
  y=signal.sosfilt(signal.butter(2,[450,2400],fs=SR,btype='bandpass',output='sos'),noise)*np.exp(-t/.028)
 else:
  y=signal.sosfilt(signal.butter(2,[1000,3600],fs=SR,btype='bandpass',output='sos'),noise)*np.exp(-t/.014)
 return y*np.minimum(1,t/.003)*.22

def compose(name,spec):
 beat=60/spec['bpm']; secs=32*4*beat; n=round(secs*SR)
 buf=np.zeros((n,2),dtype=np.float64);rng=np.random.default_rng(spec['seed'])
 def put(y,at,amp=1,pan=0):
  indices=(round(at*SR)+np.arange(len(y)))%n
  buf[indices]+=y[:,None]*amp*np.sqrt([(1-pan)/2,(1+pan)/2])
 drums={k:drum(k,rng) for k in ['kick','rim','brush','shaker']}
 for bar in range(32):
  time=bar*4*beat;section=bar//8;degree=spec['progression'][bar%8]
  for off,offset,length in [(0,0,.85),(1.5,0,.4),(2,4,.75),(3.25,0,.5)]:
   put(voice(midi(spec,degree+offset,-2),beat*length,'bass'),time+off*beat,.75)
  # Light electric piano stabs leave room around the lead melody.
  for off in [.5,2.5]:
   for k,chord_degree in enumerate([degree,degree+2,degree+4,degree+6]):
    put(voice(midi(spec,chord_degree,-1),beat*.85,'chord'),time+off*beat,.23,(-.32 if k%2 else .30))
  cursor=0.0;phrase=spec['phrases'][bar%4]
  assert abs(sum(phrase[1::2])-4)<1e-9,(name,bar)
  for index in range(0,len(phrase),2):
   note,length=phrase[index:index+2]
   # Answer phrases stay lower and quieter, then reprise in the final section.
   lead_note=midi(spec,int(note),0 if section!=2 else -1)
   if not (section==1 and bar%4==3 and cursor>2):
    put(voice(lead_note,beat*length*.83,'lead' if name!='ballpark_soda' else 'chord'),time+cursor*beat,.80 if section!=2 else .65,.06)
   if section==3 and index%4==0:
    put(voice(lead_note+12,beat*.25,'bell'),time+(cursor+.5)*beat,.12,-.25)
   cursor+=length
  for off in [0,2,2.75] if bar%2==0 else [0,1.5,2]: put(drums['kick'],time+off*beat,.52)
  for off in [1,3]:
   put(drums['rim'],time+off*beat,.32,-.08)
   put(drums['brush'],time+off*beat,.26,.12)
  for eighth in range(8): put(drums['shaker'],time+eighth*.5*beat,.11 if eighth%2 else .16,.35)
  if bar%8==7:
   for off in [3.25,3.5,3.75]: put(drums['rim'],time+off*beat,.18)
 # Circular, short stereo room; every delayed tail wraps musically at the loop boundary.
 dry=buf.copy()
 for delay,gain in [(.071,.065),(.127,.05),(.213,.035)]: buf+=np.roll(dry,round(delay*SR),axis=0)[:,::-1]*gain
 buf=signal.sosfilt(signal.butter(2,5000,fs=SR,output='sos'),np.concatenate([buf[-SR:],buf]))[SR:]
 buf=signal.sosfilt(signal.butter(2,35,fs=SR,btype='highpass',output='sos'),np.concatenate([buf[-SR:],buf]))[SR:]
 buf-=buf.mean(0)
 buf*=10**((-18-S.lufs(buf))/20)
 tp=S.true_peak_db(buf)
 if tp>-3.5: buf*=10**((-3.5-tp)/20)
 # Endpoint smoothing over 4 ms removes the codec boundary's only possible step.
 end=(buf[0]+buf[-1])*.5;m=round(.004*SR)
 buf[:m]=end+(buf[:m]-end)*np.linspace(0,1,m)[:,None]
 buf[-m:]=end+(buf[-m:]-end)*np.linspace(1,0,m)[:,None]
 path=OUT/f'{name}.ogg'
 subprocess.run(['ffmpeg','-v','error','-y','-f','f32le','-ar',str(SR),'-ac','2','-i','-', '-c:a','libvorbis','-b:a','128k','-metadata','title='+spec['title'],'-metadata','artist=Swamp Rabbit Surfers','-metadata','SRS_AUDIO_PROFILE=b78',str(path)],input=buf.astype('<f4').tobytes(),check=True)
 data=S.decode(str(path)).astype(float)
 seam=float(np.max(abs(data[0]-data[-1])))
 info=dict(title=spec['title'],bpm=spec['bpm'],bars=32,key_root_midi=spec['root'],ch=2,secs=len(data)/SR,lufs=round(S.lufs(data),2),tp=round(S.true_peak_db(data),2),loop=True,gain_db=0.0,source='Original b78 composition and deterministic additive/FM synthesis; no external songs, recordings or samples',composition_license='Original project composition; no third-party music or sample license',sample_rate=SR,codec='Vorbis',nominal_bitrate=128000,sha256=hashlib.sha256(path.read_bytes()).hexdigest(),loop_seam_dbfs=round(20*np.log10(max(seam,1e-12)),2))
 print(name,json.dumps(info),flush=True)
 assert -18.7<info['lufs']<-17.4 and info['tp']<-3.0,info
 assert seam<.01,(name,seam)
 return info

def main():
 srs_write_gate.require('four original smooth Party music tracks and manifest')
 OUT.mkdir(parents=True,exist_ok=True)
 manifest=json.loads((OUT/'manifest.json').read_text())
 for name,spec in TRACKS.items():manifest[name]=compose(name,spec)
 (OUT/'manifest.json').write_text(json.dumps(manifest,indent=1)+'\n')
if __name__=='__main__':main()
