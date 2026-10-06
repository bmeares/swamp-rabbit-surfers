#!/usr/bin/env python3
"""Rebuild data/activities/parks.json from data/geo/parks.geojson. Run after a re-export, then tools/check_content.py.
Major parks get hand-written blurbs (widely known facts only); the rest get a line built from their exported amenities."""
import json, re
from pathlib import Path

import os as _o, sys as _s; _s.path.insert(0, _o.path.join(_o.path.dirname(_o.path.abspath(__file__)), "..")); import srs_write_gate; srs_write_gate.require("data/activities/parks.json")  # b36: real data build only with --write (docs/TESTING.md)
ROOT = Path(__file__).resolve().parents[2]
K = lambda n: re.sub(r"[^A-Z0-9]", "", n.upper())  # normalized key: upper case, punctuation/space-insensitive

MAJOR = {  # key: any name or aka of the park -> (blurb <= 30 words, reward_hint override)
 "Falls Park": ("The Reedy River Falls in the heart of downtown, crossed by the curved Liberty Bridge, with gardens and overlooks on both banks.", "regional"),
 "Cleveland Park": ("Greenville's big riverside park: ball fields, picnic shelters and playgrounds, with the Swamp Rabbit Trail winding past the zoo along the Reedy.", "regional"),
 "Unity Park": ("Opened in 2022 along the Reedy, joining the land of the old Meadowbrook and Mayberry parks: Honor Tower, a splash pad, gardens and bridges.", "regional"),
 "Greenville Zoo": ("The city zoo, tucked inside Cleveland Park beside the Swamp Rabbit Trail.", "regional"),
 "Mayberry Park": ("Baseball and softball fields with picnic shelters, beside Unity Park on the Reedy.", None),
 "Trailblazer Park": ("Travelers Rest's trailside green, with an amphitheater and the town's farmers market right on the Swamp Rabbit Trail.", None),
 "Herdklotz Park": ("A county park with athletic fields, sand volleyball, a playground, a shelter and a walking trail.", None),
 "Timmons Park": ("A wooded city park with ball fields, tennis courts, a playground, a disc golf course and a short mountain bike trail.", None),
 "Paris Mountain State Park": ("Hiking and mountain biking trails, Lake Placid, and stonework built by the Civilian Conservation Corps in the 1930s.", None),
 "Lake Conestee Nature Park": ("Wetlands, woods and boardwalks along the Reedy south of the city, with walking and mountain bike trails.", None),
 "Linky Stone Park": ("A small children's garden beside the Reedy near downtown.", None),
 "Cancer Survivors Park": ("Gardens, a shelter and a boardwalk along the Reedy near downtown.", None),
 "McPherson Park": ("A classic city park near North Main with miniature golf, tennis, shuffleboard, a playground and picnic shelter.", None),
 "Shoeless Joe Jackson Memorial Park": ("Ball fields, a playground and a walking trail in a park named for Greenville's most famous ballplayer.", None),
 "Rock Quarry Garden @ Cleveland Park": ("A garden set in an old rock quarry inside Cleveland Park.", None),
}
PHRASE = [("PLAYGROUND", "a playground"), ("PALYGROUND", "a playground"), ("SHELTER", "picnic shelters"), ("BASKETBALL", "basketball"),
          ("BAKETBALL", "basketball"), ("BASEBALL", "ball fields"), ("SOFTBALL", "ball fields"), ("BALL FIELD", "ball fields"),
          ("ATHLETIC", "athletic fields"), ("SOCCER", "soccer fields"), ("TENNIS", "tennis courts"), ("PICKLEBALL", "pickleball"),
          ("DISC GOLF", "disc golf"), ("VOLLEYBALL", "sand volleyball"), ("WALKING TRAIL", "a walking trail"), ("WALKLING", "a walking trail"),
          ("MOUNTAIN BIK", "mountain bike trails"), ("HORSEBACK", "horseback riding"), ("HORSESHOE", "horseshoe pits"),
          ("SWIMMING", "a swimming pool"), ("WATERPARK", "a waterpark"), ("DOG PARK", "a dog park"), ("GYM", "a gym"),
          ("GARDEN", "gardens"), ("AMPHITHEATER", "an amphitheater"), ("KITCHEN", "a kitchen"), ("ACTIVITY", "activity rooms"),
          ("FITNESS", "a fitness room"), ("GRILL", "grills"), ("PICNIC AREA", "picnic areas")]
TEMPLATES = [
 "{name}: a patch of green and a bench with your name on it.",
 "{name}: shade, a breeze, and the sound of the neighborhood going by.",
 "{name}: a small park where the city slows down for a minute.",
 "{name}: grass, trees, and a good spot to sit and do nothing at all.",
 "{name}: a neighborhood green worth the detour.",
 "{name}: a pocket of quiet between the streets.",
 "{name}: somewhere to stretch your legs and refill your water bottle.",
 "{name}: a little park with big trees and room to breathe.",
 "{name}: kids' laughter, birdsong, and a shady place to rest.",
 "{name}: a small green square the neighbors keep an eye on.",
 "{name}: pause here. The trail will still be there.",
 "{name}: a friendly patch of grass on a friendly street.",
]

def blurb(n, a):
    t = []
    for k, p in PHRASE:
        if k in a.upper() and p not in t: t.append(p)
    if "ball fields" in t and "athletic fields" in t: t.remove("athletic fields")
    t = t[:5]
    if not t:
        if "GARDEN" in n.upper(): return f"{n}: planted beds and a quiet path, a pause between errands."
        if "CREEK" in n.upper(): return f"{n}: shade, moving water, and the sound of the creek over rocks."
        return None  # engine falls back to a template
    lst = t[0] if len(t) == 1 else ", ".join(t[:-1]) + " and " + t[-1]
    tail = "A neighborhood hub." if re.search(r"CENTER|GYM", n.upper()) else "Catch your breath under the trees."
    return f"{n}: {lst[0].upper() + lst[1:]}. {tail}"

major = {K(k): v for k, v in MAJOR.items()}
parks = {}
for f in sorted(json.loads((ROOT / "data/geo/parks.geojson").read_text())["features"], key=lambda f: -(f["properties"].get("area_ha") or 0)):
    p = f["properties"]; n = p["name"]
    if n in parks: continue  # largest polygon of a repeated name wins
    hit = next((major[K(x)] for x in [n] + (p.get("aka") or []) if K(x) in major), None)
    b, h = hit if hit else (blurb(n, p.get("amenities") or ""), None)
    parks[n] = dict(display_name=n, blurb=b, reward_hint=h or p.get("park_class"))
(ROOT / "data/activities/parks.json").write_text(json.dumps({"templates": TEMPLATES, "parks": parks}, indent=1, ensure_ascii=False) + "\n")
print(f"{len(parks)} parks, {sum(v['blurb'] is None for v in parks.values())} use templates")
