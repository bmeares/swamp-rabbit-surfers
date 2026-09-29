"""Blank storefront sign slots and awning color cells, shared by all storefronts."""
from pathlib import Path
import json
from PIL import Image,ImageDraw
OUT=Path(__file__).resolve().parents[1]/'game/assets/v2/buildings'
COLORS=[('forest',(32,71,54)),('navy',(34,57,82)),('wine',(104,39,45)),('ochre',(155,107,38)),('teal',(32,97,99)),('charcoal',(55,58,54))]
def main():
 image=Image.new('RGB',(4096,4096),(18,25,23));emission=Image.new('RGB',image.size,0);draw=ImageDraw.Draw(image);cells=[]
 for index in range(30):
  x=index%4*1024;y=index//4*512;kind='sign' if index<24 else 'awning';uv=[x/4096,y/4096];size=[.25,.125]
  if kind=='sign':
   background=[(25,51,42),(35,48,67),(82,37,39),(67,54,35)][index%4];draw.rectangle((x,y,x+1023,y+511),fill=background)
   draw.rounded_rectangle((x+22,y+30,x+1002,y+482),radius=25,outline=(215,198,154),width=7)
   cells.append({'id':index,'kind':kind,'label':'','source_id':None,'uv_offset':uv,'uv_scale':size})
  else:
   label,color=COLORS[index-24];draw.rectangle((x,y,x+1023,y+511),fill=color)
   for stripe in range(24):
    if stripe%3==0:draw.rectangle((x+stripe*1024//24,y,x+(stripe+1)*1024//24-1,y+511),fill=(221,212,184))
   # Fine weave stays subtle; color is selectable independently of shop identity.
   for yy in range(y,y+512,5):
    for xx in range(x,x+1024,5):
     c=image.getpixel((xx,yy));draw.point((xx,yy),fill=tuple(max(0,k-12) for k in c))
   cells.append({'id':index,'kind':kind,'color':label,'uv_offset':uv,'uv_scale':size})
 image.save(OUT/'storefront_signs_atlas.png');emission.save(OUT/'storefront_signs_atlas_emissive.png')
 catalog={'schema_version':1,'atlas':'storefront_signs_atlas.png','emissive':'storefront_signs_atlas_emissive.png','size_px':[4096,4096],'cell_size_px':[1024,512],'uv_origin':'top-left (glTF/Godot imported UV convention)','cell_uv_size':[.25,.125],'mesh_default_cells':{'sign':0,'awning':24},'selection':'UV_selected = UV_default + selected.uv_offset - default.uv_offset. Use independent uniforms on sign and awning. No scale change; sign slots are blank until assigned a source-linked real business.','fictional':False,'cells':cells}
 (OUT/'storefront_signs_atlas.json').write_text(json.dumps(catalog,indent=2)+'\n')
if __name__=='__main__':main()
