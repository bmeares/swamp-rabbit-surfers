"""Where the shops stand: at the restaurant's real place along the street, the front parallel to it behind the sidewalk, clear of
crossing streets, the trail, houses and each other. Writes game/assets/v3/north/north_shops.json (centre of the front, turn, order board).

    python3 assets-src/december24/north/place_shops.py
"""
import json, math
from shapely import LineString, Point, Polygon, affinity, box
from shops import SHOPS, OUT, ROOT

FRONT = 13.2          # from the middle of the 13 m street: kerb, trees, sidewalk, then a step and a bench
IDS = {"shop_pink_mamas": "pink_mamas_ice_cream", "shop_topsoil": "topsoil_restaurant", "shop_brewery": "swamp_rabbit_brewery_and_taproom", "shop_shortfields": "shortfields",
       "shop_tandem": "tandem_creperie_and_coffeehouse", "shop_sidewall": "sidewall_pizza", "shop_whistle": "the_whistle_stop_at_the_american_cafe",
       "shop_tipsy": "tipsy_taco_3", "shop_treehouse": "treehouse_cafe_studio", "shop_farmhouse": "farmhouse_tacos"}
w = json.load(open(ROOT/"game/data/world.json"))
rest = json.load(open(ROOT/"game/data/content/restaurants.json")); rest = rest["restaurants"] if isinstance(rest, dict) else rest
by = {r["id"]: r["name"] for r in rest}
real = json.load(open(ROOT/"game/data/places.json"))["restaurants"]
near = lambda pts: any(math.dist(p[:2], (-3780, -13400)) < 700 for p in pts)          # noqa: E731
roads = [r for r in w["roads"] if near(r["pts"])]
main = [r for r in roads if "Main Street" in r.get("name", "")]
other = [(r, LineString([p[:2] for p in r["pts"]]).buffer({"tertiary": 5.5, "secondary": 6.5, "primary": 7}.get(r["class"], 4.6)+1.5)) for r in roads if r not in main and len(r["pts"]) > 1]
trails = [LineString([p[:2] for p in t]).buffer(5) for t in (w["trail"] if isinstance(w["trail"][0][0], list) else [w["trail"]]) if len(t) > 1 and near(t)]
houses = []
for l in open(ROOT/"game/data/buildings.json"):
    if l.strip():
        p = json.loads(l)["pts"]
        if near(p):
            houses.append(Polygon(p).buffer(1))
rows, taken = [], []
for name, d in SHOPS.items():
    rid = IDS[name]
    if rid not in by:
        print("NO ID", rid, [i for i in by if rid.split("_")[0] in i]); continue
    p = Point(real[rid])
    road = min(main, key=lambda r: LineString([q[:2] for q in r["pts"]]).distance(p))
    line = LineString([q[:2] for q in road["pts"]])
    s0 = line.project(p)
    done = False
    for k in range(0, 160):
        s = s0+(k+1)//2*(1 if k % 2 else -1)*.5
        if not 1 < s < line.length-1:
            continue
        a, b = line.interpolate(max(0, s-5)), line.interpolate(min(line.length, s+5))
        t = ((b.x-a.x), (b.y-a.y)); l = math.hypot(*t); t = (t[0]/l, t[1]/l)
        c = line.interpolate(s)
        side = 1 if (p.x-c.x)*-t[1]+(p.y-c.y)*t[0] > 0 else -1
        n = (-t[1]*side, t[0]*side)                 # away from the street
        at = (c.x+n[0]*FRONT, c.y+n[1]*FRONT)
        yaw = math.atan2(-n[0], -n[1])              # +z looks at the street
        cy, sy = math.cos(yaw), math.sin(yaw)
        W, deep = d["wide"]/2, d.get("deep", 7.5)

        def world(x, z):
            return (at[0]+cy*x+sy*z, at[1]-sy*x+cy*z)
        foot = Polygon([world(-W-.3, 1.2), world(W+.3, 1.2), world(W+.3, -deep-.6), world(-W-.3, -deep-.6)])
        street = min(LineString([q[:2] for q in r["pts"]]).distance(foot) for r in main)
        if street < 11.0 or any(o.intersects(foot) for _, o in other) or any(o.intersects(foot) for o in trails+houses) or any(q.buffer(.7).intersects(foot) for q in taken):
            continue
        door = d.get("door_at", 0.)*W
        order = world(door-1.55, 1.55)
        rows.append({"model": name, "id": rid, "x": round(at[0], 2), "z": round(at[1], 2), "yaw": round(yaw, 4), "wide": d["wide"], "deep": deep,
                     "order": [round(order[0], 2), round(order[1], 2), round(yaw, 3)], "ring": [[round(v, 2) for v in q] for q in list(foot.exterior.coords)[:4]]})
        taken.append(foot); done = True
        print(name, "moved along the street", round(s-s0, 1), "m; from its mapped point", round(p.distance(Point(at)), 1), "m")
        break
    if not done:
        print("NO ROOM", name, rid)
(OUT/"north_shops.json").write_text(json.dumps({"shops": rows}, indent=1)+"\n")
