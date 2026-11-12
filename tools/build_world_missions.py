#!/usr/bin/env python3
"""Merge the six authored native World Missions into the existing content files.

Existing IDs and all unrelated records are preserved. Mission sites are authored
game locations; see docs/WORLD-MISSIONS-b23.md for primary sources and scope.
"""
from __future__ import annotations

import json
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
WORLD = "story:world_"


def site(name: str, x: float, z: float, note: str = "") -> dict:
    return {"name": name, "xz": [x, z], "note": note or "Authored outdoor mission stop on the game's modeled terrain; not a surveyed amenity."}


SITES = {
    "unity_fielddesk": site("Mira's field desk · Unity Park west path", -1216.2, -808.3),
    "unity_upstream": site("Unity Park · upstream path observation", -1248.0, -843.0),
    "unity_westbank": site("Unity Park · Spinx Bridge land approach", -1183.0, -807.0),
    "unity_river_view": site("Unity Park · Auro Bridge land approach", -1003.9, -662.8),
    "unity_welcome": site("Devon's welcome cart · Unity Park", -1069.8, -721.5),
    "unity_play_edge": site("Unity Park · playground path stop", -1060.0, -791.0),
    "unity_splash_edge": site("Unity Park · splash pad dry path", -1014.0, -780.0),
    "unity_tower_view": site("Unity Park · Honor Tower ground-level view", -1147.6, -629.9),
    "cleveland_desk": site("Nell's garden notebook · Cleveland Park", 737.0, 519.4),
    "cleveland_meadow": site("Cleveland Park · garden path observation", 790.0, 503.0),
    "cleveland_shade": site("Cleveland Park · shaded trail bend", 743.9, 422.4),
    "quarry_view": site("Rock Quarry Garden · path-side photo stop", 713.3, 352.7),
    "cleveland_labels": site("Cleveland Park · seed-label handoff", 661.0, 478.0),
    "west_end_workshop": site("Kit's outdoor print table · Reedy Riverwalk", -78.16194, -167.4591),
    "west_end_brick": site("Wyche Pavilion · exterior brickwork study", -83.0, -145.0),
    "west_end_windows": site("West End · storefront rhythm study", -292.0, 120.0),
    "west_end_view": site("West End · ballpark approach photo stop", -597.3726, 249.3726),
    "west_end_print_drop": site("West End · neighborhood print exchange", -597.3726, 249.3726),
    "furman_desk": site("Ellis's listening notebook · Furman Lake", -3505.0, -9187.0),
    "furman_listen": site("Furman · lakeside listening stop", -3473.0, -9210.0),
    "furman_tower_view": site("Furman · Bell Tower land approach", -3512.323, -9167.375),
    "furman_path_north": site("Furman · north lakeside path stop", -3520.0, -9220.0),
    "furman_path_south": site("Furman · south lakeside path stop", -3475.0, -9050.0),
    "hampton_workshop": site("Ravi's repair stand · Hampton Station", -1410.941, -2216.059),
    "hampton_courtyard": site("Hampton Station · courtyard photo stop", -1312.0, -2208.0),
    "hampton_trail": site("Hampton Station · trail-side handoff", -1424.1, -2315.8),
    "relay_north": site("Swamp Rabbit Trail · north relay stop", -1790.0, -2600.0),
    "relay_bend": site("Swamp Rabbit Trail · returning relay stop", -1605.0, -2430.0),
    "cafe_pickup": site("Swamp Rabbit Cafe · outdoor relay pickup", -1838.3, -2706.2),
}

WETLANDS = {"title": "City of Greenville · Reedy River Wetlands", "url": "https://www.greenvillesc.gov/the-reedy-river-wetlands?contentId=15f549d0-135a-4222-af62-e83d5f29488d", "note": "The restored wetlands occupy the former river course along Unity Park's north side. They provide habitat, filter water and help absorb floods."}
UNITY = {"title": "City of Greenville · Unity Park", "url": "https://connections.greenvillesc.gov/1843/Unity-Park", "note": "Unity Park includes playgrounds, a splash pad, trails and river restoration. The welcome event and its route are fictional."}
GARDENS = {"title": "City of Greenville · Pollinator Gardens", "url": "https://connections.greenvillesc.gov/2475/Pollinator-Gardens", "note": "Cleveland Park has a certified Monarch Waystation. The city lists milkweeds, coneflowers and goldenrod among its pollinator plants."}
ARTS = {"title": "Artisphere · Impact & History", "url": "https://artisphere.org/impact-history", "note": "Artisphere has brought visual arts and community activity to downtown Greenville since 2005. Kit and the neighborhood print exchange are fictional, inspired by that local arts culture."}
BELLS = {"title": "Furman University · History of the Bell Tower", "url": "https://www.furman.edu/news/?p=8486", "note": "The original downtown tower dates to 1854; the lakeside replica was dedicated in 1965. Ellis's three-note exercise is an original game composition."}
HAMPTON = {"title": "Hampton Station · Visitor information", "url": "https://hamptonstation.com/", "note": "Hampton Station describes its location on a Swamp Rabbit Trail spur and its mix of local businesses. Ravi's relay is a fictional neighborhood project."}


def go(place: str, hint: str) -> dict:
    return {"type": "go_to", "place": WORLD + place, "hint": hint}


def photo(place: str, hint: str) -> dict:
    return {"type": "photo", "place": WORLD + place, "hint": hint}


def talk(npc: str, hint: str) -> dict:
    return {"type": "talk_to", "npc": npc, "hint": hint}


def deliver(source: str, dest: str, item: str, hint: str) -> dict:
    return {"type": "deliver", "from": WORLD + source, "to": WORLD + dest, "item": item, "hint": hint}


def service(place: str, label: str, activity: str, brief: str, **kwargs) -> dict:
    return {"type": "service", "place": WORLD + place, "label": label, "activity": activity,
            "brief": brief, "mode": "walk", **kwargs}


def route(place: str, label: str, brief: str, stops: list, modes=None) -> dict:
    return service(place, label, "route", brief, allowed_modes=modes or ["walk"],
                   checkpoints=[{"place": WORLD + p, "label": label, "note": note, "radius": 8.0,
                                 "hold_seconds": 1.5} for p, label, note in stops])


def plan(place: str, label: str, brief: str, capacity: int, needs: dict, items: list) -> dict:
    return service(place, label, "plan", brief, capacity=capacity, needs=needs,
                   items=[{"name": name, "cost": cost, "provides": provides} for name, cost, provides in items])


def question(place: str, label: str, question: str, choices: list, correct: int, hint: str) -> dict:
    return {"type": "service", "place": WORLD + place, "label": label, "question": question,
            "choices": choices, "correct": correct, "mode": "walk", "hint": hint}


QUESTS = [
    {
        "id": "q_world_unity_wetlands", "giver": "mira_sutton", "title": "A River With Room",
        "region": "Unity Park", "duration": "10–15 min", "reward_bucks": 450,
        "description": "Mira's field notes blew off her clipboard. Walk a three-stop river survey, take a bank-side photo, and rebuild a wetland care plan before sharing the notes with Devon.",
        "intro": "Mira hands you a clipboard held together with bicycle tape. ‘The river needs room. My notes could use a little order.’",
        "outro": "Mira binds your observations into a pocket notebook. ‘You noticed the quiet work this place does. That's the first thing a good field partner learns.’ Devon can now add the river story to the welcome map.",
        "souvenir": {"id": "souvenir_river_notebook", "name": "Reedy Field Notebook", "description": "Three river observations, a bank-side photograph, and Mira's coffee-ring seal of approval."},
        "sources": [WETLANDS],
        "steps": [
            go("unity_upstream", "Meet the first survey marker on the upstream park path. Stay on the land approach."),
            route("unity_upstream", "Walk the river field circuit", "Visit the three markers in order. Walk between them and pause inside each marker until the observation is recorded. There is no time limit.", [
                ("unity_westbank", "Observe the river corridor", "Field note 1: a river needs space around it, including land that can hold water."),
                ("unity_welcome", "Observe a shared park path", "Field note 2: people need a clear route through the park while habitat has room beside it."),
                ("unity_river_view", "Observe from the Auro land approach", "Field note 3: keep the river view and the route open; photograph from the bank.")]),
            photo("unity_river_view", "Open Photo Mode at the Auro Bridge land approach and take one photograph."),
            plan("unity_fielddesk", "Build Mira's wetland care plan", "Choose a mix of projects that provides flood space, habitat and visitor access within six work tokens. Several plans can work; the totals are your guide.", 6,
                 {"Flood space": 2, "Habitat": 2, "Access": 1}, [
                     ("Native planting strip", 2, {"Habitat": 2}),
                     ("Low river meadow", 3, {"Flood space": 2, "Habitat": 1}),
                     ("Path-edge wayfinding", 1, {"Access": 1}),
                     ("Raised viewing platform", 4, {"Access": 2, "Habitat": 1}),
                     ("Small rain garden", 2, {"Flood space": 1, "Habitat": 1})]),
            deliver("unity_fielddesk", "unity_welcome", "river_note_cards", "Collect Mira's note cards, then bring them to Devon's welcome cart on the park path."),
            talk("mira_sutton", "Return to Mira on the west path to bind your field notebook and collect the reward.")],
    },
    {
        "id": "q_world_unity_welcome", "giver": "devon_pratt", "title": "Every Way Through",
        "region": "Unity Park", "duration": "10–15 min", "reward_bucks": 500,
        "description": "Devon is making a park map for a family meet-up. Fit a welcome kit onto one cart, test the walking route with full stops, and photograph Honor Tower from the ground.",
        "intro": "Devon unfolds a map that is almost entirely arrows. ‘I asked where everyone wanted to go. Apparently the answer is everywhere.’",
        "outro": "Devon draws one last dotted line and hands you a copy. ‘My first map showed the attractions. Ours shows how to spend a good afternoon together.’ Your stops become the meet-up's route.",
        "souvenir": {"id": "souvenir_unity_map", "name": "Everyone's Unity Map", "description": "Devon's hand-drawn route, with room for a quiet stop, playful detours, and your name beside the compass."},
        "sources": [UNITY],
        "steps": [
            plan("unity_welcome", "Pack the welcome cart", "You have six spaces on the cart. Pack enough wayfinding, comfort and play for Devon's meet-up. Useful supplies compete for the same space.", 6,
                 {"Wayfinding": 2, "Comfort": 2, "Play": 1}, [
                     ("Large-print maps and signs", 2, {"Wayfinding": 2}),
                     ("Water and folding shade", 3, {"Comfort": 2}),
                     ("Pocket scavenger cards", 1, {"Play": 1}),
                     ("Big lawn-game set", 3, {"Play": 3}),
                     ("Portable information table", 4, {"Wayfinding": 2, "Comfort": 1})]),
            deliver("unity_welcome", "unity_westbank", "welcome_kit", "Bring the packed welcome kit to the Spinx Bridge land approach."),
            route("unity_westbank", "Test Devon's walking route", "Walk the route in order. Come to a gentle stop at each marker so a mixed-pace group can regroup. Your progress saves at every stop.", [
                ("unity_play_edge", "Regroup by the playground path", "Route note: mark the playground as a place to pause, with the through path kept clear."),
                ("unity_splash_edge", "Regroup on the dry splash-pad path", "Route note: put the meet-up point on the dry path beside the splash pad."),
                ("unity_river_view", "Regroup at the Auro approach", "Route note: let the group gather on land before crossing a busy bridge."),
                ("unity_tower_view", "Regroup with Honor Tower in view", "Route note: everyone can share this ground-level view; the tower visit is an optional detour.")]),
            photo("unity_tower_view", "Take the map's cover photo from the ground-level Honor Tower stop."),
            question("unity_welcome", "Finish the map legend", "Which legend matches the route you just tested?", [
                "One long route with no regrouping stops",
                "Regrouping stops, dry meeting points, and optional detours",
                "Every activity has a compulsory timed finish"], 1, "Your field notes describe regrouping stops and optional detours."),
            talk("devon_pratt", "Show Devon the completed route and collect a signed copy of the map.")],
    },
    {
        "id": "q_world_cleveland_pollinators", "giver": "nell_calder", "title": "Small Wings, Big City",
        "region": "Cleveland Park", "duration": "10–15 min", "reward_bucks": 550,
        "description": "Nell wants a garden guide that makes sense without a botany degree. Walk her observation circuit, balance a habitat plan, and deliver plant labels after a Rock Quarry Garden photo stop.",
        "intro": "Nell's notebook has more bookmarks than pages. ‘A garden guide should help you look up from the guide. Shall we test that theory?’",
        "outro": "Nell slips a monarch-shaped bookmark into your notebook. ‘You gave the little things enough room in the plan.’ She keeps your route for her next neighborhood garden walk.",
        "souvenir": {"id": "souvenir_monarch_bookmark", "name": "Nell's Monarch Bookmark", "description": "A paper butterfly with a handwritten reminder: food, shelter, water, and a little patience."},
        "sources": [GARDENS],
        "steps": [
            route("cleveland_desk", "Walk Nell's observation circuit", "Walk Nell's three observation markers along the park paths. Stop at each to collect a note for your garden plan. Look around at your own pace.", [
                ("cleveland_meadow", "Look across the garden path", "Garden note 1: pollinator-friendly planting needs food as well as a place to reproduce."),
                ("cleveland_shade", "Pause at the shaded trail bend", "Garden note 2: a habitat needs shelter as well as flowers."),
                ("cleveland_desk", "Return to the notebook", "Garden note 3: Nell's little plan needs nectar, host plants, shelter and water.")]),
            plan("cleveland_desk", "Plan a pocket habitat", "Fit a complete habitat into seven planting tokens. Nell's demonstration plan needs all four habitat benefits in the checklist.", 7,
                 {"Nectar": 2, "Host plants": 1, "Shelter": 1, "Water": 1}, [
                     ("Milkweed patch", 2, {"Host plants": 1, "Nectar": 1}),
                     ("Mixed flowering patch", 2, {"Nectar": 2}),
                     ("Sheltered native shrub", 2, {"Shelter": 1}),
                     ("Shallow water feature", 1, {"Water": 1}),
                     ("Large flower display", 5, {"Nectar": 4})]),
            go("quarry_view", "Follow the park paths to the Rock Quarry Garden photo stop."),
            photo("quarry_view", "Take a photo for the guide from the path-side garden stop."),
            deliver("cleveland_desk", "cleveland_labels", "plant_label_envelopes", "Pick up Nell's labels at the notebook, then bring them to the marked park handoff."),
            talk("nell_calder", "Return to Nell and show her how the guide came together.")],
    },
    {
        "id": "q_world_west_end_print", "giver": "kit_morales", "title": "Impressions of the West End",
        "region": "West End & Reedy Riverwalk", "duration": "15–20 min", "reward_bucks": 650,
        "description": "Kit needs a print for a neighborhood exchange. Collect exterior texture studies, solve a nine-pad printing puzzle, and carry the edition to a small West End display.",
        "intro": "Kit holds up a print with one enormous accidental ink blot. ‘That's the experimental edition. Let's make the edition people can actually read.’",
        "outro": "Kit numbers the first clean print and gives it to you. ‘You can walk past a place a hundred times before you notice its rhythm. Now you have a little of that rhythm to take home.’ The exchange keeps the rest of your edition.",
        "souvenir": {"id": "souvenir_west_end_print", "name": "West End · Print No. 1", "description": "Kit's two-color study of riverwalk brickwork and West End windows, signed by both of you. The ink blot is on the back."},
        "sources": [ARTS],
        "steps": [
            route("west_end_workshop", "Collect three texture studies", "Walk the outdoor markers from the riverwalk into the West End. Stop to study brickwork, windows and the overall streetscape.", [
                ("west_end_brick", "Study the brick rhythm", "Sketch 1: repeat a small mark to suggest brick without copying every brick."),
                ("west_end_windows", "Study the window rhythm", "Sketch 2: leave paper between the dark shapes so the windows can breathe."),
                ("west_end_view", "Study the streetscape silhouette", "Sketch 3: one clear silhouette can hold the whole print together.")]),
            photo("west_end_view", "Photograph the West End streetscape for Kit's reference sheet."),
            service("west_end_workshop", "Pull a clean stencil proof", "stencil", "Match the small target proof. Pressing a square flips that ink pad and its direct neighbors. Hints are available whenever you want them.",
                    target=[0, 1, 0, 1, 1, 1, 0, 1, 0], scramble=[0, 4, 8, 2]),
            deliver("west_end_workshop", "west_end_print_drop", "numbered_print_edition", "Collect the numbered edition and follow the streets to the print exchange near the ballpark."),
            plan("west_end_print_drop", "Arrange the small display", "The exchange has six setup tokens. Make the print visible, give visitors room, and credit the people who made it.", 6,
                 {"Visibility": 2, "Room to pass": 1, "Artist credit": 1}, [
                     ("Wall-height display rail", 2, {"Visibility": 2}),
                     ("Clear floor plan", 2, {"Room to pass": 1}),
                     ("Large caption card", 1, {"Artist credit": 1}),
                     ("Full display cabinet", 5, {"Visibility": 3, "Artist credit": 1}),
                     ("Small raised easel", 3, {"Visibility": 1, "Room to pass": 1})]),
            talk("kit_morales", "Return to Kit's outdoor print table for your signed first edition.")],
    },
    {
        "id": "q_world_furman_echoes", "giver": "ellis_cho", "title": "A Bell Between Places",
        "region": "Furman Lake", "duration": "10–15 min on campus", "reward_bucks": 750,
        "description": "Ellis is making an audio postcard about the Bell Tower. Echo three short chime phrases, walk a lakeside circuit, and connect a new photograph to the tower's two-campus history.",
        "intro": "Ellis presses Record, waits, then laughs. ‘A beautiful recording of me forgetting what I meant to say. Help me give this postcard a beginning, middle and end?’",
        "outro": "Ellis plays the finished postcard: a short tune, the lakeside walk, and the story of two campuses. ‘Now it sounds like being somewhere with a friend.’ You keep a little three-note chime card.",
        "souvenir": {"id": "souvenir_three_note_bell", "name": "Ellis's Three-Note Chime", "description": "An original game melody from your audio postcard, written in note names so you can replay it without sound."},
        "sources": [BELLS],
        "steps": [
            go("furman_listen", "Travel north to Furman, then meet the listening marker on dry land beside the lake."),
            service("furman_listen", "Echo Ellis's chime phrases", "echo", "Watch or listen to each short phrase, then play it back in order. There is no reaction timer. Replay the phrase or turn on the written score at any time.",
                    notes=["Low · C", "Middle · E", "High · G"], frequencies=[261.63, 329.63, 392.0], rounds=[[0, 2, 1], [1, 0, 2, 1], [2, 1, 0, 2, 0]]),
            photo("furman_tower_view", "Take a Bell Tower photo from the dry land approach; the tower itself is not a required climb."),
            route("furman_tower_view", "Walk the audio postcard route", "Visit each land-side marker and pause to let Ellis's recorder settle. Ellis wrote the little tune for this postcard; the tower provides its setting.", [
                ("furman_path_north", "Record the north-side pause", "Postcard note 1: leave a moment of quiet before the melody."),
                ("furman_path_south", "Record the south-side pause", "Postcard note 2: let the story change with the view."),
                ("furman_desk", "Bring the postcard back to Ellis", "Postcard note 3: the tower links the old downtown campus to this lakeside setting.")]),
            question("furman_desk", "Write the postcard caption", "Furman's first tower stood downtown in 1854. What is the tower beside the lake?", [
                "The original tower moved here stone by stone in 1854",
                "A replica dedicated on this campus in 1965",
                "A former railway signal tower"], 1, "Ellis's source card says the lakeside replica was dedicated in 1965."),
            talk("ellis_cho", "Give Ellis the finished audio postcard and collect your three-note keepsake.")],
    },
    {
        "id": "q_world_hampton_relay", "giver": "ravi_mercer", "title": "Good Neighbors, Full Panniers",
        "region": "Hampton Station & the Trail", "duration": "12–18 min", "reward_bucks": 700,
        "description": "Ravi's neighborhood repair afternoon needs supplies. Balance the pannier load, collect a parcel at the Cafe, ride a three-stop relay, and print the crew's little spoke-card emblem.",
        "intro": "Ravi has fixed three bikes and misplaced three pencils. ‘I am very good at keeping wheels turning. Inventory is where I need a partner.’",
        "outro": "Ravi clips a small card between two fingers and makes an exaggerated engine noise. ‘Official sound of a successful supply run.’ The repair afternoon has what it needs, and you have a new trail friend.",
        "souvenir": {"id": "souvenir_neighbor_spoke_card", "name": "Good Neighbor Spoke Card", "description": "Ravi's hand-printed relay emblem, with the three handoff stops marked on its reverse."},
        "sources": [HAMPTON],
        "steps": [
            plan("hampton_workshop", "Balance the repair-day load", "Choose a useful load within seven pannier spaces. The repair afternoon needs tools, replacement parts and something to help volunteers refuel.", 7,
                 {"Tools": 2, "Parts": 2, "Refuel": 1}, [
                     ("Compact shared tool roll", 2, {"Tools": 2}),
                     ("Tubes and patch supplies", 3, {"Parts": 2}),
                     ("Water and snack parcel", 2, {"Refuel": 1}),
                     ("Full workshop toolbox", 5, {"Tools": 4}),
                     ("Display wheel and tire", 4, {"Parts": 1, "Tools": 1})]),
            deliver("hampton_workshop", "cafe_pickup", "repair_day_order", "Carry the order to the Cafe's outdoor pickup marker. Your bike from Mike is enough for the relay."),
            route("cafe_pickup", "Ride the neighbor relay", "Ride the three markers in order on a bike, e-bike, cargo bike or handcycle. Slow to a full stop at each handoff. There is no time limit; fast travel pauses the leg until you return to its start.", [
                ("relay_north", "Stop at the north relay marker", "First handoff complete: tool roll checked and secured."),
                ("relay_bend", "Stop at the returning trail bend", "Second handoff complete: replacement supplies accounted for."),
                ("hampton_trail", "Stop at the Hampton trail handoff", "Final handoff complete: the volunteers' parcel made it home.")], ["bike", "ebike", "cargo_bike", "handcycle"]),
            photo("hampton_courtyard", "Photograph the Hampton courtyard for the repair crew's album."),
            service("hampton_workshop", "Print the relay emblem", "stencil", "Make the crew's spoke-card emblem match the target proof. A press flips that square and its direct neighbors. You can ask for the next move.",
                    target=[1, 0, 1, 0, 1, 0, 1, 0, 1], scramble=[1, 3, 6, 8]),
            talk("ravi_mercer", "Return to Ravi for the crew's spoke card and your relay reward.")],
    },
]

CHARACTERS = [
    ("mira_sutton", "Mira Sutton", "she/her", "female", "adult", "sturdy", "gardener", "curls", "#80543C", "#29221E", "#39856A", "unity_fielddesk",
     "A fictional neighborhood field volunteer who records careful observations on a comically battered clipboard. Patient, dryly funny, and happier asking a good question than giving a lecture.",
     "The river did the hard work. I mostly chase my paperwork. Want to help me put together a field notebook?",
     "I used to write down everything. Now I try to write down what makes me notice the place better. The clipboard has survived three bicycles and one very determined gust.",
     "Walk my three-stop river circuit, take a photo from the bank, and use the planning board to give flood space, habitat and people a fair share. Bring Devon the finished notes, then come back to me.",
     "Devon is drawing a welcome map by the main park path. Your field notes will give that map a river story as well as arrows.",
     "I still have the coffee-ring copy of our notebook. Every time I open it I remember to leave a little more room around the river."),
    ("devon_pratt", "Devon Pratt", "they/them", "male", "adult", "slim", "hoodie", "crop", "#B67F56", "#37231B", "#E4A63D", "unity_welcome",
     "A fictional mapmaker organizing a family meet-up. Enthusiastic about legible maps, optional detours and letting people set their own pace; carries more pencils than necessary.",
     "I've drawn the attractions. Now I need to know how a whole group gets between them happily. Want to test my map?",
     "I once drew a very beautiful map nobody could follow. These days I ask somebody to walk it before I get attached to the lettering.",
     "Pack the welcome cart, deliver it to the west meeting point, and walk our four regrouping stops. Bring back a ground-level tower photo and help me finish the legend.",
     "Mira knows the river, Nell knows the garden walks, and Kit is always making something for somebody. A map gets better when more people write on it.",
     "Our route has doodles on it now. Apparently every regrouping stop also deserves a rabbit. I am taking that as an excellent review."),
    ("nell_calder", "Nell Calder", "she/her", "female", "senior", "average", "gardener", "bob", "#F0CBA9", "#D9D7CF", "#9776B3", "cleveland_desk",
     "A fictional retired science teacher and garden-walk enthusiast. Keeps paper bookmarks shaped like insects and likes practical, small-scale experiments.",
     "Cleveland Park has a real pollinator garden. My little demonstration guide needs a field tester with good walking shoes and no fear of paper butterflies.",
     "After teaching science I discovered I missed the questions more than the marking. Garden walks are perfect: wonderful questions, very little marking.",
     "Walk my observation circuit, balance a small habitat plan, and take a Rock Quarry Garden photo. Then collect the labels here and carry them to the park handoff before we finish the guide.",
     "Devon's Unity map convinced me to stop writing directions like ‘past that tree you know.’ Now every stop has a name. Revolutionary stuff.",
     "The guide gets borrowed all the time. I keep telling people the best page is the one they close so they can look around."),
    ("kit_morales", "Kit Morales", "they/them", "female", "adult", "athletic", "casual", "ponytail", "#C18A62", "#32251F", "#B65B45", "west_end_workshop",
     "A fictional independent printmaker working at an outdoor table by the Reedy Riverwalk, not a representative of Artisphere. Cheerful about mistakes and serious about crediting collaborators.",
     "The West End gives you patterns everywhere you look. My press gives you ink everywhere you don't. Help me turn one into the other?",
     "I'm a printmaker. A good day ends with one satisfying print and exactly as many fingers as it started with. Usually those fingers are all blue.",
     "Walk the exterior studies, bring me a reference photo, and solve the stencil proof. Deliver the clean edition to the West End exchange, arrange the little display, and come back for print number one.",
     "Artisphere brings people downtown to share art. I like carrying a little of that make-it-together spirit into an ordinary afternoon.",
     "Print number one always belongs to the person who helped make it possible. Yours has the honest-to-goodness experimental ink blot on the back."),
    ("ellis_cho", "Ellis Cho", "he/him", "male", "adult", "slim", "furman", "long", "#E2B98E", "#251F24", "#72538F", "furman_desk",
     "A fictional student who makes audio postcards and writes every melody in note names. Curious about history, easily amused by recording mistakes, and attentive to people who prefer visual cues.",
     "I'm making an audio postcard about the tower. Can you help me remember a tune long enough to record the rest of the story?",
     "An audio postcard is a tiny recording of a place. Mine have a remarkable amount of zipper noise. The three-note tune is my own, so nobody can tell me I've played it wrong except me.",
     "Find the listening marker, echo three short phrases, and photograph the tower from the land approach. Walk the postcard stops, then help me write the caption about the old and new campuses.",
     "The original tower stood downtown in 1854. Furman's history page says this lakeside replica was dedicated in 1965. That's a good journey for a very short postcard.",
     "I finally got a clean take. Then I kept the part where we laughed anyway. That's the part that sounds most like the afternoon."),
    ("ravi_mercer", "Ravi Mercer", "he/him", "male", "adult", "average", "cycling", "cap", "#956247", "#30231C", "#338EAB", "hampton_workshop",
     "A fictional neighborhood repair volunteer with a talent for wheel truing and an alarming pencil-loss rate. Values steady handoffs and shared tools over racing.",
     "Repair afternoon is nearly ready. Nearly is doing a lot of work in that sentence. Want to help with the supply relay?",
     "I like a bike you can fix, tools you can share, and a ride with an excuse to stop. I can offer you all three. You may have to bring your own pencil.",
     "Balance the pannier load, carry the order to the Cafe pickup, then ride our three handoff stops back toward Hampton. Take a courtyard photo and help me print the crew's spoke card.",
     "Hampton sits by a Swamp Rabbit Trail spur. The good part of a neighborhood relay is seeing how much you can connect with a short ride and a few people willing to help.",
     "The tools made it, the bikes got fixed, and I only lost two pencils. A personal best. Your spoke card has earned a place in the crew's album."),
]


def build() -> None:
    npcs, dialogue = [], {}
    by_giver = {q["giver"]: q for q in QUESTS}
    for row in CHARACTERS:
        nid, name, pronouns, sex, age, body, outfit, hair, skin, hair_color, color, home, personality, greeting, about, brief, connection, after = row
        q = by_giver[nid]
        q.update(story=True, world_mission=True, repeatable=False, requires="q_mike_pizza", unlock=q["souvenir"]["id"])
        npcs.append({"id": nid, "name": name, "pronouns": pronouns, "sex": sex, "age_band": age,
                     "body_type": body, "outfit": outfit + " clothes", "outfit_style": outfit, "hair": hair,
                     "home": WORLD + home, "schedule": [{"start_hour": 0, "end_hour": 24, "place": WORLD + home}],
                     "personality": personality, "greetings": [greeting, brief, after], "dialogue_id": nid,
                     "requires": "q_mike_pizza", "story": True, "fictional": True,
                     "skin_colour": skin, "hair_colour": hair_color, "outfit_colour": color})

        def node(text, choices=(), effects=()):
            return {"text": text, "choices": [{"text": t, "next": n, **extra} for t, n, extra in choices], "effects": list(effects)}

        dialogue[nid] = {"start": "start", "nodes": {
            "start": node(greeting, [("Tell me about the mission.", "brief", {}), ("Tell me about yourself.", "about", {}),
                                      ("How did our project turn out?", "after", {"if": "unlocked:" + q["souvenir"]["id"]})]),
            "about": node(about, [("How does this connect to the neighborhood?", "connection", {}), ("Let's hear the plan.", "brief", {})]),
            "connection": node(connection, [("I'd like to help.", "brief", {})]),
            "brief": node(brief + " Finish the project for %d Rabbit Bucks and %s. You can pause whenever you like." % (q["reward_bucks"], q["souvenir"]["name"]),
                          [("Let's do it.", "accept", {}), ("I'll come back later.", None, {})]),
            "accept": node("The World Missions board keeps your route and progress. Follow the mission card to the next stop. I'll be right here when you return.", effects=["give_quest:" + q["id"]]),
            "after": node(after, [("I'm glad we made it together.", None, {})]),
        }}
    merges = [
        ("data/activities/quests.json", "quests", QUESTS), ("game/data/content/quests.json", "quests", QUESTS),
        ("data/npc/npcs.json", "npcs", npcs), ("game/data/content/npcs.json", "npcs", npcs),
        ("data/npc/dialogue.json", None, dialogue), ("game/data/content/dialogue.json", None, dialogue),
        ("game/data/content/story_places.json", None, {"world_" + key: value for key, value in SITES.items()}),
    ]
    for relative, key, additions in merges:
        path = ROOT / relative
        data = json.loads(path.read_text())
        if key:
            index = {entry["id"]: i for i, entry in enumerate(data[key])}
            for entry in additions:
                if entry["id"] in index:
                    data[key][index[entry["id"]]] = entry
                else:
                    data[key].append(entry)
        else:
            data.update(additions)
        path.write_text(json.dumps(data, indent=2) + "\n")
    print("Merged %d World Missions, %d fictional residents, %d outdoor mission stops." % (len(QUESTS), len(npcs), len(SITES)))


if __name__ == "__main__":
    import os as _o, sys as _s; _s.path.insert(0, _o.path.join(_o.path.dirname(_o.path.abspath(__file__)), ".")); import srs_write_gate; srs_write_gate.require("data/activities + data/npc + game/data/content json", mirrors=True)  # b36: real data build only with --write (docs/TESTING.md)
    build()
