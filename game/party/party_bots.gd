extends Node3D
const PLAYER=preload("res://player/player.gd")
const ACTOR=preload("res://party/party_bot_rider.gd")
const NAMES:=["Juniper","River","Pepper","Clover","Sunny","Scout"]
const VEHICLES:=["bike","ebike","skates","scooter","cargo_bike","trishaw","longboard","bmx","cart"]
const BUILDS:=["balanced","nimble","cruiser"]
const LEVELS:={"easy":{"pace":0.64,"aim":0.18,"shot":2.2},"normal":{"pace":0.82,"aim":0.07,"shot":1.65},"hard":{"pace":1.0,"aim":0.025,"shot":1.2}}
var party: Node
var actors: Dictionary={}
var cards: Array=[]
var _ground_patches: Dictionary={}
var _ground_timer:=0.0

static func normalized_participants(raw, humans: Dictionary) -> Array:
 var out: Array=[]
 var used: Dictionary={}
 var requested: Array=raw if raw is Array else []
 for i in mini(6,requested.size()):
  var value: Dictionary=requested[i] if requested[i] is Dictionary else {}
  var kind: String=str(value.get("type","open"))
  if kind not in ["human","bot","open"]: kind="open"
  var id: String=str(value.get("id",""))
  if kind=="human":
   if not humans.has(id) or used.has(id):
    id=""
    for human in humans:
     if not used.has(human): id=str(human); break
   if id=="": kind="open"
   else: used[id]=true
  elif kind=="bot": id="bot%d"%(i+1)
  else: id=""
  var vehicle: String=str(value.get("vehicle","bike"))
  var build: String=str(value.get("build","balanced"))
  var level: String=str(value.get("difficulty","normal"))
  var look: Dictionary=value.get("appearance",{}) if value.get("appearance",{}) is Dictionary else {}
  out.append({"type":kind,"id":id,"name":preload("res://party/profiles.gd").clean(value.get("name","")),"vehicle":vehicle if vehicle in VEHICLES else "bike","build":build if build in BUILDS else "balanced","difficulty":level if LEVELS.has(level) else "normal","appearance":PLAYER.normalize(look)})
 # Connected humans always own a place, even when the staging roster was made before they joined.
 for id in humans:
  if used.has(id): continue
  var seat: int=-1
  for i in out.size():
   if out[i].type=="open": seat=i; break
  if seat<0:
   for i in out.size():
    if out[i].type!="human": seat=i; break
  var human: Dictionary={"type":"human","id":str(id),"vehicle":"bike","build":"balanced","difficulty":"normal","appearance":PLAYER.normalize(humans[id].get("appearance") if is_instance_valid(humans[id]) and humans[id].get("appearance") is Dictionary else {})}
  if seat>=0: out[seat]=human
  elif out.size()<6: out.append(human)
  used[id]=true
 while out.size()<6:
  var i: int=out.size()
  out.append({"type":"open","id":"","vehicle":"bike","build":"balanced","difficulty":"normal","appearance":PLAYER.normalize({})})
 return out

func configure(raw,humans: Dictionary):
 cards=normalized_participants(raw,humans)
 if not raw is Array or raw.is_empty():
  for card in cards:
   var tuning: Dictionary=party.loadouts.get(card.id,party._last_config)
   card.vehicle=tuning.get("vehicle","bike"); card.build=tuning.get("build","balanced")
 var wanted: Dictionary={}
 for card in cards:
  if card.type=="bot": wanted[card.id]=card
 _reconcile(wanted)

func _reconcile(wanted: Dictionary):
 for id in actors.keys():
  if not wanted.has(id): actors[id].free(); actors.erase(id)
 for id in wanted:
  var card: Dictionary=wanted[id]
  if not actors.has(id):
   var actor=ACTOR.new()
   actor.name=id; actor.coop_index=100+int(id.trim_prefix("bot"))
   actor.set_meta("party_bot",true); actor.manager=self; actor.appearance=card.appearance.duplicate(true)
   actors[id]=actor; add_child(actor)
  var rider: Node=actors[id]
  if rider.appearance!=card.appearance: rider.appearance=card.appearance.duplicate(true)
  rider.set_meta("bot_card",card.duplicate(true))

func clear():
 for actor in actors.values():
  if is_instance_valid(actor): actor.free()
 actors.clear(); cards.clear()
 for body in _ground_patches.values():
  if is_instance_valid(body): body.queue_free()
 _ground_patches.clear()

func _physics_process(dt: float):
 if not is_instance_valid(party) or not party._authority() or get_tree().paused: return
 _ground_timer-=dt
 if _ground_timer>0: return
 _ground_timer=0.25
 var wanted: Dictionary={}
 var world: Node=party.main.get_node_or_null("World") if party.main else null
 var terrain=world.get("terrain") if world else null
 var human: Node=party.main.me() if party.main and party.main.has_method("me") else null
 if party.state.get("kind","") in ["race","jetpack_race","trail_sprint","market_relay","soccer","baseball"] and terrain and terrain.has_method("height") and is_instance_valid(human):
  for rider in actors.values():
   if rider.global_position.distance_to(human.global_position)<46: continue
   var cell:=Vector2i(floori(rider.global_position.x/16),floori(rider.global_position.z/16))
   wanted[cell]=true
   if not _ground_patches.has(cell): _make_ground(cell,terrain)
 for cell in _ground_patches.keys():
  if not wanted.has(cell): _ground_patches[cell].queue_free(); _ground_patches.erase(cell)

func _make_ground(cell: Vector2i,terrain: Node):
 # Terrain3D's collision ring follows P1. Match Coop's terrain samples/holes
 # for leaders farther away, sharing one immutable patch per 16m cell.
 var center:=Vector2(cell.x*16+8,cell.y*16+8)
 var heights:=PackedFloat32Array(); heights.resize(33*33)
 var finite_count:=0
 var world: Node=party.main.get_node_or_null("World") if party.main else null
 var grounded_event: bool=party.state.get("kind","") in ["trail_sprint","market_relay","soccer","baseball","greenville_race"]
 var trail_surface: bool=party.state.get("kind","")=="trail_sprint" or party.state.get("kind","")=="greenville_race" and party.state.get("course","")=="unity"
 var holes=terrain.t3d.data if terrain.get("t3d")!=null and terrain.t3d.get("data")!=null else null
 for z in 33:
  for x in 33:
   var at:=Vector3(center.x+x-16,0,center.y+z-16)
   var height: float=terrain.height(at.x,at.z)
   if grounded_event and world and world.has_method("ground_y"): height=world.ground_y(Vector2(at.x,at.z),trail_surface)
   elif holes and holes.get_control_hole(at): height=NAN
   if is_finite(height): finite_count+=1
   heights[z*33+x]=height if is_finite(height) else NAN
 if finite_count==0: return
 var body:=StaticBody3D.new(); body.name="BotGround_%d_%d"%[cell.x,cell.y]
 var collision:=CollisionShape3D.new(); var shape:=HeightMapShape3D.new()
 shape.map_width=33; shape.map_depth=33; shape.map_data=heights
 collision.shape=shape; body.add_child(collision); add_child(body)
 body.position=Vector3(center.x,0,center.y); _ground_patches[cell]=body

func poses() -> Dictionary:
 var out: Dictionary={}
 for id in actors:
  var rider: Node3D=actors[id]
  out[id]={"position":rider.global_position,"rotation":rider.rotation,"velocity":rider.velocity,"speed":rider.speed,"mode":rider.mode,"motion":rider.motion_hint,"dive":Vector2(rider._dive_t,rider._dive_floor_time)}
 return out

func receive(s: Dictionary):
 var wanted: Dictionary={}
 for id in s.get("roster",{}):
  var row: Dictionary=s.roster[id]
  if row.get("bot",false): wanted[id]=row.bot_card
 _reconcile(wanted)
 for id in s.get("bot_poses",{}):
  if not actors.has(id): continue
  var row: Dictionary=s.bot_poses[id]
  var rider: Node=actors[id]
  if not rider.remote_ready: rider.global_position=row.position; rider.rotation=row.rotation
  rider.remote_position=row.position; rider.remote_rotation=row.rotation; rider.remote_ready=true
  rider.velocity=row.velocity; rider.speed=row.speed
  if rider.mode!=row.mode: rider.mode=row.mode
  rider.motion_hint=row.get("motion",Vector2(rider.velocity.y,1.0 if absf(rider.velocity.y)<.05 else 0.0))
  var dive_state: Vector2=row.get("dive",Vector2(0,-1))
  if dive_state.x>0 and rider._dive_t<=0 and rider.get_node_or_null("PartyDivePose")==null:rider.dive(Vector2(rider.velocity.x,rider.velocity.z))
  rider._dive_t=clampf(dive_state.x,0,rider.DIVE_DURATION);rider._dive_floor_time=clampf(dive_state.y,-1,rider.DIVE_SLIDE)

func _nearest(rider: Node,all: Dictionary) -> Node:
 var nearest: Node=null; var distance:=INF
 for id in party.state.roster:
  if id==str(rider.name) or party.state.roster[id].eliminated: continue
  var other: Node=all.get(id)
  if not is_instance_valid(other): continue
  var d: float=rider.global_position.distance_squared_to(other.global_position)
  if d<distance: nearest=other; distance=d
 return nearest

func think(rider: Node,dt: float):
 rider.controls.clear()
 if not party._authority() or not party.active() or party.state.phase!="playing" or party.state.get("circuit_paused",false) or get_tree().paused or not party.state.roster.has(str(rider.name)): return
 var row: Dictionary=party.state.roster[str(rider.name)]
 if row.eliminated: return
 var memory: Dictionary=rider.decisions
 var card: Dictionary=rider.get_meta("bot_card")
 var level: Dictionary=LEVELS[card.difficulty]
 var at: Vector3=rider.global_position
 var goal: Vector3=at
 var pace: float=level.pace
 var all: Dictionary={}
 var target: Node
 if party.state.kind!="greenville_race":
  all=party._riders();target=_nearest(rider,all)
 var module=party._game_module()
 if module:
  if party.state.kind=="greenville_race" and module.has_method("bot_controls"):
   module.bot_controls(str(rider.name),rider,rider.controls,dt,level)
   if int(memory.get("race_last_gate",-1))!=int(row.ring):memory.race_last_gate=int(row.ring);memory.race_no_gate=0.0
   else:memory.race_no_gate=float(memory.get("race_no_gate",0))+dt
   if memory.last.is_finite() and at.distance_to(memory.last)<.025 and float(rider.controls.get("move_forward",0))>.3:memory.stuck=float(memory.stuck)+dt
   else:memory.stuck=0.0
   memory.last=at
   memory.jump=maxf(0,float(memory.jump)-dt)
   if memory.stuck>.7 and memory.jump<=0:rider.controls.jump=1.0;memory.jump=1.1
   return
  goal=module.bot_goal(str(rider.name),rider)
  # The accepted bat animation needs its physical wrist to keep facing the tee.
  # Ordinary approach steering resumes as soon as its short swing completes.
  if party.state.kind=="baseball" and module.baseball().bot_swinging(str(rider.name)):return
  if party.state.kind=="platform_climb":
   if module.has_method("bot_jump_hint") and module.bot_jump_hint(rider) and float(memory.jump)<=0:
    rider.controls.jump=1.0;memory.jump=.55
   if module.has_method("bot_dive_hint") and module.bot_dive_hint(str(rider.name),rider):party.rider_action(rider,"dive")
  if party.state.kind=="shootout":
   target=module.opponent(str(rider.name),rider)
   if is_instance_valid(target):
    var distance: float=at.distance_to(target.global_position)
    var offset: Vector3=target.global_position-at
    var aim: Vector3=offset+target.velocity*preload("res://party/bounce_aim.gd").intercept(offset,target.velocity,module.projectile_speed())
    var aim_yaw:=atan2(-aim.x,-aim.z)
    var window: bool=fposmod(party._clock+float(rider.coop_index)*.67,3.8)>2.3 and distance<32
    if window:
     pace=0.0;goal=at;rider.rotation.y=lerp_angle(rider.rotation.y,aim_yaw,1-exp(-8.0*dt))
    rider.set_meta("bot_aim",aim.normalized())
    if _shot_ready(rider,target,dt,distance,38.0,absf(wrapf(aim_yaw-rider.rotation.y,-PI,PI))<.22):module.action(str(rider.name),"use")
  if party.state.kind in ["jetpack_race","jetpack_battle"]:
   var height_error: float=goal.y-at.y-float(rider.velocity.y)*0.35
   if height_error>1.0: rider.controls.jump=1.0
   elif height_error< -1.0: rider.controls.sprint=1.0
   if party.state.kind=="jetpack_battle" and is_instance_valid(target):
    var distance: float=at.distance_to(target.global_position)
    var aim: Vector3=target.global_position+Vector3.UP+target.velocity*(distance/float(party.WEAPONS[row.weapon].speed))-(at+Vector3.UP)
    rider.set_meta("bot_aim",aim.normalized())
    if _shot_ready(rider,target,dt,distance,35.0,true): party.rider_action(rider,"use")
 elif party.state.kind=="race":
  if party.rings.is_empty() or row.finish>=0: return
  goal=party.rings[mini(int(row.ring),party.rings.size()-1)]
  if row.item!="": party.rider_action(rider,"use")
  if bool(party.state.config.get("items",true)):
   for station in party.stations:
    if station.kind=="gift" and at.distance_to(station.at)<3.5: party.rider_action(rider,"interact")
 elif party.state.kind=="bumper":
  goal=party._bumper_game().bot_goal(str(rider.name),rider,target)
 else:
  if not is_instance_valid(target): return
  var dist: float=at.distance_to(target.global_position)
  goal=target.global_position
  if dist<5.0: goal=at+(at-target.global_position).normalized()*4.0
  elif dist<11.0:
   # Keep moving across the opponent's aim while staying at useful toy range.
   var away: Vector3=(at-target.global_position).normalized()
   var side: float=1.0 if sin(party._clock*.8+float(rider.coop_index))>=0 else -1.0
   goal=at+Vector3(-away.z,0,away.x)*side*4.0
   pace=level.pace*.75
   # Brief aiming windows keep ordinary forward-fired toys useful between
   # evasive runs; most of the cycle remains on the move.
   if fposmod(party._clock+float(rider.coop_index)*.6,4.0)>=2.5: pace=0.0
  memory.station=float(memory.station)-dt
  if memory.station<=0 and row.weapon=="foam":
   var station_goal: Dictionary={}; var station_distance:=INF
   for station in party.stations:
    if not party.WEAPONS.has(station.kind): continue
    var distance: float=at.distance_squared_to(station.at)
    if distance<station_distance: station_goal=station; station_distance=distance
   if not station_goal.is_empty():
    if station_distance<10.0: party.rider_action(rider,"interact"); memory.station=8.0
    elif dist>12.0: goal=station_goal.at; pace=level.pace
  var aim: Vector3=target.global_position+target.velocity*(dist/float(party.WEAPONS[row.weapon].speed))-at
  var aim_yaw: float=atan2(-aim.x,-aim.z)+sin(party._clock*1.7+float(rider.coop_index))*float(level.aim)
  if pace==0: rider.rotation.y=lerp_angle(rider.rotation.y,aim_yaw,1-exp(-7.0*dt))
  if _shot_ready(rider,target,dt,dist,28.0,absf(wrapf(aim_yaw-rider.rotation.y,-PI,PI))<0.17): party.rider_action(rider,"use")
 var delta: Vector3=goal-at
 var desired: float=atan2(-delta.x,-delta.z)
 var error: float=wrapf(desired-rider.rotation.y,-PI,PI)
 if party.state.kind in ["trail_sprint","market_relay"] and delta.length()>8 and absf(error)<.5: rider.controls.sprint=1.0
 var steer: float=clampf(error*1.6,-1,1)
 var throttle: float=pace*clampf(1.2-absf(error)*0.5,0.12,1.0)
 var stop_distance: float=.18 if party.state.kind=="baseball" else 1.0
 if delta.length()<stop_distance: throttle=0
 if rider.mode=="walk" and party.get("_arena_camera") and party._arena_camera.enabled():
  var direction: Vector3=delta.normalized()*pace
  if party.state.kind=="baseball" and delta.length()<stop_distance:direction=Vector3.ZERO
  rider.controls.move_right=maxf(direction.x,0); rider.controls.move_left=maxf(-direction.x,0)
  rider.controls.move_forward=maxf(-direction.z,0); rider.controls.move_back=maxf(direction.z,0)
 else:
  # Wheels now coast when forward pressure eases. Brake with the same reverse
  # input as a human before a sharp turn, rather than sliding past the goal.
  if rider.mode not in ["walk","jetpack"] and absf(error)>1.2 and absf(rider.speed)>4.0:
   rider.controls.move_back=0.8
  else: rider.controls.move_forward=throttle
  rider.controls.move_left=maxf(steer,0); rider.controls.move_right=maxf(-steer,0)
 if party.state.kind=="bumper" and party._bumper_game().should_hop(rider): rider.controls.jump=1.0
 # Jump a physical obstacle; recovery uses the same bounded race action as humans.
 memory.jump=maxf(0.0,float(memory.jump)-dt)
 if memory.last.is_finite() and at.distance_to(memory.last)<0.03 and throttle>0.35: memory.stuck=float(memory.stuck)+dt
 else: memory.stuck=0.0
 memory.last=at
 if party.state.kind=="shootout" and is_instance_valid(target):
  memory.combat_hop=float(memory.get("combat_hop",1.0+posmod(int(rider.coop_index),5)*.35))-dt
  if float(memory.combat_hop)<=0 and at.distance_to(target.global_position)<16.0 and memory.jump<=0:
   rider.controls.jump=1.0
   memory.jump=1.2
   memory.combat_hop=2.8+posmod(int(rider.coop_index),5)*.3
 if memory.stuck>0.6 and memory.jump<=0:
  rider.controls.jump=1.0; memory.jump=1.2
 if memory.stuck>3.0 and party.state.kind in ["race","trail_sprint","market_relay"]:
  party.rider_action(rider,"rescue"); memory.stuck=0.0

# Short volleys with breathing room, staggered first shots and actual scenery LOS.
# Same fair cadence in ground and airborne toy battles; never target recovery shields.
static func shot_delay(level: String, shot: int, seat: int) -> float:
 var base: float=LEVELS.get(level,LEVELS.normal).shot
 return base+float(posmod(shot*17+seat*11,5))*.12+(1.2 if shot%3==0 else 0.0)

func _shot_ready(rider: Node,target: Node,dt: float,distance: float,reach: float,aligned: bool) -> bool:
 var memory: Dictionary=rider.decisions
 if int(memory.get("fire_round",-1))!=int(party.state.round):
  memory.fire_round=party.state.round
  memory.shot=.75+posmod(int(rider.coop_index),6)*.18
  memory.shot_count=0
 memory.shot=maxf(0,float(memory.shot)-dt)
 if memory.shot>0 or distance>reach or not aligned or not is_instance_valid(target): return false
 var target_row: Dictionary=party.state.roster.get(str(target.name),{})
 if float(target_row.get("shield",0))>0 or float(target.get("knock_t"))>0: return false
 if rider.is_inside_tree():
  var ray:=PhysicsRayQueryParameters3D.create(rider.global_position+Vector3.UP,target.global_position+Vector3.UP,1)
  var exclude: Array[RID]=[]
  for actor in party._riders().values():
   if actor is CollisionObject3D: exclude.append(actor.get_rid())
  ray.exclude=exclude
  if not rider.get_world_3d().direct_space_state.intersect_ray(ray).is_empty():
   memory.shot=.2
   return false
 memory.shot_count=int(memory.shot_count)+1
 memory.shot=shot_delay(str(rider.get_meta("bot_card").difficulty),int(memory.shot_count),int(rider.coop_index))
 return true
