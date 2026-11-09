extends Node
# The host owns every prop, transfer, impact and timer. Rider movement remains peer-owned.
const PROP=preload("res://party/physics_prop.gd")
const ART=preload("res://party/arena_art.gd")
const MAX_PROPS:=32
const MAX_GHOSTS:=4
const REACH:=2.8
const PLAYER_HOLD:=1.8
const PROP_HOLD:=8.0
const IMMUNITY:=3.0
const GHOST_COOLDOWN:=5.5
const CALM_EVENTS:=["trail_sprint","soccer","baseball","market_relay","manhunt"]
var party: Node
var _bodies: Dictionary={}
var _rider_serials: Dictionary={}
var _request_ready: Dictionary={}
var _exceptions: Dictionary={}
var _snapshot_age:=0.0
var _previous_phase:=""

func _ready(): process_mode=Node.PROCESS_MODE_ALWAYS
func authoritative() -> bool:
 return is_instance_valid(party) and party._authority()
func _state() -> Dictionary:
 if not is_instance_valid(party) or party.state.is_empty(): return {}
 if not party.state.has("toybox"):
  if not authoritative(): return {}
  party.state.toybox={"props":{},"holds":{},"players":{},"events":[],"ghost_ready":{},"serial":0}
 return party.state.toybox
func _now() -> float: return float(party.state.get("elapsed",0)) if is_instance_valid(party) else 0.0
func _round() -> int: return int(party.state.get("round",0)) if is_instance_valid(party) else 0
func _calm_event() -> bool: return is_instance_valid(party) and str(party.state.get("kind","")) in CALM_EVENTS
func _prop_allowed(id: String,propid: String,row: Dictionary) -> bool:
 if not _calm_event(): return true
 if party.state.get("kind","")!="market_relay" or not propid.begins_with("market_basket_") or row.get("kind","")!="basket": return false
 var data: Variant=row.get("data",{})
 var team: Variant=party.state.get("roster",{}).get(id,{}).get("team")
 return data is Dictionary and typeof(team)==TYPE_INT and team in [0,1] and typeof(data.get("team"))==TYPE_INT and data.team==team
func _playing() -> bool:
 return is_instance_valid(party) and party.state.get("phase","")=="playing" and not party.state.get("circuit_paused",false) and not get_tree().paused
func _riders() -> Dictionary: return party._riders() if is_instance_valid(party) else {}
func _rider(id: String) -> Node3D: return _riders().get(id)
func _active(id: String, forced:=false) -> bool:
 var rider:=_rider(id)
 var row: Dictionary=party.state.get("roster",{}).get(id,{}) if is_instance_valid(party) else {}
 if not is_instance_valid(rider) or row.is_empty() or row.get("eliminated",false): return false
 if forced and party.state.get("phase","") not in ["countdown","playing"]: return false
 if not forced and (not _playing() or rider.get("party_locked")==true or float(rider.get("knock_t"))>0 or float(row.get("knock_until",0))>_now() or held_by(id)!="" or float(_state().get("players",{}).get(id,{}).get("throw_until",0))>_now()): return false
 return true
func _vec(value: Variant, fallback:=Vector3.ZERO) -> Vector3:
 var answer: Vector3=fallback
 if value is Vector3: answer=value
 elif value is Array and value.size()==3: answer=Vector3(float(value[0]),float(value[1]),float(value[2]))
 return answer if answer.is_finite() else fallback
func _plain(value: Variant,depth:=0) -> Variant:
 if depth>3: return null
 if value is bool or value==null: return value
 if value is int: return clampi(value,-1000000,1000000)
 if value is float: return clampf(value,-1000000,1000000) if is_finite(value) else 0.0
 if value is String or value is StringName: return str(value).substr(0,160)
 if value is Vector3: return _array(value) if value.is_finite() else [0,0,0]
 if value is Color: return value.to_html()
 if value is Array:
  var values: Array=[]
  for element in value.slice(0,24): values.append(_plain(element,depth+1))
  return values
 if value is Dictionary:
  var values: Dictionary={}
  for key in value.keys().slice(0,24): values[str(key).substr(0,64)]=_plain(value[key],depth+1)
  return values
 return null
func _array(value: Vector3) -> Array: return [value.x,value.y,value.z]
func body(id: String) -> RigidBody3D: return _bodies.get(id)
func _set_frozen(prop: RigidBody3D,frozen: bool):
 if prop.freeze==frozen: return
 var pose:=prop.transform; var velocity:=prop.linear_velocity; var angular:=prop.angular_velocity
 prop.freeze=frozen
 # Preserve the live pose when switching a CCD rigid body to its kinematic proxy.
 prop.transform=pose; prop.linear_velocity=velocity; prop.angular_velocity=angular
func _clear_exception(id: String):
 var prop:=body(id)
 if is_instance_valid(prop):
  for previous in prop.get_collision_exceptions():
   if is_instance_valid(previous): prop.remove_collision_exception_with(previous)
 _exceptions.erase(id)
func prop_state(id: String) -> Dictionary: return _state().get("props",{}).get(id,{})
func held_prop(id: String) -> String:
 var hold: Dictionary=_state().get("holds",{}).get(id,{})
 return str(hold.get("target","")) if hold.get("kind","")=="prop" else ""
func held_player(id: String) -> String:
 var hold: Dictionary=_state().get("holds",{}).get(id,{})
 return str(hold.get("target","")) if hold.get("kind","")=="player" else ""
func held_by(id: String) -> String: return str(_state().get("players",{}).get(id,{}).get("holder",""))
func seed_clutter(center: Vector3,radius:=12.0,count:=6):
 if not authoritative() or not center.is_finite(): return
 for index in clampi(count,0,10):
  var angle:=TAU*float(index)/maxf(1,count)+.4
  var at:=center+Vector3(cos(angle),0,sin(angle))*clampf(radius,3,35)+Vector3.UP*1.4
  spawn_prop("clutter_%d" % index,["crate","cone","plush"][index%3],at,{"mass":1.5,"radius":.42,"color":["db9c60","ee8d45","a8cce8"][index%3]})

func spawn_prop(id: String,kind: String,at: Vector3,config: Dictionary={}) -> RigidBody3D:
 if not authoritative() or not at.is_finite() or id=="" or id.length()>80 or party.state.get("phase","") not in ["countdown","playing"]: return null
 var state:=_state()
 if state.props.has(id): return body(id)
 if state.props.size()>=MAX_PROPS: return null
 var radius:=clampf(float(config.get("radius",.4)),.12,1.6)
 var size:=_vec(config.get("size",Vector3.ONE*.8),Vector3.ONE*.8).clamp(Vector3.ONE*.18,Vector3.ONE*3.0)
 var row: Dictionary={"kind":kind.substr(0,32),"at":_array(at),"rotation":[0,0,0],"velocity":[0,0,0],"angular":[0,0,0],"holder":"","broken":false,"damage":0.0,"durability":clampf(float(config.get("durability",16)),2,100),"fragile":bool(config.get("fragile",kind=="parcel")),"grabbable":bool(config.get("grabbable",true)),"mass":clampf(float(config.get("mass",1.3)),.15,12),"radius":radius,"size":_array(size),"bounce":clampf(float(config.get("bounce",.65 if kind in ["ball","potato","plush","mischief"] else .2)),0,1),"color":str(config.get("color","ef9e58")),"last_thrower":"","thrown_at":-99.0,"catch_until":0.0,"held_until":0.0,"ttl":maxf(0,float(config.get("ttl",0))),"created":_now(),"data":config.get("data",{}).duplicate(true)}
 state.props[id]=row
 row.color=config.color.to_html(false) if config.get("color") is Color else str(config.get("color","ef9e58"))
 row.throw_strength=clampf(float(config.get("throw_strength",14)),6,20)
 var hold_seconds: Variant=config.get("hold_seconds",PROP_HOLD)
 row.hold_seconds=clampf(float(hold_seconds),2,180) if typeof(hold_seconds) in [TYPE_INT,TYPE_FLOAT] and is_finite(float(hold_seconds)) else PROP_HOLD
 row.data=_plain(row.data) if row.data is Dictionary else {}
 var prop:=_make_body(id,row)
 prop.position=at
 _set_frozen(prop,not _playing())
 return prop
func _make_body(id: String,row: Dictionary) -> RigidBody3D:
 var prop:=PROP.new()
 prop.name="Toy_"+str(id.hash()).replace("-","n"); prop.prop_id=id; prop.toybox=self
 prop.mass=float(row.get("mass",1.3)); prop.continuous_cd=true; prop.contact_monitor=true; prop.max_contacts_reported=8
 prop.linear_damp=.12; prop.angular_damp=.25; prop.freeze_mode=RigidBody3D.FREEZE_MODE_KINEMATIC
 prop.data=row.get("data",{}); row.data=prop.data
 var shape:=CollisionShape3D.new()
 var kind:=str(row.get("kind","crate")); var size:=_vec(row.get("size"),Vector3.ONE*.8); var radius:=float(row.get("radius",.4))
 if kind in ["ball","potato","plush","mischief"]:
  var sphere_shape:=SphereShape3D.new(); sphere_shape.radius=radius; shape.shape=sphere_shape
 elif kind=="cone":
  var cone_shape:=CylinderShape3D.new(); cone_shape.radius=radius; cone_shape.height=size.y; shape.shape=cone_shape
 else:
  var box_shape:=BoxShape3D.new(); box_shape.size=size; shape.shape=box_shape
 prop.add_child(ART.toy_model(kind,radius,size,Color.from_string(str(row.get("color","ef9e58")),Color.CORAL))); prop.add_child(shape)
 var physics:=PhysicsMaterial.new(); physics.bounce=float(row.get("bounce",.3)); physics.friction=.6; prop.physics_material_override=physics
 prop.position=_vec(row.get("at")); prop.rotation=_vec(row.get("rotation"))
 # Enter physics at the actual spawn transform. Moving a newly registered
 # frozen kinematic proxy from origin can sweep through other new props.
 prop.freeze=true; add_child(prop); _bodies[id]=prop
 return prop
func remove_prop(id: String):
 if not authoritative(): return
 var row:=prop_state(id)
 if not row.is_empty() and str(row.get("holder",""))!="": release(str(row.holder))
 _erase_body(id); _state().get("props",{}).erase(id)
func _erase_body(id: String):
 var prop:=body(id)
 if is_instance_valid(prop): prop.freeze=true; prop.collision_layer=0; prop.collision_mask=0; prop.queue_free()
 _bodies.erase(id); _exceptions.erase(id)
func reset_prop(id: String,at: Vector3) -> bool:
 if not authoritative() or not at.is_finite(): return false
 var row:=prop_state(id); var prop:=body(id)
 if row.is_empty() or not is_instance_valid(prop): return false
 if str(row.holder)!="": release(str(row.holder))
 prop.position=at; prop.rotation=Vector3.ZERO; prop.linear_velocity=Vector3.ZERO; prop.angular_velocity=Vector3.ZERO; prop.sleeping=false
 prop.clear_impacts()
 row.at=_array(at); row.rotation=[0,0,0]; row.velocity=[0,0,0]; row.angular=[0,0,0]; row.last_thrower=""; row.thrown_at=-99.0; row.catch_until=0.0
 return true
func impulse_prop(id: String,impulse: Vector3,at_offset:=Vector3.ZERO) -> bool:
 if not authoritative() or not _playing() or not impulse.is_finite() or not at_offset.is_finite(): return false
 var prop:=body(id); var row:=prop_state(id)
 if not is_instance_valid(prop) or row.get("broken",false) or row.get("holder","")!="": return false
 _set_frozen(prop,false); prop.sleeping=false; prop.apply_impulse(impulse.limit_length(100),at_offset.limit_length(3)); return true

func _aim(id: String,aim: Vector3) -> Vector3:
 var rider:=_rider(id)
 var forward: Vector3=-rider.global_basis.z if is_instance_valid(rider) else Vector3.FORWARD
 if aim.is_finite() and aim.length_squared()>.1: forward=aim.normalized()
 forward.y=clampf(forward.y,-.4,.65)
 return forward.normalized()
func holder_anchor(id: String,target:="") -> Vector3:
 var rider:=_rider(id)
 if not is_instance_valid(rider): return Vector3.ZERO
 return rider.global_position-rider.global_basis.z*(.95 if target=="" else 1.0)+Vector3.UP*(1.25 if target=="" else 1.1)
func _line_clear(from: Vector3,to: Vector3,exclude: Array[RID]) -> bool:
 if from.distance_to(to)<.05: return true
 var rider: Node3D=_riders().values()[0] if not _riders().is_empty() else null
 if not is_instance_valid(rider) or not rider.is_inside_tree(): return false
 var query:=PhysicsRayQueryParameters3D.create(from,to,1,exclude)
 return rider.get_world_3d().direct_space_state.intersect_ray(query).is_empty()
func grab_prop(id: String,propid: String,forced:=false) -> bool:
 if not authoritative() or not _active(id,forced) or not _state().get("holds",{}).get(id,{}).is_empty(): return false
 var rider:=_rider(id); var row:=prop_state(propid); var prop:=body(propid)
 if row.is_empty() or not is_instance_valid(prop) or row.get("broken",false) or not row.get("grabbable",true): return false
 if not _prop_allowed(id,propid,row): return false
 if not forced and (rider.global_position.distance_to(prop.global_position)>REACH or float(row.get("catch_until",0))>_now()): return false
 if not forced and not _line_clear(rider.global_position+Vector3.UP*.9,prop.global_position,[rider.get_rid(),prop.get_rid()]): return false
 var previous:=str(row.get("holder",""))
 if previous!="": release(previous); record_fun("steal",id,previous)
 row.holder=id; row.held_until=_now()+float(row.get("hold_seconds",PROP_HOLD)); row.catch_until=_now()+.75
 _state().holds[id]={"kind":"prop","target":propid,"until":row.held_until}
 _set_frozen(prop,true); prop.linear_velocity=Vector3.ZERO; prop.angular_velocity=Vector3.ZERO
 prop.clear_impacts()
 _clear_exception(propid)
 prop.add_collision_exception_with(rider); _exceptions[propid]={"rider":id,"until":INF}
 record_fun("grab",id,propid)
 return true
func grab_player(id: String,target: String) -> bool:
 if _calm_event(): return false
 if not authoritative() or not _active(id) or not _active(target) or id==target or not _state().holds.get(id,{}).is_empty(): return false
 var actor:=_rider(id); var victim:=_rider(target); var row: Dictionary=_state().players.get(target,{})
 if float(row.get("immune_until",0))>_now() or held_by(target)!="" or held_player(target)!="" or actor.global_position.distance_to(victim.global_position)>REACH: return false
 if not _line_clear(actor.global_position+Vector3.UP*.9,victim.global_position+Vector3.UP*.9,[actor.get_rid(),victim.get_rid()]): return false
 release(target)
 _state().holds[id]={"kind":"player","target":target,"until":_now()+PLAYER_HOLD}
 _rider_effect(target,id,Vector3.ZERO,0,_now()+IMMUNITY)
 record_fun("player_grab",id,target)
 return true
func grab_or_throw(id: String,aim:=Vector3.ZERO) -> bool:
 if not authoritative() or not aim.is_finite() or not _active(id): return false
 if _calm_event() and (party.state.kind!="market_relay" or held_player(id)!=""): return false
 if held_prop(id)!="" and not _prop_allowed(id,held_prop(id),prop_state(held_prop(id))): return false
 if not _state().holds.get(id,{}).is_empty(): release(id,true,aim); return true
 var actor:=_rider(id); var best:=""; var best_kind:=""; var distance:=REACH+.01
 for propid in _state().props:
  var row: Dictionary=_state().props[propid]; var prop:=body(propid)
  if not is_instance_valid(prop) or row.get("broken",false) or not row.get("grabbable",true) or not _prop_allowed(id,str(propid),row) or float(row.get("catch_until",0))>_now(): continue
  var near:=actor.global_position.distance_to(prop.global_position)
  if near<distance: distance=near; best=str(propid); best_kind="prop"
 for target in _riders():
  if _calm_event(): break
  if str(target)==id or not _active(str(target)): continue
  var row: Dictionary=_state().players.get(str(target),{})
  if held_by(str(target))!="" or float(row.get("immune_until",0))>_now(): continue
  var near:=actor.global_position.distance_to(_rider(str(target)).global_position)
  if near<distance: distance=near; best=str(target); best_kind="player"
 if best_kind=="prop": return grab_prop(id,best)
 if best_kind=="player": return grab_player(id,best)
 return false
func release(id: String,throw:=false,aim:=Vector3.ZERO):
 if not authoritative(): return
 var state:=_state(); var hold: Dictionary=state.get("holds",{}).get(id,{})
 if hold.is_empty(): return
 state.holds.erase(id)
 var target:=str(hold.get("target","")); var actor:=_rider(id)
 var direction:=_aim(id,aim)
 if hold.get("kind","")=="prop":
  var row:=prop_state(target); var prop:=body(target)
  if row.is_empty(): return
  row.holder=""; row.held_until=0; row.catch_until=_now()+.45
  if is_instance_valid(prop):
   prop.clear_impacts()
   _set_frozen(prop,not _playing()); prop.sleeping=false
   var velocity:=direction*float(row.get("throw_strength",14))+Vector3.UP*3.5 if throw and _playing() else Vector3.ZERO
   if throw and is_instance_valid(actor): velocity+=actor.velocity*.3
   prop.linear_velocity=velocity.limit_length(22); prop.angular_velocity=Vector3(2,4,3) if throw else Vector3.ZERO
   row.velocity=_array(prop.linear_velocity); row.last_thrower=id if throw else str(row.last_thrower); row.thrown_at=_now() if throw else float(row.thrown_at)
   _exceptions[target]={"rider":id,"until":_now()+.35}
 else:
  var impulse:=direction*10+Vector3.UP*4.5 if throw and _playing() else Vector3.ZERO
  _rider_effect(target,"",impulse,.95 if throw else 0,_now()+IMMUNITY)
 if throw: record_fun("throw",id,target)

func request_action(rider: Node,which: String,aim:=Vector3.ZERO) -> bool:
 if not is_instance_valid(rider) or not is_instance_valid(party): return false
 var id:=str(party._id(rider))
 if authoritative(): return action(id,which,aim)
 if not rider.is_multiplayer_authority() or not aim.is_finite(): return false
 action_up.rpc_id(1,id,_round(),which,aim.limit_length(1)); return true
@rpc("any_peer","call_remote","reliable")
func action_up(id: String,round_id: int,which: String,aim: Vector3):
 if not authoritative() or round_id!=_round() or not aim.is_finite(): return
 var rider:=_rider(id); var sender:=multiplayer.get_remote_sender_id()
 if not is_instance_valid(rider) or rider.get_multiplayer_authority()!=sender: return
 if which not in ["escape","ghost","mischief","interact","grab","throw","grab_or_throw","drop"]: return
 var key:=str(sender)+":"+which; var now:=Time.get_ticks_msec()
 if now<int(_request_ready.get(key,0)): return
 _request_ready[key]=now+100
 action(id,which,aim.limit_length(1))
func action(id: String,which: String,aim:=Vector3.ZERO) -> bool:
 if not authoritative() or not _playing() or not aim.is_finite(): return false
 if which=="escape":
  var holder:=held_by(id)
  if holder=="": return false
  release(holder); return true
 if which in ["ghost","mischief"]: return ghost_action(id,aim)
 if not _active(id): return false
 if which in ["interact","grab","throw","grab_or_throw"]: return grab_or_throw(id,aim)
 if which=="drop":
  if _state().holds.get(id,{}).is_empty(): return false
  release(id); return true
 return false
func ghost_action(id: String,aim:=Vector3.ZERO) -> bool:
 if _calm_event(): return false
 if not authoritative() or not _playing() or not aim.is_finite(): return false
 var state:=_state(); var roster: Dictionary=party.state.get("roster",{})
 var spectator: bool=party.state.get("spectators",{}).has(id) if party.state.get("spectators",{}) is Dictionary else false
 if not roster.get(id,{}).get("eliminated",false) and not spectator: return false
 var rider:=_rider(id)
 if not is_instance_valid(rider) or float(state.ghost_ready.get(id,0))>_now(): return false
 var ghosts:=0
 for row in state.props.values():
  if row.kind=="mischief": ghosts+=1
 if ghosts>=MAX_GHOSTS: return false
 var center:=Vector3.ZERO; var count:=0
 for target in roster:
  if roster[target].get("eliminated",false) or not is_instance_valid(_rider(str(target))): continue
  center+=_rider(str(target)).global_position; count+=1
 if count==0: return false
 center/=float(count)
 var at:=rider.global_position+Vector3.UP*1.2
 if at.distance_to(center)>65: at=center+Vector3.UP*9
 var direction:=_aim(id,aim)
 state.serial=int(state.serial)+1
 var propid:="ghost_"+str(state.serial)
 var prop:=spawn_prop(propid,"mischief",at+direction*.8,{"radius":.24,"mass":.35,"color":"b8a0f0","grabbable":false,"ttl":3.5,"bounce":.8})
 if not is_instance_valid(prop): return false
 var row:=prop_state(propid); row.last_thrower=id; row.thrown_at=_now(); prop.linear_velocity=direction*14+Vector3.UP*2
 state.ghost_ready[id]=_now()+GHOST_COOLDOWN
 record_fun("ghost",id); return true

func _rider_effect(id: String,holder: String,impulse: Vector3,duration: float,immune: float):
 var state:=_state(); state.serial=int(state.serial)+1
 var row: Dictionary={"serial":state.serial,"holder":holder,"impulse":_array(impulse.limit_length(20)),"throw_until":_now()+duration,"immune_until":immune}
 state.players[id]=row
 _apply_rider(id,row)
 if multiplayer.has_multiplayer_peer() and multiplayer.get_peers().size()>0: rider_effect.rpc(_round(),id,row)
@rpc("authority","call_remote","reliable")
func rider_effect(round_id: int,id: String,row: Dictionary):
 if authoritative() or round_id!=_round(): return
 _apply_rider(id,row)
func _apply_rider(id: String,row: Dictionary):
 var rider:=_rider(id)
 if not is_instance_valid(rider) or int(row.get("serial",0))<=int(_rider_serials.get(id,-1)): return
 _rider_serials[id]=int(row.get("serial",0))
 var holder:=str(row.get("holder","")); var impulse:=_vec(row.get("impulse")).limit_length(20)
 if rider.has_method("toybox_effect"): rider.toybox_effect(holder,impulse,clampf(float(row.get("throw_until",0))-_now(),0,1.2))
func prop_impact(id: String,other: Variant,speed: float,source:=0):
 if not authoritative() or not _playing(): return
 if other is int: other=instance_from_id(other) if other>0 and is_instance_id_valid(other) else null
 var row:=prop_state(id); var prop:=body(id)
 if row.is_empty() or not is_instance_valid(prop) or row.get("broken",false) or row.get("holder","")!="": return
 if source>0 and prop.get_instance_id()!=source: return
 if row.get("fragile",false) and speed>3.5:
  row.damage=minf(100,float(row.damage)+(speed-3.5)*1.5)
  if float(row.damage)>=float(row.durability):
   row.at=_array(prop.position); row.broken=true; _set_frozen(prop,true); prop.visible=false; prop.collision_layer=0; prop.collision_mask=0
   record_fun("break",str(row.get("last_thrower","")),id)
 if party.state.get("kind","")=="soccer" and id=="soccer_ball":
  var game=party._game_module()
  if game and game.has_method("ball_impact"): game.ball_impact(prop.global_position,speed,other)
 if _calm_event(): return # Sports and Market contacts keep physical motion without knockdown effects.
 if not is_instance_valid(other) or not other is CharacterBody3D or speed<5 or _now()-float(row.get("thrown_at",-99))>2.2: return
 var target:=""
 for riderid in _riders():
  if _rider(str(riderid))==other: target=str(riderid); break
 var attacker:=str(row.get("last_thrower",""))
 if target=="" or target==attacker or not _active(target) or float(_state().players.get(target,{}).get("immune_until",0))>_now(): return
 var direction: Vector3=prop.linear_velocity.normalized()
 release(target)
 _rider_effect(target,"",direction*(4.0 if row.kind=="mischief" else 7.5)+Vector3.UP*2.8,.55,_now()+IMMUNITY)
 row.thrown_at=-99.0
 record_fun("prop_hit",attacker,target)
func record_fun(kind: String,actor: String,target:=""):
 if not authoritative() or actor=="": return
 var events: Array=_state().events
 events.append({"kind":kind,"actor":actor,"target":target,"at":_now()})
 while events.size()>32: events.pop_front()
 if party.has_method("record_fun"): party.record_fun(actor,kind,1)

func _physics_process(_dt: float):
 # Runs even while the host menu pauses the tree, so rigid bodies cannot coast during pause.
 _freeze_bodies()
func _freeze_bodies():
 var playing:=_playing()
 for id in _bodies:
  var prop:=body(str(id)); var row:=prop_state(str(id))
  if not is_instance_valid(prop): continue
  prop.gravity_scale=clampf(float(party.venue_gravity()),.3,1) if party.has_method("venue_gravity") else 1.0
  _set_frozen(prop,not authoritative() or not playing or row.get("holder","")!="" or row.get("broken",false))
func tick(dt: float,_rider_nodes: Dictionary={}):
 if not is_instance_valid(party) or party.state.is_empty(): return
 var state:=_state()
 if state.is_empty(): return
 for id in state.get("players",{}):
  var rider:=_rider(str(id))
  if is_instance_valid(rider) and not rider.is_multiplayer_authority(): rider._toybox_throw_t=maxf(0,float(state.players[id].get("throw_until",0))-_now())
 _freeze_bodies()
 if not authoritative():
  _snapshot_age=minf(.25,_snapshot_age+maxf(0,dt)) if _playing() else 0
  for id in _bodies:
   var prop:=body(str(id)); var row:=prop_state(str(id))
   if row.is_empty() or not is_instance_valid(prop): continue
   var at:=_vec(row.get("at"))
   if _playing() and row.get("holder","")=="": at+=_vec(row.get("velocity"))*_snapshot_age
   prop.position=prop.position.lerp(at,1-exp(-20*maxf(0,dt))) if prop.position.distance_to(at)<8 else at
   prop.rotation=_vec(row.get("rotation"))
  return
 if not _playing():
  if party.state.get("phase","")!="playing" and _previous_phase=="playing":
   for id in state.holds.keys(): release(str(id))
  _previous_phase=str(party.state.get("phase","")); return
 _previous_phase="playing"
 for id in state.holds.keys():
  var hold: Dictionary=state.holds[id]
  if not _active(str(id)) or _now()>=float(hold.until): release(str(id)); continue
  if hold.kind=="player":
   if not _active(str(hold.target),true): release(str(id))
   continue
  var prop:=body(str(hold.target)); var row:=prop_state(str(hold.target)); var rider:=_rider(str(id))
  if not is_instance_valid(prop) or row.is_empty(): release(str(id)); continue
  var desired:=holder_anchor(str(id)); var exclude: Array[RID]=[prop.get_rid(),rider.get_rid()]
  var query:=PhysicsShapeQueryParameters3D.new(); query.shape=prop.get_child(1).shape; query.transform=Transform3D(prop.global_basis,desired); query.exclude=exclude; query.collision_mask=1
  if not _line_clear(rider.global_position+Vector3.UP*.8,desired,exclude) or not rider.get_world_3d().direct_space_state.intersect_shape(query,1).is_empty():
   release(str(id))
   prop_impact(str(hold.target),null,rider.velocity.length())
   continue
  prop.position=desired; prop.rotation.y=rider.rotation.y; row.at=_array(desired)
 for id in state.props.keys():
  var prop:=body(str(id)); var row: Dictionary=state.props[id]
  if not is_instance_valid(prop): continue
  if float(row.get("ttl",0))>0 and _now()-float(row.created)>float(row.ttl): remove_prop(str(id)); continue
  if not prop.position.is_finite() or prop.position.y< -150 or prop.position.length()>12000: remove_prop(str(id)); continue
  row.at=_array(prop.position); row.rotation=_array(prop.rotation); row.velocity=_array(prop.linear_velocity.limit_length(28)); row.angular=_array(prop.angular_velocity.limit_length(18)); row.data=_plain(prop.data)
  if _exceptions.has(id) and _now()>=float(_exceptions[id].until):
   var previous:=_rider(str(_exceptions[id].rider))
   if is_instance_valid(previous): prop.remove_collision_exception_with(previous)
   _exceptions.erase(id)
func receive_snapshot():
 var state:=_state(); _snapshot_age=0
 for id in _bodies.keys():
  if not state.get("props",{}).has(id): _erase_body(str(id))
 for id in state.get("props",{}):
  var row: Dictionary=state.props[id]; var prop:=body(str(id))
  if not is_instance_valid(prop): prop=_make_body(str(id),row)
  prop.visible=not row.get("broken",false); prop.collision_layer=0 if row.get("broken",false) else 1; prop.collision_mask=prop.collision_layer
  prop.data=row.get("data",{})
  if not authoritative():
   var holder:=str(row.get("holder",""))
   if holder=="" and _now()-float(row.get("thrown_at",-99))<.35: holder=str(row.get("last_thrower",""))
   if holder!=str(_exceptions.get(id,{}).get("rider","")):
    _clear_exception(str(id))
    var rider:=_rider(holder)
    if is_instance_valid(rider): prop.add_collision_exception_with(rider); _exceptions[id]={"rider":holder,"until":INF}
 for id in state.get("players",{}): _apply_rider(str(id),state.players[id])
 _freeze_bodies()
func reset():
 for id in _riders():
  var rider:=_rider(str(id))
  if is_instance_valid(rider) and rider.has_method("toybox_effect"): rider.toybox_effect("",Vector3.ZERO,0)
 for id in _bodies.keys(): _erase_body(str(id))
 _rider_serials.clear(); _request_ready.clear(); _exceptions.clear(); _snapshot_age=0; _previous_phase=""
 if authoritative() and not party.state.is_empty(): party.state.erase("toybox")
