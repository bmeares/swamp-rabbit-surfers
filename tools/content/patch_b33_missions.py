#!/usr/bin/env python3
"""b33 missions: missions end when they are done.

Bennett: "The first mission keeps repeating, but it should end after the first pizza is delivered ...
prevent player from starting it again. Make dialog clear that mission is over. Do same for all missions."

- q_mike_pizza: one pizza from Mike's to 5 McHan St, then back to Mike. Not repeatable. Bike + 400 bucks kept.
  The two dropped delivery steps' lore stays obtainable: their cards (lore_main_trees, lore_mice, lore_hyatt)
  are all awarded by the two remaining steps, and the Mice on Main note moves to the return step.
- every story / world-mission quest gets a `completed_line`: what its giver says once the mission is over
  (game/content/content.gd falls back to a generic line built from the title for side quests).
- Mike's dialogue and greetings: one pizza, no "come back for more shifts", a completed variant on the brief.

Idempotent: re-running it rewrites the same values. Writes data/ sources and the game/data/content copies.
"""
import json
from pathlib import Path

import os as _o, sys as _s; _s.path.insert(0, _o.path.join(_o.path.dirname(_o.path.abspath(__file__)), "..")); import srs_write_gate; srs_write_gate.require("data/activities + data/npc + game/data/content json")  # b36: real data build only with --write (docs/TESTING.md)
ROOT = Path(__file__).resolve().parents[2]


def read(p):
    return json.loads((ROOT / p).read_text())


def write(p, v):
    (ROOT / p).write_text(json.dumps(v, indent=2, ensure_ascii=False) + "\n")


TCLF = ("The Cultural Landscape Foundation · Main Street, Greenville", "https://www.tclf.org/main-street-greenville")
MICE = ("VisitGreenvilleSC · Mice on Main", "https://www.visitgreenvillesc.com/mice-on-main/")

COMPLETED = {
    "q_mike_pizza": "That's the job done — the bike's yours, and 5 McHan St got their pizza hot. Thanks for the delivery! No more shifts needed; go enjoy the ride.",
    "q_steve_concert": "That mission's complete — we rocked the Peace Center, and the show's in the books! Keep the skates; the stage was yours.",
    "q_shannon_tour": "Our welcome tour is finished, and your guests loved it. That mission's complete — enjoy the e-bike!",
    "q_tima_daycare": "Room to Grow is all done — the kids have their new space. Thank you! The cargo bike is yours to keep.",
    "q_mary_parade": "The parade's over and it was wonderful. That mission is complete — ride the scooter proud!",
    "q_knox_district": "The new Falls Park chapter is open, and you helped build it. That mission is complete — thank you, neighbor.",
    "q_world_unity_wetlands": "Our wetland survey is finished — the notebook is yours. That mission's complete; come say hi anytime.",
    "q_world_unity_welcome": "The Unity map is drawn and shared. That mission's done — thanks for every dotted line!",
    "q_world_reedy_relay": "The Reedy Relay is run and the invitations are out. That one's complete — great riding!",
    "q_world_cleveland_pollinators": "The pollinator route is planted and mapped. That mission is complete — the monarchs thank you.",
    "q_world_reedy_field_notes": "The field album is full. That mission's complete — enjoy your Field Club pass.",
    "q_world_furman_echoes": "The chime postcard is finished — it still makes me smile. That mission is complete.",
    "q_world_hampton_relay": "The supply run is done and every pannier delivered. Mission complete — thanks, neighbor!",
    "q_world_west_end_print": "Print No. 1 is pulled and it's yours. That mission is complete — thank you for noticing the West End.",
    "q_world_cleanville": "The trail is cleaner and the bags are tied. That mission is complete — thank you!",
    "q_world_fluor_batting": "You stepped up to the plate and made contact. That clinic is complete — your name's on the board.",
}


def patch_quests(raw):
    quests = {q["id"]: q for q in raw["quests"]}
    q = quests["q_mike_pizza"]
    old = q["steps"]
    if len(old) == 4:  # first run: fold the four-step shift into one delivery + return
        deliver = dict(old[0])
        deliver.pop("batch_size", None)
        deliver["lore"] = dict(old[0]["lore"])
        deliver["lore"]["cards"] = ["lore_main_trees"]
        back = dict(old[3])
        back["lore"] = {"title": "Nine bronze mice", "text": old[2]["lore"]["text"], "source": MICE[0], "url": MICE[1],
                        "cards": ["lore_mice", "lore_hyatt"]}
        q["steps"] = [deliver, back]
    q["description"] = ("Borrow a delivery bike and pick up a hot pizza at Mike's. Deliver it to the neighbors at 5 McHan Street, "
                        "then return to Mike to keep the bike and collect 400 Rabbit Bucks.")
    q["repeatable"] = False
    for qid, line in COMPLETED.items():
        quests[qid]["completed_line"] = line
    return raw


def patch_dialogue(d):
    mike = d["main_st_mike"]["nodes"]
    mike["start"]["text"] = ("Hey, friend. Oven’s hot, vibes are mellow. Want to earn a bike and some Rabbit Bucks delivering a pizza? "
                             "The neighbors are getting ready for Fall for Greenville. Deliver dinner and you will meet the people who make this city feel like home.")
    mike["bold"]["text"] = "Then make it a smooth shift: one pickup, one doorstep handover, and a tidy ride back to me."
    mike["brief"]["text"] = ("Pick up a hot pizza here and deliver it to the neighbors at 5 McHan Street. "
                             "Come back to me afterwards and the bike is yours, plus 400 Rabbit Bucks.")
    mike["brief"]["text_if"] = [{"condition": "completed:q_mike_pizza", "text": COMPLETED["q_mike_pizza"]}]
    mike["accept"]["text"] = "Your task is on the mission card. Help explains the controls and what counts. Bring me back the good news when it's delivered."
    mike["after"]["text"] = "That's the job done — one hot pizza, one happy doorstep, and the bike is yours. The best part is all the people who get to enjoy this street now."
    return d


def patch_npcs(n):
    for x in n["npcs"]:
        if x["id"] == "main_st_mike":
            x["greetings"] = ["Hey, friend. Oven\u2019s hot, vibes are mellow. I\u2019m taking another smoke break.",
                              "One hot pizza to 5 McHan Street and the bike is yours. Easy money, easy ride.",
                              "Good to see you again."]
    return n


for src, native, fn in [("data/npc/npcs.json", "game/data/content/npcs.json", patch_npcs),
                        ("data/activities/quests.json", "game/data/content/quests.json", patch_quests),
                        ("data/npc/dialogue.json", "game/data/content/dialogue.json", patch_dialogue)]:
    value = fn(read(native))
    write(src, value)
    write(native, value)
print("b33 missions patched")
