"""Offline analysis of the licensed Steve track: onset strength and dynamic-programming beat tracking."""
from pathlib import Path
import json,librosa,numpy as np
import os as _o, sys as _s; _s.path.insert(0, _o.path.join(_o.path.dirname(_o.path.abspath(__file__)), "..")); import srs_write_gate; srs_write_gate.require("game/data/concert_chart.json")  # b36: real data build only with --write (docs/TESTING.md)
root=Path(__file__).resolve().parents[2]
y,sr=librosa.load(root/'game/assets/v3/audio/greenville.mp3',sr=22050)
onsets=librosa.onset.onset_strength(y=y,sr=sr)
tempo,frames=librosa.beat.beat_track(onset_envelope=onsets,sr=sr,trim=True)
times=librosa.frames_to_time(frames,sr=sr)
notes=[]
# Chart every detected pulse; stronger syncopated onsets add half-beat accents.
for i,t in enumerate(times):
 if t<3 or t>len(y)/sr-2:continue
 notes.append({'t':round(float(t),4),'lane':[0,1,2,3,2,1,0,2][i%8]})
 if i+1<len(times) and i%8 in (3,7):
  mid=(t+times[i+1])/2;frame=int(librosa.time_to_frames(mid,sr=sr))
  if onsets[max(0,frame-2):frame+3].max()>np.percentile(onsets,65):
   notes.append({'t':round(float(mid),4),'lane':(notes[-1]['lane']+1)%4})
notes.sort(key=lambda n:n['t'])
chart={'source':'greenville.mp3','method':'librosa onset envelope + dynamic-programming beat tracker; strong half-beat accents','tempo_bpm':float(np.asarray(tempo).reshape(-1)[0]),'duration':len(y)/sr,'notes':notes}
(root/'game/data/concert_chart.json').write_text(json.dumps(chart,indent=2)+'\n')
print('CONCERT_CHART',len(notes),'notes;',chart['tempo_bpm'],'BPM; duration',chart['duration'])
