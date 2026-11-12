#!/usr/bin/env python3
"""Idempotent b30: replace the seven tabletop layout puzzles with in-world games.

hop    floating platform climbs on foot (content/mission_arena.gd)
tricks a ramp park on wheels with spins, grabs, combos and R-E-E-D-Y letters
build  carry real props onto a ground grid; same solver-checked rules as the layouts

Quest IDs, step counts and step order are unchanged, so saves keep their place.
"""
import json
import math
from pathlib import Path

import os as _o, sys as _s; _s.path.insert(0, _o.path.join(_o.path.dirname(_o.path.abspath(__file__)), ".")); import srs_write_gate; srs_write_gate.require("data/activities + data/npc + game/data/content json", mirrors=True)  # b36: real data build only with --write (docs/TESTING.md)
ROOT = Path(__file__).resolve().parents[1]
def read(path): return json.loads((ROOT / path).read_text())
def write(path, value): (ROOT / path).write_text(json.dumps(value, indent=2, ensure_ascii=False) + "\n")

raw = read("game/data/content/quests.json")
quests = {q["id"]: q for q in raw["quests"]}
dialogue = read("game/data/content/dialogue.json")
npcs = read("game/data/content/npcs.json")

def spiral(n, radius, step_deg, rise, size=2.1, start_deg=0.0, bob=(), y0=0.35):
    """Platforms [x, y, z, sx, sz(, "bob")] climbing around the centre. Centre-to-centre
    chords stay under 3.6 m and rises under 0.7 m: a walking jump clears 1.2 m."""
    out, y = [], y0
    for i in range(n):
        a = math.radians(start_deg + i * step_deg)
        if i: y += 0.3 if (i in bob or i - 1 in bob) else rise
        p = [round(math.sin(a) * radius, 2), round(y, 2), round(-math.cos(a) * radius, 2), size, size]
        if i in bob: p.append("bob")
        out.append(p)
    return out

def hop(place, label, course, collect_at, names, *, item, item_name, style, brief, offset=(0, 0), extra=None):
    collect = [[course[i][0], course[i][1], course[i][2], names[k]] for k, i in enumerate(collect_at)]
    spec = dict(type="service", activity="hop", place=place, label=label, mode="walk", offset=list(offset), yaw_deg=0,
                radius=30, style=style, item=item, item_name=item_name, course=course, collect=collect, brief=brief,
                begin="Start the climb")
    spec.update(extra or {})
    return spec

def tricks(place, label, *, target, silver, gold, brief, offset=(0, 0), yaw=0, time_limit=90, extra=None):
    # Four kickers on the pad's edges all launch toward the middle, so every flight
    # lands on the pad. Letters hang on the flight lines; the last sits at the centre.
    ramps = [[0, 10, 0, 3.2, 1.0, 2.8], [0, -10, 180, 3.2, 1.0, 2.8], [10, 0, 90, 3.2, 1.0, 2.8], [-10, 0, -90, 3.2, 1.0, 2.8]]
    letters = [[0, 3.0, 2.5], [0, 3.0, -2.5], [2.5, 3.0, 0], [-2.5, 3.0, 0], [4, 1.3, 4]]
    spec = dict(type="service", activity="tricks", place=place, label=label, mode="bike", offset=list(offset), yaw_deg=yaw,
                radius=20, pad=[26, 26], time_limit=time_limit, target=target, silver=silver, gold=gold, word="REEDY",
                ramps=ramps, letters=letters, brief=brief, begin="Drop in")
    spec.update(extra or {})
    return spec

def build(old, label, *, brief, offset=(0, 0), yaw=0, cell=2.6, done_note, blocked_label="Keep clear"):
    spec = dict(type="service", activity="build", place=old["place"], label=label, mode="walk", offset=list(offset), yaw_deg=yaw,
                radius=24, cell=cell, width=old["width"], height=old["height"], entry=old["entry"], exit=old["exit"],
                blocked=old["blocked"], reserved=old.get("reserved", []), blocked_label=blocked_label, pieces=old["pieces"],
                rules=old["rules"], brief=brief, done_note=done_note, begin="Start building")
    return spec

# 1. Shannon: the runaway tour pennants (Falls Park, by Liberty Bridge)
q = quests["q_shannon_tour"]
assert q["steps"][1]["activity"] in ("layout", "hop")
q["steps"][1] = hop("story:tour_bridge", "Catch the runaway tour pennants",
    spiral(12, 4.6, 42, 0.6, bob=(6,)), [3, 7, 11], ["Green pennant!", "Blue pennant!", "The tour flag!"],
    item="pennant", item_name="pennants", style="balloon", offset=(-10, 26),
    brief="A gust lifted the welcome group's pennants onto the festival's floating balloon stones. Hop up the spiral and bring all three back before the group crosses the bridge.",
    extra=dict(done_note="Pennants back! The group can find you on the bridge", done_pop="All pennants caught!"))
q["description"] = "Lead a Falls Park walk, climb the balloon stones for the runaway tour pennants, and bring Shannon a Main Street postcard."
step0 = q["steps"][0]
step0["brief"] = step0["brief"].replace(" No trivia and no timer.", " There's no timer.")

# 2. Tina: build the play yard for real
q = quests["q_tima_daycare"]
old = q["steps"][0]
assert old["activity"] in ("layout", "build")
q["steps"][0] = build(old, "Build the neighborhood play yard",
    offset=(-30, -13), brief="Tina's crew dropped the play-yard pieces by the house. Carry each one onto the yard grid: pickup desk by the IN gate, carer seats beside the play corner, and play kept two tiles from pickup.",
    done_note="The play yard works: a clear pickup route and a supervised play corner.")
q["description"] = "Build Tina's daycare play yard piece by piece and carry the play kits to the downtown opening."

# 3. Knox: build the riverfront commons for real; his Commons pass opens a trick jam
q = quests["q_knox_district"]
old = q["steps"][0]
assert old["activity"] in ("layout", "build")
q["steps"][0] = build(old, "Build the riverfront commons", offset=(-2, -3),
    brief="Set up the commons on the riverfront lawn. Welcome map by the IN arch, shade over the public seats, the stage away from bike parking, and a walking route left open.",
    done_note="The commons is set: an open route, shaded seats and a stage with room to breathe.", blocked_label="Planting")
district = q["district_practice"]
district["name"] = "Riverfront Commons trick jam"
district["description"] = "The Commons crew set up portable ramps on the conference district lawn. Drop in for a 90-second trick jam whenever you like: spins, grabs, combos and the floating R-E-E-D-Y letters."
district["place"] = "story:conference_plan"
district["activities"] = [tricks("story:conference_plan", "Riverfront Trick Jam", offset=(-4, -7), target=1500, silver=4000, gold=8000, time_limit=90,
    brief="A free trick jam on the Commons crew's portable ramps. Chain spins and grabs into combos and chase your best score.",
    extra=dict(done_note="Jam session landed"))]
q["outro"] = q["outro"].replace("opens the night-market design studio at the riverside opening point", "opens the Commons crew's trick jam on the conference district lawn")

# 4. Devon: christen the welcome-stop ramps (Unity Park)
q = quests["q_world_unity_welcome"]
assert q["steps"][4]["activity"] in ("layout", "tricks")
q["steps"][4] = tricks("story:world_unity_welcome", "Christen the welcome-stop ramps", offset=(12, -30), target=1200, silver=3500, gold=7000, time_limit=90,
    brief="Devon set up four little kickers so new riders have somewhere fun to start. Give them a proper opening session: catch air, spin, grab and string a few combos together.",
    extra=dict(done_note="Ramps christened! Devon's welcome stop is open"))

# 5. Nell: hang the field-album prints up the observation platforms (Cleveland Park)
q = quests["q_world_reedy_field_notes"]
assert q["steps"][4]["activity"] in ("layout", "hop")
q["steps"][4] = hop("story:world_cleveland_desk", "Hang the field-album prints",
    spiral(10, 4.2, 40, 0.62), [3, 6, 9], ["Bird print hung!", "Rabbit print hung!", "Unity Park view hung!"],
    item="print", item_name="prints", style="wood", offset=(30, 12),
    brief="Nell's exhibition hangs from the club's observation platforms, where people can see the prints against the trees. Climb up and hang all three of your photos.",
    extra=dict(done_note="The exhibition is up", done_pop="Exhibition hung!", color_a="b9895a", color_b="9c7448"))
q["description"] = "Make Nell a field album with an actual bird photo, a rabbit photo and a Unity Park view, then climb the observation platforms to hang the exhibition."
district = q["district_practice"]
district["name"] = "Reedy Field Club canopy dash"
district["description"] = "Race up the Field Club's canopy platforms beside Nell's Cleveland Park notebook and collect five acorns. Beat 40 seconds for Gold; there's no time limit."
district["activities"] = [hop("story:world_cleveland_desk", "Canopy Dash",
    spiral(16, 5.0, 38, 0.55, start_deg=180, bob=(5, 11)), [3, 6, 9, 12, 15], ["Acorn 1", "Acorn 2", "Acorn 3", "Acorn 4", "Acorn 5!"],
    item="acorn", item_name="acorns", style="wood", offset=(30, 12),
    brief="A timed climb up the canopy platforms. Grab all five acorns as fast as you can; the slow-bobbing platforms reward patience.",
    extra=dict(gold_seconds=40, silver_seconds=70, done_note="Canopy Dash complete", done_pop="All five acorns!", color_a="8fb07a", color_b="b9895a"))]

# Conversations that described the old tabletop models
d = dialogue
d["shannon_lavrine"]["nodes"]["brief"]["text"] = "Lead the Falls Park welcome walk, climb the balloon stones for our runaway pennants, and save a Main Street postcard. Then come back and tell me how it felt."
d["tima_belge"]["nodes"]["quiet"]["text"] = "Quiet corners count. Put that care into the play yard, and let the pickup route stay easy to follow."
d["tima_belge"]["nodes"]["bold"]["text"] = "Try moving the pieces around before you settle. A different arrangement can make the same little yard feel generous."
d["tima_belge"]["nodes"]["brief"]["text"] = "Build the neighborhood play yard piece by piece, pick up its play kits, and deliver them to the downtown team. Come back once the opening supplies are there."
d["knox_white"]["nodes"]["bold"]["text"] = "Bring those skills together: a commons you build by hand, a real delivery, a public route and a clean opening print."
d["knox_white"]["nodes"]["brief"]["text"] = "Finish the neighborhood projects first. For the final opening, build the commons on the riverfront, carry the materials, test the public walking route and print the opening banner. Your Commons pass opens the crew's trick jam afterward."
d["devon_pratt"]["nodes"]["brief"]["text"] = "Pack the cart, deliver it, walk the regrouping stops and photograph the tower. Finish by christening the welcome-stop ramps with a few tricks, then come back for our map."
d["nell_calder"]["nodes"]["field_brief"]["text"] = "Find the bird at the garden-path marker and the rabbit at the shaded stop. Frame each actual animal and save its postcard; the camera tells you when the subject is ready. Add a Unity Park view, hang the exhibition up the observation platforms and come back for your Field Club pass."
for n in npcs["npcs"]:
    if n.get("id") == "tima_belge":
        n["greetings"] = [g.replace("choose a safe accessible layout and arrange the supplies", "build a safe, accessible play yard and bring the supplies") for g in n["greetings"]]

for source, native, value in [
    ("data/activities/quests.json", "game/data/content/quests.json", raw),
    ("data/npc/dialogue.json", "game/data/content/dialogue.json", dialogue),
    ("data/npc/npcs.json", "game/data/content/npcs.json", npcs)]:
    write(source, value); write(native, value)
left = sum(1 for q in raw["quests"] for s in q["steps"] + q.get("district_practice", {}).get("activities", []) if s.get("activity") == "layout")
print("b30 games authored; layout steps left:", left)
