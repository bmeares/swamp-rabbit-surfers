#!/usr/bin/env python3
"""Original, restrained sports cues. Regenerates only b81 assets; preserves supplied music."""
import hashlib,json,subprocess,sys,tempfile
from pathlib import Path
import numpy as np
sys.path.insert(0,str(Path(__file__).resolve().parent))
from standardize_b78 import measure,probe
ROOT=Path(__file__).resolve().parents[2];OUT=ROOT/'game/assets/v2/audio';SR=48000
rng=np.random.default_rng(8103)
def noise(t,cut=2400):
 raw=rng.normal(0,1,len(t));freq=np.fft.rfftfreq(len(t),1/SR)
 return np.fft.irfft(np.fft.rfft(raw)*np.exp(-(freq/cut)**4),n=len(t))
def thump(f,secs=.65,decay=.045,wood=False):
 t=np.arange(round(secs*SR))/SR
 phase=2*np.pi*(f*t+f*.7*.025*(1-np.exp(-t/.025)))
 y=np.sin(phase)*np.exp(-t/decay)+noise(t,3600 if wood else 1700)*np.exp(-t/.013)*(.55 if wood else .18)
 if wood:y+=.28*np.sin(2*np.pi*930*t)*np.exp(-t/.025)
 return y
sounds={
 'party_soccer_kick':(thump(115,decay=.05),-22),
 'party_soccer_bounce_soft':(thump(155,decay=.033),-25),
 'party_soccer_bounce_hard':(thump(185,decay=.055),-23),
 'party_bat_hit':(thump(270,decay=.035,wood=True),-23),
 'party_bag_land':(thump(80,secs=.8,decay=.085),-23),
}
t=np.arange(round(.6*SR))/SR
sounds['party_swing']=(noise(t,2300)*np.sin(np.pi*np.clip(t/.22,0,1))**2*np.exp(-t/.15),-27)
t=np.arange(round(.85*SR))/SR
sounds['party_bag_launch']=(.45*np.sin(2*np.pi*(160*t+370*t*t))*np.exp(-t/.12)+noise(t,2300)*np.exp(-t/.09)*.16,-22)
def chirp(freqs,step,secs):
 t=np.arange(round(secs*SR))/SR;y=np.zeros_like(t)
 for i,f in enumerate(freqs):
  u=t-i*step;env=np.where(u>=0,np.minimum(np.maximum(u,0)/.012,1)*np.exp(-np.maximum(u,0)/.09),0)
  y+=(np.sin(2*np.pi*f*u)+.18*np.sin(2*np.pi*2*f*u))*env*.35
 return y
sounds['party_soccer_goal']=(chirp([523.25,659.25,783.99],.115,1.25),-20)
sounds['party_trail_warning']=(chirp([440,440],.13,.7),-28)
sounds['party_trail_penalty']=(chirp([392,293.66],.15,.75),-25)
manifest_path=OUT/'manifest.json';manifest=json.loads(manifest_path.read_text())
audit_path=ROOT/'docs/audio-b78-profile.json';audit=json.loads(audit_path.read_text())
report={}
for name,(y,target) in sounds.items():
 y-=np.mean(y);y*=.25/max(np.max(np.abs(y)),1e-9)
 fade=min(480,len(y)//10);y[:fade]*=np.linspace(0,1,fade);y[-fade:]*=np.linspace(1,0,fade)
 path=OUT/(name+'.ogg')
 def encode(data):
  subprocess.run(['ffmpeg','-v','error','-y','-f','f32le','-ar',str(SR),'-ac','1','-i','-','-map_metadata','-1','-c:a','libvorbis','-b:a','64000','-metadata','SRS_AUDIO_PROFILE=b78',str(path)],input=data.astype('<f4').tobytes(),check=True)
 encode(y);levels=measure(path)
 gain=min(target-levels['lufs'],-4.0-levels['true_peak_dbfs'])
 encode(y*10**(gain/20));levels=measure(path);info=probe(path)
 assert info['sample_rate']==48000 and info['nominal_bitrate']==64000 and levels['true_peak_dbfs']<-3.8,(name,info,levels)
 sha=hashlib.sha256(path.read_bytes()).hexdigest();rel=path.relative_to(ROOT).as_posix()
 manifest[name]={'source':'Original b81 procedural sports cue; tools/audio/build_party_b81.py','ch':1,'secs':info['duration'],'lufs':levels['lufs'],'tp':levels['true_peak_dbfs'],'gain_db':0.0,'loop':False}
 audit['files'][rel]={'source':'tools/audio/build_party_b81.py','sha256':sha,**info,**levels}
 report[name]={'sha256':sha,**info,**levels};print(name,levels,flush=True)
manifest_path.write_text(json.dumps(manifest,indent=1)+'\n');audit_path.write_text(json.dumps(audit,indent=2,sort_keys=True)+'\n')
(ROOT/'build/b81-qa/sports-audio.json').write_text(json.dumps(report,indent=2)+'\n')
