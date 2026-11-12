extends RefCounted
# Unity Park Foam Tag: kind descriptor. Owned by the game (ground_shootout.gd). Plain data only: this file must stay
# free of preloads so lobby copy, touch controls and saved-config checks can read it without loading the
# game. Every field is documented in party/game_kinds.gd.
const MODULE:="res://party/ground_shootout.gd"
static func descriptor() -> Dictionary:
 return {"title":"Unity Park Foam Tag","family":"Park","name":"Unity Park Foam Tag","venue":"Unity Park Foam Tag",
  "description":"Blue and Gold laser tag with foam darts. A hit knocks a rival flat. Climb the stairs to shoot down from the decks, grab the bridge power-up and chain tags for double points. The team with the most tags after 90 seconds wins.",
  "goal":"Knock rivals down · Take the decks · Chain tags","stage_goal":"Knock rivals down · Take the high decks · Most team tags wins",
  "clock":90.0,"team":true,
  "hud":[["party_fire","Fire"],["bell","Dive"],["use","Return"]],
  "help":"Aim with the crosshair, take the stairs to the decks and tag the other team. A hit knocks a rival flat; chained tags score double.",
  "dive":"hub","interact":"module","stream":true,
  "touch":{"buttons":["bell","mode","use","jump","sprint","pause"],"bell":"Fire","mode":"Dive","use":"Return"}, # b93: Return (Use) was promised by the HUD hint but had no touch button
  "state":"shootout","rider_nodes":["PartyToy","PartyAim"],
  "awards":[["points","Sharpshooter","tag points"],["hits","Foam Magnet","times tagged"]]}
