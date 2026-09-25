"""Original shared street furniture materials with isolated lamp/screen emission."""
from pathlib import Path
import sys,shutil,numpy as np
from PIL import Image
sys.path.insert(0,str(Path(__file__).resolve().parent))
from surface_atlas import build
OUT=Path(__file__).resolve().parents[1]/'game/assets/v2/props'
NAMES=['lamp_post_main_st','lamp_post_main_st_lod1','lamp_post_cobra','lamp_post_cobra_lod1','bench','bike_rack','trail_sign','mile_marker','picnic_table','food_truck','market_tent','bcycle_station','bcycle_bike','trail_counter']
def main():
 palette={'paint':(30,59,49),'dark_paint':(38,64,55),'rubber':(24,28,27),'steel':(117,128,123),'chrome':(205,211,201),'skin':(191,185,167),'hair':(43,96,40),'white':(231,225,204),'cloth':(64,104,124),'pants':(34,51,60),'gold':(250,218,151),'glass':(71,116,123),'leather':(90,62,40),'red':(203,88,128),'wood':(143,99,53),'black':(17,23,22)}
 build(OUT,'street_prop_atlas',2048,palette);e=np.zeros((2048,2048,3),np.uint8);e[1024:1536,1024:1536]=[252,218,159];e[1024:1536,1536:2048]=[10,26,28];Image.fromarray(e).save(OUT/'street_prop_atlas_emissive.png')
 # Lamps are dielectric glass/LED lenses even though the shared region was named gold.
 p=OUT/'street_prop_atlas_orm.png';a=np.array(Image.open(p));a[1024:1536,1024:1536]=[255,95,0];Image.fromarray(a).save(p)
 for name in NAMES:
  for suffix in ['albedo','normal','orm','emissive']:shutil.copyfile(OUT/f'street_prop_atlas_{suffix}.png',OUT/f'{name}_{suffix}.png')
 cool=e.copy();cool[1024:1536,1024:1536]=[255,228,206];Image.fromarray(cool).save(OUT/'cobra_emissive.png')
 for name in ['lamp_post_cobra','lamp_post_cobra_lod1']:shutil.copyfile(OUT/'cobra_emissive.png',OUT/f'{name}_emissive.png')
if __name__=='__main__':main()
