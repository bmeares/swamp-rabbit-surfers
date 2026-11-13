extends Node
# Downtown After Dark comic presentation on every peer. Diffs host counters in
# state.playground (classic ping_seq) and state.playground.pursuit (tag_seq,
# escape_seq, lantern_seq, final_seq). No physics, no state writes.
const POP:=preload("res://party/party_pop.gd")
const RUNNER:=Color("5fc9b8")
const HUNTER:=Color("f08a6c")
const LANTERN:=Color("ffd56a")
const TAG_WORDS:=["GOTCHA!","TAG!","GOT YA!"]
const PURSUIT_KEYS:=["tag_seq","escape_seq","lantern_seq","final_seq"]
const MAX_PING_POPS:=5
var party: Node
var seen: Dictionary={}
var _round:=-1

func _ready():process_mode=Node.PROCESS_MODE_PAUSABLE

func _process(_dt: float):
 if not is_instance_valid(party) or party.state.get("kind","")!="manhunt":return
 var game: Dictionary=party.state.get("playground",{});var run: Dictionary=game.get("pursuit",{})
 if int(party.state.get("round",-1))!=_round or party.state.get("phase","")!="playing":
  _round=int(party.state.get("round",-1));seen.ping_seq=int(game.get("ping_seq",0))
  seen.proximity_seq=int(game.get("proximity_seq",0))
  for key in PURSUIT_KEYS:seen[key]=int(run.get(key,0))
  return
 if int(game.get("ping_seq",0))>int(seen.get("ping_seq",0)):_pings(game)
 seen.ping_seq=int(game.get("ping_seq",0))
 var near_seq:=int(game.get("proximity_seq",0))
 if near_seq>int(seen.get("proximity_seq",0)):
  POP.pop(party,POP.position(game.get("proximity_at")),"CLOSE CALL +%d" % int(game.get("proximity_award",1)),RUNNER,.85)
 seen.proximity_seq=near_seq
 for key in PURSUIT_KEYS:
  var value:=int(run.get(key,0))
  if value>int(seen.get(key,0)):present(key,run,value)
  seen[key]=value

func _pings(game: Dictionary):
 var spots: Array=game.get("pings",[])
 for i in mini(spots.size(),MAX_PING_POPS):
  var at: Variant=POP.position(spots[i])
  if at is Vector3:POP.pop(party,at+Vector3.UP*2.6,"HEY!",RUNNER,.9,"party_seek" if i==0 else "",-4.0,false)

func present(key: String,run: Dictionary,value: int):
 match key:
  "tag_seq":POP.pop(party,POP.position(run.get("tag_at")),TAG_WORDS[value%TAG_WORDS.size()],HUNTER,1.15,"party_comic_bonk")
  "escape_seq":POP.pop(party,POP.position(run.get("escape_at")),"SAFE!",RUNNER,.95)
  "lantern_seq":POP.pop(party,POP.position(run.get("lantern_at")),"+%d"%(2 if _final(run) else 1),LANTERN,.7,"party_pickup",-3.0)
  "final_seq":
   var hunter: Node3D=party._riders().get(str(run.get("hunter","")))
   var at: Vector3=hunter.global_position+Vector3.UP*3.4 if is_instance_valid(hunter) else Vector3.INF
   POP.pop(party,at,"FINAL HEAT x2",Color("ffe789"),1.6,"party_overtime",0.0,false)

func _final(run: Dictionary) -> bool:return int(run.get("heat",1))>=int(run.get("total",1)) and int(run.get("total",1))>1
