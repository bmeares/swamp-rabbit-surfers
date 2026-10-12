#!/usr/bin/env python3
"""Original b60 arcade action music and round cues; no external recordings.
Deterministic band-limited pulse/triangle voices, gentle envelopes, measured OGGs.
Run --write. The Ben Lord recording is never read or rewritten.
"""
import json
import numpy as np
import build_party_audio as A
import sampler as S

SR=S.SR
SCALE=[0,2,4,5,7,9,11]
# Original arcade hooks: two-bar calls/answers, eight-bar sections, distinct keys.
TRACKS={
 'trail_dash':(148,60,6001,[[0,2,4,7,4,None,2,4,5,4,2,None,1,2,0,None],
                          [4,5,7,None,8,7,5,4,2,None,4,2,1,None,0,None],
                          [5,None,8,7,5,4,3,None,4,5,7,5,4,2,1,None]]),
 'pixel_picnic':(156,63,6002,[[4,None,4,5,7,5,4,2,0,2,4,None,2,1,0,None],
                          [7,7,8,7,5,None,4,5,4,2,1,2,0,None,0,None],
                          [3,5,8,None,7,5,3,2,4,None,7,5,4,2,1,None]]),
 'rabbit_rally':(140,57,6003,[[0,0,2,4,7,None,5,4,2,4,5,2,1,None,0,None],
                          [4,7,8,7,5,4,2,None,4,5,7,4,2,1,0,None],
                          [5,5,8,7,5,None,3,5,4,2,4,7,5,4,1,None]]),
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

def drum(kind,rng):
 # Tight kick, bright layered snare, short hats; all deterministic synthesis.
 secs={'kick':.23,'snare':.17,'hat':.055,'open':.17,'tom':.18,'crash':.65}[kind]
 t=np.arange(round(secs*SR))/SR
 noise=rng.normal(0,1,len(t))
 high=noise-np.convolve(noise,np.ones(9)/9,'same')
 if kind=='kick':
  y=np.sin(2*np.pi*(48*t+3.4*(1-np.exp(-t/.022))))*np.exp(-t/.065)
  y+=high*.08*np.exp(-t/.004)
 elif kind=='snare':
  y=high*.35*np.exp(-t/.036)+np.sin(2*np.pi*185*t)*.38*np.exp(-t/.024)
 elif kind in ['hat','open']:
  y=high*.19*np.exp(-t/(.011 if kind=='hat' else .044))
 elif kind=='tom':
  y=np.sin(2*np.pi*(112*t+1.1*(1-np.exp(-t/.027))))*.6*np.exp(-t/.045)
 else: y=high*.16*np.exp(-t/.18)
 return y*np.minimum(1,t/.001)*np.minimum(1,(secs-t)/.005)

def tune(name,spec):
 bpm,root,seed,phrases=spec; beat=60/bpm; secs=128*beat
 # Tail storage folds releases back into the opening for a seamless 32-bar loop.
 buf=np.zeros((round((secs+2)*SR),2)); rng=np.random.default_rng(seed)
 drums={kind:drum(kind,rng) for kind in ['kick','snare','hat','open','tom','crash']}
 progression=[0,0,5,3,0,5,1,4]
 for bar in range(32):
  time=bar*4*beat
  section=bar//8
  degree=([3,5,1,4,3,5,1,4] if section==2 else progression)[bar%8]
  base=root-24+SCALE[degree]
  # Syncopated octave bass makes the groove propel the melodic call/answer.
  for offset,octave,length in [(0,0,.72),(1,0,.40),(1.5,12,.35),(2,0,.68),(3,0,.35),(3.5,12,.35)]:
   put(buf,note(base+octave,beat*length,'triangle'),time+offset*beat,1.05)
  for eighth in range(8):
   chord_degree=degree+[0,2,4,2][eighth%4]
   pitch=root+SCALE[chord_degree%7]+12*(chord_degree//7)
   put(buf,note(pitch,beat*.27),time+eighth*beat*.5,.30,-.30)
   put(buf,drums['hat' if eighth%2==0 else 'open' if eighth==7 else 'hat'],time+eighth*beat*.5,.75 if eighth%2==0 else .47,.30)
  for offset in ([0,1.5,2,2.75] if bar%2==0 else [0,.75,2,3.5]):
   put(buf,drums['kick'],time+offset*beat,.65)
  for offset in [1,3]: put(buf,drums['snare'],time+offset*beat,.72,-.07)
  if bar%8==0: put(buf,drums['crash'],time,.72,.15)
  if bar%8==7:
   for index,offset in enumerate([3,3.25,3.5,3.75]):
    put(buf,drums['snare' if index%2 else 'tom'],time+offset*beat,.46+.07*index,(-.15 if index%2 else .15))
  # A / answer / lower bridge / triumphant A reprise. Rhythmic rests matter.
  phrase=phrases[2 if section==2 else 1 if section==1 else 0]
  if section==3 and bar%8>=4: phrase=phrases[1]
  for eighth,d in enumerate(phrase[(bar%2)*8:(bar%2+1)*8]):
   if d is None: continue
   pitch=root+(0 if section==2 else 12)+SCALE[d%7]+12*(d//7)
   duration=beat*(.82 if eighth in [3,7] else .43)
   put(buf,note(pitch,duration),time+eighth*beat*.5,.97,.10)
   # Reprise gets a quiet octave answer rather than piling up continuous voices.
   if section==3 and eighth in [0,3,6]:
    put(buf,note(pitch-12,duration,'triangle'),time+eighth*beat*.5,.40,-.10)
 n=round(secs*SR); x=buf[:n].copy(); x[:len(buf)-n]+=buf[n:]
 x=S.warm(np.concatenate([x[-SR:],x]),shelf_db=-1.5)[SR:]
 info=A.encode(x,A.OUT/'party'/f'{name}.ogg',-20.5,True)
 info.update(source='Original b60 arcade action composition and synthesized percussion; no samples',
             bpm=bpm,bars=32,key={60:'C major',63:'E-flat major',57:'A major'}[root],
             title=name.replace('_',' ').title(),form='hook / answer / bridge / reprise')
 return info

def round_cue(name):
 secs=.18 if name.startswith('countdown') else .70
 buf=np.zeros((round(secs*SR),2))
 if name.startswith('countdown'):
  put(buf,note(91 if name.endswith('urgent') else 84,.15),0,1.15 if name.endswith('urgent') else .9)
  put(buf,note(72,.12,'triangle'),0,.4)
 else:
  for midi,time,length in [(72,0,.13),(79,.09,.15),(84,.18,.40)]:
   put(buf,note(midi,length),time,.9)
  put(buf,drum('snare',np.random.default_rng(6009)),.18,.30)
 info=A.encode(buf,A.OUT/f'party_{name}.ogg',-21 if name.endswith('urgent') else -23,False)
 info['source']='Original b60 round countdown / finish synthesis; no samples'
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
 A.srs_write_gate.require('three arcade action loops and round timer/finish cues')
 p=A.OUT/'party/manifest.json'; manifest=json.loads(p.read_text())
 for name,spec in TRACKS.items(): manifest[name]=tune(name,spec)
 p.write_text(json.dumps(manifest,indent=1)+'\n')
 p=A.OUT/'manifest.json'; manifest=json.loads(p.read_text())
 for name in ['countdown','countdown_urgent','finish']: manifest['party_'+name]=round_cue(name)
 p.write_text(json.dumps(manifest,indent=1)+'\n')
if __name__=='__main__': main()
