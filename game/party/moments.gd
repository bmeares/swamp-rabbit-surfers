extends Node
# Bounded, snapshot-driven highlights. These awards never change the match score.
const FRAMES:=18
const INTERVAL:=.14
const TITLES:={"throw":"Serial Yeeter","delivery":"Special Delivery","goal":"Golden Boot","bat_hit":"Big Hitter","prop_hit":"Troublemaker","ghost":"Helpful Ghost","air":"Frequent Flyer"}
var party: Node
var stats: Dictionary={}
var frames: Array=[]
var best: Dictionary={}
var _timer:=0.0
var _air: Dictionary={}
var _tail:=0.0
func reset():
 stats.clear(); frames.clear(); best.clear(); _air.clear(); _timer=0; _tail=0
func record(id: String,kind: String,amount: float):
 if not _enabled() or not party.state.get("roster",{}).has(id): return
 if not is_finite(amount) or amount<=0 or id=="" or kind=="" or kind.length()>32: return
 _store(id,kind,amount)
func _enabled() -> bool:
 return is_instance_valid(party) and party._authority() and party.state.get("phase","")=="playing" and not party.state.get("circuit_paused",false) and not get_tree().paused
func _store(id: String,kind: String,amount: float):
 var row: Dictionary=stats.get_or_add(id,{})
 if not row.has(kind) and row.size()>=16: return
 row[kind]=minf(1000000,float(row.get(kind,0))+minf(amount,1000))
 var weight: float={"throw":5,"delivery":7,"goal":9,"bat_hit":6,"prop_hit":4,"ghost":3}.get(kind,0)
 if weight>0 and frames.size()>=4 and weight>=float(best.get("weight",0)):
  best={"weight":weight,"actor":id,"title":TITLES.get(kind,"Party Moment"),"frames":frames.duplicate(true)}
  _tail=.7
func tick(dt: float,riders: Dictionary):
 if not _enabled() or not is_finite(dt) or dt<=0: return
 dt=minf(dt,.25)
 for id in riders:
  if not party.state.roster.has(id) or party.state.roster[id].get("eliminated",false): continue
  var rider: Node3D=riders[id]
  if not is_instance_valid(rider): continue
  if rider is CharacterBody3D and not rider.is_on_floor() and rider.mode!="jetpack":
   _air[id]=float(_air.get(id,0))+dt
  elif float(_air.get(id,0))>.7:
   record(str(id),"air",float(_air[id])); _air[id]=0
  else: _air[id]=0
 _timer-=dt
 if _timer>0: return
 _timer=INTERVAL
 var pose: Dictionary={}
 for id in party.state.roster:
  var rider: Node3D=riders.get(id)
  if not is_instance_valid(rider) or not rider.global_position.is_finite() or not is_finite(rider.rotation.y): continue
  var p: Vector3=rider.global_position
  pose[id]=[p.x,p.y,p.z,rider.rotation.y]
 frames.append(pose)
 if frames.size()>FRAMES: frames.pop_front()
 if _tail>0:
  _tail-=INTERVAL
  best.frames=frames.duplicate(true)
func finish() -> Dictionary:
 if not is_instance_valid(party) or not party._authority(): return {"awards":[],"replay":{}}
 for id in _air:
  if float(_air[id])>.7 and party.state.get("roster",{}).has(id): _store(str(id),"air",float(_air[id]))
  _air[id]=0
 var awards: Array=[]
 var used: Dictionary={}
 for kind in ["goal","delivery","bat_hit","throw","prop_hit","ghost","air"]:
  var winner:=""; var value:=0.0
  for id in stats:
   if used.has(id) or not party.state.get("roster",{}).has(id): continue
   var count:=float(stats[id].get(kind,0))
   if count>value: winner=str(id); value=count
  if winner!="" and (kind!="air" or value>=2):
   awards.append({"id":winner,"title":TITLES[kind],"value":snappedf(value,.1)})
   used[winner]=true
  if awards.size()>=3: break
 var clip:=best.duplicate(true)
 clip.erase("weight")
 if clip.get("frames",[]).size()<4: clip={}
 else: clip.interval=INTERVAL
 return {"awards":awards,"replay":clip}
