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
print('PARTY_AUDIO_ASSETS PASS')
