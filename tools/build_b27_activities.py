#!/usr/bin/env python3
"""Idempotent b27 authored activities/dialogue; preserves existing quest IDs/steps."""
import copy
import json
from pathlib import Path

import os as _o, sys as _s; _s.path.insert(0, _o.path.join(_o.path.dirname(_o.path.abspath(__file__)), ".")); import srs_write_gate; srs_write_gate.require("data/activities + data/npc + game/data/content json", mirrors=True)  # b36: real data build only with --write (docs/TESTING.md)
ROOT = Path(__file__).resolve().parents[1]
def read(path): return json.loads((ROOT / path).read_text())
def write(path, value): (ROOT / path).write_text(json.dumps(value, indent=2, ensure_ascii=False) + "\n")

raw = read("game/data/content/quests.json")
quests = {q["id"]: q for q in raw["quests"]}
dialogue = read("game/data/content/dialogue.json")
npcs = read("game/data/content/npcs.json")

def layout(place, label, pieces, rules, *, width=4, height=4, entry=8, exit=11, blocked=None, brief="", submit="Open this layout"):
    return dict(type="service", activity="layout", place=place, label=label, mode="walk", width=width, height=height,
                entry=entry, exit=exit, blocked=blocked or [], reserved=[], pieces=[dict(id=k, name=n, short=s) for k,n,s in pieces],
                rules=[dict(kind=k, a=a, b=b, label=l, **({"distance":d} if d else {})) for k,a,b,l,d in rules],
                brief=brief, submit=submit)

def route(place, label, stops, brief):
    return dict(type="service", activity="route", place=place, label=label, mode="walk", allowed_modes=["walk"], brief=brief,
                checkpoints=[dict(place=p,label=l,note=n,radius=8.0,hold_seconds=1.5) for p,l,n in stops])

def stencil(place, label, target, scramble, brief):
    return dict(type="service", activity="stencil", place=place, label=label, mode="walk", target=target, scramble=scramble, brief=brief)

q = quests["q_shannon_tour"]
q["steps"][0] = route("story:tour_falls", "Lead the Falls Park welcome walk", [
    ("story:world_west_end_brick", "Regroup beside the riverwalk brickwork", "The visitors have caught up. Leave room for people passing through."),
    ("story:world_west_end_view", "Pause at the West End streetscape", "The group has its bearings: riverwalk behind you, neighborhood streets ahead."),
    ("story:tour_falls", "Bring the group back to Falls Park", "The whole group is back together. Now lay out its bridge meeting point.")],
    "Walk the three stops and let the group catch up at each. Release movement in the marker until its hold bar fills. There's no timer.")
q["steps"][1] = layout("story:tour_bridge", "Arrange the bridge meet-up", [
    ("map","Route map","Map"),("seat","Rest seats","Seats"),("shade","Shade canopy","Shade"),("rack","Bike parking","Racks")], [
    ("entry","map","","Put the map beside IN",1),("adjacent","seat","shade","Put shade next to the seats",1),
    ("apart","rack","seat","Give the seats room away from bike parking",2)], blocked=[1,5,13],
    brief="Design the group's fictional meeting terrace beside Liberty Bridge. The blue tiles are river; keep a walking path across the board and leave breathing room around the seats.")
q["steps"][2] = dict(type="photo",place="story:tour_main",hint="Save a Main Street postcard for the visiting group's welcome album.")
q["description"] = "Lead a Falls Park walk, arrange a bridge-side meeting point, and bring Shannon a Main Street postcard."
q["intro"] = "Shannon's visitors need a guide. Lead a short riverwalk, design their meeting space, and photograph Main Street for the group album."

q = quests["q_tima_daycare"]
q["steps"][0] = layout("story:daycare_mchan", "Build the neighborhood play-space plan", [
    ("play","Play corner","Play"),("seat","Carer seats","Seats"),("pickup","Pickup desk","Pickup"),("garden","Quiet garden","Garden")], [
    ("entry","pickup","","Place pickup beside IN",1),("adjacent","seat","play","Keep carer seats next to play",1),
    ("apart","play","pickup","Leave two tiles between play and pickup",2)],
    brief="Move the furniture on Tina's tabletop model. Make a clear pickup route, put carers beside the play corner, and keep busy arrivals away from play.",submit="Use this play-space plan")
q["steps"][1] = dict(type="deliver",**{"from":"story:daycare_mchan","to":"story:daycare_main"},item="neighborhood_play_kits")
q["description"] = "Arrange Tina's daycare model and carry the play kits to the downtown opening."
q["intro"] = "A good opening starts with useful work: lay out the neighborhood play space, then bring its play kits to the downtown team."

q = quests["q_knox_district"]
q["requires_all"] = ["q_mike_pizza","q_steve_concert","q_shannon_tour","q_tima_daycare","q_mary_parade",
    "q_world_unity_wetlands","q_world_unity_welcome","q_world_cleveland_pollinators","q_world_furman_echoes",
    "q_world_hampton_relay","q_world_west_end_print","q_world_reedy_field_notes"]
q["steps"][0] = layout("story:conference_plan", "Design the riverfront commons", [
    ("map","Welcome map","Map"),("seat","Public seats","Seats"),("shade","River shade","Shade"),("stage","Small stage","Stage"),("rack","Bike parking","Racks")], [
    ("entry","map","","Put the welcome map beside IN",1),("adjacent","seat","shade","Shade the public seats",1),
    ("apart","stage","rack","Separate the stage from bike parking",2)],blocked=[0,3],
    brief="Bring the neighborhood projects together on a new riverfront model. Fit every piece, keep the public route open, and make the gathering space work for arrivals and people resting.",submit="Approve this commons layout")
q["steps"][2] = route("story:conference_bowater", "Walk the public opening route", [
    ("story:conference_open","Check the riverside welcome point","The riverside arrival is ready for guests."),
    ("story:tour_falls","Check the link back to Falls Park","The opening route connects with the park's public paths."),
    ("story:conference_bowater","Return the opening notes to Bowater","The route is ready. Make the opening banner next.")],
    "Test the public approach yourself. Walk every stop, pause in each marker, and bring the opening route back to the plaza.")
q["steps"][3] = stencil("story:conference_open","Print the riverfront opening banner",[1,0,1,1,1,1,0,1,0],[0,2,3,4,7],
    "Use the skills from the neighborhood print workshop to pull the opening banner. Match every pad to its ink or paper target, then take the finished banner to Knox.")
q["reward_unlocks"] = ["access_riverfront_commons"]
q["outro"] = "The opening belongs to everyone who helped. Your Riverfront Commons pass opens the night-market design studio at the riverside opening point."
q["district_practice"] = dict(access="access_riverfront_commons",name="Riverfront Commons studio",place="story:conference_open",
    description="Visit the riverside opening point for new event layouts. The night-market challenge asks you to balance a lively stage with quieter seating.",activities=[
        layout("story:conference_open","Build the Riverfront Night Market",[("stall","Local maker stall","Stall"),("seat","Quiet seats","Seats"),("stage","Music stage","Stage"),("map","Welcome sign","Sign")],
            [("entry","map","","Keep the sign beside IN",1),("apart","stage","seat","Leave three tiles between music and quiet seats",3),("adjacent","stall","map","Put the maker stall near the welcome sign",1)],
            width=5,height=4,entry=10,exit=14,blocked=[0,4,19],brief="A new free-build challenge at the riverfront studio. Leave a public walking route through a compact night market; make room for both music and quiet conversation.")])
quests["q_steve_concert"]["reward_unlocks"] = ["helmet_west_end"]
quests["q_mary_parade"]["reward_unlocks"] = ["helmet_falls_mist"]

q = quests["q_world_unity_welcome"]
q["steps"][4] = layout("story:world_unity_welcome","Build Devon's welcome-stop map",[
    ("map","Map stand","Map"),("seat","Regroup seats","Seats"),("shade","Shade stop","Shade"),("play","Play table","Play")],
    [("entry","map","","Make the map the first stop beside IN",1),("adjacent","seat","shade","Shade the regrouping seats",1),("apart","play","map","Give arrivals room away from the play table",2)],
    blocked=[1,2],brief="Turn the tested route into a small welcome-area model. Arrange the map, rest stop and play table yourself, leaving a clear path for visitors.")
q["steps"][4].pop("hint", None)
q = quests["q_world_furman_echoes"]
q["steps"][4] = stencil("story:world_furman_desk","Print the audio postcard sleeve",[0,1,0,0,1,0,1,1,1],[1,2,4,6],
    "Ellis has the sound; now make the paper sleeve. Match the bell-tower silhouette using the cross-flip ink pads. The history stays in the story, not a test.")

photo_id = "q_world_reedy_field_notes"
photo = dict(id=photo_id,title="Small Neighbors, Big Greenville",giver="nell_calder",requires="q_world_cleveland_pollinators",story=True,world_mission=True,repeatable=False,
    region="Cleveland Park & Unity Park",duration="20–30 min",reward_bucks=650,unlock="souvenir_reedy_photo_album",reward_unlocks=["access_reedy_field_club"],
    description="Make Nell a field album with an actual bird photo, a rabbit photo and a Unity Park view, then arrange the little exhibition.",
    intro="Nell has marked two quiet observation stops. Find the bird and rabbit beside their markers, frame each in the camera, then bring a Unity Park postcard back for the field album.",
    outro="The album has small neighbors as well as big landmarks. Nell gives you a Field Club pass for the observation-clearing design workshop at her Cleveland Park notebook.",
    souvenir=dict(id="souvenir_reedy_photo_album",name="Small Neighbors Field Album",description="Nell's field album holds a bird, a rabbit, a Unity Park view and the afternoon you spent looking for them."),
    sources=copy.deepcopy(quests["q_world_cleveland_pollinators"]["sources"]),steps=[
        dict(type="go_to",place="story:world_cleveland_meadow",hint="Walk to the garden-path observation marker. Nell's game observation session has a bird ready beside the stop at any hour."),
        dict(type="photo",place="story:world_cleveland_meadow",species_any=["cardinal","carolina_wren","blue_jay","mockingbird"],observation_species="cardinal",radius=35.0,label="Frame a bird at Nell's observation stop",hint="The bird is just east of the marker. Rotate the camera until it is inside the frame; the photo HUD confirms the subject before you save."),
        dict(type="photo",place="story:world_cleveland_shade",species_any=["swamp_rabbit"],observation_species="swamp_rabbit",radius=35.0,label="Frame the rabbit at the shaded stop",hint="Look beside the shaded-path marker for the rabbit. Frame it in the camera and save; a landscape without the rabbit will not count."),
        dict(type="photo",place="story:world_unity_tower_view",hint="Save a ground-level postcard with Honor Tower in view, then return to Nell's Cleveland Park notebook."),
        layout("story:world_cleveland_desk","Arrange Nell's field-album exhibition",[("bird","Bird photo","Bird"),("rabbit","Rabbit photo","Rabbit"),("tower","Tower photo","Tower"),("seat","Viewing seat","Seat")],
            [("entry","bird","","Welcome visitors with the bird photo beside IN",1),("apart","bird","rabbit","Give the two wildlife photos their own space",2),("adjacent","seat","tower","Put a viewing seat beside the tower photo",1)],brief="Place your three photographs and a viewing seat on Nell's exhibition model. Keep the viewing route open and give the small subjects space to stand out.",submit="Open the field-album display"),
        dict(type="talk_to",npc="nell_calder")])
photo["district_practice"] = dict(access="access_reedy_field_club",name="Reedy Field Club",place="story:world_cleveland_desk",
    description="Visit Nell's Cleveland Park notebook to design a quiet observation clearing. This new club exercise is available whenever you want a fresh layout.",activities=[
        layout("story:world_cleveland_desk","Design the quiet observation clearing",[("seat","Watching bench","Bench"),("screen","Plant screen","Plants"),("map","Field guide stand","Guide"),("group","Group waiting spot","Group")],
            [("entry","map","","Keep the field guide near IN",1),("adjacent","seat","screen","Shelter the bench beside the planting",1),("apart","group","seat","Keep waiting groups three tiles from the watching bench",3)],
            width=4,height=5,entry=8,exit=11,blocked=[0,1,16],brief="Arrange an observation clearing with a sheltered seat and a separate waiting area. Keep the public path clear; several quiet layouts can work.")])
quests[photo_id] = photo
existing = {q["id"] for q in raw["quests"]}
if photo_id not in existing: raw["quests"].append(photo)
else:
    raw["quests"] = [photo if q["id"] == photo_id else q for q in raw["quests"]]
for n in npcs["npcs"]:
    if n["id"] == "knox_white": n["quest_gate"] = "q_knox_district"

def node(text, choices=(), effects=(), **more): return dict(text=text,choices=list(choices),effects=list(effects),**more)
def choice(text, next_node, condition=None):
    out = dict(text=text,next=next_node)
    if condition: out["if"] = condition
    return out

profiles = {
"main_st_mike":("q_mike_pizza","A good shift leaves time to notice who's waiting at the door.","Take the scenic blocks. The order on your card will keep the deliveries straight.","Then make it a smooth shift: one pickup, three doorstep handovers, and a tidy ride home."),
"steve_eager":("q_steve_concert","A crowd hears the song. The band hears all the little moments when we help each other stay in it.","Start by finding one color and feeling its pulse. We can take another run whenever you want.","Try holding the long notes cleanly and building a phrase without rushing the next cue."),
"shannon_lavrine":("q_shannon_tour","The best tour leaves space for somebody to point out the thing I walked past a hundred times.","I'll make room for longer pauses. A tour is better when everybody can keep up.","Give the route your own rhythm. Just make sure the last person gets the same welcome as the first."),
"tima_belge":("q_tima_daycare","I notice the small things: where a tired parent can sit, where a child can see a familiar face.","Quiet corners count. Put that care into the model, and let the pickup route stay easy to follow.","Try moving the pieces around before you settle. A different layout can make the same little room feel generous."),
"mary_mcgowan":("q_mary_parade","A parade works because somebody remembers the people at the back, not just the first float.","Choose a ride you enjoy. The rehearsal is here for getting comfortable, and you can try again.","Keep a combo through a whole phrase, then make the held trick look easy. That's plenty of showmanship."),
"knox_white":("q_knox_district","Every neighborhood project brought a different voice. The final opening should sound like all of them.","Then give the commons places to rest as well as places to gather. You know who those seats are for now.","Bring those skills together: a working layout, a real delivery, a public route and a clean opening print."),
"mira_sutton":("q_world_unity_wetlands","My favorite notebook page has a coffee ring where a very important diagram used to be.","Leave the notebook open and take your time. Some observations only arrive after you stop looking for them.","Try a different workable care plan. I like seeing how two people can balance the same needs differently."),
"devon_pratt":("q_world_unity_welcome","I once drew a beautiful map nobody could follow. Now I let somebody walk it before I fall in love with the lettering.","I'll remember that. Our map can make its rest stops easy to find without treating the walk like a race.","Try rearranging the welcome area until it feels like somewhere you'd choose to linger, not just pass through."),
"nell_calder":("q_world_cleveland_pollinators","Teaching taught me to leave space after a question. Garden walks taught me to enjoy the space itself.","The small neighbors reward that pace. When our garden guide is done, I have a bird-and-rabbit photo assignment for you.","Try building the habitat in a different way, then see whether you can frame a small subject as clearly as a landmark."),
"ellis_cho":("q_world_furman_echoes","I edit the zipper noises out of my recordings, then keep the laughter. That seems fair.","Use the slower playback or the written score whenever you like. The quiet between phrases is part of this postcard too.","Try remembering the phrase without the score first. Then print a sleeve you'd actually want to send to somebody."),
"kit_morales":("q_world_west_end_print","I keep the experimental prints. A neat stack of perfect copies never explains how an idea happened.","Undo a press, try another, look again. Paper is much more patient than people think.","See if you can make a clean proof with fewer presses. The hint is there whenever experimentation stops being fun."),
"ravi_mercer":("q_world_hampton_relay","A borrowed tool that comes back clean is a very good kind of thank-you.","An unhurried handoff is a good handoff. There's no prize for scattering the repair supplies along the trail.","Keep the whole relay smooth: pick a useful load, ride each leg and stop cleanly inside every handoff marker.")}
briefs = {
"q_shannon_tour":"Lead the Falls Park welcome walk, arrange the bridge meet-up on the model, and save a Main Street postcard. Then come back and tell me how it felt.",
"q_tima_daycare":"Arrange the neighborhood daycare model, pick up its play kits, and deliver them to the downtown team. Come back once the opening supplies are there.",
"q_knox_district":"Finish the neighborhood projects first. For the final opening, design the commons model, carry the materials, test the public walking route and print the opening banner. Your Commons pass opens a new event-design studio afterward.",
"q_world_unity_welcome":"Pack the cart, deliver it, walk the regrouping stops and photograph the tower. Finish by actually arranging the welcome-stop model, then come back for our map.",
"q_world_furman_echoes":"Echo three phrases, photograph the tower, walk the recording stops and print a paper sleeve for the audio postcard. Then bring the whole little project back here."}
for person,(qid,personal,quiet,bold) in profiles.items():
    old = dialogue[person]["nodes"]
    quest = quests[qid]
    intro = old["start"]["text"]
    about = personal
    connection = old.get("connection", {}).get("text", "Our project is one small part of Greenville. The next marker will show you where to put your help to work.")
    brief = briefs.get(qid, old["brief"]["text"])
    after = old.get("after", {}).get("text", "I'm glad you came back. The useful part of this project is all the people who get to enjoy it now.")
    nodes = {
      "start":node(intro,[choice("Let's work on the project.","brief",f"available:{qid}"),choice("Tell me something about yourself.","about"),choice("Let's catch up.","catchup")]),
      "about":node(about,[choice("I enjoy taking things slowly.","quiet"),choice("I like experimenting and trying a challenge.","bold"),choice("How does this connect to the neighborhood?","connection")]),
      "quiet":node(quiet,[choice("That sounds like my kind of afternoon.","catchup"),choice("Tell me about the project.","brief")],[f"remember:{person}=quiet"]),
      "bold":node(bold,[choice("I'll try putting my own spin on it.","catchup"),choice("Tell me about the project.","brief")],[f"remember:{person}=bold"]),
      "connection":node(connection,[choice("What can I work on next?","directions"),choice("Back to our conversation.","start")]),
      "brief":node(brief,[choice("Let's do it.","accept",f"available:{qid}"),choice("Show me my current task.","directions",f"active:{qid}"),choice("I'll come back later.",None)]),
      "accept":node("Your task is on the mission card. Help explains the controls and what counts. Come back whenever you want to talk.",[],[f"give_quest:{qid}"]),
      "catchup":node("How has the afternoon been treating you?",[choice("What should I do next?","directions"),choice("How did our project turn out?","after",f"completed:{qid}"),choice("Good to see you. I'll keep exploring.",None)],text_if=[
          dict(condition=f"memory:{person}=quiet",text="I remember you like to take things slowly. Found a good place to pause since we last talked?"),
          dict(condition=f"memory:{person}=bold",text="I remember you like to experiment. I hope the afternoon has given you something interesting to try.")]),
      "directions":node("Let's look at the project together.",[choice("Back to our conversation.","start"),choice("I've got it. See you soon.",None)],task_for=qid),
      "after":node(after,[choice("I'm glad we made it together.","catchup"),choice("See you around the neighborhood.",None)])}
    if person == "nell_calder":
        nodes["start"]["choices"][0]["variants"] = [
            choice("Let's make the wildlife photo album.","field_brief",f"available:{photo_id}"),
            choice("Help me with the wildlife assignment.","directions",f"active:{photo_id}")]
        nodes["after"]["choices"].insert(0,choice("Let's make the wildlife photo album.","field_brief",f"available:{photo_id}"))
        nodes["directions"]["task_also"] = photo_id
        nodes["field_brief"] = node("Find the bird at the garden-path marker and the rabbit at the shaded stop. Frame each actual animal and save its postcard; the camera tells you when the subject is ready. Add a Unity Park view, arrange the album exhibition and come back for your Field Club pass.",[
            choice("I'll take the field assignment.","field_accept",f"available:{photo_id}"),choice("Another afternoon.",None)])
        nodes["field_accept"] = node("The first observation marker is in Cleveland Park. This game field session keeps its bird and rabbit ready at any hour, so take the walk at your own pace.",[],[f"give_quest:{photo_id}"])
    dialogue[person] = dict(start="start",nodes=nodes)

for source,native,value in [
    ("data/activities/quests.json","game/data/content/quests.json",raw),
    ("data/npc/dialogue.json","game/data/content/dialogue.json",dialogue),
    ("data/npc/npcs.json","game/data/content/npcs.json",npcs)]:
    write(source,value);write(native,value)
print("b27 activities authored:",len(raw["quests"]),"quests; 10 quizzes replaced; 12 branching story conversations")
