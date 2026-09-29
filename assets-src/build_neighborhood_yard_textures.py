"""Flat-colour 256 px atlas for the yard / playground props (concrete, bright plastic, EPDM rubber, galvanised steel)."""
from pathlib import Path
import sys
sys.path.insert(0,str(Path(__file__).resolve().parent))
from surface_atlas import build
O=Path(__file__).resolve().parents[1]/'game/assets/v2/props'
# Region names are the shared Geometry regions; the colours are what this atlas makes of them.
build(O,'playground_atlas',size=256,overrides={
 'paint':(30,105,185),'dark_paint':(36,132,78),'rubber':(150,60,50),'steel':(150,155,158),'chrome':(200,204,206),
 'skin':(32,160,152),'hair':(58,40,30),'white':(178,175,166),'cloth':(240,192,42),'pants':(236,118,38),
 'red':(200,48,44),'wood':(146,104,62),'black':(18,20,24),'gold':(150,155,158),'glass':(120,190,220),'leather':(58,40,30)})
print('YARD_ATLAS_READY')
