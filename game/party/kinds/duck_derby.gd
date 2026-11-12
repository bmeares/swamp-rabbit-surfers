extends RefCounted
# Reedy River Duck Derby: kind descriptor. Owned by the game (duck_derby.gd). Plain data only: this file must stay
# free of preloads so lobby copy, touch controls and saved-config checks can read it without loading the
# game. Every field is documented in party/game_kinds.gd.
const MODULE:="res://party/duck_derby.gd"
const CLOCK:=150.0 # hard cap: toss + race + victory (duck_derby.gd ROUND_SECONDS reads this)
static func descriptor() -> Dictionary:
 return {"title":"Reedy River Duck Derby","family":"River","name":"Reedy River Duck Derby","venue":"Reedy River Duck Derby",
  "description":"Toss your rubber duck into the Reedy at RiverPlace, then steer it down the current: ride the fast thread and the bread crumbs, hop rocks, bump rivals and pick your chute over Reedy River Falls. First duck under the finish banner wins; every place scores for your team.",
  "goal":"Toss · Ride the current · Win over the falls","stage_goal":"Toss your duck · Ride the current · Over the falls to the banner",
  "clock":CLOCK,"team":true,"tiebreak":"winning duck", # team_score() adds TIE_BREAK (+0.5) to the winning duck's team
  "help":"Toss on the meter, then steer your duck down the current: Burst to paddle, Hop over rocks, bump rivals and pick a chute over the falls.",
  "dive":"hub","interact":"toybox","stream":true,
  # The rider body is the duck: "stationary" only stops walking. Touch still needs the stick (steer/paddle) and Jump (hop).
  # Use is the HUD's Toss (toss phase) and Burst (race): the caption names both with the same words.
  "touch":{"compact":true,"stick":true,"stationary_buttons":["use","jump","pause"],"use":"Toss / Burst"},
  "state":"duck","rider_nodes":[],
  "awards":[["duck_wins","Top Duck","derby win"],["duck_bumps","Bumper Duck","bumps"],["duck_great","Golden Arm","great throw"],["duck_spins","Spin Cycle","spins"]]}
