extends Node
# Host-led Story co-op. This session mirrors guidance, never the host's personal
# quest save. Supported physical objectives accept every rider's contribution;
# conversations and authored story games stay with the host.
const SNAPSHOT_PERIOD := .3
const ARRIVAL_GRACE := 1.0
const MAX_MOVE_SPEED := 60.0
var main: Node
var remote: Dictionary = {}
var notice := ""
var _snapshot: Dictionary = {}
var _samples: Dictionary = {}
var _contributions: Dictionary = {}
var _previous_quests: Dictionary = {}
var _regroup_ready: Dictionary = {}
var _send_t := 0.0
var _request_t := 0.0
var _revision := 0
var _connection := 0
var _was_shared := false
signal objective_changed(summary: Dictionary)

func _ready():
 name="StoryCoop"
 process_mode=Node.PROCESS_MODE_PAUSABLE
 process_physics_priority=120

func _online() -> bool:
 return multiplayer.has_multiplayer_peer() and not multiplayer.multiplayer_peer is OfflineMultiplayerPeer
func guest() -> bool: return _connected() and not multiplayer.is_server()
func _connected() -> bool:
 return _online() and multiplayer.multiplayer_peer.get_connection_status()==MultiplayerPeer.CONNECTION_CONNECTED
func _local_members() -> Array:
 var coop: Node=main.get("coop") if is_instance_valid(main) else null
 return coop.members if is_instance_valid(coop) else []
func _riders() -> Dictionary:
 var out: Dictionary={}
 if not is_instance_valid(main): return out
 var players: Node=main.get("players")
 if is_instance_valid(players):
  for rider in players.get_children():
   if rider is CharacterBody3D: out[str(rider.name)]=rider
 for member in _local_members():
  if not member.get("disconnected",false) and is_instance_valid(member.get("rider")): out["local%d" % int(member.index)]=member.rider
 return out
func shared() -> bool:
 if not is_instance_valid(main): return false
 if guest(): return _connected() and bool(remote.get("active",false))
 return not main.free_play() and (_local_members().size()>0 or (_connected() and multiplayer.get_peers().size()>0))
func summary() -> Dictionary:
 return remote.duplicate(true) if guest() else _snapshot.duplicate(true)
func guidance(rider: Node3D=null) -> Dictionary:
 var state:=summary()
 if not shared() or not state.get("active",false): return {}
 if not guest() and rider != null: preload("res://content/story_helpers.gd").guide(main, rider, state)
 # The host's carrier may have a different useful job from this seat. Derive
 # guidance from the authoritative work snapshot and this actual rider.
 if state.get("id","")=="q_community_ride" and state.get("kind","")=="community_ride":
  var content: Node=main.get("content")
  var ride: Node=content.get("community_ride") if is_instance_valid(content) else null
  if is_instance_valid(ride):
   state.objective=ride.instruction(rider)
   state.progress_label=ride.progress_label()
   var marks: Array=ride.marks(rider)
   if not marks.is_empty():
    var at: Vector3=marks[0].position
    state.target=[at.x,at.y,at.z];state.near_action=marks[0].get("near_action","Help here")
 return state
func shared_text() -> String:
 var state:=guidance()
 if state.is_empty(): return ""
 return "%s · %s" % [str(state.get("title","Shared adventure")),str(state.get("objective","Follow the host"))]
func _safe_to_progress() -> bool:
 if not shared() or guest() or get_tree().paused or main.me()==null: return false
 var menus: Node=main.get("menus")
 if menus and menus.get("title_ui")!=null: return false
 var cuts: Node=main.get("cutscenes")
 if cuts and cuts.has_method("active") and cuts.active(): return false
 var life: Node=main.get("lifestyle")
 if life and (bool(life.get("inside")) or (life.get("director") and is_instance_valid(life.director.get("panel")))): return false
 var ui:=get_node_or_null("/root/ControllerUI")
 return not ui or not ui.blocks_gameplay()
func _physics_process(dt: float):
 if not is_instance_valid(main): return
 var peer: MultiplayerPeer=multiplayer.multiplayer_peer
 var identity:=peer.get_instance_id() if peer else 0
 if identity!=_connection:
  _connection=identity; remote.clear(); _samples.clear(); _previous_quests.clear(); _contributions.clear(); _request_t=0; _send_t=0
 if _online() and not _connected(): remote.clear(); return
 if guest():
  if not _connected(): remote.clear(); return
  _request_t-=dt
  if _request_t<=0 and 1 in multiplayer.get_peers():
   _request_t=3.0
   request_snapshot.rpc_id(1)
  return
 if not shared():
  if _was_shared: _publish_empty()
  _was_shared=false; _samples.clear(); _previous_quests.clear(); return
 _was_shared=true
 var content: Node=main.get("content")
 if not is_instance_valid(content) or not content.has_method("active_mission_summary"): return
 if _safe_to_progress(): _contribute(dt,content)
 _detect_completions(content)
 _send_t-=dt
 if _send_t<=0:
  _send_t=SNAPSHOT_PERIOD
  settle_pending(content)
  _build_snapshot(content)
  if _connected(): receive_snapshot.rpc(_snapshot)

func _build_snapshot(content: Node):
 var current: Dictionary=content.active_mission_summary()
 var target:=Vector3.INF
 var marks: Array=content.story_marks()
 if not marks.is_empty():
  var mark: Dictionary=marks[0]
  if mark.get("position") is Vector3: target=mark.position
  elif mark.get("xz") is Vector2: target=main.ground(mark.xz)
 var id:=str(current.get("id",""))
 var qs: Dictionary=content.st().get("quests",{}).get(id,{})
 var kind:=str(content.step(id).get("type","")) if not qs.is_empty() else "meet_host"
 var supported: bool=id!="q_mike_pizza" and kind in ["go_to","ride_mode_distance","deliver","fly_through","community_ride"]
 _revision+=1
 _snapshot={"active":not current.is_empty(),"revision":_revision,"id":id,"step":int(qs.get("step",-1)),"title":str(current.get("title","Shared adventure")),"objective":str(current.get("objective","Follow the host")),"step_text":str(current.get("step_text","")),"progress":float(current.get("progress",-1)),"progress_label":str(current.get("progress_label","")),"target":[target.x,target.y,target.z] if target.is_finite() else [],"kind":kind,"can_help":supported,"hint":"Everyone can help with this objective" if supported else "Stay with the host for conversations and story activities","contributions":_contributions.duplicate(true),"notice":notice}
 for field in ["giver","state","chapter","final","gig"]:
  if current.has(field): _snapshot[field]=current[field]
 var ride: Node=content.get("community_ride")
 if is_instance_valid(ride): _snapshot.world_ride=ride.snapshot()
 if kind=="ride_mode_distance":
  var distance: float=float(content.step(id).get("meters",1))
  _snapshot.progress=clampf(float(qs.get("n",0))/maxf(1,distance),0,1)
  _snapshot.progress_label="Crew distance · %s / %s" % [preload("res://ui/units.gd").distance(minf(float(qs.get("n",0)),distance)),preload("res://ui/units.gd").distance(distance)]
 objective_changed.emit(_snapshot.duplicate(true))
func _publish_empty():
 _revision+=1;_snapshot={"active":false,"revision":_revision}
 if _connected(): receive_snapshot.rpc(_snapshot)
@rpc("any_peer","call_remote","reliable")
func request_snapshot():
 if not multiplayer.is_server() or not _connected(): return
 var sender:=multiplayer.get_remote_sender_id()
 if sender not in multiplayer.get_peers(): return
 receive_snapshot.rpc_id(sender,_snapshot if shared() else {"active":false,"revision":_revision})
@rpc("authority","call_remote","reliable")
func receive_snapshot(state: Dictionary):
 if not guest() or state.size()>24: return
 if int(state.get("revision",0))<int(remote.get("revision",-1)): return
 remote=state.duplicate(true);notice=str(state.get("notice",""))
 objective_changed.emit(remote.duplicate(true))

func _guest_riders() -> Dictionary:
 var riders:=_riders()
 var host: Node=main.me()
 for id in riders.keys():
  if riders[id]==host: riders.erase(id)
 return riders
func _credit(id: String):
 _contributions[id]=int(_contributions.get(id,0))+1

# Physical adventure handlers call this only after validating the actual rider.
# Save a bounded pending receipt so disconnecting does not erase useful work.
func contribute_story(quest: String,rider_id: String,role: String=""):
 if guest() or quest!="q_community_ride": return
 _credit(rider_id)
 if role in ["scout","carry","welcome","lead"]:
  notice={"scout":"Crew contribution · Path connection checked","carry":"Crew contribution · Banner raised","welcome":"Crew contribution · Welcome board and rest area ready","lead":"Crew contribution · Park loop stop reached"}[role]
 var save: Dictionary={}
 var member: Dictionary={}
 if rider_id.begins_with("local"):
  for row in _local_members():
   if "local%d" % int(row.index)==rider_id: member=row;save=row.save;break
 elif rider_id.is_valid_int() and int(rider_id)!=multiplayer.get_unique_id(): save=main.econ.get(int(rider_id),{})
 if save.is_empty() or quest in save.get("coop_story_completed",[]): return
 var pending: Dictionary=save.get_or_add("coop_story_pending",{})
 var receipt: Dictionary=pending.get(quest,{}).duplicate(true) if pending.get(quest) is Dictionary else {}
 var roles: Array=receipt.get("roles",[]) if receipt.get("roles",[]) is Array else []
 var changed: bool=not pending.has(quest)
 if role in ["scout","carry","welcome","lead"] and role not in roles: roles.append(role);changed=true
 if not changed: return
 pending[quest]={"roles":roles}
 if not member.is_empty(): member.dirty=true
 elif _connected() and int(rider_id) in multiplayer.get_peers(): main.set_save.rpc_id(int(rider_id),save,"")
func _contribute(dt: float,content: Node):
 var account: Dictionary=content.st()
 var current: Dictionary=content.active_mission_summary()
 var id:=str(current.get("id",""))
 if id=="" or not account.get("quests",{}).has(id): return
 var qs: Dictionary=account.quests[id]
 var index:=int(qs.get("step",0))
 var sp: Dictionary=content.step(id)
 var riders:=_guest_riders()
 for rider_id in _samples.keys():
  if not riders.has(rider_id): _samples.erase(rider_id)
 for rider_id in _contributions.keys():
  if not riders.has(rider_id): _contributions.erase(rider_id)
 for peer in _regroup_ready.keys():
  if not riders.has(str(peer)): _regroup_ready.erase(peer)
 for rider_id in riders:
  var rider: Node3D=riders[rider_id]
  var at: Vector3=rider.global_position
  if not at.is_finite(): continue
  var sample: Dictionary=_samples.get(rider_id,{"at":at,"grace":ARRIVAL_GRACE})
  var moved: float=Vector2(at.x-sample.at.x,at.z-sample.at.z).length()
  var teleported: bool=moved>maxf(4,MAX_MOVE_SPEED*dt)
  sample.at=at;sample.grace=maxf(0,float(sample.grace)-dt)
  if teleported: sample.grace=ARRIVAL_GRACE
  _samples[rider_id]=sample
  if float(sample.grace)>0 or rider.get("parked")==true or float(rider.get("knock_t") if rider.get("knock_t")!=null else 0)>0: continue
  if not account.quests.has(id) or int(account.quests[id].get("step",0))!=index: break
  match str(sp.get("type","")):
   "go_to":
    var dest=content.place(str(sp.get("place","")))
    var park=content.park(str(sp.get("place",""))) if content.has_method("park") else null
    var here:=Vector2(at.x,at.z)
    if (park!=null and content.in_rings(park.rings,here)) or (park==null and dest is Vector3 and here.distance_to(Vector2(dest.x,dest.z))<20 and absf(at.y-dest.y)<15):
     _credit(rider_id);content.advance(id);break
   "ride_mode_distance":
    if str(rider.get("mode"))!=str(sp.get("mode","")) or moved<.01 or teleported: continue
    var travel:=minf(moved,MAX_MOVE_SPEED*dt)
    qs.n=float(qs.get("n",0))+travel
    if travel>.15: _credit(rider_id)
    if float(qs.n)>=float(sp.get("meters",INF)): content.advance(id);break
   "deliver":
    if id=="q_mike_pizza": continue  # Mike's hello, the bike lesson and Walt's door own this delivery.
    var target: String=content.deliver_target(id)
    var dest=content.place(target)
    if not dest is Vector3 or Vector2(at.x-dest.x,at.z-dest.z).length()>=12 or absf(at.y-dest.y)>12: continue
    _credit(rider_id)
    if float(qs.get("n",0))==0:
     qs.n=1.0;qs.cargo=int(sp.get("batch_size",1));content.commit("")
     notice="A friend picked up the delivery · Everyone can help bring it to the next marker"
    elif target!=str(sp.to):
     qs.via=int(qs.get("via",0))+1;content.commit("");notice="A friend reached the delivery waypoint"
    else:
     qs.cargo=maxi(0,int(qs.get("cargo",1))-1);content.advance(id);notice="Delivery completed together!"
    break
   "fly_through":
    for ring in content.rings.duplicate():
     if str(ring[1])!=id or not is_instance_valid(ring[0]) or ring[0].global_position.distance_to(at)>=content.RING_R: continue
     ring[0].queue_free();content.rings.erase(ring);qs.n=float(qs.get("n",0))+1;_credit(rider_id)
     if float(qs.n)>=float(sp.get("rings",INF)): content.advance(id)
     break

func _detect_completions(content: Node):
 var account: Dictionary=content.st()
 var active: Dictionary=account.get("quests",{})
 for id in _previous_quests:
  if active.has(id) or id not in account.get("done",[]): continue
  _complete(id,_previous_quests[id])
 var next: Dictionary={}
 for id in active:
  if not content.data.quests.has(id): continue
  next[id]={"title":str(content.data.quests[id].get("title",id)),"reward":int(content.quest_reward(id))}
 _previous_quests=next
func _complete(id: String,chapter: Dictionary):
 var title:=str(chapter.get("title",id))
 notice="Completed together: %s" % title
 var host: Node3D=main.me()
 var riders:=_guest_riders()
 for rider_id in riders:
  var rider: Node3D=riders[rider_id]
  var receipt: Dictionary={}
  var jobs:=0
  if rider_id.begins_with("local"):
   for member in _local_members():
    if member.rider!=rider: continue
    receipt=member.save
    jobs=int(member.get("chapter_help",{}).get(id,0))
    member.get("chapter_help",{}).erase(id)
  elif rider_id.is_valid_int(): receipt=main.econ.get(int(rider_id),{})
  var helped: bool=receipt.get("coop_story_pending",{}).has(id) or int(_contributions.get(rider_id,0))>0 or (is_instance_valid(host) and rider.global_position.distance_to(host.global_position)<100)
  if not helped and jobs==0: continue
  if rider_id.begins_with("local"):
   for member in _local_members():
    if member.rider!=rider: continue
    member.note="Completed together: "+title;member.note_t=6.0
    if jobs>0: member.note+="\n%d %s" % [jobs,"assist" if jobs==1 else "assists"]
    if not member.save.is_empty():
     _log_completion(member.save,id,title,0);member.dirty=true
     var work:=contribution_text(member.save,id)
     if work!="": member.note+="\n"+work
  elif _connected() and rider_id.is_valid_int():
   var peer:=int(rider_id)
   var save: Dictionary=main.econ.get(peer,{})
   if save.is_empty(): continue
   var paid:=_log_completion(save,id,title,clampi(int(chapter.get("reward",0)),0,10000))
   main.set_save.rpc_id(peer,save,"Helped finish %s · +%d Rabbit Bucks · Your own story is unchanged" % [title,paid])
   completion_ack.rpc_id(peer,id,title,paid)
 _contributions.clear()
static func _log_completion(save: Dictionary,id: String,title: String,reward: int) -> int:
 var pending: Variant=save.get("coop_story_pending",{}).get(id,{})
 var roles: Array=[]
 if pending is Dictionary and pending.get("roles") is Array:
  for role in pending.roles:
   if role in ["scout","carry","welcome","lead"] and role not in roles: roles.append(role)
 save.get("coop_story_pending",{}).erase(id)
 var completed: Array=save.get_or_add("coop_story_completed",[])
 if id in completed: return 0
 completed.append(id)
 var log: Array=save.get_or_add("coop_story_log",[])
 log.append({"quest":id,"title":title,"assisted":true,"reward":reward,"roles":roles})
 if log.size()>64: log.pop_front()
 save.bucks=int(save.get("bucks",0))+reward
 return reward

static func contribution_text(save: Dictionary,id: String) -> String:
 const names: Dictionary={"scout":"Scouted the paths","carry":"Carried a banner","welcome":"Prepared the welcome","lead":"Led the loop"}
 var log: Array=save.get("coop_story_log",[])
 for i in range(log.size()-1,-1,-1):
  if not log[i] is Dictionary or log[i].get("quest","")!=id: continue
  var parts: PackedStringArray=[]
  for role in log[i].get("roles",[]):
   if names.has(role): parts.append(names[role])
  return " · ".join(parts)
 return ""

# A contributing friend may return after the host finished. Their receipt can
# settle exactly once without advancing or replacing any personal quest.
func settle_pending(content: Node):
 if guest(): return
 const id: String="q_community_ride"
 if id not in content.st().get("done",[]) and id not in content.st().get("story_completed",[]): return
 # 2.61.x: the quest is retired (merged into the trail chapter); old receipts still settle once under its last title.
 var q: Dictionary=content.data.quests.get(id,{"title":"One Trail, Many Lines","reward_bucks":240})
 var reward:=clampi(int(content.st().get("community_ride_reward",q.get("reward_bucks",0))),0,10000)
 for member in _local_members():
  var save: Dictionary=member.save
  if not save.get("coop_story_pending",{}).has(id): continue
  var paid:=_log_completion(save,id,str(q.title),reward)
  member.dirty=true;member.note="Your community ride contribution is remembered · +%d Rabbit Bucks" % paid;member.note_t=6.0
  var work:=contribution_text(save,id)
  if work!="": member.note+="\n"+work
 if not _connected(): return
 for peer in multiplayer.get_peers():
  var save: Dictionary=main.econ.get(peer,{})
  if not save.get("coop_story_pending",{}).has(id): continue
  var paid:=_log_completion(save,id,str(q.title),reward)
  main.set_save.rpc_id(peer,save,"Your community ride contribution is remembered · +%d Rabbit Bucks" % paid)
  completion_ack.rpc_id(peer,id,str(q.title),paid)
@rpc("authority","call_remote","reliable")
func completion_ack(id: String,title: String,reward: int):
 if not guest(): return
 notice="Completed together: %s · +%d Rabbit Bucks" % [title,reward]
 if is_instance_valid(main):
  var work:=contribution_text(main.save,id)
  if work!="": notice+="\n"+work
  main.msg=notice

func request_regroup() -> bool:
 if not shared() or main.me()==null: return false
 if guest(): regroup_up.rpc_id(1); return true
 for member in _local_members():
  if is_instance_valid(member.rider): main.coop._place_beside(member.rider,int(member.index))
 return true
@rpc("any_peer","call_remote","reliable")
func regroup_up():
 if not multiplayer.is_server() or not shared() or not _safe_to_progress(): return
 var id:=multiplayer.get_remote_sender_id()
 if id not in multiplayer.get_peers() or Time.get_ticks_msec()<int(_regroup_ready.get(id,0)): return
 var riders:=_riders();var rider: Node3D=riders.get(str(id));var host: Node3D=main.me()
 if not is_instance_valid(rider) or not is_instance_valid(host): return
 _regroup_ready[id]=Time.get_ticks_msec()+10000
 var landing:=_clear_beside(host,rider)
 if not landing.is_finite(): return
 _samples[str(id)]={"at":landing,"grace":2.0}
 receive_regroup.rpc_id(id,landing)
@rpc("authority","call_remote","reliable")
func receive_regroup(at: Vector3):
 if not guest() or not at.is_finite() or not shared(): return
 var rider: Node3D=main.me()
 if not is_instance_valid(rider): return
 rider.global_position=at;rider.velocity=Vector3.ZERO;rider.speed=0;rider.knock_t=0;rider._cam_fresh=true
 rider.reset_physics_interpolation();main.msg="Back with your story group"
func _clear_beside(host: Node3D,rider: Node3D) -> Vector3:
 var exclude: Array[RID]=[rider.get_rid()]
 var query:=PhysicsShapeQueryParameters3D.new();var capsule:=CapsuleShape3D.new();capsule.radius=.45;capsule.height=1.8;query.shape=capsule;query.exclude=exclude;query.collision_mask=1
 for radius in [3.0,5.0,7.0]:
  for n in 8:
   var offset: Vector2=Vector2.from_angle(n*TAU/8)*radius
   var at: Vector3=main.ground(Vector2(host.global_position.x,host.global_position.z)+offset,false,true,host.global_position.y)
   if not at.is_finite() or absf(at.y-host.global_position.y)>3: continue
   at.y+=.1;query.transform=Transform3D(Basis(),at+Vector3.UP*.95)
   if host.get_world_3d().direct_space_state.intersect_shape(query,1).is_empty(): return at
 return Vector3.INF
