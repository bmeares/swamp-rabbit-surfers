"""Park-name atlases sourced verbatim from the finalized 85-feature GeoJSON."""
from pathlib import Path
import json,hashlib,textwrap
from PIL import Image,ImageDraw
from build_neighborhood_art import lettering
R=Path(__file__).resolve().parents[1];O=R/'game/assets/v2/props';source=R/'data/geo/parks.geojson';features=json.loads(source.read_text())['features'];cells=[]
for i,f in enumerate(features):
 p=f['properties'];cells.append({'id':i,'label':p['name'],'owner':p.get('owner'),'uv_offset':[(i%8)/8,(i//8)/16],'uv_scale':[1/8,1/16]})
assert len({c['label'] for c in cells})==len(cells)==85
for variant in ['city','county']:
 color=(32,81,58) if variant=='city' else (35,65,51);im=Image.new('RGB',(4096,4096),color)
 for cell in cells:
  i=cell['id'];tile=Image.new('RGB',(512,256),color);d=ImageDraw.Draw(tile);d.rounded_rectangle((7,7,504,248),radius=10,outline=(230,231,207),width=3)
  # Original leaf emblem, matching the city's green park-sign vocabulary.
  d.ellipse((22,18,47,42),fill=(222,230,204));d.line((28,42,47,20),fill=color,width=2);lettering(tile,'CITY OF GREENVILLE' if variant=='city' else 'GREENVILLE COUNTY',(57,16,427,31),(235,237,219))
  lines=textwrap.wrap(cell['label'],26,break_long_words=False,break_on_hyphens=False);rowh=min(65,150//len(lines));start=61+(150-rowh*len(lines))//2
  for row,line in enumerate(lines):lettering(tile,line,(23,start+row*rowh,466,rowh-3),(245,243,218))
  lettering(tile,'PARKS & RECREATION',(28,221,456,23),(228,232,208));im.paste(tile,((i%8)*512,(i//8)*256))
 im.save(O/('park_names_atlas.png' if variant=='city' else 'park_names_county_atlas.png'))
spec={'schema_version':1,'atlas':'park_names_atlas.png','variants':{'city':'park_names_atlas.png','county':'park_names_county_atlas.png'},'size_px':[4096,4096],'grid':[8,16],'cell_uv_size':[.125,.0625],'uv_origin':'top-left glTF/Godot','source':str(source.relative_to(R)),'source_sha256':hashlib.sha256(source.read_bytes()).hexdigest(),'cells':cells,'name_to_cell':{c['label']:c['id'] for c in cells},'selection':'UV_selected = UV_default + selected.uv_offset - default.uv_offset. 2px cell-edge inset in mesh. City/county atlases have identical cell layout. Owner hint is copied from source; choose branding in the engine.'};(O/'park_names_atlas.json').write_text(json.dumps(spec,indent=2)+'\n');print('PARK_NAME_ATLASES_PASS',len(cells))
