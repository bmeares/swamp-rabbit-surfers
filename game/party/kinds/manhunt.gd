extends RefCounted
# Downtown After Dark: kind descriptor. Owned by the game (playground_games.gd). Plain data only: this file must stay
# free of preloads so lobby copy, touch controls and saved-config checks can read it without loading the
# game. Every field is documented in party/game_kinds.gd.
const MODULE:="res://party/playground_games.gd"
static func descriptor() -> Dictionary:
 return {"title":"Downtown Chase","family":"After Dark","name":"Downtown After Dark","venue":"Downtown After Dark",
  "description":"Race through downtown alleys to lit refuges while a hunter pursues you. Everyone takes a turn hunting; caught runners rejoin. Online players on separate screens play hide-and-seek instead.",
  "goal":"Reach refuges · Chase rivals · Take turns hunting","stage_goal":"TEAL runs · RED tags · Tagged runners join RED",
  "clock":240.0,"team":false,
  "hud":[["bell","Dive"],["jump","Jump"],["use","Return"]],
  "help":"Use alleys and cover; follow the current objective. Runners score at lanterns and lit refuges.",
  "dive":"use","interact":"toybox","course":"downtown",
  "touch":{"compact":true,"bell":"Dive","bell_at":"mode"},
  "state":"playground","rider_nodes":[],
  "awards":[["pursuit_tags","Bloodhound","tags"],["tags_made","Bloodhound","tags"],["lanterns","Lantern Hoarder","lanterns"],["pursuit_escapes","Escape Artist","refuges"],["hits","Caught Red-Handed","times caught"]]}
