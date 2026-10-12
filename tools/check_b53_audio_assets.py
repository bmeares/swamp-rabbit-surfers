#!/usr/bin/env python3
"""Read-only encoded Party audio quality checks; source assets must already be generated."""
import json, sys
from pathlib import Path
import numpy as np
sys.path.insert(0,str(Path(__file__).resolve().parent/'audio'))
import sampler as S
root=Path(__file__).resolve().parents[1]/'game/assets/v2/audio'
manifest=json.loads((root/'manifest.json').read_text())
for name in [n for n in manifest if n.startswith('party_')]:
    data=S.decode(str(root/(name+'.ogg')))
    assert np.isfinite(data).all() and S.true_peak_db(data)<-6, name
    assert 0.15<len(data)/S.SR<3, name
    print('PARTY_ASSET PASS',name,'peak',round(S.true_peak_db(data),2))
for name,bpm in [('race',112),('bumper',108),('shootout',116)]:
    data=S.decode(str(root/'party'/(name+'.ogg')))
    assert np.isfinite(data).all() and S.true_peak_db(data)<-4.5,name
    assert abs(len(data)/S.SR-64*60/bpm)<0.01,name
    jump=float(np.abs(data[0]-data[-1]).max())
    # Exclude the seam itself from the reference slope (otherwise the check is tautological).
    step=max(float(np.abs(np.diff(data[:512],axis=0)).max()),float(np.abs(np.diff(data[-512:],axis=0)).max()))
    assert jump<=step*1.5+0.002,(name,jump,step)
    assert -23<S.lufs(data)<-20,name
    print('PARTY_MUSIC PASS',name,'LUFS',round(S.lufs(data),2),'seam',round(jump,6),round(step,6))
music_manifest=json.loads((root/'party/manifest.json').read_text())
expected_classical = {
    'trail_dash': ('Ludwig van Beethoven', 'Ode to Joy'),
    'pixel_picnic': ('Wolfgang Amadeus Mozart', 'Eine kleine Nachtmusik — Allegro'),
    'rabbit_rally': ('Edvard Grieg', 'In the Hall of the Mountain King'),
}
for name, (composer, title) in expected_classical.items():
    info=music_manifest[name]
    assert info['composer']==composer and info['title']==title,name
    assert info['composition_license']=='Public Domain',name
    assert info['score_url'].startswith('https://www.mutopiaproject.org/'),name
    data=S.decode(str(root/'party'/(name+'.ogg')))
    peak=S.true_peak_db(data); loudness=S.lufs(data)
    jump=float(np.abs(data[0]-data[-1]).max())
    step=max(float(np.abs(np.diff(data[:512],axis=0)).max()),float(np.abs(np.diff(data[-512:],axis=0)).max()))
    assert np.isfinite(data).all() and peak<-6,name
    assert info['loop'] and info['bars']==32,name
    assert abs(len(data)/S.SR-32*240/info['bpm'])<.01,name
    assert -21.5<loudness<-19.5,name
    assert np.abs(data.mean(axis=0)).max()<.001,name
    assert jump<=step*1.5+.002,(name,jump,step)
    assert 20*np.log10(max(jump,1e-12)) < -45,(name,jump)
    # Each eight-bar section stays active; the bridge must keep its dance beat.
    blocks=np.array_split(data,4)
    energy=[float(np.sqrt(np.mean(block**2))) for block in blocks]
    assert min(energy)>max(energy)*.5,(name,energy)
    print('CLASSICAL_CHIP_MUSIC PASS',name,'BPM',info['bpm'],'LUFS',round(loudness,2),
          'true_peak',round(peak,2),'seam',round(jump,6),round(step,6))
print('PARTY_AUDIO_ASSETS PASS')
