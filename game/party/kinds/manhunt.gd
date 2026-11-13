extends RefCounted
# Downtown After Dark: kind descriptor. Owned by the game (playground_games.gd). Plain data only: this file must stay
# free of preloads so lobby copy, touch controls and saved-config checks can read it without loading the
# game. Every field is documented in party/game_kinds.gd.
const MODULE:="res://party/playground_games.gd"
static func descriptor() -> Dictionary:
 return {"title":"Downtown Chase","family":"After Dark","name":"Downtown After Dark","venue":"Downtown After Dark",
  "description":"Score by staying near the searcher without getting tagged. Chase through downtown alleys, collect lanterns and reach lit refuges. Everyone takes a turn hunting; caught runners rejoin. Online players on separate screens play hide-and-seek instead.",
  "goal":"Stay close without getting tagged · Collect points","stage_goal":"Stay near searchers to score · Escape tags",
  "clock":240.0,"team":false,
  "hud":[["bell","Dive"],["jump","Jump"],["use","Return"]],
  "help":"Stay within 40 ft of a searcher for +1 every 2 seconds, or within 20 ft for +2. You must be visible and vulnerable; tags or leaving the area reset bonus progress. Radar shows nearby searchers in red and hiders in teal, with rings at 20 and 40 ft. Yellow rings mark searcher pings. Lanterns and lit refuges also score in rotating pursuit.",
  "dive":"use","interact":"toybox","course":"downtown",
  "touch":{"compact":true,"bell":"Dive","bell_at":"mode"},
  "state":"playground","rider_nodes":[],
  "awards":[["pursuit_tags","Bloodhound","tags"],["tags_made","Bloodhound","tags"],["proximity_points","Close Call","close-call points"],["lanterns","Lantern Hoarder","lanterns"],["pursuit_escapes","Escape Artist","refuges"],["hits","Caught Red-Handed","times caught"]]}
