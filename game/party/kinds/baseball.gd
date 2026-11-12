extends RefCounted
# Fluor Field Fort Fight: kind descriptor. Owned by the game (arcade_games.gd; rules in bat_chaos.gd). Plain data only: this file must stay
# free of preloads so lobby copy, touch controls and saved-config checks can read it without loading the
# game. Every field is documented in party/game_kinds.gd.
const MODULE:="res://party/arcade_games.gd"
static func descriptor() -> Dictionary:
 return {"title":"Fluor Field Fort Fight","family":"Ballpark","name":"Fluor Field Fort Fight","venue":"Fluor Field",
  "description":"Three ways to wreck the rival fort: slug exploding mortar balls from your tee, charge across no-man's-land and BONK riders and blocks with your bat, or man the rapid-fire pitching machine to pin chargers down. Level the fort for a FORT DOWN bonus.",
  "goal":"Mortar · Charge · Turret · Level their fort","stage_goal":"Mortar from the tee · Charge and BONK · Man the turret · Most points wins",
  "clock":90.0,"team":true,
  "hud":[["party_fire","Swing"],["use","Turret"],["bell","Dodge"]],
  "help":"Tee: Swing launches exploding mortar balls (block +1, direct hit +3). Charge: Swing BONKs riders (+2) and smashes blocks. Turret: man the pitching machine and hold Swing to fire until it overheats. Level a fort for +5.",
  "dive":"module","interact":"module","stream":true,"swing_rpc":true,
  "touch":{"compact":true,"buttons":["bell","mode","use","jump","sprint","pause"],"stationary_buttons":["bell","use","pause"],"bell":"Swing","mode":"Dodge","use":"Turret","bell_at":"use","use_at":"mode","mode_at":"bell"},
  "state":"longball","rider_nodes":["PartyBatSwing","PartyBatGrip"],
  "awards":[["points","Top Scorer","points"],["bonks","Bonk Master","bonks"],["turret_kos","Pitching Machine","barrage knockdowns"],["fort_hits","Wrecking Crew","blocks"],["rider_tags","Bullseye","direct hits"],["launches","Launch Pad","mortars"]]}
