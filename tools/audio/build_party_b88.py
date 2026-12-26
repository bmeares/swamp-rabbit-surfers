#!/usr/bin/env python3
"""Original Greenville theme arrangements and physical cues. Explicit --write.

Uses the repository's credited CC0 FreePats guitar/piano multisamples. No borrowed
composition. Existing four runtime paths are replaced, avoiding duplicate music.
"""
from pathlib import Path
import hashlib, json, subprocess, sys
import numpy as np
from scipy import signal

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
import srs_write_gate
import sampler as S
from music_synth import inst
from build_party_b78 import drum
from build_party_b87 import chime, sweep
from standardize_b78 import measure, probe

ROOT=Path(__file__).resolve().parents[2]
OUT=ROOT/'game/assets/v2/audio'
SR=48000
# The same six-note rising-and-returning theme has four deliberate arrangements.
THEME=[(0,.5),(2,.5),(4,1),(3,.5),(2,.5),(0,1)]
ANSWER=[(1,.75),(2,.25),(3,1),(2,.5),(1,.5),(0,1)]
TRACKS={
 'boardwalk_bounce':('Greenway Morning',112,'guitar',False,8801),
 'alleycat_shuffle':('Main Street After Dark',102,'piano',True,8802),
 'cloud_candy':('Unity in the Air',116,'piano',False,8803),
 'ballpark_soda':('West End Weekend',120,'guitar',False,8804),
}

def encode(path, pcm, target, channels, loop=False, codec_gain_db=0.):
    pcm=np.asarray(pcm,dtype=np.float64)
    pcm-=pcm.mean(axis=0)
    if not loop:
        fade=min(480,len(pcm)//8)
        pcm[:fade]*=np.linspace(0,1,fade)
        pcm[-fade:]*=np.linspace(1,0,fade)
    pcm*=10**((target+codec_gain_db-S.lufs(pcm))/20)
    pcm*=min(1,10**(((-3.7 if loop else -6.9)-S.true_peak_db(pcm))/20))
    if loop:
        edge=(pcm[0]+pcm[-1])*.5;n=192
        pcm[:n]=edge+(pcm[:n]-edge)*np.linspace(0,1,n)[:,None]
        pcm[-n:]=edge+(pcm[-n:]-edge)*np.linspace(1,0,n)[:,None]
    path.parent.mkdir(parents=True,exist_ok=True)
    subprocess.run(['ffmpeg','-v','error','-y','-f','f32le','-ar',str(SR),'-ac',str(channels),'-i','-',
      '-map_metadata','-1','-c:a','libvorbis','-b:a',str(64000 if channels==1 else 128000),
      '-metadata','SRS_AUDIO_PROFILE=b78',str(path)],input=pcm.astype('<f4').tobytes(),check=True)
    info=probe(path);levels=measure(path)
    assert info['sample_rate']==SR and info['nominal_bitrate']==(64000 if channels==1 else 128000)
    assert levels['true_peak_dbfs']<(-3.0 if loop else -6.2),(path,levels)
    assert abs(levels['lufs']-target)<.3,(path,levels,target)
    return dict(sha256=hashlib.sha256(path.read_bytes()).hexdigest(),**info,**levels)

def music(name,spec):
    title,bpm,lead,minor,seed=spec
    beat=60/bpm;n=round(32*4*beat*SR);buf=np.zeros((n,2))
    rng=np.random.default_rng(seed);scale=[0,2,3,5,7,8,10] if minor else [0,2,4,5,7,9,11]
    degree=lambda d,octave=0:62+scale[d%7]+12*(d//7+octave)
    def place(y,at,gain=1,pan=0):
        if y.ndim==1:y=np.repeat(y[:,None],2,axis=1)
        indices=(round(at*SR)+np.arange(len(y)))%n
        buf[indices]+=y*gain*np.sqrt([1-pan,1+pan])
    guitar,piano=inst('guitar'),inst('piano')
    lead_inst=guitar if lead=='guitar' else piano
    rhythm=piano if lead=='guitar' else guitar
    drums={k:drum(k,rng) for k in ['kick','rim','brush','shaker']}
    progression=[0,5,3,4,0,3,1,4]
    for bar in range(32):
        section=bar//8;chord=progression[bar%8];start=bar*4*beat
        # Breath between statements and an eight-bar instrumental answer.
        melody=THEME if bar%4 in [0,2] else ANSWER
        if section!=2 or bar%2==0:
            cursor=0.0
            for i,(note,length) in enumerate(melody):
                if bar%4==3 and i>=4:break
                midi=degree(note, -1 if section==2 else 0)
                place(lead_inst.note(midi,.51 if minor else .62,length*beat*.75,release=.18,bright=.75),start+cursor*beat,.76,.12)
                cursor+=length
        for off in [0,2]:
            place(guitar.note(degree(chord,-2),.66,beat*.9,release=.1),start+off*beat,.72,-.08)
        for off in [.5,2.5]:
            for index,d in enumerate([chord,chord+2,chord+4]):
                place(rhythm.note(degree(d,-1),.40,beat*.62,release=.2,bright=.68),start+(off+index*.025)*beat,.24,-.22)
        if section in [1,3]:
            for off,d in [(1.5,chord+4),(3.5,chord+2)]:
                place(guitar.note(degree(d),.38,beat*.28,release=.1),start+off*beat,.22,-.28)
        for off in [0,2]:place(drums['kick'],start+off*beat,.40)
        for off in [1,3]:
            place(drums['brush'],start+off*beat,.28,.18)
            place(drums['rim'],start+off*beat,.12,-.1)
        for step in range(8):place(drums['shaker'],start+step*.5*beat,.08 if minor else .12,.34)
    dry=buf.copy()
    for delay,gain in [(.063,.08),(.117,.05),(.191,.025)]:buf+=np.roll(dry,round(delay*SR),axis=0)[:,::-1]*gain
    buf=signal.sosfilt(signal.butter(2,[42,6400],fs=SR,btype='bandpass',output='sos'),np.concatenate([buf[-SR:],buf]),axis=0)[SR:]
    path=OUT/'party'/f'{name}.ogg';info=encode(path,buf,-18,2,True)
    decoded=S.decode(str(path));seam=float(np.abs(decoded[0]-decoded[-1]).max())
    assert seam<.01,(name,seam)
    info.update(title=title,bpm=bpm,bars=32,ch=2,secs=info['duration'],lufs=info['lufs'],tp=info['true_peak_dbfs'],gain_db=0.0,loop=True,loop_seam_dbfs=20*np.log10(max(seam,1e-12)),source='Original b88 Greenville theme; CC0 FreePats guitar/piano samples credited in docs/ATTRIBUTION.md',composition_license='Original project composition; samples CC0')
    return path,info

def foam_pop():
    """A soft air-driven pew: rounded attack, low falling tone, no buzzy square wave.

    The audible body lasts about 200 ms; the quiet decay also gives BS.1770 its
    complete 400 ms measurement block. No borrowed samples or composition.
    """
    t=np.arange(round(.42*SR))/SR
    freq=195+335*np.exp(-t/0.038)
    phase=2*np.pi*np.cumsum(freq)/SR
    # A short rounded body avoids trading the old long whine for a sharp click.
    envelope=(1-np.exp(-t/.008))*np.exp(-np.maximum(t-.05,0)/.07)
    tone=np.sin(phase)*envelope
    rng=np.random.default_rng(8810)
    air=signal.sosfilt(signal.butter(2,[230,1700],fs=SR,btype='bandpass',output='sos'),rng.standard_normal(len(t)))
    air*=.12*(1-np.exp(-t/.004))*np.exp(-t/.022)
    return signal.sosfilt(signal.butter(2,2100,fs=SR,output='sos'),tone+air)

def main():
    srs_write_gate.require('b88 original Greenville music arrangements and physical skill cues')
    only_blaster='--only-blaster' in sys.argv
    audit_path=ROOT/'docs/audio-b78-profile.json';audit=json.loads(audit_path.read_text())
    manifest_path=OUT/'manifest.json';manifest=json.loads(manifest_path.read_text())
    music_path=OUT/'party/manifest.json';music_manifest=json.loads(music_path.read_text())
    report={}
    for name,spec in ({} if only_blaster else TRACKS).items():
        path,info=music(name,spec);music_manifest[name]=info
        audit['files'][path.relative_to(ROOT).as_posix()]=info;report[name]=info
        print(name,info['lufs'],info['tp'],flush=True)
    cues={
      'party_race_draft':(sweep(130,380,.50,8805)+chime([293.66,440],.11,.50)*.16,-26),
      'party_race_carve':(sweep(180,520,.42,8806)+chime([369.99,440,587.33],.07,.42)*.21,-25),
      'party_race_landing':(sweep(95,65,.48,8807,True)+chime([293.66,369.99,440],.07,.48)*.32,-24),
      'party_spring':(sweep(95,240,.5,8808)+chime([220,293.66],.10,.5)*.16,-25),
      'party_blaster_pew':(foam_pop(),-27),
    }
    if only_blaster:cues={'party_blaster_pew':cues['party_blaster_pew']}
    for name,(pcm,target) in cues.items():
        path=OUT/f'{name}.ogg';info=encode(path,pcm,target,1)
        manifest[name]=dict(ch=1,secs=info['duration'],lufs=info['lufs'],tp=info['true_peak_dbfs'],gain_db=0.0,loop=False,source='Original b88 physical cue; tools/audio/build_party_b88.py')
        audit['files'][path.relative_to(ROOT).as_posix()]=info;report[name]=info
        print(name,info['lufs'],info['true_peak_dbfs'],flush=True)
    manifest_path.write_text(json.dumps(manifest,indent=1)+'\n')
    if not only_blaster:music_path.write_text(json.dumps(music_manifest,indent=1)+'\n')
    audit_path.write_text(json.dumps(audit,indent=2,sort_keys=True)+'\n')
    qa=ROOT/'build/b88/audio';qa.mkdir(parents=True,exist_ok=True);(qa/('blaster-render.json' if only_blaster else 'render.json')).write_text(json.dumps(report,indent=2)+'\n')
if __name__=='__main__':main()
