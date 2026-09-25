"""Reproduce the original Greenlink-inspired bus PBR atlas."""
from pathlib import Path
import numpy as np
from PIL import Image
from surface_atlas import build
folder=Path(__file__).resolve().parents[1]/'game/assets/v2/vehicles'
build(folder,'greenlink_bus',overrides={'paint':(38,101,50),'white':(201,211,198),'cloth':(55,90,119),'glass':(39,62,72),'gold':(199,165,66)})
p=folder/'greenlink_bus_orm.png';a=np.array(Image.open(p));a[1024:1536,1024:1536,2]=0;Image.fromarray(a).save(p)
