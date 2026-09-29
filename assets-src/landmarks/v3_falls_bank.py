"""Sample the game's 4 m DEM at the registered Liberty Bridge footprint.

The v2 Falls bank grid is centred 95 m north of the city trail bridge. This
module reads the same half-float heightmap as Terrain3D and computes the new
footprint's mean corner elevation, so the authored mesh meets real terrain.
"""
import json
import math
import struct
import zlib
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
META = json.loads((ROOT / "game/data/heightmap_4m.json").read_text())
HEIGHTS = zlib.decompress((ROOT / "game/data/heightmap_4m.bin").read_bytes())
COLS = META["cols"]
ROWS = META["rows"]
PX = META["px_m"]
X0 = META["top_left_x_m"]
Z0 = META["top_left_z_m"]
ANGLE = math.radians(-188.0)
C = math.cos(ANGLE)
S = math.sin(ANGLE)
ORIGIN = (0.0, 95.0)


def world(x, y):
    # Blender +Y is Godot -Z; the model heading is clockwise from north.
    z = -y
    return ORIGIN[0] + C*x + S*z, ORIGIN[1] - S*x + C*z


def _pixel(i, j):
    return struct.unpack_from("<e", HEIGHTS, 2*(j*COLS+i))[0]


def height(x, z):
    u = min(max((x-X0)/PX, 0.0), COLS-1.001)
    v = min(max((z-Z0)/PX, 0.0), ROWS-1.001)
    i, j = int(u), int(v)
    fu, fv = u-i, v-j
    return ((_pixel(i,j)*(1-fu)+_pixel(i+1,j)*fu)*(1-fv)
            +(_pixel(i,j+1)*(1-fu)+_pixel(i+1,j+1)*fu)*fv)


# Footprint coordinates in the generator's x / y frame.
MODEL_Y = sum(height(*world(x,y)) for x,y in
              [(-62,-40),(62,-40),(62,40),(-62,40)])/4.0


def sample(x, y):
    return height(*world(x,y))-MODEL_Y
