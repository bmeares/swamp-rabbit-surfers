#!/usr/bin/env python3
"""Read-only validation of rendered arrangement notation against credited PD scores."""
import re,sys
from pathlib import Path
sys.path.insert(0,str(Path(__file__).resolve().parent/'audio'))
SCORES=Path(__file__).resolve().parent/'audio/classical_scores'
import build_party_chiptunes as C
pitch={'c':0,'d':2,'e':4,'f':5,'g':7,'a':9,'b':11}
def parse(text,relative=None,transpose=0):
 text=re.sub(r'%[^\n]*','',text)
 text=re.sub(r'\\markup\s*\{.*?\}\}', '', text)
 text=re.sub(r'\\grace\s*\{[^}]*\}','',text)
 text=re.sub(r'<([^>]*)>',lambda m:m[1].split()[0],text)
 text=re.sub(r'\\[a-zA-Z]+','',text)
 tokens=re.findall(r'(?<![a-zA-Z])([a-g](?:is|es)?|r)([,\']*)(\d+)?(\.?)(?![a-zA-Z])',text)
 result=[]; duration=1;prev=relative
 for name,octave,length,dot in tokens:
  if length: duration=4/int(length)*(1.5 if dot else 1)
  if name=='r': midi=None
  else:
   pc=pitch[name[0]]+({'is':1,'es':-1}.get(name[1:],0))
   if relative is None: midi=48+pc
   else:
    midi=prev//12*12+pc
    if midi-prev>6:midi-=12
    if midi-prev<-6:midi+=12
   midi+=12*(octave.count("'")-octave.count(','));prev=midi
   midi+=transpose
  result.append((midi,duration))
 return result
ode=(SCORES/'beethoven_ode.ly').read_text().split('sop =')[1].split('alto =')[0]
ode=ode.split('\\voiceOne')[1].rsplit('}',1)[0]
assert parse(ode,transpose=12)==sum([C.phrase(x) for x in C.ODE],[])
mozart=(SCORES/'mozart_nachtmusik_violin1.ily').read_text()
mozart=mozart.split('\\repeat volta 2 {')[1].split('|')[:16]
actual=parse('|'.join(mozart),relative=62,transpose=-12)
expected=sum([C.phrase(x) for x in C.MOZART],[])
assert actual==expected,(actual,expected)
grieg=(SCORES/'grieg_mountain_king.ly').read_text().split('rightOne =')[1].split('<fis,, fis\'>1')[1]
grieg=grieg.split('\\break')[:5]
# Remove the opening fermata and stop before the 17th theme bar.
grieg=' '.join(grieg).split('b,8\\pp')[0]
# Grieg moves across registers; chip octave placement may differ from the piano.
actual=parse(grieg,relative=54,transpose=24)
expected=sum([C.phrase(x) for x in C.GRIEG],[])
assert [(p%12 if p is not None else None,d) for p,d in actual]==[(p%12 if p is not None else None,d) for p,d in expected],(actual,expected)
print('CLASSICAL_SCORE PASS: all 48 theme bars match public-domain source pitch classes and rhythms; octave transposition and omitted grace notes are arrangement choices.')
