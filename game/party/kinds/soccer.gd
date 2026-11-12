extends RefCounted
# Unity Park Soccer: kind descriptor. Owned by the game (team_games.gd). Plain data only: this file must stay
# free of preloads so lobby copy, touch controls and saved-config checks can read it without loading the
# game. Every field is documented in party/game_kinds.gd.
const MODULE:="res://party/team_games.gd"
static func descriptor() -> Dictionary:
 return {"title":"Unity Park Soccer","family":"Park","name":"Unity Park Soccer","venue":"Unity Park",
  "description":"One big ball, two teams and a walled pitch. Tap to pass, hold and release for power, or bounce a pass off the boards. Dive across a shot to save your goal.",
  "goal":"Pass, shoot and defend your goal","stage_goal":"Tap Kick to pass · Hold Kick to shoot · Score in the rival net",
  "clock":0.0,"cup_clock":120.0,"team":true,"score_unit":"goals","charge":true,
  "hud":[["party_fire","Kick"],["bell","Dive"]],
  "help":"Tap Kick to pass; hold and release it for a power shot. Dive across a shot to save your goal. A tie goes to golden-goal overtime.",
  "dive":"hub","interact":"none","stream":true,
  "touch":{"compact":true,"buttons":["bell","mode","jump","sprint","pause"],"bell":"Kick","mode":"Dive","use":"Grab / Throw","bell_at":"use"},
  "state":"team_game","rider_nodes":["PartyKickPose"],
  "awards":[["goals","Golden Boot","goals"],["saves","Brick Wall","saves"],["tackles","Crunch Time","tackles"],["assists","Playmaker","assists"],["tackled","Crash Test Dummy","times flattened"]]}
