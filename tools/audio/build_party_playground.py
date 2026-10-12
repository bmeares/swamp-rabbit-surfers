#!/usr/bin/env python3
"""Original playful Party themes. Uses the repository's credited acoustic samples.
Run --write; seamless tails, deterministic arrangements, measured loudness/peaks.
"""
import json
import numpy as np
import build_party_audio as A
import music_synth as M
import sampler as S

THEMES={
 'manhunt': {'key':'Am','bpm':94,'seed':5801,'lead':'piano','pattern':[0,None,2,None,4,3,None,1],'answer':[4,None,3,2,None,1,0,None],'progression':[0,3,6,2,0,5,4,0],'strum':.12,'drum':.38},
 'crown_chase': {'key':'D','bpm':118,'seed':5802,'lead':'glock','pattern':[0,2,4,None,5,4,2,None],'answer':[4,5,7,5,4,None,2,0],'progression':[0,4,5,3,0,3,4,0],'strum':.28,'drum':.64},
 'bulldog': {'key':'G','bpm':108,'seed':5803,'lead':'ukulele','pattern':[0,None,0,2,4,None,2,1],'answer':[3,3,None,5,4,2,None,0],'progression':[0,3,0,4,5,3,4,0],'strum':.22,'drum':.58},
}

def theme(name, spec):
 beat=60/spec['bpm']; duration=16*4*beat
 part=M.Part(duration); rng=np.random.default_rng(spec['seed'])
 root, mode=M.KEYS[spec['key']]; top, trb=root+28,[root+16,root+19,root+24]
 for bar in range(16):
  t=bar*4*beat; degree=spec['progression'][bar%8]
  top,trb=M.guitar_bar(part,rng,t,beat,spec['key'],degree,'travis',top,trb,.2,False,.5)
  M.uke_strum(part,rng,t,beat,spec['key'],degree,spec['strum'])
  M.cajon_bar(part,rng,t,beat,spec['drum']*(.7 if bar in [7,15] else 1))
  notes=spec['answer'] if bar%4>=2 else spec['pattern']
  if bar==15: notes=[2,None,1,None,0,None,None,None]
  lead=spec['lead'] if bar<8 else ('piano' if name!='manhunt' else 'guitar')
  for eighth,note in enumerate(notes):
   if note is None: continue
   midi=root+24+M.SCALE[mode][note%7]+12*(note//7)
   if lead=='glock': midi+=12
   part.add(lead,midi,t+eighth*beat/2,.28,beat*.50,pan=-.12 if bar%2 else .12,release=.24,gain=1.3 if lead=='glock' else .8)
 n=round(duration*S.SR); audio=part.buf[:n].copy()
 for start in range(n,len(part.buf),n):
  tail=part.buf[start:start+n]; audio[:len(tail)]+=tail
 audio=S.room(audio,spec['seed'],t60=.55,wet=.10,fold=True)
 audio=S.warm(np.concatenate([audio[-S.SR:],audio]),shelf_db=-3)[S.SR:]
 info=A.encode(audio,A.OUT/'party'/f'{name}.ogg',-23,True)
 info.update(title={'manhunt':'Hideaway Hop','crown_chase':'Crown Scramble','bulldog':'Across the Playground'}[name],bpm=spec['bpm'],key=spec['key'])
 return info

def main():
 A.srs_write_gate.require('three original Party themes and objective cues')
 path=A.OUT/'party/manifest.json'; manifest=json.loads(path.read_text()) if path.exists() else {}
 for name,spec in THEMES.items(): manifest[name]=theme(name,spec)
 path.write_text(json.dumps(manifest,indent=1)+'\n')
 path=A.OUT/'manifest.json'; manifest=json.loads(path.read_text())
 for name,notes,step,seconds in [('seek',[76,79,83],.09,.7),('crown',[86,91,95,91],.07,.9),('wave',[79,86,91],.13,.9)]:
  manifest['party_'+name]=A.cue(name,notes,step,seconds)
 path.write_text(json.dumps(manifest,indent=1)+'\n')
if __name__=='__main__': main()
