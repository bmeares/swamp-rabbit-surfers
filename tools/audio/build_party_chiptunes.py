#!/usr/bin/env python3
"""Public-domain classical chiptune arrangements and original round cues; no external recordings.
Deterministic band-limited pulse/triangle voices, gentle envelopes, measured OGGs.
Run --write. The Ben Lord recording is never read or rewritten.
"""
import json
import numpy as np
import build_party_audio as A
import sampler as S

SR=S.SR
# The lead notes below are transcriptions of PUBLIC DOMAIN scores, not new hooks.
# Durations are quarter-note beats; R is a scored rest. Grace notes are omitted.
# Sources: Mutopia 528 (Beethoven), 2230 (Mozart), 1888 (Grieg).
def phrase(text):
 return [(S.note_num(token.split(":")[0]) if not token.startswith("R:") else None,
          float(token.split(":")[1])) for token in text.split()]

ODE=[
 "B4:1 B4:1 C5:1 D5:1", "D5:1 C5:1 B4:1 A4:1",
 "G4:1 G4:1 A4:1 B4:1", "B4:1.5 A4:.5 A4:2",
 "B4:1 B4:1 C5:1 D5:1", "D5:1 C5:1 B4:1 A4:1",
 "G4:1 G4:1 A4:1 B4:1", "A4:1.5 G4:.5 G4:2",
 "A4:1 A4:1 B4:1 G4:1", "A4:1 B4:.5 C5:.5 B4:1 G4:1",
 "A4:1 B4:.5 C5:.5 B4:1 A4:1", "G4:1 A4:1 D4:2",
 "B4:1 B4:1 C5:1 D5:1", "D5:1 C5:1 B4:1 A4:1",
 "G4:1 G4:1 A4:1 B4:1", "A4:1.5 G4:.5 G4:2"]
MOZART=[
 "G4:1 R:.5 D4:.5 G4:1 R:.5 D4:.5",
 "G4:.5 D4:.5 G4:.5 B4:.5 D5:1 R:1",
 "C5:1 R:.5 A4:.5 C5:1 R:.5 A4:.5",
 "C5:.5 A4:.5 F#4:.5 A4:.5 D4:1 R:1",
 "G4:.5 R:.5 G4:1.5 B4:.5 A4:.5 G4:.5",
 "G4:.5 F#4:.5 F#4:1.5 A4:.5 C5:.5 F#4:.5",
 "A4:.5 G4:.5 G4:1.5 B4:.5 A4:.5 G4:.5",
 "G4:.5 F#4:.5 F#4:1.5 A4:.5 C5:.5 F#4:.5",
 "G4:.5 G4:.5 F#4:.5 E4:.25 F#4:.25 G4:.5 G4:.5 A4:.5 G4:.25 A4:.25",
 "B4:.5 B4:.5 C5:.5 B4:.25 C5:.25 D5:1 R:1",
 "D4:2 E4:2", "C4:1 C4:1 B3:1 B3:1",
 "A3:1 A3:1 G3:.5 F#3:.5 E3:.5 F#3:.5",
 "G3:.5 R:.5 A3:.5 R:.5 B3:.5 R:.5 R:1",
 "D4:2 E4:2", "D4:.5 C4:.5 C4:.5 C4:.5 C4:.5 B3:.5 B3:.5 B3:.5"]
GRIEG=[
 "B3:.5 C#4:.5 D4:.5 E4:.5 F#4:.5 D4:.5 F#4:1",
 "F4:.5 C#4:.5 F4:1 E4:.5 C4:.5 E4:1",
 "B3:.5 C#4:.5 D4:.5 E4:.5 F#4:.5 D4:.5 F#4:.5 B4:.5",
 "A4:.5 F#4:.5 D4:.5 F#4:.5 A4:2",
 "B3:.5 C#4:.5 D4:.5 E4:.5 F#4:.5 D4:.5 F#4:1",
 "F4:.5 C#4:.5 F4:1 E4:.5 C4:.5 E4:1",
 "B3:.5 C#4:.5 D4:.5 E4:.5 F#4:.5 D4:.5 F#4:.5 B4:.5",
 "A4:.5 F#4:.5 D4:.5 F#4:.5 A4:2",
 "F#4:.5 G#4:.5 A#4:.5 B4:.5 C#5:.5 A#4:.5 C#5:1",
 "D5:.5 A#4:.5 D5:1 C#5:.5 A#4:.5 C#5:1",
 "F#4:.5 G#4:.5 A#4:.5 B4:.5 C#5:.5 A#4:.5 C#5:1",
 "D5:.5 A#4:.5 D5:1 C#5:2",
 "F#4:.5 G#4:.5 A#4:.5 B4:.5 C#5:.5 A#4:.5 C#5:1",
 "D5:.5 A#4:.5 D5:1 C#5:.5 A#4:.5 C#5:1",
 "F#4:.5 G#4:.5 A#4:.5 B4:.5 C#5:.5 A#4:.5 C#5:1",
 "D5:.5 A#4:.5 D5:1 C#5:2"]

TRACKS={
 'trail_dash':dict(bpm=152, seed=6101, title='Ode to Joy', composer='Ludwig van Beethoven',
  opus='Symphony No. 9, Op. 125, fourth movement theme', key='G major', melody=ODE,
  chords=['G','G','G','D','G','G','G','G','D','D','D','D','G','G','D','G'],
  url='https://www.mutopiaproject.org/cgibin/piece-info.cgi?id=528', score='Peter Chubb, Mutopia-2009/08/05-528; public domain'),
 'pixel_picnic':dict(bpm=160, seed=6102, title='Eine kleine Nachtmusik — Allegro', composer='Wolfgang Amadeus Mozart',
  opus='Serenade No. 13, K. 525, first movement opening', key='G major', melody=MOZART,
  chords=['G','G','D','D','G','D','G','D','G','G','G','C','D','G','G','C'],
  url='https://www.mutopiaproject.org/cgibin/piece-info.cgi?id=2230', score='Mike Blackstock; Breitkopf & Härtel, 1883; Mutopia-2018/08/04-2230; public domain'),
 'rabbit_rally':dict(bpm=148, seed=6103, title='In the Hall of the Mountain King', composer='Edvard Grieg',
  opus='Peer Gynt Suite No. 1, Op. 46, No. 4, opening themes', key='B minor', melody=GRIEG,
  chords=['Bm','F#','Bm','Bm','Bm','F#','Bm','Bm','F#','F#','F#','F#','F#','F#','F#','F#'],
  url='https://www.mutopiaproject.org/cgibin/piece-info.cgi?id=1888', score='Coyau; The University Society, 1918; Mutopia-2013/12/07-1888; public domain'),
}
CHORDS={'G':(43, [67,71,74]),'D':(38,[66,69,74]),'C':(36,[64,67,72]),
        'Bm':(35,[62,66,71]),'F#':(42,[66,70,73])}

def note(midi,secs,voice='pulse',duty=.25):
 # Fourier synthesis of NES-like pulse duty cycles; band-limit before rendering.
 t=np.arange(round(secs*SR))/SR; f=440*2**((midi-69)/12)
 y=np.zeros(len(t))
 if voice=='triangle':
  for h in range(1,min(31,int(SR*.42/f)),2):
   y+=((-1)**((h-1)//2)/h**2)*np.sin(2*np.pi*f*h*t)
 else:
  for h in range(1,min(24,int(SR*.42/f))+1):
   y+=(np.sin(np.pi*h*duty)/h)*np.cos(2*np.pi*f*h*t-np.pi*h*duty)
 attack=np.minimum(1,t/.006); release=np.minimum(1,(secs-t)/.025)
 return y*attack*np.maximum(0,release)*np.exp(-t*(.8 if voice=='triangle' else 1.0))*.21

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
 bpm=spec['bpm']; beat=60/bpm; secs=128*beat
 buf=np.zeros((round((secs+2)*SR),2)); rng=np.random.default_rng(spec['seed'])
 drums={kind:drum(kind,rng) for kind in ['kick','snare','hat','open','tom','crash']}
 for bar in range(32):
  time=bar*4*beat; section=bar//8
  bass,chord=CHORDS[spec['chords'][bar%16]]
  # Identifiable melody stays out front. Each eight bars changes chip texture.
  for offset,octave,length in [(0,0,.68),(1,12,.35),(1.5,0,.35),(2,0,.68),(3,12,.35),(3.5,0,.35)]:
   put(buf,note(bass+octave,beat*length,'triangle'),time+offset*beat,.95)
  for eighth in range(8):
   pitch=chord[[0,1,2,1,0,2,1,2][eighth]]
   put(buf,note(pitch,beat*.24,duty=.125),time+eighth*beat*.5,.20 if section==2 else .29,-.34)
   if section!=2 or eighth%2==0:
    put(buf,drums['open' if eighth==7 and section!=0 else 'hat'],time+eighth*beat*.5,.55 if eighth%2==0 else .36,.32)
  for offset in ([0,1.5,2,2.75] if bar%2==0 else [0,.75,2,3.5]):
   put(buf,drums['kick'],time+offset*beat,.52)
  for offset in [1,3]: put(buf,drums['snare'],time+offset*beat,.56,-.07)
  if bar%8==0: put(buf,drums['crash'],time,.42,.15)
  if bar%8==7:
   for i,offset in enumerate([3.25,3.5,3.75]):
    put(buf,drums['tom' if i==0 else 'snare'],time+offset*beat,.33+.04*i,(-.15 if i%2 else .15))
  cursor=0
  for midi,length in phrase(spec['melody'][bar%16]):
   if midi is not None:
    # A clear statement, lighter pulse answer, then an octave-up reprise.
    transpose=12 if name=='pixel_picnic' or name=='rabbit_rally' or section==3 else 0
    pitch=midi+transpose
    duration=beat*length*(.82 if name=='rabbit_rally' else .90)
    put(buf,note(pitch,duration,duty=.5 if section==2 else .25),time+cursor*beat,1.12,.07)
    if section==3 and length>=1:
     put(buf,note(pitch-12,duration,'triangle'),time+cursor*beat,.28,-.10)
   cursor+=length
  assert abs(cursor-4)<1e-9, (name,bar,cursor)
 n=round(secs*SR); x=buf[:n].copy(); x[:len(buf)-n]+=buf[n:]
 x=S.warm(np.concatenate([x[-SR:],x]),shelf_db=-.5)[SR:]
 info=A.encode(x,A.OUT/'party'/f'{name}.ogg',-20.5,True)
 # Measure actual codec-decoded boundary, not just the pre-encode samples.
 decoded=S.decode(str(A.OUT/'party'/f'{name}.ogg')).astype(float)
 seam=float(np.max(np.abs(decoded[0]-decoded[-1])))
 seam_db=20*np.log10(max(seam,1e-12))
 assert seam_db < -45, (name,seam_db)
 info.update(source='Public-domain classical melody; original b61 chiptune arrangement and synthesized percussion; no samples or recordings',
  bpm=bpm,bars=32,key=spec['key'],title=spec['title'],composer=spec['composer'],opus=spec['opus'],
  score_url=spec['url'],score_credit=spec['score'],composition_license='Public Domain',
  arrangement='Swamp Rabbit Surfers b61; original pulse / triangle / synthesized noise arrangement',
  form='16-bar scored theme / varied 16-bar reprise',loop_seam_dbfs=round(seam_db,2))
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
 A.srs_write_gate.require('three classical chiptune loops and music manifest')
 p=A.OUT/'party/manifest.json'; manifest=json.loads(p.read_text())
 for name,spec in TRACKS.items(): manifest[name]=tune(name,spec)
 p.write_text(json.dumps(manifest,indent=1)+'\n')
if __name__=='__main__': main()
