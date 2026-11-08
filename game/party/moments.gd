extends Node
# Bounded local rider poses plus an authoritative goal-ball endpoint when needed.
# These awards and visual clips never change the match score or live bodies.
const FRAMES:=18
const INTERVAL:=.14
const TITLES:={"tag":"Clean tag","bump":"Air bump","gold":"Gold landing","launch":"The big launch","finish":"Across the line","boost":"Smooth riding","throw":"Serial Yeeter","delivery":"Special Delivery","goal":"Golden Boot","bat_hit":"Big Hitter","prop_hit":"Troublemaker","ghost":"Helpful Ghost","air":"Frequent Flyer"}
var party: Node
var stats: Dictionary={}
var frames: Array=[]
var best: Dictionary={}
var _timer:=0.0
var _air: Dictionary={}
var _tail:=0.0
var _observed: Dictionary={}
var _round:=-1
var _goal_seq:=0
var _capture_cache: Dictionary={}
func reset():
 stats.clear(); frames.clear(); best.clear(); _air.clear(); _observed.clear(); _capture_cache.clear(); _timer=0; _tail=0;_round=-1;_goal_seq=0
func record(id: String,kind: String,amount: float):
 if not _enabled() or not party.state.get("roster",{}).has(id): return
 if not is_finite(amount) or amount<=0 or id=="" or kind=="" or kind.length()>32: return
 if kind=="goal":
  # The host calls this before the kickoff reset: retain the real crossing.
  if not preload("res://player/feel_prefs.gd").reduce_motion():_capture(party._riders())
  if _observed.has(id):_observed[id].goal=int(party.state.roster[id].get("goals",0))
 _store(id,kind,amount)
func _enabled() -> bool:
 return is_instance_valid(party) and party.state.get("phase","")=="playing" and not party.state.get("circuit_paused",false) and not get_tree().paused
func _store(id: String,kind: String,amount: float):
 var row: Dictionary=stats.get_or_add(id,{})
 if not row.has(kind) and row.size()>=16: return
 row[kind]=minf(1000000,float(row.get(kind,0))+minf(amount,1000))
 var weight: float={"throw":5,"delivery":7,"goal":9,"bat_hit":6,"prop_hit":4,"ghost":3,"tag":5,"bump":7,"gold":6,"launch":10,"finish":9,"boost":4}.get(kind,0)
 if weight>0 and frames.size()>=4 and weight>=float(best.get("weight",0)):
  best={"weight":weight,"actor":id,"kind":kind,"title":TITLES.get(kind,"Party Moment"),"frames":frames.duplicate(false)}
  _tail=0.0 if kind=="goal" else .7
func observe_events(allow_final_results:=false):
 # The last goal can first reach a guest in the results snapshot. Consume only
 # deltas from a round this observer already sampled; a late join has no clip.
 var final_snapshot: bool=allow_final_results and is_instance_valid(party) and party.state.get("phase","")=="results" and int(party.state.get("round",-1))==_round and not party.state.get("circuit_paused",false) and not get_tree().paused
 if not _enabled() and not final_snapshot:return
 var round_id:=int(party.state.get("round",-1))
 if round_id!=_round:_observed.clear();_round=round_id;_goal_seq=0
 var ids: Array=party.state.get("roster",{}).keys()
 var endpoint: Variant=party.state.get("team_game",{}).get("goal_endpoint",{})
 # A delayed snapshot can contain several goals. Let the latest scorer's
 # equal-weight event select the clip after earlier goal counters are counted.
 var latest: String=str(endpoint.get("scorer","")) if endpoint is Dictionary else ""
 if latest in ids:ids.erase(latest);ids.append(latest)
 for id in ids:
  var row: Dictionary=party.state.roster[id]
  var values: Dictionary={"goal":row.get("goals",0),"tag":row.get("points",0) if party.state.kind=="shootout" else 0,"bump":row.get("air_bumps",0),"gold":row.get("gold_landings",0),"launch":row.get("launches",0),"finish":1 if float(row.get("finish",-1))>=0 else 0,"boost":row.get("race",{}).get("earned_boosts",0)}
  var old: Dictionary=_observed.get(id,values)
  for kind in values:
   if int(values[kind])>int(old.get(kind,0)):
    if kind=="goal":_capture_goal_endpoint(str(id))
    _store(str(id),kind,float(values[kind])-float(old.get(kind,0)))
  _observed[id]=values

func _capture_goal_endpoint(id: String) -> bool:
 if party._authority() or party.state.get("kind","")!="soccer" or preload("res://player/feel_prefs.gd").reduce_motion():return false
 var game: Dictionary=party.state.get("team_game",{})
 var raw: Variant=game.get("goal_endpoint",{})
 if not raw is Dictionary or typeof(raw.get("round"))!=TYPE_INT or typeof(raw.get("seq"))!=TYPE_INT:return false
 if int(raw.round)!=int(party.state.get("round",-1)) or int(raw.seq)<=_goal_seq or int(raw.seq)!=int(game.get("goal_seq",0)) or str(raw.get("scorer",""))!=id:return false
 var at: Variant=raw.get("ball_transform")
 if not at is Transform3D or not at.is_finite():return false
 var toys: Node=party.get("_toybox")
 if not is_instance_valid(toys):return false
 var body: RigidBody3D=party._game_module().soccer_body()
 if not is_instance_valid(body):return false
 # Preserve current local animation; supplement only the recorded ball pose.
 # The host may have reset the live ball before a guest rendered its crossing.
 _capture(party._riders())
 frames[-1].props[str(toys.get_path_to(body))]=at
 _goal_seq=int(raw.seq)
 return true

static func visual_source(rider: Node3D) -> Node3D:
 var rig: Node=preload("res://party/physical_ragdoll.gd").find_pose(rider)
 if is_instance_valid(rig) and is_instance_valid(rig.get("copy")):return rig.copy
 return rider.get("visual")

func visual_sample(source: Node3D) -> Dictionary:
 var identity:=source.get_instance_id()
 if not _capture_cache.has(identity):
  var entries: Array=[]
  for sk: Skeleton3D in source.find_children("*","Skeleton3D",true,false).slice(0,4):
   entries.append({"node":weakref(sk),"path":str(source.get_path_to(sk))})
  _capture_cache[identity]={"source":weakref(source),"skeletons":entries}
 var skeletons: Dictionary={}
 for entry in _capture_cache[identity].skeletons:
  var sk: Skeleton3D=entry.node.get_ref()
  if not is_instance_valid(sk):continue
  var poses: Array[Transform3D]=[]
  for index in mini(sk.get_bone_count(),80):poses.append(sk.get_bone_pose(index))
  skeletons[entry.path]=poses
 return {"transform":source.global_transform,"skeletons":skeletons}

func tick(dt: float,riders: Dictionary):
 if not _enabled() or not is_finite(dt) or dt<=0: return
 dt=minf(dt,.25)
 observe_events()
 for id in riders:
  if not party.state.roster.has(id) or party.state.roster[id].get("eliminated",false): continue
  var rider: Node3D=riders[id]
  if not is_instance_valid(rider): continue
  if rider is CharacterBody3D and not rider.is_on_floor() and rider.mode!="jetpack":
   _air[id]=float(_air.get(id,0))+dt
  elif float(_air.get(id,0))>.7:
   record(str(id),"air",float(_air[id])); _air[id]=0
  else: _air[id]=0
 if preload("res://player/feel_prefs.gd").reduce_motion():
  frames.clear();best.clear();_capture_cache.clear();_tail=0
  return
 _timer-=dt
 if _timer>0: return
 _timer=INTERVAL
 _capture(riders)
 if _tail>0:
  _tail-=INTERVAL
  best.frames=frames.duplicate(false)

func _capture(riders: Dictionary):
 var began:=Time.get_ticks_usec()
 for identity in _capture_cache.keys():
  if not is_instance_valid(_capture_cache[identity].source.get_ref()):_capture_cache.erase(identity)
 var pose: Dictionary={"riders":{},"props":{}}
 for id in party.state.roster:
  var rider: Node3D=riders.get(id)
  if not is_instance_valid(rider) or not rider.global_position.is_finite():continue
  var source:=visual_source(rider)
  if is_instance_valid(source):pose.riders[id]=visual_sample(source)
 var toys: Node=party.get("_toybox")
 if is_instance_valid(toys):
  for child in toys.find_children("*","RigidBody3D",true,false):
   if pose.props.size()>=4:break
   if child.visible and child.global_position.is_finite():pose.props[str(toys.get_path_to(child))]=child.global_transform
 frames.append(pose)
 if frames.size()>FRAMES: frames.pop_front()
 PerfTelemetry.add(&"party_replay_capture",Time.get_ticks_usec()-began)
func finish() -> Dictionary:
 if not is_instance_valid(party): return {"awards":[],"replay":{}}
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
 var clip:=best.duplicate(false)
 clip.erase("weight")
 if clip.get("frames",[]).size()<4: clip={}
 else: clip.interval=INTERVAL
 return {"awards":awards,"replay":clip}
