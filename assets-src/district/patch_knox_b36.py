#!/usr/bin/env python3
"""b36 DISTRICT: Knox White's final chapter becomes the Falls Park Conference District build.

Idempotent, text-level edits (no reformatting, so other agents' concurrent edits elsewhere in the same files survive):
each block is located by exact text and replaced, re-reading the file right before writing. Applies the same edit to
the data/ source and its game/data/content/ copy and asserts the two stay byte-identical.

  quests.json     q_knox_district: description; the crew ride's notes; steps 1-4 (deliver, Riverfront Commons build,
                  bunting climb, opening-night concert) -> four Build the District steps; outro and completed line
  cutscenes.json  pre / post Knox scenes without June Bell (Bennett: June is a community character only), the crew's
                  district scenes (groundbreaking, plan review, workers' lunch, tree planting), the legacy scene for
                  saves that finished Knox before b36, and finale shots of the district with Knox's quote
  npcs.json / dialogue.json  Knox's pitch lines

Run from the repo root:  python3 assets-src/district/patch_knox_b36.py
"""
import json
import os
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
PAIRS = {
    "quests": ("data/activities/quests.json", "game/data/content/quests.json"),
    "cutscenes": ("data/activities/cutscenes.json", "game/data/content/cutscenes.json"),
    "npcs": ("data/npc/npcs.json", "game/data/content/npcs.json"),
    "dialogue": ("data/npc/dialogue.json", "game/data/content/dialogue.json"),
}
KNOX_Q = ("This redevelopment will emphasize thoughtful design that complements downtown's beloved riverfront "
          "environment, enhancing the pedestrian experience along the Reedy River and integrating seamlessly into the "
          "surrounding conference district.")
SHANNON_Q = ("Activating this underutilized land near Falls Park, while strengthening downtown connectivity supports "
             "long-term economic vitality.")


def j(v, indent):
    """JSON text for v at a given indent (matches the files' 2-space style)."""
    s = json.dumps(v, indent=2, ensure_ascii=False)
    pad = " " * indent
    return ("\n" + pad).join(s.split("\n"))


def edit(path, fn):
    full = os.path.join(ROOT, path)
    with open(full, encoding="utf-8") as f:
        s = f.read()
    t = fn(s)
    if t != s:
        json.loads(t)  # still valid JSON
        with open(full, "w", encoding="utf-8") as f:
            f.write(t)
        return True
    return False


def replace_once(s, old, new, label):
    if new in s and old not in s:
        return s  # already applied
    n = s.count(old)
    if n != 1:
        raise SystemExit("patch_knox_b36: %s: expected 1 match, found %d" % (label, n))
    return s.replace(old, new)


# --- quests ----------------------------------------------------------------------------------------------------------
LORE_MCBEE = {"title": "A wall from 1819", "text": "Vardry McBee built a brick corn mill on the Reedy in 1819 and a stone grist mill in 1829. One wall of the brick mill still stands in Falls Park.", "source": "HMdb · Hunting Grounds to Mill Town", "url": "https://www.hmdb.org/m.asp?m=14535", "cards": ["lore_mcbee_mill"]}
LORE_REGISTER = {"title": "On the National Register", "text": "Both banks of the Reedy from the falls to Church Street were listed on the National Register in 1973 as the Reedy River Falls Historic Park and Greenway.", "source": "National Register · Reedy River Falls Historic Park and Greenway", "url": "https://npgallery.nps.gov/AssetDetail/NRIS/73001711", "cards": []}
LORE_WYCHE = {"title": "Paint shop, then mayonnaise", "text": "The Wyche Pavilion began in 1904 as the paint shop of the Greenville Coach Factory, designed by J. E. Sirrine. From 1925 Eugenia Duke made Duke's Mayonnaise in the building.", "source": "HMdb · Wyche Pavilion", "url": "https://www.hmdb.org/m.asp?m=16466", "cards": ["lore_wyche"]}
LORE_FESTIVAL = {"title": "A festival that grew", "text": "Fall for Greenville began in 1982 as a one-day festival in front of the Hyatt. About 14 restaurants took part, and roughly 20,000 people came: twice what organizers expected.", "source": "WSPA 7News · The history behind Greenville's biggest food festival", "url": "https://digital-release.wspa.com/news/top-stories/the-history-behind-greenvilles-biggest-food-festival", "cards": []}
ANY_MODE = ["walk", "bike", "ebike", "cargo_bike", "scooter", "skates", "handcycle", "trishaw", "jetpack"]


def district_step(label, stages, scene, brief, lore, ambience=""):
    st = {"type": "service", "activity": "district", "place": "story:district_site", "label": label, "mode": "walk",
          "allowed_modes": ANY_MODE, "stages": stages, "scene": scene, "brief": brief, "lore": lore}
    if ambience:
        st["ambience"] = ambience
        st["ambience_db"] = -16.0
    return st


NEW_STEPS = [
    district_step("Break ground on the Conference District", ["clear", "dig"], "district:groundbreaking",
                  "The six-acre surface lot behind the Grand Bohemian becomes the Falls Park Conference District. The lot is already closed and empty: drivers use the nearby garages now. Bring in the wrecking ball for the old kiosks, light-pole stands and low buildings, and the bulldozers to push the asphalt into piles from the low end, so rain keeps draining toward the Reedy (a zone goes once the zone below it is done); dump trucks haul it all away. Then dig the 1,250-space garage from its ramp on Calvin St. The clear-out clock only grades a medal. Leave any time: every job is saved.",
                  LORE_MCBEE, "res://assets/v3/audio/greenville.mp3"),
    district_step("Raise the conference center and Hotel Annex", ["conference", "hotel"], "district:plan_review",
                  "Place the Grand Ballroom, the Junior Ballroom and the Hotel Annex on the site plan. A building that sits right on the planners' gold outline, turned to match, earns a gold fit; anywhere clear on the site still works. The glass sky bridge joins the Annex to the hotel across Falls Street.",
                  LORE_REGISTER),
    district_step("Raise the offices and homes", ["offices", "homes"], "district:workers_lunch",
                  "Place Office 1 and Office 2 either side of the garage entrance, then the Multifamily building with about 250 homes along the north edge. Good fits put more of the land to work.",
                  LORE_WYCHE),
    district_step("Grow the Open Park", ["park"], "district:tree_planting",
                  "Roll out the Open Park lawns, plant the trees with Tina's daycare kids, and lay the paths from the park to Falls Street and down to a new Reedy River overlook. Paths stay under a 1:12 grade so everyone can use them; a leg that is too steep is refused and another way works.",
                  LORE_FESTIVAL),
]

DESC_OLD = "The final chapter. Round up everyone you've helped against a friendly clock, carry the opening supplies to the river, build the Riverfront Commons, climb the balloon stones to hang the bunting, and play opening night with Steve. Then meet Knox for the Community Opening. Every finished step stays finished, and retries are free."
DESC_NEW = "The final chapter, and the hardest. Round up everyone you've helped against a friendly clock, then build the Falls Park Conference District on the surface lot behind the Grand Bohemian: clear the lot, dig the 1,250-space underground garage, raise the conference center, Hotel Annex, offices and homes on the site plan, and grow the Open Park down to the Reedy. Then meet Knox for the ribbon-cutting. Every finished job stays finished, and retries are free."


def patch_quests(s):
    s = replace_once(s, '"description": "%s"' % DESC_OLD, '"description": "%s"' % DESC_NEW, "knox description")
    s = replace_once(s, '"brief": "Everyone you\'ve helped wants to be at the opening. Ride to each friend in order, slow to a stop in their marker to pass on the news, and finish at Tina\'s downtown daycare, where the opening supplies are waiting.',
                     '"brief": "Everyone you\'ve helped wants to be at the groundbreaking. Ride to each friend in order, slow to a stop in their marker to pass on the news, and finish at Tina\'s downtown daycare. Shortcuts and midair hops shave seconds off for Silver and Gold.', "ride brief")
    s = replace_once(s, '"note": "Steve\'s tuning up for opening night."', '"note": "Steve\'s bringing his guitar to the groundbreaking."', "steve note")
    s = replace_once(s, '"note": "The whole crew is coming! Tina has the opening supplies ready for you."',
                     '"note": "The whole crew is coming! Tina\'s daycare kids want to help plant the park."', "tina note")
    s = replace_once(s, '"label": "Round up the opening crew"', '"label": "Round up the crew"', "ride label")
    # steps 1..4: from the deliver step to the talk_to step of Knox's quest
    k = s.index('"id": "q_knox_district"')
    end_q = s.index('"chapter": 6', k)
    if '"activity": "district"' not in s[k:end_q]:
        a = s.index('        {\n          "type": "deliver",\n          "from": "story:daycare_main"', k)
        b = s.index('        {\n          "type": "talk_to",\n          "npc": "knox_white"', a)
        assert b < end_q
        body = ",\n        ".join(j(st, 8) for st in NEW_STEPS)
        s = s[:a] + "        " + body + ",\n" + s[b:]
    s = replace_once(s, '"outro": "The Community Opening belongs to everyone who helped. Your Riverfront Commons pass opens the Commons crew\'s trick jam on the conference district lawn, and neighbors all over town have Rabbit Bucks gigs for you now."',
                     '"outro": "The Falls Park Conference District is open, and it belongs to everyone who helped. Your Riverfront Commons pass opens the Commons crew\'s trick jam on the lawn by the Grand Bohemian, you can rebuild the district for a better medal from its plaque, and neighbors all over town have Rabbit Bucks gigs for you."', "outro")
    s = replace_once(s, '"completed_line": "The Community Opening is open, and you helped build every piece of it. Our final chapter is complete. Thank you, neighbor."',
                     '"completed_line": "The Conference District is open, cars underground and people on the riverfront, and you helped build every piece of it. Our final chapter is complete. Thank you, neighbor."', "completed line")
    return s


# --- cutscenes ---------------------------------------------------------------------------------------------------------
PRE = {
    "title": "The final chapter",
    "actors": ["main_st_mike", "steve_eager", "shannon_lavrine", "mary_mcgowan", "tima_belge"],
    "lines": [
        {"speaker": "knox_white", "anim": "wave", "shot": "crane", "text": "So you're the newcomer everyone keeps telling me about. Some friends of yours wanted to be here for this."},
        {"speaker": "main_st_mike", "anim": "wave", "text": "Told you word gets around on Main."},
        {"speaker": "steve_eager", "text": "I'll bring my guitar to the groundbreaking. Just a little background music this time."},
        {"speaker": "shannon_lavrine", "text": "And I'll bring the site plan."},
        {"speaker": "mary_mcgowan", "text": "And a float for the ribbon-cutting."},
        {"speaker": "tima_belge", "text": "And a play yard full of kids who want to plant trees."},
        {"speaker": "knox_white", "text": "You fed neighbors, played the stage, guided visitors, rode in the parade and helped families. Every one of those mattered."},
        {"speaker": "shannon_lavrine", "text": "Which brings us to the very last line on the city's list: the Falls Park Conference District."},
        {"speaker": "knox_white", "text": "Right behind the Grand Bohemian there are six acres of surface parking. Some of the most valuable land in Greenville, next to our best park, and all it holds is parked cars."},
        {"speaker": "knox_white", "text": "We'll put that land to work. The cars go underground, into a 1,250-space garage that replaces acres of surface parking. Above it: the Falls Park Conference Center, a hotel, offices, homes, and more Falls Park for everyone."},
        {"speaker": "knox_white", "text": "It's the biggest job yet. Round up the crew, then meet me at the lot on Falls Street. Take it one step at a time; nothing you finish gets lost."}
    ]
}
POST = {
    "title": "The ribbon-cutting",
    "actors": ["knox_white", "main_st_mike", "steve_eager", "shannon_lavrine", "mary_mcgowan", "tima_belge"],
    "lines": [
        {"speaker": "mary_mcgowan", "anim": "wave", "shot": "crane", "text": "Here comes the parade! Bikes, strollers, the whole neighborhood, right down to the ribbon."},
        {"speaker": "knox_white", "anim": "wave", "text": "Greenville, the Falls Park Conference District is open!"},
        {"speaker": "knox_white", "text": KNOX_Q},
        {"speaker": "shannon_lavrine", "anim": "wave", "text": "Six acres of parking, put to work for people."},
        {"speaker": "tima_belge", "anim": "wave", "text": "The kids already found the trees they planted. Of course they did."},
        {"speaker": "main_st_mike", "anim": "wave", "text": "Pizza for everybody. On the house. Don't tell my accountant."},
        {"speaker": "steve_eager", "anim": "wave", "text": "That's what a whole city cheering sounds like."},
        {"speaker": "knox_white", "text": "From all of us: one more Swamp Rabbit ear. You've earned every hop."},
        {"speaker": "knox_white", "text": "Walk with me a minute. There's something I'd like you to see."}
    ]
}
DISTRICT_SCENES = {
    "district:groundbreaking": {
        "title": "The groundbreaking",
        "actors": ["knox_white", "steve_eager", "main_st_mike", "shannon_lavrine", "mary_mcgowan", "tima_belge"],
        "lines": [
            {"speaker": "steve_eager", "anim": "wave", "shot": "crane", "text": "Don't mind me. Just a little something to dig to."},
            {"speaker": "knox_white", "text": "Look at it: six acres of asphalt, steps from Falls Park. Surface parking is about the least we can do with land this good."},
            {"speaker": "knox_white", "text": "The lot's closed now, and the drivers use the garages nearby. So first the asphalt comes up, from the low end, so the rain keeps draining toward the Reedy. The wrecking ball takes the old poles, kiosks and low buildings, and the dump trucks haul it all off."},
            {"speaker": "knox_white", "text": "Then the garage: 1,250 spaces underground, dug out from the ramp on Calvin Street. The cars go below. The people get the riverfront."},
            {"speaker": "mary_mcgowan", "text": "A golden shovel and a guitar. Greenville knows how to start a project."},
            {"speaker": "knox_white", "text": "Ready when you are. Step up to the sign and break ground."}
        ]
    },
    "district:plan_review": {
        "title": "The site plan review",
        "actors": ["shannon_lavrine", "knox_white"],
        "lines": [
            {"speaker": "shannon_lavrine", "anim": "wave", "shot": "crane", "text": "Site plan review! Every building has its outline on the plan: the Grand Ballroom, the Junior Ballroom on Falls Street, and the Hotel Annex with its sky bridge."},
            {"speaker": "shannon_lavrine", "text": SHANNON_Q},
            {"speaker": "knox_white", "text": "Put each one on its outline, turned the right way, and it fits the plan. Anywhere clear still works, but a good fit serves more people."},
            {"speaker": "shannon_lavrine", "text": "I'll be checking."}
        ]
    },
    "district:workers_lunch": {
        "title": "Lunch for the crew",
        "actors": ["main_st_mike", "knox_white"],
        "lines": [
            {"speaker": "main_st_mike", "anim": "wave", "shot": "crane", "text": "Lunch break! A stack of pies for every crew on the site. Builders work better fed."},
            {"speaker": "knox_white", "text": "Next come the offices, either side of the garage entrance, and the homes along the north edge: about 250 of them."},
            {"speaker": "main_st_mike", "text": "Two hundred fifty new neighbors on my delivery route. Best news all week."}
        ]
    },
    "district:tree_planting": {
        "title": "The first trees",
        "actors": ["tima_belge", "knox_white"],
        "lines": [
            {"speaker": "tima_belge", "anim": "wave", "shot": "crane", "text": "The daycare kids brought their shovels. They want to plant the first trees in the new park."},
            {"speaker": "knox_white", "text": "The Open Park runs along Camperdown and joins Falls Park. Lay the paths down to the Reedy, and keep them gentle so everyone can use them."},
            {"speaker": "tima_belge", "text": "A park the kids planted themselves. They'll be telling their own kids about this."}
        ]
    },
    "district:one_more": {
        "title": "One more thing",
        "speaker": "knox_white",
        "tour": [
            {"id": "district_overview", "look": [201.8, -25.5, 10.0], "from": [225.4, 165.5, 95.0], "to": [210.2, 149.0, 85.0], "secs": 9.0,
             "text": "Knox has one more thing to show you. Remember the surface lot behind the Grand Bohemian? It's the Falls Park Conference District now, with 1,250 cars parked underground."},
            {"id": "district_park", "look": [184.8, 47.2, 6.0], "from": [194.2, 123.6, 14.0], "to": [189.2, 108.8, 10.0], "secs": 9.0,
             "text": KNOX_Q},
            {"id": "district_overlook", "look": [20.0, 100.0, 0.0], "from": [166.8, 142.1, 4.0], "to": [171.2, 150.2, 4.0], "secs": 7.0,
             "text": "The Open Park runs down to the Reedy. Rebuild it for a better medal any time from the district plaque on Falls Street."}
        ],
        "credits": []
    }
}
FINALE_SHOTS = [
    {"id": "district", "look": [201.8, -25.5, 10.0], "from": [225.4, 165.5, 95.0], "to": [210.2, 149.0, 85.0], "secs": 9.0,
     "text": "And where six acres of cars sat in the sun, there's the Falls Park Conference District: the cars underground, the people on the riverfront."},
    {"id": "district_park", "look": [184.8, 47.2, 6.0], "from": [194.2, 123.6, 14.0], "to": [189.2, 108.8, 10.0], "secs": 10.0,
     "text": KNOX_Q},
]


def patch_cutscenes(s):
    d = json.loads(s)
    sc = d["scenes"]
    old_pre = j(sc["pre:q_knox_district"], 4)
    old_post = j(sc["post:q_knox_district"], 4)
    if "june_bell" in old_pre:
        s = replace_once(s, '"pre:q_knox_district": ' + old_pre, '"pre:q_knox_district": ' + j(PRE, 4), "pre knox")
    if "june_bell" in old_post or "Community Opening is open" in old_post:
        s = replace_once(s, '"post:q_knox_district": ' + old_post, '"post:q_knox_district": ' + j(POST, 4), "post knox")
    d = json.loads(s)
    if "district:groundbreaking" not in d["scenes"]:
        anchor = '    "finale": '
        add = "".join('    "%s": %s,\n' % (k, j(v, 4)) for k, v in DISTRICT_SCENES.items())
        s = replace_once(s, anchor, add + anchor, "district scenes")
    d = json.loads(s)
    tour = d["scenes"]["finale"]["tour"]
    if not any(t.get("id") == "district" for t in tour):
        # after the Unity Park splash pad, before the library: two shots of the finished district
        i = next(n for n, t in enumerate(tour) if t.get("id") == "library") if any(t.get("id") == "library" for t in tour) else len(tour) - 2
        anchor_shot = j(tour[i], 8)
        s = replace_once(s, "        " + anchor_shot, "        " + ",\n        ".join(j(t, 8) for t in FINALE_SHOTS) + ",\n        " + anchor_shot, "finale shots")
    return s


# --- Knox's pitch in npcs / dialogue -----------------------------------------------------------------------------------
PITCH_OLD_1 = "You've delivered pizza, played the stage, guided visitors, ridden in the parade and built a play yard. Everyone I talk to mentions you. I have one last thing to ask: the final chapter of the Community Opening."
PITCH_NEW_1 = "You've delivered pizza, played the stage, guided visitors, ridden in the parade and built a play yard. Everyone I talk to mentions you. I have one last thing to ask: the Falls Park Conference District."
PITCH_OLD_2 = "Round up the crew, bring the supplies to the river, build the commons, hang the bunting and play opening night. This is our story's final chapter."
PITCH_NEW_2 = "Six acres of surface parking behind the Grand Bohemian, right next to Falls Park. Round up the crew, put the cars underground and give the land back to people. This is our story's final chapter."
DIALOGUE_OLD = "This is the final chapter. Round up everyone you've helped, carry the opening supplies to the river, build the Riverfront Commons, climb the balloon stones to hang the bunting, and play opening night with Steve."
DIALOGUE_NEW = "This is the final chapter. Round up everyone you've helped, then build the Falls Park Conference District where the surface lot is today: clear the lot, dig the 1,250-space garage, raise the buildings on the site plan and grow the Open Park down to the Reedy."


def patch_npcs(s):
    if PITCH_OLD_1 in s: s = replace_once(s, PITCH_OLD_1, PITCH_NEW_1, "pitch 1")
    if PITCH_OLD_2 in s: s = replace_once(s, PITCH_OLD_2, PITCH_NEW_2, "pitch 2")
    return s


def patch_dialogue(s):
    if PITCH_OLD_1 in s: s = replace_once(s, PITCH_OLD_1, PITCH_NEW_1, "dialogue pitch")
    if DIALOGUE_OLD in s: s = replace_once(s, DIALOGUE_OLD, DIALOGUE_NEW, "dialogue chapter")
    return s


def main():
    fns = {"quests": patch_quests, "cutscenes": patch_cutscenes, "npcs": patch_npcs, "dialogue": patch_dialogue}
    for key, (src, copy) in PAIRS.items():
        for path in (src, copy):
            changed = edit(path, fns[key])
            print("%-40s %s" % (path, "patched" if changed else "already current"))
        a = open(os.path.join(ROOT, src), "rb").read()
        b = open(os.path.join(ROOT, copy), "rb").read()
        if a != b:
            print("WARNING: %s and %s differ (another agent's edit in one copy?)" % (src, copy))
    return 0


if __name__ == "__main__":
    sys.exit(main())
