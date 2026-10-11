#!/usr/bin/env python3
"""Read-only county pavement regression: valid polygons, retained islands, no overlaps."""
import json
from pathlib import Path
from shapely.geometry import Polygon
from shapely.strtree import STRtree
root = Path(__file__).resolve().parents[1]
lots = [x for x in json.loads((root / 'game/data/parking_lots.json').read_text()) if x['k'] == 'lot']
shapes = [Polygon(x['ring'], x.get('holes', [])) for x in lots]
assert len(lots) > 800 and sum(len(x.get('holes', [])) for x in lots) > 100
assert all(x.is_valid and x.area > 0 for x in shapes)
tree = STRtree(shapes)
overlap = 0.0
for i, shape in enumerate(shapes):
    for j in tree.query(shape):
        if j > i:
            overlap += shape.intersection(shapes[int(j)]).area
assert overlap < 1e-6, f'{overlap} m2 overlapping county pavement'
print(f'PARKING PASS {len(lots)} valid paved polygons; {sum(len(x.get("holes", [])) for x in lots)} islands; overlap {overlap:.9f} m2')
