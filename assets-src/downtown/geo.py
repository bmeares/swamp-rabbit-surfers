"""Georeference of the City of Greenville Downtown Design District SketchUp models -> game frame.

The .skp GeoReference dictionary (dumped by skpdump/skpdump.exe, SketchUp C API 14.1):
  Latitude/Longitude 34.848536715509, -82.406601905823 at the model origin; ModelTranslationX/Y
  = -(UTM 17N easting/northing of that origin) in inches; GeoReferenceNorthAngle 0.804 deg = the UTM grid
  convergence there. So model +X/+Y are UTM zone 17N (EPSG:32617) grid east/north, 1 unit = 1 inch
  (skpdump already writes metres), and model Z is elevation in metres (NAVD88; checked against the county
  base_elev_ft of the footprints, see verify in build_downtown.py).
Game frame (data/geo/frame.json): TM at the Liberty Bridge, X = east, Z = -north, Y = elevation - 275.5 m.
"""
import json, os
import numpy as np
from pyproj import Transformer

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
FRAME = json.load(open(os.path.join(ROOT, "data/geo/frame.json")))
GROUND_M = FRAME["origin"]["ground_m"]
UTM_T = Transformer.from_crs("EPSG:32617", FRAME["projection"], always_xy=True)
LL_T = Transformer.from_crs("EPSG:4326", FRAME["projection"], always_xy=True)


def origin_utm(info):
    g = info["attribute_dictionaries"]["GeoReference"]
    return -g["ModelTranslationX"] * 0.0254, -g["ModelTranslationY"] * 0.0254


def model_to_game(p, info):
    """p: (n, 3) model metres -> (n, 3) game X, Y, Z."""
    e0, n0 = origin_utm(info)
    e, n = UTM_T.transform(p[:, 0] + e0, p[:, 1] + n0)
    return np.stack([np.asarray(e), p[:, 2] - GROUND_M, -np.asarray(n)], 1)


def ll_to_game(lon, lat):
    e, n = LL_T.transform(lon, lat)
    return np.asarray(e), -np.asarray(n)
