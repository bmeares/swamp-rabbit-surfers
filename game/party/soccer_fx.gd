extends Node
# Unity Park Soccer comic presentation on every peer. Diffs the host's
# team_game counters (tackle_seq, save_seq, goal_seq, overtime_seq); the goal
# horn and kick sounds stay in party/audio.gd. No physics, no state writes.
const POP:=preload("res://party/party_pop.gd")
const TEAM_COLORS:=[Color("70baf0"),Color("e8c547")]
const TACKLE_WORDS:=["POW!","WHAM!","THUD!"]
const KEYS:=["tackle_seq","save_seq","goal_seq","overtime_seq","rush_seq"]
var game: RefCounted
var seen: Dictionary={}
var _round:=-1

func _ready():process_mode=Node.PROCESS_MODE_PAUSABLE

func _process(_dt: float):
 var party: Node=game.party if game else null
 if not is_instance_valid(party) or party.state.get("kind","")!="soccer":return
 var state: Dictionary=party.state.get("team_game",{})
 if int(party.state.get("round",-1))!=_round or party.state.get("phase","")=="countdown":
  _round=int(party.state.get("round",-1));for key in KEYS:seen[key]=int(state.get(key,0))
  return
 for key in KEYS:
  var value:=int(state.get(key,0))
  if value>int(seen.get(key,0)):present(party,key,state)
  seen[key]=value

func present(party: Node,key: String,state: Dictionary):
 match key:
  "tackle_seq":
   var word: String=TACKLE_WORDS[int(state.tackle_seq)%TACKLE_WORDS.size()]
   POP.pop(party,POP.position(state.get("tackle_at")),word,TEAM_COLORS[clampi(int(state.get("tackle_team",0)),0,1)],1.1,"party_comic_pow")
  "save_seq":
   POP.pop(party,POP.position(state.get("save_at")),"SAVE!",TEAM_COLORS[clampi(int(state.get("save_team",0)),0,1)],1.2,"party_comic_bop")
  "goal_seq":
   var team:=clampi(int(state.get("goal_team",0)),0,1);var side:=1.0 if team==0 else -1.0
   var mouth: Vector3=game.floor_at(game.center()+Vector2(side*game.HALF_LENGTH,0))+Vector3.UP*(game.GOAL_HEIGHT+1.6)
   POP.pop(party,mouth,"GOAL!",TEAM_COLORS[team],2.2)
   POP.explode(party,mouth-Vector3.UP*1.4,3.0,TEAM_COLORS[team])
  "rush_seq":
   POP.pop(party,game.ball_start()+Vector3.UP*2.4,"RUSH!",TEAM_COLORS[clampi(int(state.get("rush_team",0)),0,1)],1.2)
  "overtime_seq":
   POP.pop(party,game.ball_start()+Vector3.UP*3.2,"GOLDEN GOAL!",Color("ffe789"),2.0,"party_overtime",0.0,false)
