"""Original looping mission arrangements using the repository's credited CC0 sampled instruments."""
import sys,json,subprocess
from pathlib import Path
import numpy as np
import os as _o, sys as _s; _s.path.insert(0, _o.path.join(_o.path.dirname(_o.path.abspath(__file__)), "..")); import srs_write_gate; srs_write_gate.require("game/assets/v3/audio/missions")  # b36: real data build only with --write (docs/TESTING.md)
sys.path.insert(0,str(Path(__file__).parent))
import music_synth as M
ROOT=Path(__file__).resolve().parents[2];OUT=ROOT/'game/assets/v3/audio/missions';OUT.mkdir(parents=True,exist_ok=True)
manifest={}
for name,bpm,lead,roots in [('pizza_pedal',126,'guitar',[60,65,67,60]),('neighborhood_helpers',104,'piano',[62,67,69,62]),('parade_roll',116,'ukulele',[67,72,74,67])]:
 beat=60/bpm;duration=32*4*beat;p=M.Part(duration)
 motif=[0,4,7,9,7,4,2,0]
 for bar in range(32):
  root=roots[(bar//2)%4]
  for b in range(4):
   t=(bar*4+b)*beat
   p.add('guitar',root-24+(7 if b%2 else 0),t,.5,beat*.8,gain=.55,pan=-.15)
   for interval in [0,4,7]:p.add(lead,root+interval,t+beat*.5,.36,beat*.35,gain=.3,pan=.2)
  for n in range(8):
   p.add(lead,root+12+motif[(n+bar%2*2)%8],(bar*4+n*.5)*beat,.56,beat*.35,gain=.38,pan=-.1)
 x=p.buf[:int(duration*M.SR)]
 # Soft kick/shaker, composed here; stable sample seed and no external recordings.
 rng=np.random.default_rng(42)
 for b in range(128):
  at=int(b*beat*M.SR);t=np.arange(int(.16*M.SR))/M.SR
  kick=np.sin(2*np.pi*(65*t-100*t*t))*np.exp(-t*28)*.12
  x[at:at+len(t)] += kick[:,None]
  at=int((b+.5)*beat*M.SR);sh=rng.normal(0,.025,int(.07*M.SR))*np.exp(-np.arange(int(.07*M.SR))/M.SR*55)
  x[at:at+len(sh)] += sh[:,None]
 # Tiny edge fades avoid a discontinuity when the loop returns to beat one.
 n=240;x[:n]*=np.linspace(0,1,n)[:,None];x[-n:]*=np.linspace(1,0,n)[:,None]
 peak=np.max(abs(x));x=x/max(peak,1)*.85
 subprocess.run(['ffmpeg','-v','error','-y','-f','f32le','-ar',str(M.SR),'-ac','2','-i','pipe:0','-c:a','libvorbis','-q:a','4',str(OUT/(name+'.ogg'))],input=x.astype('<f4').tobytes(),check=True)
 manifest[name]={'bpm':bpm,'bars':32,'duration':duration,'composer':'Original procedural game arrangement','samples':'CC0 FreePats guitar/piano/ukulele; see docs/ATTRIBUTION.md'}
 print(name,duration,flush=True)
(OUT/'manifest.json').write_text(json.dumps(manifest,indent=2)+'\n')
