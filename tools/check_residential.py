"""Offline geometry and source checks. Run python3 tools/check_residential.py."""
import json
import math
import unittest

import numpy as np
import shapely as s
from pyproj import Transformer

import bake_residential as homes


class ResidentialSurvey(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.catalog = {m['name']: m for m in json.loads(homes.CATALOG.read_text())['modules']}
        cls.lots = homes.read('content/residential')
        tr = Transformer.from_crs('EPSG:4326', json.loads((homes.GEO / 'frame.json').read_text())['projection'],
                                  always_xy=True)

        def project(x, y):
            east, north = tr.transform(x, y)
            return east, -north

        cls.project = staticmethod(project)

    def test_east_eighth(self):
        road = s.union_all([s.LineString(r['pts']) for r in homes.read('world')['roads']
                            if r['name'] == 'East 8th Street'])
        # Independent count, including the three homes beyond the focus edge.
        survey, _ = homes.projected('buildings', self.project, lambda p: p.get('feat_code') == 812)
        survey = survey[(s.distance(road, s.centroid(survey)) <= 25) & (s.area(survey) >= 45)]
        self.assertEqual(len(survey), 35)
        centers = s.points([r[1:3] for r in self.lots['WOODSIDE']])
        hits, lots = s.STRtree(centers).query(survey, predicate='covers')
        self.assertEqual(len(set(hits)), 35)
        self.assertEqual(len(set(lots)), 35)

    def test_final_envelopes(self):
        # Reconstruct the engine's -Z fronts and catalog roof/stair extents.
        outlines = []
        ids = set()
        for rows in self.lots.values():
            for name, x, z, angle, sx, sz, walk in rows:
                self.assertTrue(.7 <= sx <= 1.16 and .7 <= sz <= 1.16)
                self.assertTrue(walk == 0 or 1.8 <= walk <= 16)
                ids.add((round(10*x), round(10*z)))
                lo, hi = self.catalog[name]['visual_bounds_godot_m']
                f = np.array([math.cos(angle), math.sin(angle)])
                r = np.array([-f[1], f[0]])
                outlines.append(s.Polygon([[x, z] + r * sx * a[0] - f * sz * b[2]
                                           for a, b in [(lo, lo), (lo, hi), (hi, hi), (hi, lo)]]))
        self.assertEqual(len(outlines), len(ids))
        tree = s.STRtree(outlines)
        a, b = tree.query(outlines, predicate='intersects')
        self.assertTrue(np.all(a == b))
        self.assertEqual(tree.query(homes.COMMUNITY, predicate='intersects').size, 0)
        lines = [s.LineString(r) for r in homes.read('world')['trail'] if len(r) >= 2]
        self.assertEqual(tree.query(lines, predicate='dwithin', distance=4).size, 0)

    def test_approach_stops_at_sidewalk(self):
        # The centerline misses this walk. One edge of the rendered flags hits it.
        row = ['house_mill_cottage', 0, 0, 0, 1, 1, 14]
        tree = s.STRtree([s.box(12, .65, 13, 6), s.box(18, -3, 19, 3)])
        length = homes.walk_length(row, self.catalog, tree)
        self.assertAlmostEqual(length, 4.6, delta=.11)

    def test_profile_precedence(self):
        places = homes.read('places')
        district = homes.neighborhood_index(places, self.project)
        self.assertEqual(district(s.Point(835, -1870)), 'EARLE STREET')
        self.assertEqual(district(s.Point(-2100, -1399)), 'WOODSIDE')
        for key in ('HOLLINGSWORTH PARK', 'UNION BLEACHERY', 'NICHOLTOWN'):
            self.assertGreaterEqual(len({row[0].removesuffix('_alt') for row in self.lots[key]}), 3)


if __name__ == '__main__':
    unittest.main()
