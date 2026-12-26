#!/usr/bin/env python3
"""Read-only encoded Party audio quality checks; source assets must already be generated."""
import hashlib, json, sys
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
music_manifest=json.loads((root/'party/manifest.json').read_text())
names={'race','bulldog','trail_dash','rabbit_rally','boardwalk_bounce','cloud_candy',
       'alleycat_shuffle','ballpark_soda','manhunt'}
assert set(music_manifest)==names
assert len({m['title'] for m in music_manifest.values()})==len(names)
assert not (root/'party/pixel_picnic.ogg').exists()
layer=S.decode(str(root/'party/last_lap.ogg'))
assert len(layer)==4*S.SR and abs(S.lufs(layer)+24)<.6 and S.true_peak_db(layer)<-3
for name,info in music_manifest.items():
    assert info['composition_license'].startswith('Original project composition')
    assert info['sha256']==hashlib.sha256((root/'party'/(name+'.ogg')).read_bytes()).hexdigest()
    data=S.decode(str(root/'party'/(name+'.ogg')))
    peak=S.true_peak_db(data); loudness=S.lufs(data)
    jump=float(np.abs(data[0]-data[-1]).max())
    step=max(float(np.abs(np.diff(data[:512],axis=0)).max()),float(np.abs(np.diff(data[-512:],axis=0)).max()))
    assert np.isfinite(data).all() and peak<-3,name
    assert info['loop'] and info['bars']==32,name
    assert abs(len(data)/S.SR-32*240/info['bpm'])<.01,name
    assert -18.5<loudness<-17.5,name
    assert np.abs(data.mean(axis=0)).max()<.001,name
    assert jump<=step*1.5+.002,(name,jump,step)
    assert 20*np.log10(max(jump,1e-12)) < -45,(name,jump)
    # Each eight-bar section stays active; the bridge must keep its dance beat.
    blocks=np.array_split(data,4)
    energy=[float(np.sqrt(np.mean(block**2))) for block in blocks]
    assert min(energy)>max(energy)*.5,(name,energy)
    print('RIVER_BAND_MUSIC PASS',name,'BPM',info['bpm'],'LUFS',round(loudness,2),
          'true_peak',round(peak,2),'seam',round(jump,6),round(step,6))
print('PARTY_AUDIO_ASSETS PASS')
