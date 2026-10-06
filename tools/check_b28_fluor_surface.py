"""Check the serialized playing surface, including the depth-fighting regression."""
from pathlib import Path
import json
import sys

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "assets-src"))
from validate_assets import accessor, read_glb

path = ROOT / "game/assets/v2/landmarks/fluor_field.glb"
doc, buf = read_glb(path)

def triangles(name):
    node = next(n for n in doc["nodes"] if n.get("name") == name)
    for primitive in doc["meshes"][node["mesh"]]["primitives"]:
        points = accessor(doc, buf, primitive["attributes"]["POSITION"])
        indices = accessor(doc, buf, primitive["indices"])
        for i in range(0, len(indices), 3):
            yield [points[indices[i + j][0]] for j in range(3)]

def area(tri):
    a, b, c = tri
    return abs((b[0]-a[0])*(c[2]-a[2])-(b[2]-a[2])*(c[0]-a[0])) / 2

support = list(triangles("field-colonly"))
assert all(abs(p[1]) < 1e-7 for tri in support for p in tri), "support remains exactly Y=0"
turf = [tri for tri in triangles("playing_surface") if all(abs(p[1]) < 1e-7 for p in tri)]
assert turf, "serialized single-layer turf exists"
# Every turf triangle belongs to one clipped 2 m tile. A full-field underlying
# n-gon would fail this check even if its area were hidden under the visible tiles.
assert all(max(p[axis] for p in tri)-min(p[axis] for p in tri) <= 2.0001 for tri in turf for axis in [0, 2]), "no broad overlapping base under turf"
assert abs(sum(map(area, turf))-sum(map(area, support))) < .03, "turf covers the support footprint once"
assert not any(0 < p[1] < .002 for tri in triangles("playing_surface") for p in tri), "no 1 mm overlapping turf layer"
field_node = next(n for n in doc["nodes"] if n.get("name") == "playing_surface")
for primitive in doc["meshes"][field_node["mesh"]]["primitives"]:
    points = accessor(doc, buf, primitive["attributes"]["POSITION"])
    uv = accessor(doc, buf, primitive["attributes"]["TEXCOORD_0"])
    indices = accessor(doc, buf, primitive["indices"])
    for i in range(0, len(indices), 3):
        tri = [indices[i+j][0] for j in range(3)]
        if all(abs(points[j][1]) < 1e-7 for j in tri):
            assert len({uv[j] for j in tri}) == 1, "zero-derivative turf swatches prevent distant atlas mip bleed"
report = {"checks": 6, "status": "PASS", "turf_triangles": len(turf), "turf_area_m2": sum(map(area, turf)), "support_area_m2": sum(map(area, support))}
print(json.dumps(report, indent=2))
