#!/usr/bin/env python3
# script_profile_top.py FOLDER [self|total] [N] [filter]: script functions by microseconds per picture (made by tools/script_profile.gd)
import sys
n=sys.argv[1]; by=sys.argv[2] if len(sys.argv)>2 else 'self'; N=int(sys.argv[3]) if len(sys.argv)>3 else 60; flt=sys.argv[4] if len(sys.argv)>4 else ''
L=open(f'{n}/scripts.tsv').read().split('\n'); h=L[0].split('\t'); fr=int(h[1]); print(L[0])
R=[]
for l in L[1:]:
    p=l.split('\t')
    if len(p)<5: continue
    R.append((p[0],int(p[1]),float(p[2])*1e6/fr,float(p[3])*1e6/fr,float(p[4])*1e6/fr))
print('sum of own time per frame: %.0f us in %d functions'%(sum(r[2] for r in R),len(R)))
R=[r for r in R if flt in r[0]]
R.sort(key=lambda r:-r[2 if by=='self' else 3])
print('%8s %8s %8s  %s'%('own us','with all','calls/f','function'))
for r in R[:N]: print('%8.1f %8.1f %8.2f  %s'%(r[2],r[3],r[1]/fr,r[0].replace('res://','')))
