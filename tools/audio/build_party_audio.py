#!/usr/bin/env python3
"""Original Party arrangements using the game's already credited acoustic sample library.
Run with --write. Deterministic 16-bar seamless loops and short, peak-limited cues.
"""
import json, sys, subprocess
from pathlib import Path
import numpy as np
sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
import srs_write_gate
import music_synth as M
import sampler as S
SR = S.SR
ROOT = Path(__file__).resolve().parents[2]
OUT = ROOT / 'game/assets/v2/audio'

def encode(x, path, target=-22.0, loop=False):
    x = x - x.mean(axis=0)
    if not loop:
        n=min(len(x)//4, int(.025*SR))
        x[:n] *= np.linspace(0,1,n)[:,None]
        x[-n:] *= np.linspace(1,0,n)[:,None]
    x *= 10 ** ((target-S.lufs(x))/20)
    peak=S.true_peak_db(x)
    if peak > -5: x *= 10 ** ((-5-peak)/20)
    path.parent.mkdir(parents=True,exist_ok=True)
    subprocess.run(['ffmpeg','-y','-loglevel','error','-f','f32le','-ar',str(SR),'-ac','2','-i','-','-c:a','libvorbis','-q:a','5',str(path)],input=x.astype('<f4').tobytes(),check=True)
    y=S.decode(str(path)).astype(float)
    info={'source':'Original Party arrangement; existing credited acoustic samples and synthesis','ch':2,'secs':len(y)/SR,'lufs':round(S.lufs(y),2),'tp':round(S.true_peak_db(y),2),'gain_db':0.0,'loop':loop}
    assert np.isfinite(y).all() and info['tp'] < -4.5
    print(path.name,info,flush=True)
    return info

def music(kind, bpm, seed):
    beat=60/bpm; secs=16*4*beat
    p=M.Part(secs); r=np.random.default_rng(seed)
    prog=[0,4,5,3,0,4,3,4,0,4,5,3,0,3,4,0]
    top,trb=71,[59,62,67]
    phrases={'race':[[4,2,4,5,7,5,4,2],[1,None,2,4,2,1,-1,None],[0,2,4,None,7,5,4,2],[3,None,5,4,3,2,1,None]],
             'bumper':[[0,None,4,2,None,4,5,None],[1,2,None,4,2,None,1,-1],[0,None,2,4,None,7,4,None],[3,5,None,4,3,None,1,2]],
             'shootout':[[4,None,2,4,None,5,7,None],[1,2,4,None,2,None,1,-1],[0,2,None,4,7,None,5,4],[3,None,5,4,None,3,2,1]]}
    for b,deg in enumerate(prog):
        t=b*4*beat
        top,trb=M.guitar_bar(p,r,t,beat,'G',deg,'travis',top,trb,.12,False,.7)
        M.uke_strum(p,r,t,beat,'G',deg,.28 if kind!='bumper' else .36)
        M.cajon_bar(p,r,t,beat,.70 if kind=='race' else .85)
        notes=phrases[kind][b%4]
        # A contrasting middle phrase and a tonic answer prevent a relentless short ostinato.
        if b==15: notes=[0,None,None,None,2,None,0,None]
        lead='glock' if b<8 else 'piano'
        for e,degree in enumerate(notes):
            if degree is None: continue
            midi=67+M.SCALE['major'][degree%7]+12*(degree//7)
            if lead=='glock': midi+=12
            p.add(lead,midi,t+e*beat/2+r.uniform(0,.006),.32 if lead=='glock' else .43,beat*.72,pan=-.16,release=.32,gain=1.6 if lead=='glock' else .75)
    n=round(secs*SR); x=p.buf[:n].copy()
    for start in range(n,len(p.buf),n):
        tail=p.buf[start:start+n]; x[:len(tail)]+=tail
    x=S.room(x,seed,t60=.6,wet=.12,fold=True)
    # Seed causal tone filters with the preceding second of the same loop.
    # Starting them at silence produces a discontinuity even when the arrangement wraps.
    x=S.warm(np.concatenate([x[-SR:],x]),shelf_db=-3)[SR:]
    return encode(x,OUT/'party'/f'{kind}.ogg',-21,True)

def cue(name, notes, step=.10, secs=1.0):
    p=M.Part(secs)
    for i,midi in enumerate(notes): p.add('glock',midi,i*step,.34,.12,release=.3,pan=(i%2-.5)*.2,gain=1.5)
    return encode(p.buf[:int(secs*SR)],OUT/f'party_{name}.ogg',-23)

def pop(name,seed,frequency):
    r=np.random.default_rng(seed); t=np.arange(int(.22*SR))/SR
    phase=2*np.pi*(frequency*t+frequency*.6*.03*(1-np.exp(-t/.03)))
    y=np.sin(phase)*np.exp(-t/.036)+r.normal(0,.08,len(t))*np.exp(-t/.012)
    x=np.column_stack([y,y]); return encode(x,OUT/f'party_{name}.ogg',-25)

def main():
    srs_write_gate.require('Party sound cues, music and audio manifest')
    man=json.loads((OUT/'manifest.json').read_text())
    for name,notes,step,secs in [('tick',[79],.1,.45),('go',[79,83,86],.075,.65),('ring',[83,86],.06,.55),('pickup',[74,79,83],.07,.7),('tag',[86,83],.07,.6),('round',[79,83,86,91],.14,1.4),('cup',[79,83,86,91,86,91,95],.18,2.4)]:
        man['party_'+name]=cue(name,notes,step,secs)
    # Three original answers keep repeated rounds/cup finales varied, with the same gain.
    for name,notes,step,secs in [('round_1',[79,83,86,91],.14,1.4),('round_2',[83,86,91,95,91],.12,1.5),('round_3',[79,86,83,91,86,91],.11,1.5),('cup_1',[79,83,86,91,86,91,95],.18,2.4),('cup_2',[83,86,91,95,91,86,91,95],.16,2.4),('cup_3',[79,86,91,83,91,95,98],.18,2.4)]:
        man['party_'+name]=cue(name,notes,step,secs)
    man['party_pop']=pop('pop',53,190)
    man['party_bump']=pop('bump',54,100)
    music_manifest={}
    for kind,bpm,seed in [('race',112,5301),('bumper',108,5302),('shootout',116,5303)]: music_manifest[kind]=music(kind,bpm,seed)
    (OUT/'party/manifest.json').write_text(json.dumps(music_manifest,indent=1)+'\n')
    (OUT/'manifest.json').write_text(json.dumps(man,indent=1)+'\n')
if __name__=='__main__':main()
