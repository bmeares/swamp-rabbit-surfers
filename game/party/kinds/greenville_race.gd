extends RefCounted
# Greenville Cup: kind descriptor. Owned by the game (greenville_racing.gd). Plain data only: this file must stay
# free of preloads so lobby copy, touch controls and saved-config checks can read it without loading the
# game. Every field is documented in party/game_kinds.gd.
const MODULE:="res://party/greenville_racing.gd"
static func descriptor() -> Dictionary:
 return {"title":"Greenville Cup","family":"City racing","name":"Greenville Cup Racing","venue":"Greenville Cup",
  "description":"Race Greenville like a maxed-out Reedy Rides rider. Power orbs stack Speed, Sprint and Jump every lap, so the race escalates; take the street or leap the rooftop line, sprint the straights and pop rivals to knock their power loose. Nine rides, each its own playstyle.",
  "goal":"Stack power · Sprint · Take the rooftops","stage_goal":"Grab power orbs · Sprint · Take the rooftops · Finish first",
  "clock":240.0,"team":false,"hud_owner":"dashboard",
  "hud":[["jump","Hop"],["party_fire","Item"],["use","Return"]],
  "help":"Return puts you back on the course. Release forward to coast; pull back to brake. Grab power orbs, draft behind rivals and land facing forward.",
  "dive":"hub","interact":"module","foot":false,"items":true,"stream":true,"stream_bots":false,"course_picker":"race",
  "touch":{"bell":"Item"},
  "state":"racing","rider_nodes":["PartyRacingHop","PartyRaceJetpack","PartyRaceSprintFx","PartyRaceCart","PartyRaceFinish"],"awards":[]}
