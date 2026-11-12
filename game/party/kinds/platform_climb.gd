extends RefCounted
# Bounce Bump: kind descriptor. Owned by the game (arcade_games.gd). Plain data only: this file must stay
# free of preloads so lobby copy, touch controls and saved-config checks can read it without loading the
# game. Every field is documented in party/game_kinds.gd.
const MODULE:="res://party/arcade_games.gd"
static func descriptor() -> Dictionary:
 return {"title":"Bounce Bump","family":"Bounce","name":"Bounce Bump","venue":"Unity Park Bounce Yard",
  "description":"Bounce between trampolines and contest the gold pad for four seconds. Each rider can claim it once; bump rivals away and aim your landings. Jump near contact for extra height.",
  "goal":"Land on gold · Bump rivals away","stage_goal":"Gold landing +1 · Air bump +1 · Ring-out bonus +2",
  "clock":90.0,"team":true,
  "hud":[["jump","Pump / Hop"],["bell","Dive"],["use","Return"]],
  "help":"Land on gold and bump rivals away; jump near a landing for extra height, and Dive onto the pad to STOMP everyone on it. Gold landing +1, air bump +1, ring-out bonus +2. Gold stays for 4 s; one claim each.",
  "dive":"hub","interact":"module","stream":true,"course_picker":"bounce",
  "touch":{"bell":"Dive","use":"Return"},
  "state":"arcade","rider_nodes":["PartyBounceBumper"],
  "awards":[["stomp_hits","Stomp Star","rivals bucked"],["air_bumps","Bump King","air bumps"],["ringouts","Ring Master","ring-outs"],["gold_landings","Gold Digger","gold landings"],["hits","Frequent Faller","falls"]]}
