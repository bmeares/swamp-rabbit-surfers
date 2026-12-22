#!/usr/bin/env python3
"""Validate data/npc, data/activities (incl. parks), data/neighborhoods and game/data/content/spots.json. Prints problems, then ALL OK or N PROBLEMS (exit 1).

b39 fixup: restored from tools/archive. data/ is the source osm_to_world.py copies into game/data/content, so it must
match the shipped copies (the shipped game data is the reference, docs/TESTING.md); the SYNC block below checks that.
b39 cast rules: quests are offered by the giver (the eight real people), never by a dialogue give_quest effect, and the
ambient NPCs keep their old trees minus the quest branches, so orphaned nodes are NOTEs, not problems."""
import json, re, sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
J = lambda p: json.loads((ROOT / p).read_text())
# Real local/public figures who must never appear as NPC names (statues and tips may mention historical ones).
DENY = ["max heller", "joe jackson", "charles townes", "joel poinsett", "vardry mcbee",
        "richard pearis", "jesse jackson", "lena bell", "benjamin perry"]
BAD = []
bad = BAD.append
NOTES = []

# b93: validate what ships (game/data/content, read by the game). The data/ copies are stale mirrors since 2.57; they are
# compared at the end as non-failing NOTEs, and the old data/ generators refuse --write until they match (srs_write_gate).
SHIP = lambda name: J(f"game/data/content/{name}.json")
npcs = SHIP("npcs"); dlg = SHIP("dialogue")
quests = SHIP("quests")["quests"]; rest = J("data/activities/restaurants.json")["restaurants"]  # all OSM rows (coverage below)
hams = SHIP("hammock_spots")["hammock_spots"]; tips = SHIP("tips")["tips"]
lm = {l["id"] for l in J("game/data/landmarks.json")}

def ids(rows, what):
    s = [r["id"] for r in rows]
    for d in {x for x in s if s.count(x) > 1}: bad(f"{what}: duplicate id {d}")
    return set(s)

N, Q, RS, H, T = ids(npcs["npcs"], "npc"), ids(quests, "quest"), ids(rest, "restaurant"), ids(hams, "hammock"), ids(tips, "tip")
PARKS = {"park:" + f["properties"]["name"] for f in J("data/geo/parks.geojson")["features"]}  # Park Finder zones
PLACES = lm | H | RS | PARKS | {"story:" + k for k in J("game/data/content/story_places.json")}

def place(p, where):
    if p is None or p.startswith(("wander:", "neighborhood:")): return
    if p not in PLACES: bad(f"{where}: unknown place {p}")

# Optional NPC look fields (else seeded from the id in game/content/content.gd); Codex NPC glb components.
FACES = ("oval", "round", "angular")
HAIRS = ("crop", "curls", "ponytail", "bob", "long", "bald", "cap", "bun", "afro")  # bun/afro: crowd.gd HAIR_F (b39 Tina)
OUTFITS = ("casual", "cycling", "hoodie", "business", "sundress", "uniform", "furman", "barista", "gardener", "trolley", "biketaxi", "runner")  # the NPC library outfits (docs/CHECKPOINT-npc.md)


def coord(r, where):
    if not (34.78 <= r["lat"] <= 34.98 and -82.50 <= r["lon"] <= -82.30): bad(f"{where}: {r['lat']},{r['lon']} outside bounds")
    if not isinstance(r.get("approx"), bool): bad(f"{where}: approx must be true/false")

for n in npcs["npcs"]:
    w = f"npc {n['id']}"
    if any(d in n["name"].lower() for d in DENY): bad(f"{w}: denylisted real name {n['name']}")
    if n["body_type"] not in npcs["body_types"]: bad(f"{w}: body_type {n['body_type']}")
    if n.get("sex") not in ("male", "female"): bad(f"{w}: sex must be male or female (picks the body glb)")
    for k, opts in (("face", FACES), ("hair", HAIRS), ("outfit_style", OUTFITS)):
        if k in n and n[k] not in opts: bad(f"{w}: {k} {n[k]} not in {opts}")
    if len(n["greetings"]) != 3: bad(f"{w}: needs 3 greetings")
    if n["dialogue_id"] not in dlg: bad(f"{w}: missing dialogue {n['dialogue_id']}")
    place(n["home"], w)
    for s in n["schedule"]:
        if not 0 <= s["start_hour"] < s["end_hour"] <= 24: bad(f"{w}: bad hours {s}")
        place(s["place"], w)

EFF = {"give_quest": Q, "teach": T, "give_bucks": None, "set_flag": None, "unlock": None, "remember": None}
for k, t in dlg.items():
    w, nodes = f"dialogue {k}", t["nodes"]
    if not 4 <= len(nodes) <= 12: bad(f"{w}: {len(nodes)} nodes (want 4..12)")
    if t["start"] not in nodes: bad(f"{w}: start {t['start']} missing")
    seen, todo = set(), [t["start"]]
    while todo:
        i = todo.pop()
        if i in seen or i not in nodes: continue
        seen.add(i); todo += [c["next"] for c in nodes[i]["choices"] if c["next"]]
    for i, nd in nodes.items():
        if len(nd["choices"]) > 3: bad(f"{w}.{i}: >3 choices")
        if i not in seen: NOTES.append(f"{w}.{i}: unreachable (b39 cut quest branch)")
        for c in nd["choices"]:
            if c["next"] and c["next"] not in nodes: bad(f"{w}.{i}: next {c['next']} missing")
        for e in nd["effects"]:
            kind, _, arg = e.partition(":")
            if kind not in EFF or not arg: bad(f"{w}.{i}: bad effect {e}")
            elif EFF[kind] is not None and arg not in EFF[kind]: bad(f"{w}.{i}: {e} does not resolve")
            elif kind == "give_bucks" and not arg.isdigit(): bad(f"{w}.{i}: {e} not an int")

given = {e.split(":", 1)[1] for t in dlg.values() for nd in t["nodes"].values() for e in nd["effects"] if e.startswith("give_quest:")}
for q in quests:
    w = f"quest {q['id']}"
    if q["giver"] not in N: bad(f"{w}: giver {q['giver']} unknown")
    if q["requires"] and q["requires"] not in Q: bad(f"{w}: requires {q['requires']} unknown")
    for required in q.get("requires_all", []):
        if required not in Q or required == q["id"]: bad(f"{w}: invalid requires_all {required}")
    for s in q["steps"]:
        ty = s["type"]
        for k in ("place", "near", "from", "to"):
            if k in s: place(s[k], w)
        if ty == "talk_to" and s["npc"] not in N: bad(f"{w}: npc {s['npc']} unknown")
        if ty == "eat_at" and s["business"] not in RS: bad(f"{w}: business {s['business']} unknown")
        if ty == "land_at" and s["place"] != "kgmu_downtown_airport": bad(f"{w}: land_at must be KGMU")
        if ty not in {"go_to", "talk_to", "photo", "ride_mode_distance", "deliver", "eat_at", "hang_hammock", "fly_through", "land_at", "service", "concert", "parade", "valet", "community_ride", "trail_network", "room_to_grow", "greenville_welcome", "district_finale"}:
            bad(f"{w}: step type {ty}")
arc = [q["unlock"] for q in quests if not q.get("story") and q["unlock"] in ("bike", "ebike", "jetpack", "plane")]
if arc != ["bike", "ebike", "jetpack", "plane"]: bad(f"main arc unlocks out of order: {arc}")

for r in rest:
    coord(r, f"restaurant {r['id']}")
    if len(r["menu"]) != 3 or r["price_tier"] not in (1, 2, 3): bad(f"restaurant {r['id']}: menu/tier")
    if not isinstance(r.get("generic"), bool) or not (r.get("blurb") is None or isinstance(r["blurb"], str)): bad(f"restaurant {r['id']}: blurb/generic")
    for m in r["menu"]:
        if m["buff"]["stat"] not in ("stamina", "speed"): bad(f"restaurant {r['id']}: buff {m['buff']}")
        if not 2 <= m["price"] <= 32: bad(f"restaurant {r['id']}: price {m['price']}")
osm = {r.get("osm") for r in rest}
for f in J("data/geo/restaurants.geojson")["features"]:
    if f["properties"].get("osm") not in osm: bad(f"restaurant {f['properties']['name']}: no entry (run tools/content/build_restaurants.py)")
for h in hams:
    coord(h, f"hammock {h['id']}"); place(h["near"], f"hammock {h['id']}")

ARCH = {"craftsman", "shotgun", "ranch", "victorian", "foursquare", "tudor_cottage", "colonial", "cape_cod", "split_level",
        "mill_cottage", "brick_warehouse", "storefront", "townhouse_row", "mixed_use"}
TREE = {"willow_oak", "red_maple", "southern_magnolia", "loblolly_pine", "crepe_myrtle", "dogwood"}
hoods = SHIP("profiles")
geo = {f["properties"]["name"].upper() for f in J("data/geo/boundaries.geojson")["features"] if f["properties"]["kind"] == "neighborhood"}
ICONIC = {"HAMPTON-PINCKNEY", "NORTH MAIN", "OVERBROOK", "AUGUSTA ROAD", "ALTA VISTA", "PETTIGRU", "EARLE STREET", "SANS SOUCI",
          "DUNEAN", "JUDSON", "WOODSIDE", "BRANDON", "POE MILL", "MONAGHAN", "VILLAGE OF WEST GREENVILLE", "DOWNTOWN",
          "TRAVELERS REST", "FURMAN", "PARIS MOUNTAIN", "CLEVELAND FOREST", "CLEVELAND PARK", "VERDAE",
          "HOLLINGSWORTH PARK", "BOTANY WOODS", "GOWER ESTATES", "PARKINS MILL", "CHANTICLEER", "EASTOVER", "PARK AVENUE",
          "CROFTSTONE", "MONTEBELLO", "CHERRYDALE", "GREEN VALLEY", "BEREA", "WELCOME", "MILLS MILL", "AMERICAN SPINNING"}
NK = lambda n: re.sub(r"[^A-Z0-9]", "", n.upper())  # profile lookup: key or any aka, upper case, punctuation-insensitive
known = {NK(k) for k in hoods} | {NK(a) for h in hoods.values() for a in h.get("aka", [])}
want = geo | ICONIC | {f["properties"]["iconic"] for f in J("data/geo/neighborhoods.geojson")["features"] if f["properties"].get("iconic")}
want |= {f["properties"]["name"] for f in J("data/geo/neighborhoods_manual.geojson")["features"]}
for k in sorted(n for n in want if NK(n) not in known): bad(f"neighborhood {k}: missing profile")
def weights(d, allowed, w):
    if set(d) - allowed: bad(f"{w}: unknown keys {set(d) - allowed}")
    if abs(sum(d.values()) - 1) > 0.001 or min(d.values()) < 0: bad(f"{w}: weights sum {sum(d.values()):.3f}")
for k, h in hoods.items():
    w = f"neighborhood {k}"
    if k != k.upper(): bad(f"{w}: key must be upper case")
    weights(h["architecture_mix"], ARCH, w + " architecture_mix"); weights(h["canopy"]["species"], TREE, w + " canopy")
    if h["canopy"]["density"] not in ("low", "medium", "high") or h["canopy"]["age"] not in ("young", "medium", "mature"): bad(f"{w}: canopy enum")
    if h["sidewalks"] not in ("both", "one", "none") or h["lamp"] not in ("main_st", "cobra", "none"): bad(f"{w}: sidewalks/lamp enum")
    if not isinstance(h["street_trees_in_verge"], bool) or not isinstance(h["entry_sign"], bool): bad(f"{w}: bool fields")
    if h["church_count_hint"] not in (0, 1, 2, 3): bad(f"{w}: church_count_hint")
    if not (0 <= h["lot_setback_m"] <= 50 and 3 <= h["typical_lot_width_m"] <= 60): bad(f"{w}: lot dims")
    if len(h["banner"]) != 2 or len(h["resident_lines"]) != 3: bad(f"{w}: banner 2 lines, resident_lines 3")
    for p in h["notable_places"]:  # snake_case means an id and must resolve; anything else is a free-text name
        if re.fullmatch(r"[a-z0-9_]+", p): place(p, w)

pk = SHIP("parks"); pnames = [f["properties"].get("name") for f in J("data/geo/parks.geojson")["features"]]
missing = sorted({n for n in pnames if n} - pk["parks"].keys())
if len(pk["templates"]) < 12 or any("{name}" not in t for t in pk["templates"]): bad("parks: need 12 templates with {name}")
for n in missing: bad(f"park {n}: no entry (run tools/content/build_parks.py)")
for n, e in pk["parks"].items():
    if e["reward_hint"] not in (None, "pocket", "neighborhood", "community", "regional"): bad(f"park {n}: reward_hint")
    if not e["display_name"]: bad(f"park {n}: display_name")
for b in [e["blurb"] for e in pk["parks"].values() if e["blurb"]] + [t.replace("{name}", "Some Park") for t in pk["templates"]]:
    if len(b.split()) > 30: bad(f"parks: blurb over 30 words: {b[:50]}")

# lore cards, events, pedicab/trolley lines
lore = SHIP("lore"); LK = {"landmark": lm, "neighborhood": set(hoods), "park": set(pk["parks"])}
ids(lore["cards"], "lore")
if not 60 <= len(lore["cards"]) <= 100: bad(f"lore: {len(lore['cards'])} cards (want 60..100)")
for c in lore["cards"]:
    w = f"lore {c['id']}"
    if c["kind"] not in LK or c["key"] not in LK[c["kind"]]: bad(f"{w}: key {c['kind']}:{c['key']} does not resolve")
    if len(c["detail"].split()) > 60: bad(f"{w}: detail over 60 words")
    if c["source_note"] not in lore["source_notes"]: bad(f"{w}: source_note {c['source_note']}")
    if not c["title"] or not c["one_liner"]: bad(f"{w}: title/one_liner")
ev = SHIP("events_content")["events"]; ids(ev, "event")
_sea = {x["id"]: x for x in J("game/events/seasonal.json")["events"]}
for e_id in ("saturday_market", "artisphere", "fall_for_greenville", "christmas_parade"):
    if len(_sea.get(e_id, {}).get("activities", [])) != 1: bad(f"event {e_id}: want exactly one seasonal.json activity")
for e_id in ("saturday_market", "artisphere", "jazz_fest", "drive_game_night", "fall_for_greenville", "ice_on_main", "christmas_parade", "holiday_lights", "new_year_fireworks"):
    if e_id not in {e["id"] for e in ev}: bad(f"event {e_id}: missing")
for e in ev:
    w = f"event {e['id']}"
    if not e["when"]["months"] or not all(1 <= m <= 12 for m in e["when"]["months"]) or not e["when"].get("rule"): bad(f"{w}: when")
    if len(e["blurb"].split()) > 30: bad(f"{w}: blurb over 30 words")
    # b40 EVENTS: the street festivals' one calm activity lives in game/events/seasonal.json; their events_content rows have none
    ONE_ACT = ("saturday_market", "artisphere", "fall_for_greenville", "christmas_parade")
    if len(e["npc_lines"]) != 3 or len(e["activities"]) != (0 if e["id"] in ONE_ACT else 2): bad(f"{w}: 3 npc_lines and {0 if e['id'] in ONE_ACT else 2} activities")
    place(e["place"], w)
    for a in e["activities"]:
        if not isinstance(a.get("reward_bucks"), int): bad(f"{w}: activity reward")
        for k in ("place", "from", "to"):
            if k in a: place(a[k], w)
        if "business" in a and a["business"] not in RS: bad(f"{w}: business {a['business']} unknown")
rides = SHIP("rides")
if len(rides["pedicab"]["drivers"]) != 6: bad("rides: want 6 pedicab drivers")
for d in rides["pedicab"]["drivers"]:
    if d["npc"] not in N or len(d["pickup"]) != 3 or len(d["dropoff"]) != 3: bad(f"rides: driver {d['npc']}")
# what Ray says when she gets on and off is with everybody's words now (crowd/ride_talk.gd)
_ray = SHIP("neighbor_lines")["people"][rides["trolley"]["npc"]] if rides["trolley"]["npc"] in N else {}
if not rides["trolley"]["stop_calls"] or not all(_ray.get(k) for k in ("pickup", "dropoff")): bad("rides: trolley")

# hidden spots (game/data/content/spots.json, interact/spots.gd): 9 real places, x/z = the TM projection of lat/lon
# (data/geo/frame.json), a radius, a height band, a hint, two sentences of lore, a postcard frame reward.
spots = J("game/data/content/spots.json")
HEX = re.compile(r"#[0-9A-Fa-f]{6}")
def frame_ok(f, w):
    if f.get("kind") != "frame" or not re.fullmatch(r"[a-z0-9_]+", f.get("id", "")) or not f.get("name"): bad(f"{w}: frame kind/id/name")
    for k in ("border", "rule", "ink"):
        if not HEX.fullmatch(str(f.get(k, ""))): bad(f"{w}: frame {k} {f.get(k)} not #rrggbb")
frame_ok(spots["default_frame"], "spots default_frame")
try:
    from pyproj import Transformer
    fr = J("data/geo/frame.json")
    _tm = Transformer.from_crs("EPSG:4326", fr["projection"], always_xy=True)
    proj, tol = (lambda lat, lon: (lambda e, n: (e, -n))(*_tm.transform(lon, lat))), 1.0
except ImportError:  # the approx formula from frame.json: up to ~54 m off at the corners, a few m downtown
    import math
    proj, tol = (lambda lat, lon: ((lon + 82.40113) * 111320 * math.cos(math.radians(34.84545)), -(lat - 34.84545) * 110574)), 60.0
SI = ids(spots["spots"], "spot")
if len(SI) != 9: bad(f"spots: {len(SI)} (want 9)")
if len({s["reward"]["id"] for s in spots["spots"]} | {spots["default_frame"]["id"]}) != len(SI) + 1: bad("spots: frame ids must be unique")
for s in spots["spots"]:
    w = f"spot {s['id']}"
    if not (34.78 <= s["lat"] <= 34.98 and -82.50 <= s["lon"] <= -82.30): bad(f"{w}: {s['lat']},{s['lon']} outside bounds")
    x, z = proj(s["lat"], s["lon"])
    if abs(x - s["x"]) > tol or abs(z - s["z"]) > tol: bad(f"{w}: x/z {s['x']},{s['z']} != projected {x:.1f},{z:.1f}")
    if not 3 <= s["radius_m"] <= 60: bad(f"{w}: radius_m {s['radius_m']}")
    lo, hi = s["above_ground_m"]
    if not (-5 <= lo < hi <= 80): bad(f"{w}: above_ground_m {s['above_ground_m']}")
    if not s["name"] or not s["place"] or not s["hint"]: bad(f"{w}: name/place/hint")
    if len(re.findall(r"[.!?](?:\s|$)", s["lore"].strip())) != 2: bad(f"{w}: lore must be two sentences")
    if len(s["lore"].split()) > 50: bad(f"{w}: lore over 50 words")
    frame_ok(s["reward"], w)

counts = dict(npcs=len(N), dialogue=len(dlg), quests=len(Q), restaurants=len(RS), hammocks=len(H), tips=len(T), neighborhoods=len(hoods), parks=len(pk["parks"]), lore=len(lore["cards"]), events=len(ev), spots=len(SI))
for k, want in dict(npcs=57, quests=45, hammocks=12, tips=40).items():  # 2.61.x: the trail chapter is one quest (q_community_ride merged into q_ty_trail_connections).
    if counts[k] != want: bad(f"{k}: {counts[k]} (want {want})")
# The data/ mirrors vs the shipped game/data/content files (osm_to_world.py CONTENT list plus the b35/b36 extras). b93:
# the shipped files are the source of truth and the mirrors have been stale since 2.57, so a difference is a NOTE, not a
# problem; tools/srs_write_gate.py stops the data/ generators from writing while any of these differ.
# restaurants.json is the exception: the game copy is the v3 focus-area subset (65ca384), every entry identical.
SAME_BYTES = ["npc/npcs", "npc/dialogue", "npc/friends", "activities/quests", "activities/cutscenes", "activities/lore", "activities/photo_requests", "activities/home_mail"]
SAME_JSON = ["activities/hammock_spots", "activities/tips", "activities/parks", "neighborhoods/profiles", "events/events", "events/events_content", "npc/rides"]
for p in SAME_BYTES + SAME_JSON:
    a, b = ROOT / "data" / (p + ".json"), ROOT / "game/data/content" / (p.split("/")[1] + ".json")
    if p in SAME_BYTES and a.read_bytes() != b.read_bytes(): NOTES.append(f"stale mirror (not shipped): data/{p}.json is not byte-identical to {b.relative_to(ROOT)}")
    elif p in SAME_JSON and J(a.relative_to(ROOT)) != J(b.relative_to(ROOT)): NOTES.append(f"stale mirror (not shipped): data/{p}.json differs from {b.relative_to(ROOT)}")
# b40 STORYTEXT: the story builds to the real Fall for Greenville; the old fictional "Community Opening" stays gone.
for f in sorted((ROOT / "game/data/content").glob("*.json")) + [ROOT / "game/content/content.gd"]:
    if "community opening" in f.read_text().lower().replace("-", " "): bad(f"story: {f.relative_to(ROOT)} still says 'Community Opening' (it is Fall for Greenville)")
grest = {r["id"]: r for r in J("data/activities/restaurants.json")["restaurants"]}
for r in J("game/data/content/restaurants.json")["restaurants"]:
    if grest.get(r["id"]) != r: bad(f"sync: game restaurant {r['id']} differs from data/activities/restaurants.json")
print(*(f"NOTE {n}" for n in NOTES), sep="\n") if NOTES else None
print(*BAD, sep="\n") if BAD else None
print(counts)
print("ALL OK" if not BAD else f"{len(BAD)} PROBLEMS")
sys.exit(1 if BAD else 0)
