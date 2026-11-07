#!/usr/bin/env python3
"""Read-only audio release contract: profile hashes, matched music and smooth loops.
Run: uv run --with numpy --with scipy python tools/check_b78_audio.py
"""
import json,sys,hashlib
from pathlib import Path
import numpy as np
from scipy import signal
sys.path.insert(0,str(Path(__file__).resolve().parent/'audio'))
import sampler as S
import standardize_b78 as P
ROOT=Path(__file__).resolve().parents[1]
manifest=json.loads((ROOT/'game/assets/v2/audio/party/manifest.json').read_text())
profile=json.loads((ROOT/'docs/audio-b78-profile.json').read_text())
for name in ['boardwalk_bounce','alleycat_shuffle','cloud_candy','ballpark_soda']:
 path=ROOT/f'game/assets/v2/audio/party/{name}.ogg';entry=manifest[name]
 data=S.decode(str(path)).astype(float)
 assert np.isfinite(data).all() and np.max(abs(data))<1,name
 lu=S.lufs(data);tp=S.true_peak_db(data)
 assert abs(lu+18)<.5 and tp<-3,name
 assert abs(len(data)/S.SR-32*240/entry['bpm'])<.01,name
 assert hashlib.sha256(path.read_bytes()).hexdigest()==entry['sha256'],name
 jump=float(np.max(abs(data[0]-data[-1])))
 step=max(float(np.max(abs(np.diff(data[:512],axis=0)))),float(np.max(abs(np.diff(data[-512:],axis=0)))))
 assert jump<step*1.5+.002 and 20*np.log10(max(jump,1e-12))<-45,(name,jump,step)
 assert np.max(abs(data.mean(0)))<.001,name
 frequency,power=signal.welch(data.mean(1),fs=S.SR,nperseg=8192)
 upper_ratio=float(power[frequency>=5000].sum()/power.sum())
 upper_db=10*np.log10(max(upper_ratio,1e-12))
 assert upper_db<-30,(name,upper_db)
 energy=[float(np.sqrt((part**2).mean())) for part in np.array_split(data,4)]
 assert min(energy)>max(energy)*.48,(name,energy)
 print('ORIGINAL_PARTY_SCORE PASS',name,'LUFS',round(lu,2),'TP',round(tp,2),'seam dBFS',round(20*np.log10(max(jump,1e-12)),2),'above 5kHz dB',round(upper_db,2))
for name in ['gymnopedie','liebestraume']:
 entry=profile['files'][f'game/assets/v3/audio/missions/{name}.ogg']
 assert abs(entry['lufs']+18)<.3 and entry['true_peak_dbfs']<-2.5,name
 original=P.SOURCES[f'game/assets/v3/audio/missions/{name}.ogg']
 assert P.digest(original)==entry['source_sha256'],name
 print('BEN_NORMALIZATION PASS',name,entry['lufs'],'LUFS',entry['true_peak_dbfs'],'dBTP; constant gain',entry['applied_gain_db'])
# Standardization must not make purposeful ambience as loud as foreground music.
for rel,entry in profile['files'].items():
 if 'source_lufs' in entry and rel not in P.SOURCES:
  assert abs(entry['lufs']-entry['source_lufs'])<.6,rel
assert not list((ROOT/'game/assets').rglob('*.mp3')),'Runtime recording should use the common OGG profile'
print('B78_AUDIO_ASSETS PASS',len(profile['files']),'audited files; source recordings, original score, loop joins and mix preservation')
