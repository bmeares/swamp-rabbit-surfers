"""Shared ambient-car paint, lights and paint-only mask; original material atlas."""
from pathlib import Path
from PIL import Image
import numpy as np
from surface_atlas import build
O=Path(__file__).resolve().parents[1]/'game/assets/v2/vehicles';build(O,'ambient_vehicle',overrides={'paint':(190,196,202),'white':(230,224,202),'glass':(31,48,58),'red':(180,32,25),'cloth':(56,58,62)})
e=np.zeros((2048,2048,3),dtype=np.uint8);e[512:1024,1536:2048]=[255,234,193];e[1536:2048,512:1024]=[235,20,9];e[1024:1536,1024:1536]=[190,91,12];Image.fromarray(e).save(O/'ambient_vehicle_emissive.png');m=np.zeros((2048,2048),dtype=np.uint8);m[:512,:512]=255;Image.fromarray(m).save(O/'ambient_vehicle_paint_mask.png')
print('AMBIENT_VEHICLE_TEXTURES_READY')
