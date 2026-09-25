"""Fit outer Falls banks to the implementer's local-frame elevation grid."""
from pathlib import Path
import json,math,bisect,hashlib
PATH=Path(__file__).resolve().parents[1]/'data/elevation/falls_park_footprint.json'
DATA=json.loads(PATH.read_text());SHA256=hashlib.sha256(PATH.read_bytes()).hexdigest();GRID=DATA['heights'];STEP=DATA['spacing_m'];X0,Z0=DATA['origin_local'];NX,NZ=DATA['nx'],DATA['nz']
assert len(GRID)==NZ and all(len(row)==NX for row in GRID)
def extrapolate(row,neighbor,left,right):
    result=[a+(a-b)*.5 for a,b in zip(row,neighbor)];dl=left-result[0];dr=right-result[-1]
    return [v+dl*(1-i/(NX-1))+dr*i/(NX-1) for i,v in enumerate(result)]
# The final two meters are outside the sampled grid. Linear continuation is
# constrained to the independently supplied exact footprint corner elevations.
ROWS=[extrapolate(GRID[0],GRID[1],DATA['corners']['NW'],DATA['corners']['NE'])]+GRID+[extrapolate(GRID[-1],GRID[-2],DATA['corners']['SW'],DATA['corners']['SE'])]
ZS=[-40]+[Z0+k*STEP for k in range(NZ)]+[40]
def sample(x,blender_y):
    z=-blender_y;u=max(0,min(NX-1,(x-X0)/STEP));i=min(NX-2,int(u));tx=u-i;k=max(0,min(len(ZS)-2,bisect.bisect_right(ZS,z)-1));tz=max(0,min(1,(z-ZS[k])/(ZS[k+1]-ZS[k])))
    a=ROWS[k][i]*(1-tx)+ROWS[k][i+1]*tx;b=ROWS[k+1][i]*(1-tx)+ROWS[k+1][i+1]*tx
    return a*(1-tz)+b*tz
def smooth(t):t=max(0,min(1,t));return t*t*(3-2*t)
def offset(x,y,base,river_width):
    boundary=smooth((12-min(62-abs(x),40-abs(y)))/12)
    bank=smooth((abs(x)-river_width-2)/8)
    return (sample(x,y)-base)*boundary*bank
