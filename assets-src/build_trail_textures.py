"""Original trail materials and a deliberately schematic orientation map."""
from pathlib import Path
from PIL import Image,ImageDraw,ImageFont
import shutil,json
from surface_atlas import build
O=Path(__file__).resolve().parents[1]/'game/assets/v2'
for category in ['landmarks','props']:
 build(O/category,'trail_atlas',overrides={'paint':(48,88,67),'dark_paint':(73,51,40),'white':(174,170,155),'cloth':(115,118,109),'wood':(121,91,61),'red':(218,173,42)})
 im=Image.new('RGB',(2048,2048),'black');d=ImageDraw.Draw(im);d.rectangle((1024,1024,1535,1535),fill=(255,227,171));im.save(O/category/'trail_atlas_emissive.png')
for suffix in ['png','json']:shutil.copyfile(O/'props'/f'neighborhood_murals_atlas.{suffix}',O/'landmarks'/f'neighborhood_murals_atlas.{suffix}')
font='/usr/share/fonts/liberation-sans-fonts/LiberationSans-Regular.ttf';bold=font.replace('Regular','Bold')
im=Image.new('RGB',(1024,1536),(235,230,211));d=ImageDraw.Draw(im)
d.rectangle((0,0,1024,210),fill=(40,87,57));d.text((60,45),'SWAMP RABBIT',font=ImageFont.truetype(bold,85),fill='white');d.text((65,145),'TRAIL ORIENTATION',font=ImageFont.truetype(font,43),fill='white')
points=[(335,350),(410,535),(320,720),(435,905),(360,1110)]
d.line(points,fill=(55,114,64),width=22)
for (x,y),title,subtitle in zip(points,['TRAVELERS REST','FURMAN','SWAMP RABBIT CAFE','UNITY PARK','FALLS PARK'],['Main Street trailhead','Lake and campus','Food and rest stop','Commons / Reedy River','Downtown Greenville']):
 d.ellipse((x-15,y-15,x+15,y+15),fill=(40,69,54),outline='white',width=4)
 d.text((x+45,y-25),title,font=ImageFont.truetype(bold,28),fill=(30,60,40));d.text((x+45,y+15),subtitle,font=ImageFont.truetype(font,22),fill=(65,70,60))
d.text((65,1240),'SCHEMATIC • NOT TO SCALE',font=ImageFont.truetype(bold,33),fill=(40,75,48));d.text((65,1310),'Keep right  •  Pass with care',font=ImageFont.truetype(font,38),fill=(40,75,48));d.text((65,1380),'Share the trail',font=ImageFont.truetype(bold,42),fill=(40,75,48));im.save(O/'props'/'trailhead_map.png')
(O/'props'/'trailhead_map.json').write_text(json.dumps({'authorship':'Original illustrated orientation diagram, not an official navigation map','dimensions':[1024,1536],'north':'top','scale':'schematic'},indent=2)+'\n')
