#!/usr/bin/env python3
"""b35 story: new chapter order, Tina, and Knox White as the final chapter.

Bennett:
- Story order: Mike -> Steve -> Shannon -> Mary McGowan -> Tina Belge -> Knox White (Knox right after Tina).
- "Tima" -> "Tina" everywhere a player can read it (ids stay tima_* so saves keep working).
- Knox is clearly THE final story mission and the most challenging one: a multi-stage chapter that uses the skills of
  the earlier chapters (riding against a fair clock, a guided delivery, building, a precision hop climb, the stage).
  Every finished stage stays finished; rounds retry for free.
- After Knox: the finale cinematic (cutscenes.json "finale", content/cutscenes.gd), then community missions open as
  Rabbit Bucks gigs (content.gd gates every non-story quest behind q_knox_district).

Idempotent: re-running it rewrites the same values. Writes the data/ sources and the game/data/content copies.
"""
import json
import math
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
CHAIN = ["q_mike_pizza", "q_steve_concert", "q_shannon_tour", "q_mary_parade", "q_tima_daycare", "q_knox_district"]
WHEELS = ["bike", "ebike", "cargo_bike", "scooter", "skates", "handcycle"]


def read(p):
    return json.loads((ROOT / p).read_text())


def write(p, v):
    (ROOT / p).write_text(json.dumps(v, indent=2, ensure_ascii=False) + "\n")


def hop_course():
    """Knox's bunting climb: longer, smaller and higher than Shannon's pennant spiral (12 stones, 2.1 m, 6.4 m top).
    18 stones of 1.8 m on a 5.2 m spiral, 0.6 m rise per stone (a 1.2 m jump clears it with room), three bobbing
    stones, a 2.4 m landing on top. Edge gaps stay under 2 m, so every hop is a normal running jump."""
    course = []
    for i in range(18):
        a = math.radians(-90 + i * 40)
        r = 5.2
        size = 2.4 if i == 17 else 1.8
        row = [round(r * math.cos(a), 2), round(0.35 + 0.6 * i, 2), round(r * math.sin(a), 2), size, size]
        if i in (6, 11, 15):
            row.append("bob")
        course.append(row)
    names = {5: "Red bunting!", 9: "Blue bunting!", 13: "Gold bunting!", 17: "The opening banner!"}
    collect = [[course[i][0], course[i][1], course[i][2], label] for i, label in names.items()]
    return course, collect


def knox_steps(old):
    lore = {}
    for sp in old:
        if "lore" in sp:
            lore[sp["lore"]["title"]] = sp["lore"]
    build = next((dict(sp) for sp in old if sp.get("activity") == "build"), None)
    assert build, "Knox's commons build step is missing"
    build["label"] = "Build the Riverfront Commons"
    build["lore"] = lore["Paint shop, then mayonnaise"]
    course, collect = hop_course()
    return [
        {"type": "service", "activity": "timed_route", "place": "story:conference_plan",
         "label": "Round up the opening crew", "mode": "bike", "allowed_modes": WHEELS,
         "time_limit": 300.0, "gold_seconds": 165.0, "silver_seconds": 215.0,
         "brief": "Everyone you've helped wants to be at the opening. Ride to each friend in order, slow to a stop in their marker to pass on the news, and finish at Tina's downtown daycare, where the opening supplies are waiting. Five minutes is plenty; Silver and Gold are just for fun. Menus pause the clock, and a missed time only means riding it again.",
         "checkpoints": [
             {"place": "story:mikes_pizza", "label": "Tell Mike at the pizza shop", "note": "Mike's in. He's baking for the whole crowd.", "radius": 10.0, "hold_seconds": 1.0},
             {"place": "story:festival_stage", "label": "Tell Steve at the downtown stage", "note": "Steve's tuning up for opening night.", "radius": 10.0, "hold_seconds": 1.0},
             {"place": "story:tour_main", "label": "Tell Shannon on Main Street", "note": "Shannon's bringing her visitors back for the opening.", "radius": 10.0, "hold_seconds": 1.0},
             {"place": "story:parade_start", "label": "Tell Mary at the Bike Walk Greenville float", "note": "Mary's rolling the float down to the river.", "radius": 10.0, "hold_seconds": 1.0},
             {"place": "story:daycare_main", "label": "Meet Tina at the downtown daycare", "note": "The whole crew is coming! Tina has the opening supplies ready for you.", "radius": 10.0, "hold_seconds": 1.0},
         ],
         "lore": lore["What a park can start"]},
        {"type": "deliver", "from": "story:daycare_main", "to": "story:conference_bowater", "item": "opening_supplies",
         "lore": lore["A wall from 1819"]},
        build,
        {"type": "service", "activity": "hop", "place": "story:conference_plan", "label": "Hang the opening bunting",
         "mode": "walk", "offset": [-4, -7], "yaw_deg": 0, "radius": 24, "style": "balloon", "item": "pennant",
         "item_name": "bunting strings", "course": course, "collect": collect,
         "gold_seconds": 70.0, "silver_seconds": 110.0,
         "brief": "A gust carried the opening bunting up onto the festival's floating balloon stones, higher than Shannon's pennants ever went. Climb the long spiral and bring back all four strings. The stones are smaller and some of them bob, so take your time: a fall only drops you to the lawn, and every string you've caught stays caught.",
         "begin": "Start the climb", "done_note": "The bunting is up over the commons", "done_pop": "All the bunting caught!",
         "lore": lore["On the National Register"]},
        {"type": "concert", "place": "story:festival_stage", "label": "Play opening night with Steve",
         "lore": {"title": "A festival that grew", "text": "Fall for Greenville began in 1982 as a one-day festival in front of the Hyatt. About 14 restaurants took part, and roughly 20,000 people came: twice what organizers expected.", "source": "WSPA 7News · The history behind Greenville's biggest food festival", "url": "https://digital-release.wspa.com/news/top-stories/the-history-behind-greenvilles-biggest-food-festival", "cards": []}},
        {"type": "talk_to", "npc": "knox_white", "lore": lore["A college above the falls"]},
    ]


def patch_quests(raw):
    rows = raw["quests"]
    by = {q["id"]: q for q in rows}
    # Mary's chapter now comes before Tina's: keep file order = story order (next_mission walks it in order).
    ids = [q["id"] for q in rows]
    mi, ti = ids.index("q_mary_parade"), ids.index("q_tima_daycare")
    if mi > ti:
        mary = rows.pop(mi)
        rows.insert(ti, mary)
    by["q_mary_parade"]["requires"] = "q_shannon_tour"
    by["q_tima_daycare"]["requires"] = "q_mary_parade"
    k = by["q_knox_district"]
    k["requires"] = "q_tima_daycare"
    k["requires_all"] = CHAIN[:-1]  # Knox comes straight after Tina; World Missions are gigs now, not a gate
    for n, qid in enumerate(CHAIN, 1):
        by[qid]["chapter"] = n
    k["final"] = True
    k["title"] = "The Next Falls Park Chapter"
    k["description"] = ("The final chapter. Round up everyone you've helped against a friendly clock, carry the opening "
                        "supplies to the river, build the Riverfront Commons, climb the balloon stones to hang the bunting, "
                        "and play opening night with Steve. Then meet Knox for the Community Opening. Every finished step "
                        "stays finished, and retries are free.")
    if k["steps"][0].get("activity") != "timed_route":
        k["steps"] = knox_steps(k["steps"])
    k["outro"] = ("The Community Opening belongs to everyone who helped. Your Riverfront Commons pass opens the Commons "
                  "crew's trick jam on the conference district lawn, and neighbors all over town have Rabbit Bucks gigs "
                  "for you now.")
    k["completed_line"] = ("The Community Opening is open, and you helped build every piece of it. Our final chapter is "
                           "complete. Thank you, neighbor.")
    tina = by["q_tima_daycare"]
    tina["intro"] = "Mary sent you to the right person. Build the neighborhood play yard, then bring its play kits to the downtown team."
    mary = by["q_mary_parade"]
    mary["completed_line"] = "The parade's over and it was wonderful. That mission is complete. Ride the scooter proud!"
    return raw


def patch_npcs(raw):
    by = {n["id"]: n for n in raw["npcs"]}
    by["mary_mcgowan"]["requires"] = "q_shannon_tour"
    by["tima_belge"]["requires"] = "q_mary_parade"
    by["knox_white"]["requires"] = "q_tima_daycare"
    by["mary_mcgowan"]["greetings"][0] = MARY_START
    by["tima_belge"]["name"] = "Tina Belge"
    by["tima_belge"]["greetings"][0] = TINA_START
    by["tima_belge"]["greetings"][1] = "Build the play yard at the Alta Vista house, then bring the play kits downtown. Every family should be able to use these spaces."
    k = by["knox_white"]
    k["personality"] = "Greenville's mayor and a longtime champion of Falls Park and Unity Park."
    k["greetings"][0] = KNOX_START
    k["greetings"][1] = "Round up the crew, bring the supplies to the river, build the commons, hang the bunting and play opening night. This is our story's final chapter."
    return raw


MARY_START = ("Shannon says you can lead a crowd. I'm Mary, and I coordinate Bike Walk Greenville volunteers: safe streets, "
              "connected routes and room for everyone. Will you ride with our float?")
TINA_START = ("Mary says you ride like you've lived here for years. I'm Tina. Families need childcare close to home and work. "
              "Will you help me build a play yard for the neighborhood?")
KNOX_START = ("You've delivered pizza, played the stage, guided visitors, ridden in the parade and built a play yard. Everyone "
              "I talk to mentions you. I have one last thing to ask: the final chapter of the Community Opening.")


def patch_dialogue(raw):
    raw["mary_mcgowan"]["nodes"]["start"]["text"] = MARY_START
    raw["tima_belge"]["nodes"]["start"]["text"] = TINA_START
    kn = raw["knox_white"]["nodes"]
    kn["start"]["text"] = KNOX_START
    kn["bold"]["text"] = "Then this chapter is for you: a ride against the clock, a delivery, a commons you build by hand, a high climb and one more song. Every skill you've learned, all at once."
    kn["quiet"]["text"] = "Then take the final chapter one piece at a time. Every finished step stays finished, and the commons will have places to rest as well as places to gather."
    kn["brief"]["text"] = ("This is the final chapter. Round up everyone you've helped, carry the opening supplies to the river, "
                           "build the Riverfront Commons, climb the balloon stones to hang the bunting, and play opening night "
                           "with Steve. It's the biggest job yet, but nothing is lost if a try goes wrong.")
    kn["about"]["text"] = "Every chapter of this story brought a different voice. The opening should sound like all of them."
    return raw


EAR = "Swamp Rabbit ear"


def patch_cutscenes(raw):
    s = raw["scenes"]
    # The ear each story chapter hands out (EXPLORE's rabbit_ears; content.gd grants it on completion).
    s["post:q_mike_pizza"]["lines"] = [
        {"speaker": "main_st_mike", "anim": "wave", "text": "You know what you just did? You met a whole street. 5 McHan already texted me a thumbs-up."},
        {"speaker": "main_st_mike", "text": "Here, take this for luck: a Swamp Rabbit ear. Each ear gives you one more hop in midair: press Jump again while you're in the air. Find them all and you can chain up to 15 hops."},
        {"speaker": "main_st_mike", "text": "And word travels fast on Main. Steve Eager is rehearsing music for the Community Opening, and I told him you've got rhythm."},
        {"speaker": "main_st_mike", "text": "Do you have rhythm? Doesn't matter. Head to the Fall for Greenville stage and tell him Mike sent you."},
    ]
    s["post:q_steve_concert"]["lines"] = [
        {"speaker": "steve_eager", "anim": "wave", "text": "Listen to that! A crowd singing along on the first try. That's Greenville for you."},
        {"speaker": "steve_eager", "text": "Mike told me about the ear. Here's another one for your collection. Every Swamp Rabbit ear adds one more midair hop, up to 15."},
        {"speaker": "steve_eager", "text": "Shannon Lavrine was out there tapping her foot. She has visitors coming to town and she's looking for a guide."},
        {"speaker": "steve_eager", "text": "Go find her on Main Street. Take the skates. Rock stars roll."},
    ]
    s["post:q_shannon_tour"] = {"title": "Good guides make good neighbors", "lines": [
        {"speaker": "shannon_lavrine", "anim": "wave", "text": "They loved it. Half the group is still standing on the Liberty Bridge taking photos."},
        {"speaker": "shannon_lavrine", "text": "One of them dropped this on the bridge and insisted you keep it: a Swamp Rabbit ear. Apparently they bring luck."},
        {"speaker": "shannon_lavrine", "unless_done": "q_mary_parade", "text": "A city works when people can get around it. Mary McGowan from Bike Walk Greenville is putting together a parade float, and she's short a rider."},
        {"speaker": "shannon_lavrine", "unless_done": "q_mary_parade", "text": "Take the e-bike and find her at the float assembly up Main Street. I told her you can lead a crowd."},
        {"speaker": "shannon_lavrine", "if_done": "q_mary_parade", "text": "Take the e-bike. I hear the mayor has been asking about you."},
    ]}
    s["pre:q_mary_parade"] = {"title": "Streets for everyone", "lines": [
        {"speaker": "mary_mcgowan", "anim": "wave", "text": "You must be Shannon's tour guide! I'm Mary. I coordinate Bike Walk Greenville volunteers."},
        {"speaker": "mary_mcgowan", "text": "A parade is the best way to show that Main Street works for everybody: walking, rolling and riding."},
        {"speaker": "mary_mcgowan", "text": "Follow the float, hit the trick cues, and wave a lot. Santa notices good waving."},
    ]}
    s["post:q_mary_parade"] = {"title": "The kids were watching", "lines": [
        {"speaker": "mary_mcgowan", "anim": "wave", "text": "You rode like you've lived here for years. People were cheering your name!"},
        {"speaker": "mary_mcgowan", "text": "Santa left something on the float for you. Another Swamp Rabbit ear! I think he's a fan."},
        {"speaker": "mary_mcgowan", "unless_done": "q_tima_daycare", "text": "Did you see all the families along the route? Tina Belge is working on childcare so more of them can come to the Community Opening."},
        {"speaker": "mary_mcgowan", "unless_done": "q_tima_daycare", "text": "She's by the downtown daycare and could use someone dependable. Keep the scooter. You've earned it."},
        {"speaker": "mary_mcgowan", "if_done": "q_tima_daycare", "text": "Tina says you already built her play yard. Then there's just one person left to see: Mayor Knox White, down by the river with one last plan."},
        {"speaker": "mary_mcgowan", "if_done": "q_tima_daycare", "text": "Go see him at Falls Park. And keep the scooter. You've earned it."},
    ]}
    s["pre:q_tima_daycare"] = {"title": "Room to grow", "lines": [
        {"speaker": "tima_belge", "anim": "wave", "text": "Mary recommended you. I'm Tina. Thank you for coming."},
        {"speaker": "tima_belge", "text": "If families are going to come to the Community Opening, they need childcare close to home and work."},
        {"speaker": "tima_belge", "text": "Let's build a play yard the neighborhood can use, then carry the play kits downtown. Mind the pieces, they're heavier than they look."},
    ]}
    s["post:q_tima_daycare"] = {"title": "Somebody wants to meet you", "lines": [
        {"speaker": "tima_belge", "anim": "wave", "text": "The kids found the play corner before we'd even finished the gate. That's how you know it's right."},
        {"speaker": "tima_belge", "text": "One of them found this in the sandbox and wanted you to have it: a Swamp Rabbit ear."},
        {"speaker": "tima_belge", "if_done": "q_mary_parade", "text": "Now, Mayor Knox White has been hearing your name all over town. He's down by the river with one last plan for the Community Opening."},
        {"speaker": "tima_belge", "if_done": "q_mary_parade", "text": "Take the cargo bike. If his plan is anything like I've heard, you'll be hauling something big. Go see him at Falls Park."},
        {"speaker": "tima_belge", "unless_done": "q_mary_parade", "text": "Before the opening, Mary McGowan from Bike Walk Greenville needs a rider for her parade float. Find her at the float assembly up Main Street."},
        {"speaker": "tima_belge", "unless_done": "q_mary_parade", "text": "Take the cargo bike. After the parade, the mayor wants a word with you."},
    ]}
    friends = ["june_bell", "main_st_mike", "steve_eager", "shannon_lavrine", "mary_mcgowan", "tima_belge"]
    s["pre:q_knox_district"] = {"title": "The final chapter", "actors": friends, "lines": [
        {"speaker": "knox_white", "anim": "wave", "shot": "crane", "text": "So you're the newcomer everyone keeps telling me about. Some friends of yours wanted to be here for this."},
        {"speaker": "main_st_mike", "anim": "wave", "text": "Told you word gets around on Main."},
        {"speaker": "steve_eager", "text": "We've got a song ready."},
        {"speaker": "shannon_lavrine", "text": "And visitors who want to see the river."},
        {"speaker": "mary_mcgowan", "text": "And a float with a spare seat."},
        {"speaker": "tima_belge", "text": "And a play yard full of kids who would love a party."},
        {"speaker": "knox_white", "text": "You fed neighbors, played the stage, guided visitors, rode in the parade and helped families. Every one of those mattered."},
        {"speaker": "knox_white", "text": "Falls Park was a forgotten stretch of river once. It came back because people believed the falls belonged at the heart of the city."},
        {"speaker": "june_bell", "text": "Which brings us to the very last line on my clipboard: a new public place by the river, for the Community Opening."},
        {"speaker": "knox_white", "text": "One last thing, then, and it's the biggest job yet. Round everyone up, bring the supplies, build the commons, hang the bunting and give us an opening night."},
        {"speaker": "knox_white", "text": "Take it one step at a time. Nothing you finish gets lost. Let's finish this together."},
    ]}
    s["post:q_knox_district"] = {"title": "Welcome home", "actors": ["knox_white"] + friends, "lines": [
        {"speaker": "knox_white", "anim": "wave", "shot": "crane", "text": "Greenville, the Community Opening is open!"},
        {"speaker": "steve_eager", "anim": "wave", "text": "That's what a whole city singing sounds like."},
        {"speaker": "tima_belge", "anim": "wave", "text": "The kids are already on the commons. Of course they are."},
        {"speaker": "june_bell", "anim": "wave", "text": "Remember my clipboard? I'm crossing off the very last line. Look, it says your name."},
        {"speaker": "main_st_mike", "anim": "wave", "text": "Pizza for everybody. On the house. Don't tell my accountant."},
        {"speaker": "knox_white", "text": "From all of us: one more Swamp Rabbit ear. You've earned every hop."},
        {"speaker": "june_bell", "text": "You came here as a newcomer with one backpack. Now half the city knows your name."},
        {"speaker": "knox_white", "text": "Walk with me a minute. There's something I'd like you to see."},
    ]}
    s["finale"] = FINALE
    raw["_doc"] = raw["_doc"].split(" b35:")[0] + (" b35: 'finale' plays once after post:q_knox_district: a camera tour of real places in the game"
        " world ('tour': shots with a look point [x, z], a camera start 'from' and end 'to' as [x, z, height above the look"
        " point's ground], seconds, and a subtitled line; 'kids' spawns children playing at that shot), then 'credits' cards."
        " Knox speaks in subtitles only (no voice blips). Facts come from in-game lore cards (lore.json).")
    return raw


# Shots: look = [x, z, height above ground at that point]; from / to = [x, z, height above the higher of the ground
# under the camera and under the look point] (content/cutscenes.gd tour_pose). Framed on the Mac with
# tools/render_b35_finale.gd (build/b35-story/shots2): Falls from the east overlook (falls_district.json V02), the
# Liberty Bridge from the lower pool (V05/V06), S Main St on its centerline, the Peace Center from Broad St, the Auro
# Bridge from its trail approach, a Unity Park aerial (river, Honor Tower, skyline), the splash pad, the library front,
# and the Falls from downstream.
# Coordinates from game/data/landmarks.json (Reedy River Falls 21,75.6; Liberty Bridge 0,95.6; Peace Center
# -52.9,-230.2; Unity Park splash pad -1034.4,-768.9; Auro Bridge -1033.9,-644.9; Hughes Main Library -82.1,-1277.6)
# and story_places.json (Main Street tour stop 134,-483). Tuned on the Mac (docs/CHECKPOINT-b35-story.md).
FINALE = {
    "title": "Built for people",
    "speaker": "knox_white",
    "music": "res://assets/v3/audio/greenville.mp3",
    "tour": [
        {"id": "falls", "look": [8.0, 70.0, 0.0], "from": [30.0, 98.0, 2.0], "to": [27.0, 93.5, 1.8], "secs": 9.0,
         "text": "For more than forty years, a four-lane highway bridge ran right over these falls. Most people driving across never knew they were here."},
        {"id": "liberty_bridge", "look": [0.0, 95.0, 5.0], "from": [-9.0, 123.0, 2.0], "to": [-15.0, 115.0, 2.0], "secs": 9.0,
         "text": "In 2002 Greenville took the Camperdown Bridge down and built Falls Park and the Liberty Bridge instead: a bridge just for people."},
        {"id": "main_street", "look": [59.8, -222.6, 5.0], "from": [19.5, -115.0, 5.0], "to": [24.8, -129.1, 4.5], "secs": 9.0,
         "text": "Main Street used to carry four lanes of traffic. In the 1970s the city cut it to two, planted trees and widened the sidewalks, so people could stay awhile."},
        {"id": "peace_center", "look": [-52.9, -230.0, 8.0], "from": [-46.0, -284.0, 5.0], "to": [-42.5, -285.0, 5.0], "secs": 8.0,
         "text": "The Peace Center opened in 1990 on old factory land by the river, and downtown grew back around it."},
        {"id": "auro_bridge", "look": [-1033.9, -644.9, 3.0], "from": [-1006.0, -661.5, 2.5], "to": [-1010.0, -659.0, 2.5], "secs": 9.0,
         "text": "The Swamp Rabbit Trail turned an old railroad into about twenty-two miles of trail. You can ride it to work, to school, or out for ice cream."},
        {"id": "unity_park", "look": [-1080.0, -720.0, 0.0], "from": [-1180.0, -830.0, 25.0], "to": [-1170.0, -820.0, 22.0], "secs": 9.0,
         "text": "Unity Park opened in 2022. It took in Mayberry Park, built in 1925 for Black children, and made a long-promised park whole, for everyone."},
        {"id": "splash_pad", "look": [-1034.4, -768.9, 0.8], "from": [-1021.0, -781.0, 2.4], "to": [-1023.0, -779.0, 2.2], "secs": 8.0, "kids": 6,
         "text": "And on a hot afternoon, this is the best sound in Greenville."},
        {"id": "library", "look": [-82.1, -1277.6, 6.0], "from": [-126.0, -1290.0, 3.0], "to": [-117.0, -1287.0, 3.0], "secs": 8.0,
         "text": "The Hughes Main Library on Heritage Green is free and open to everyone, with museums right next door."},
        {"id": "falls_wide", "look": [5.0, 80.0, 2.0], "from": [27.0, 113.0, 10.0], "to": [22.0, 108.0, 8.0], "secs": 10.0,
         "text": "Greenville is special because it builds for people: places to walk, to ride, to play and to sit by the river."},
        {"id": "falls_close", "look": [12.0, 70.0, 0.0], "from": [-6.0, 100.0, 2.0], "to": [-2.0, 96.0, 2.0], "secs": 8.0,
         "text": "Thank you for helping build it, neighbor. Now go enjoy it."},
    ],
    "credits": [
        {"kicker": "Swamp Rabbit Surfers", "text": "Thanks for playing."},
        {"kicker": "Keep exploring", "text": "Greenville is yours. Neighbors all over town have Rabbit Bucks gigs whenever you want one, and there are Swamp Rabbit ears still hidden out there."},
    ],
}


def main():
    for p in ["data/activities/quests.json", "game/data/content/quests.json"]:
        write(p, patch_quests(read(p)))
    for p in ["data/npc/npcs.json", "game/data/content/npcs.json"]:
        write(p, patch_npcs(read(p)))
    for p in ["data/npc/dialogue.json", "game/data/content/dialogue.json"]:
        write(p, patch_dialogue(read(p)))
    for p in ["data/activities/cutscenes.json", "game/data/content/cutscenes.json"]:
        write(p, patch_cutscenes(read(p)))
    # sources and game copies stay byte-identical
    for a, b in [("data/activities/quests.json", "game/data/content/quests.json"), ("data/npc/npcs.json", "game/data/content/npcs.json"),
                 ("data/npc/dialogue.json", "game/data/content/dialogue.json"), ("data/activities/cutscenes.json", "game/data/content/cutscenes.json")]:
        assert (ROOT / a).read_bytes() == (ROOT / b).read_bytes(), (a, b)
    raw = read("data/activities/quests.json")
    order = [q["id"] for q in raw["quests"] if q["id"] in CHAIN]
    assert order == CHAIN, order
    print("B35_STORY_PATCH OK", order)


if __name__ == "__main__":
    import os as _o, sys as _s; _s.path.insert(0, _o.path.join(_o.path.dirname(_o.path.abspath(__file__)), "..")); import srs_write_gate; srs_write_gate.require("data/activities + data/npc + game/data/content json")  # b36: real data build only with --write (docs/TESTING.md)
    main()
