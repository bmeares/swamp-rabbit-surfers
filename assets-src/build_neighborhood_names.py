"""Canonical profile-key -> selectable sign atlas; original monument typography."""
from pathlib import Path
import json,hashlib,textwrap
from PIL import Image,ImageDraw
from build_neighborhood_art import lettering
R=Path(__file__).resolve().parents[1];O=R/'game/assets/v2/props';source=R/'data/neighborhoods/profiles.json';profiles=json.loads(source.read_text());items=[(k,v['display_name']) for k,v in profiles.items() if v['display_name']!='Cleveland Park'];im=Image.new('RGB',(4096,4096),(29,59,45));cells=[]
for i,(key,label) in enumerate(items):
 tile=Image.new('RGB',(1024,256),(29,59,45));d=ImageDraw.Draw(tile);d.rounded_rectangle((14,12,1009,243),radius=12,outline=(207,196,152),width=4);lines=textwrap.wrap(label,22,break_long_words=False,break_on_hyphens=False)
 if len(lines)==1:lettering(tile,label,(40,55,944,146),(238,228,195))
 else:
  for row,line in enumerate(lines):lettering(tile,line,(40,24+row*104,944,96),(238,228,195))
 x=i%4*1024;y=i//4*256;im.paste(tile,(x,y));cells.append({'id':i,'profile_key':key,'label':label,'uv_offset':[x/4096,y/4096],'uv_scale':[.25,.0625]})
im.save(O/'neighborhood_names_atlas.png');spec={'schema_version':1,'atlas':'neighborhood_names_atlas.png','size_px':[4096,4096],'grid':[4,16],'cell_uv_size':[.25,.0625],'uv_origin':'top-left glTF/Godot','source':str(source.relative_to(R)),'source_sha256':hashlib.sha256(source.read_bytes()).hexdigest(),'excluded_profiles':['CLEVELAND PARK'],'selection':'UV_selected = UV_default + selected.uv_offset - default.uv_offset; default cell0, 2px inset. Map profile_key directly to id.','cells':cells,'profile_key_to_cell':{c['profile_key']:c['id'] for c in cells}};(O/'neighborhood_names_atlas.json').write_text(json.dumps(spec,indent=2)+'\n');print('NEIGHBORHOOD_NAMES',len(cells))
