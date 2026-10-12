#!/usr/bin/env python3
"""Original b59 melodies and soft toy/fall effects; no external recordings.
Deterministic band-limited pulse/triangle voices, gentle envelopes, measured OGGs.
Run --write. The Ben Lord recording is never read or rewritten.
"""
import json
import numpy as np
import build_party_audio as A
import sampler as S

SR=S.SR
SCALE=[0,2,4,5,7,9,11]
TRACKS={
 'trail_dash':(132,60,5901,[0,2,4,7,5,4,2,None,1,3,5,8,7,5,3,None]),
 'pixel_picnic':(144,63,5902,[4,None,2,0,2,4,5,7,5,4,None,2,1,2,4,None]),
 'rabbit_rally':(126,57,5903,[0,0,4,None,2,4,7,5,4,2,1,None,3,5,4,None]),
}

def note(midi,secs,voice='pulse'):
 t=np.arange(round(secs*SR))/SR; f=440*2**((midi-69)/12)
 y=np.zeros(len(t))
 harmonics=[(1,1),(3,-1/9),(5,1/25),(7,-1/49)] if voice=='triangle' else [(1,1),(2,.19),(3,.25),(5,.10)]
 for h,gain in harmonics:
  if f*h<SR*.42: y+=gain*np.sin(2*np.pi*f*h*t)
 attack=np.minimum(1,t/.012); release=np.minimum(1,(secs-t)/.045)
 return y*attack*np.maximum(0,release)*np.exp(-t*(.9 if voice=='triangle' else 1.7))*.24

def put(buf,y,time,amp=1,pan=0):
 start=round(time*SR); end=min(len(buf),start+len(y))
 if end<=start: return
 p=np.array([np.sqrt((1-pan)/2),np.sqrt((1+pan)/2)])
 buf[start:end]+=y[:end-start,None]*p*amp

def tune(name,spec):
 bpm,root,seed,motif=spec; beat=60/bpm; secs=128*beat+1.4
 buf=np.zeros((round(secs*SR),2)); rng=np.random.default_rng(seed)
 progression=[0,5,3,4,0,3,1,4]
 for bar in range(32):
  time=bar*4*beat; degree=progression[bar%8]
  for b in range(4):
   base=root-24+SCALE[degree]
   put(buf,note(base,beat*.84,'triangle'),time+b*beat,.75,0)
   for eighth in range(2):
    chord_degree=(degree+[0,2,4,2][(b*2+eighth)%4])
    pitch=root+SCALE[chord_degree%7]+12*(chord_degree//7)
    put(buf,note(pitch,beat*.30),time+(b+eighth*.5)*beat,.26,-.28)
   t=np.arange(round(.13*SR))/SR
   kick=np.sin(2*np.pi*(56*t+2*(1-np.exp(-t/.026))))*np.exp(-t/0.032)*.18
   put(buf,kick,time+b*beat,.75 if b in [0,2] else .38)
   if b in [1,3]:
    noise=rng.normal(0,1,len(t)); noise=np.convolve(noise,np.ones(13)/13,'same')
    put(buf,noise*np.exp(-t/.032)*.13,time+b*beat,.70,.10)
  phrase=motif if bar%8<4 else motif[8:]+motif[:8]
  if 16<=bar<24: phrase=list(reversed(motif))
  if bar==31: phrase=[4,None,2,None,0,None,None,None]
  for eighth,d in enumerate(phrase[:8] if bar%2==0 else phrase[8:]):
   if d is None: continue
   pitch=root+12+SCALE[d%7]+12*(d//7)
   if 16<=bar<24: pitch-=12
   put(buf,note(pitch,beat*.44),time+eighth*beat*.5,.76,.14)
 # A tonic answer gives each finite playlist track a clear ending.
 put(buf,note(root+12,beat*1.8),124*beat,.65,.12)
 buf=S.warm(buf,shelf_db=-3)
 info=A.encode(buf,A.OUT/'party'/f'{name}.ogg',-24,False)
 info.update(source='Original b59 chiptune composition and synthesis; no samples',bpm=bpm,key={60:'C major',63:'E-flat major',57:'A major'}[root],title=name.replace('_',' ').title())
 return info

def effect(name):
 durations={'shot_foam':.19,'shot_paint':.25,'shot_pickleball':.16,'fall':.42}
 secs=durations[name]; t=np.arange(round(secs*SR))/SR; rng=np.random.default_rng(5909+list(durations).index(name))
 noise=np.convolve(rng.normal(0,1,len(t)),np.ones(17)/17,'same')
 if name=='shot_foam':
  phase=2*np.pi*(135*t+2.8*(1-np.exp(-t/.025)))
  y=np.sin(phase)*np.exp(-t/.034)+noise*np.exp(-t/.018)*.28
 elif name=='shot_paint':
  phase=2*np.pi*(210*t+3.1*(1-np.exp(-t/.02)))
  y=.55*np.sin(phase)*np.exp(-t/.032)+noise*np.exp(-t/.045)*.50
  y+=.22*np.sin(2*np.pi*440*t)*np.exp(-np.maximum(0,t-.04)/.028)*(t>=.04)
 elif name=='shot_pickleball':
  y=(np.sin(2*np.pi*470*t)+.28*np.sin(2*np.pi*790*t))*np.exp(-t/.025)+noise*np.exp(-t/.011)*.18
 else:
  phase=2*np.pi*(150*t+18*(1-np.exp(-t/.11)))
  y=.32*np.sin(phase)*np.sin(np.pi*np.minimum(1,t/.30))**2*np.exp(-t/.15)
  bounce=np.maximum(0,t-.28)
  y+=(t>=.28)*.18*np.sin(2*np.pi*190*bounce)*np.exp(-bounce/.027)
 info=A.encode(np.column_stack([y,y]),A.OUT/f'party_{name}.ogg',-28,False)
 info['source']='Original b59 soft toy/fall effect synthesis; no samples'
 return info

def main():
 A.srs_write_gate.require('three original chiptunes and soft toy/fall sounds')
 p=A.OUT/'party/manifest.json'; manifest=json.loads(p.read_text())
 for name,spec in TRACKS.items(): manifest[name]=tune(name,spec)
 p.write_text(json.dumps(manifest,indent=1)+'\n')
 p=A.OUT/'manifest.json'; manifest=json.loads(p.read_text())
 for name in ['shot_foam','shot_paint','shot_pickleball','fall']: manifest['party_'+name]=effect(name)
 p.write_text(json.dumps(manifest,indent=1)+'\n')
if __name__=='__main__': main()
