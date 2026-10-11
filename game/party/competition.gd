extends Node3D
# Session-only competitive games. The host owns checkpoints, pickups, hits, scores and round clock.
# Movement remains peer owned like co-op; authoritative effects are applied by the target's owner.
const RESULTS_SECONDS := 4.0
const MAX_PLAYERS := 6
const CIRCUIT := ["race","bumper","shootout"]
const STAGE_NAMES := {"race":"Ring race","bumper":"Rooftop bumper bikes","shootout":"Toy shootout"}
const STAGE_GOALS := {"race":"Follow the rings in order · First to finish wins","bumper":"Bump friends off the roof · Last rider wins","shootout":"Borrow toys from stations · First to %d tags wins"}
const LOADOUTS := {
 "balanced": {"speed":14.0,"accel":18.0,"turn":120.0,"hops":2},
 "nimble": {"speed":12.0,"accel":21.0,"turn":155.0,"hops":3},
 "cruiser": {"speed":16.0,"accel":14.0,"turn":95.0,"hops":1},
}
const WEAPONS := {"foam": {"speed":24.0,"cooldown":0.45,"push":9.0}, "paint": {"speed":32.0,"cooldown":0.7,"push":12.0}, "pickleball": {"speed":19.0,"cooldown":0.3,"push":7.0}}
const TOWER := Vector3(51, 76.9, -87)
const COURSES := {
 "falls": {"name":"Falls Park dash", "points":[Vector2(-130,-181.9),Vector2(-103.6,-126.4),Vector2(-75.8,-86.6),Vector2(-54,-54.4),Vector2(-28.7,-16.8),Vector2(-12.6,5.5),Vector2(-4.1,27.6),Vector2(-20.9,58.4),Vector2(-38,97.6),Vector2(-63.7,126)]},
 "downtown": {"name":"Main Street sprint", "points":[Vector2(1.2,-81.5),Vector2(12.6,-101.1),Vector2(19.5,-115),Vector2(59.8,-222.6),Vector2(70.1,-250.2),Vector2(80.2,-277.2),Vector2(96.3,-320.3),Vector2(103.2,-338.6),Vector2(116.2,-373.4),Vector2(135.9,-426.2),Vector2(149.2,-461.6)]},
 "unity": {"name":"Unity Park trail", "points":[Vector2(-843.8,-475),Vector2(-887.4,-478.3),Vector2(-934.1,-487),Vector2(-972.8,-507.3),Vector2(-1008.2,-543.1),Vector2(-1030.6,-589.5),Vector2(-1041,-628.7),Vector2(-1073.2,-668.7)]},
}
const COLORS := [Color("e8c547"),Color("5fc9b8"),Color("f08a6c"),Color("b59cf0"),Color("70baf0"),Color("ef96bf")]
var main: Node
var state := {} # kind, phase, remaining, countdown, course, config, roster, projectile visuals
var scores := {}
var loadouts := {}
var _menu_was_paused := false
var participants := {} # id -> weak rider reference, original mode/hops/stats/allowed/position
var rings: Array = []
var stations: Array = []
var projectiles: Array = []
var _world: Node3D
var _hud: CanvasLayer
var _label: Label
var panel: Control
var _menu_layer: CanvasLayer
var _results_controls: VBoxContainer
var _result_card: Panel
var _result_title: Label
var _result_accent: ColorRect
var _sync := 0.0
var _clock := 0.0
var _shared_before := false
var _split_forced := false
var _last_kind := "race"
var _last_course := "falls"
var _last_config := {}
var _round := 0
var _stage_number := 0
var _cup_start_kind := "race"
var _cup_start_course := "falls"
var _request_wait := 0.8
var notice := ""

func exploration_position(rider: Node3D) -> Vector3:
 var d: Dictionary = participants.get(_id(rider),{})
 return d.get("pos",rider.global_position)

func choose_loadout(rider: Node, config: Dictionary):
 if _authority(): loadouts[_id(rider)] = normalized_config(config)
 else: loadout_up.rpc_id(1,config)

@rpc("any_peer","call_remote","reliable")
func loadout_up(config: Dictionary):
 if _authority(): loadouts[str(multiplayer.get_remote_sender_id())] = normalized_config(config)

func engaged() -> bool:
 return not state.is_empty()

func active() -> bool:
 return not state.is_empty() and str(state.get("phase","")) in ["countdown","playing"]

func _ready():
 name = "Party"
 # Watch the host's menu pause even while normal world physics is held.
 process_mode=Node.PROCESS_MODE_ALWAYS
 _hud = CanvasLayer.new()
 _hud.layer = 6
 add_child(_hud)
 _result_card=Panel.new()
 _result_card.name="ResultCard"
 _result_card.mouse_filter=Control.MOUSE_FILTER_IGNORE
 var card_style:=StyleBoxFlat.new()
 card_style.bg_color=Color(0.075,0.069,0.055,0.94)
 card_style.border_color=Color(0.56,0.47,0.33,0.8)
 card_style.set_border_width_all(1)
 card_style.set_corner_radius_all(18)
 card_style.shadow_color=Color(0,0,0,0.25)
 card_style.shadow_size=6
 _result_card.add_theme_stylebox_override("panel",card_style)
 _result_card.visible=false
 _hud.add_child(_result_card)
 _result_title=Label.new()
 _result_title.mouse_filter=Control.MOUSE_FILTER_IGNORE
 _result_title.add_theme_font_size_override("font_size",22)
 _result_title.add_theme_color_override("font_color",Color("f4ce89"))
 _result_title.visible=false
 _hud.add_child(_result_title)
 _result_accent=ColorRect.new()
 _result_accent.mouse_filter=Control.MOUSE_FILTER_IGNORE
 _result_accent.color=Color("5fc9b8")
 _result_accent.size=Vector2(52,3)
 _result_accent.visible=false
 _hud.add_child(_result_accent)
 _label = Label.new()
 _label.position = Vector2(20,70)
 _label.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
 _label.size.x=maxf(200,get_viewport().get_visible_rect().size.x-40)
 _label.add_theme_font_size_override("font_size",19)
 _label.add_theme_constant_override("outline_size",7)
 _label.add_theme_color_override("font_outline_color",Color(0.03,0.02,0.02,0.9))
 _hud.add_child(_label)
 if multiplayer.has_multiplayer_peer():
  multiplayer.peer_disconnected.connect(_disconnected)


func _authority() -> bool:
 if not multiplayer.has_multiplayer_peer(): return true
 if multiplayer.multiplayer_peer.get_connection_status()!=MultiplayerPeer.CONNECTION_CONNECTED: return false
 return multiplayer.is_server()

func _riders() -> Dictionary:
 var out := {}
 if not main: return out
 if main.get("players"):
  for r in main.players.get_children():
   if r is CharacterBody3D: out[_id(r)] = r
 for r in main.local_riders():
  out["local%d" % r.coop_index if int(r.coop_index) > 0 else str(r.name)] = r
 return out

func _id(r: Node) -> String:
 return "local%d" % r.coop_index if int(r.coop_index) > 0 else str(r.name)

static func normalized_config(c: Dictionary) -> Dictionary:
 var build := str(c.get("build","balanced"))
 if not LOADOUTS.has(build): build = "balanced"
 var vehicle := str(c.get("vehicle","bike"))
 if vehicle not in ["bike","ebike","skates","scooter","cargo_bike","trishaw","longboard","bmx"]: vehicle = "bike"
 var twist:=str(c.get("twist","standard"))
 if twist not in ["standard","extra_hop","foam_only"]: twist="standard"
 return {"build":build,"vehicle":vehicle,"duration":clampf(float(c.get("duration",60)),30,300),"gentle":bool(c.get("gentle",false)),"score_target":clampi(int(c.get("score_target",10)),3,30),"circuit_rounds":6 if int(c.get("circuit_rounds",0))==6 else 0,"twist":twist}

func start_round(kind: String, course := "falls", config := {}, continuing := false) -> bool:
 if not _authority() or kind not in ["race","bumper","shootout"]: return false
 if not COURSES.has(course): return false
 var riders := _riders()
 if riders.is_empty(): return false
 if not engaged():
  notice = ""
  if main.get("cutscenes") and main.cutscenes.active(): notice="Finish the scene before starting a party game."
  if main.get("world_missions") and not main.world_missions.session.is_empty(): notice="Finish or leave the current activity before starting a party game."
  if (main.get("trial") is Dictionary and not main.trial.is_empty()) or (main.get("ride") is Dictionary and not main.ride.is_empty()): notice="Finish the current ride or time trial before starting a party game."
  for rider in riders.values():
   if rider.get("parked") or rider.get("indoors") or rider.get("carried_by") or rider.get("carrying"):
    notice="Everyone needs to be outside, standing or riding, before a party game."
  if notice!="": return false
 _clear_stage()
 _last_kind = kind
 _last_course = course
 _last_config = normalized_config(config)
 _stage_number=_stage_number+1 if continuing else 1
 if not continuing and int(_last_config.circuit_rounds)>0:
  scores.clear()
  _cup_start_kind=kind
  _cup_start_course=course
 _round += 1
 var roster := {}
 var spectators: Array=[]
 var i := 0
 for id in riders:
  if i>=MAX_PLAYERS:
   spectators.append(id)
   continue
  var net := get_node_or_null("/root/Net")
  var rider_name: String = str(net.names.get(int(id),"Player %d" % (i+1))) if net and id.is_valid_int() else "Player %d" % (i+1)
  roster[id] = {"name":rider_name,"ring":0,"points":0,"item":"","weapon":"foam","ready":0.0,"shield":3.0,"boost":0.0,"slow":0.0,"eliminated":false,"finish":-1.0,"last":[],"hits":0,"pickup":0.0,"tuning":loadouts.get(id,_last_config).duplicate()}
  i += 1
 state = {"kind":kind,"course":course,"config":_last_config,"phase":"countdown","countdown":3.0,"remaining":_last_config.duration,"roster":roster,"starting_count":roster.size(),"round":_round,"stage_number":_stage_number,"elapsed":0.0,"spectators":spectators}
 _publish()
 return true

func rematch() -> bool:
 if int(_last_config.get("circuit_rounds",0))>0: return start_round(_cup_start_kind,_cup_start_course,_last_config)
 return start_round(_last_kind,_last_course,_last_config)

func _clear_stage():
 _close_menu()
 if is_instance_valid(_results_controls): _results_controls.queue_free()
 _results_controls=null
 for d in participants.values():
  var rider = d.ref.get_ref()
  if not is_instance_valid(rider): continue
  var toy: Node=rider.get_node_or_null("PartyToy")
  if toy: rider.remove_child(toy); toy.queue_free()
 projectiles.clear()
 stations.clear()
 rings.clear()
 if is_instance_valid(_world): _world.queue_free()
 _world=null

func stop_round():
 _clear_stage()
 for id in participants:
  var d: Dictionary = participants[id]
  var r = d.ref.get_ref()
  if not is_instance_valid(r): continue
  var toy: Node = r.get_node_or_null("PartyToy")
  if toy: toy.queue_free()
  r.party_stats = {}
  r.party_locked = false
  r.mode = d.mode
  r.allowed = d.allowed
  r.air_hops_max = d.hops
  r.speed_mult = d.speed_mult
  r.gear_speed = d.gear_speed
  r.gear_jump = d.gear_jump
  if r.is_multiplayer_authority():
   r.global_position = d.pos
   r.velocity = Vector3.ZERO
   r.knock_t = 0.0
   r._cam_fresh = true
 participants.clear()
 if _split_forced and main and main.get("coop"):
  main.coop.shared = _shared_before
  for m in main.coop.members: main.coop._ensure_camera(m)
 _split_forced = false
 state = {}
 projectiles.clear()
 stations.clear()
 rings.clear()
 if is_instance_valid(_world): _world.queue_free()
 _world = null
 if _label: _label.text = ""
 for decoration in [_result_card,_result_title,_result_accent]:
  if is_instance_valid(decoration): decoration.visible=false
 if _authority() and multiplayer.has_multiplayer_peer(): receive_state.rpc(state,scores)

func _ground(p: Vector2) -> Vector3:
 var at: Vector3 = main.ground(p) if main and main.has_method("ground") else Vector3(p.x,0,p.y)
 return at + Vector3.UP*1.2

func _spawn(id: String, index: int) -> Vector3:
 if state.kind == "bumper":
  return TOWER + Vector3(cos(index*TAU/maxi(2,state.roster.size()))*5,0,sin(index*TAU/maxi(2,state.roster.size()))*5)
 if state.kind == "shootout":
  return _ground(Vector2(66,-50)+Vector2(cos(index*TAU/maxi(2,state.roster.size())),sin(index*TAU/maxi(2,state.roster.size())))*18)
 var at := _ground(COURSES[state.course].points[0])
 return at + Vector3((index%4-1.5)*2.2,0,3.0+floorf(index/4.0)*3)

func _prepare():
 var riders := _riders()
 var i := 0
 for id in state.roster:
  var r: Node = riders.get(id)
  if r == null: i += 1; continue
  if participants.has(id) and participants[id].ref.get_ref()!=r:
   participants.erase(id)
  if not participants.has(id):
   participants[id] = {"ref":weakref(r),"mode":r.mode,"allowed":r.allowed.duplicate(),"hops":r.air_hops_max,"speed_mult":r.speed_mult,"gear_speed":r.gear_speed,"gear_jump":r.gear_jump,"pos":r.global_position,"stage":-1}
  if int(participants[id].get("stage",-1))!=int(state.round):
   participants[id].stage=state.round
   if r.is_multiplayer_authority():
    r.mode = "walk" if state.kind == "shootout" else "bike" if state.kind == "bumper" else state.roster[id].tuning.vehicle
    r.allowed = [r.mode]
    r.global_position = _spawn(id,i)
    if state.kind == "race":
     var next: Vector3 = _ground(COURSES[state.course].points[1])
     r.rotation.y = atan2(-(next.x-r.global_position.x),-(next.z-r.global_position.z))
    r.velocity = Vector3.ZERO
    r.speed = 0.0
    r.knock_t = 0.0
    r._cam_fresh = true
   r.party_stats = LOADOUTS[state.roster[id].tuning.build].duplicate()
   if state.kind == "shootout": r.party_stats = {"speed":5.8,"accel":20.0,"turn":200.0,"hops":1}
   if state.config.get("twist","standard")=="extra_hop": r.party_stats.hops+=1
   r.air_hops_max = int(r.party_stats.hops)
  r.party_locked = state.phase != "playing" or bool(state.get("circuit_paused",false)) or bool(state.roster[id].eliminated)
  if state.kind=="shootout":
   var weapon_kind: String = state.roster[id].weapon
   var toy: Node3D = r.get_node_or_null("PartyToy")
   if toy==null or str(toy.get_meta("weapon",""))!=weapon_kind:
    if toy: r.remove_child(toy); toy.queue_free()
    toy=load("res://party/toy_visuals.gd").weapon(weapon_kind)
    toy.name="PartyToy"
    toy.set_meta("weapon",weapon_kind)
    toy.position=Vector3(0.38,1.05,-0.45)
    r.add_child(toy)
  i += 1
 if main.get("coop") and main.coop.active() and not _split_forced:
  _shared_before = main.coop.shared
  _split_forced = true
  main.coop.shared = false
  for m in main.coop.members: main.coop._ensure_camera(m)
 if not is_instance_valid(_world): _build_world()

func _mesh(mesh: Mesh, at: Vector3, color: Color, parent: Node) -> MeshInstance3D:
 var m := MeshInstance3D.new()
 m.mesh = mesh
 var mat := StandardMaterial3D.new()
 mat.albedo_color = color
 mat.emission_enabled = true
 mat.emission = color
 mat.emission_energy_multiplier = 0.5
 m.material_override = mat
 m.visibility_range_end=220
 m.visibility_range_end_margin=25
 m.position = at
 parent.add_child(m)
 return m

func _sign(at: Vector3, text: String):
 var l := Label3D.new()
 l.text = text
 l.font_size = 44
 l.outline_size = 10
 l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
 l.visibility_range_end=140
 l.visibility_range_end_margin=20
 l.position = at + Vector3.UP*2.5
 _world.add_child(l)

func _build_world():
 _world = Node3D.new()
 _world.name = "PartyCourse"
 _world.process_mode=Node.PROCESS_MODE_PAUSABLE
 add_child(_world)
 rings.clear()
 stations.clear()
 if state.kind == "race":
  var pts: Array = COURSES[state.course].points
  for i in pts.size():
   var at := _ground(pts[i])
   rings.append(at)
   var torus := TorusMesh.new()
   torus.inner_radius = 3.0
   torus.outer_radius = 3.4
   var m := _mesh(torus,at+Vector3.UP*1.1,COLORS[i%4],_world)
   m.rotation.x = PI/2
   if i+1 < pts.size():
    var delta: Vector3 = _ground(pts[i+1])-at
    m.rotation.y = atan2(delta.x,delta.z)
   _sign(at,"%d / %d%s" % [i+1,pts.size()," · FINISH" if i==pts.size()-1 else ""])
   if i>0 and i<pts.size()-1: _station(at,"gift","Mystery picnic")
 elif state.kind == "bumper":
  var body := StaticBody3D.new()
  var shape := CollisionShape3D.new()
  shape.shape = CylinderShape3D.new()
  shape.shape.radius = 10.5
  shape.shape.height = 0.35
  body.position = TOWER-Vector3.UP*0.7
  body.add_child(shape)
  _world.add_child(body)
  var floor_mesh := CylinderMesh.new()
  floor_mesh.top_radius = 10.5
  floor_mesh.bottom_radius = 10.5
  floor_mesh.height = 0.35
  _mesh(floor_mesh,Vector3.ZERO,Color("487a7d"),body)
  _sign(TOWER,"FALLS TOWER · BUMPER BIKES\nStay on the rooftop!")
  for i in 16:
   var sphere := SphereMesh.new()
   sphere.radius = 0.3
   sphere.height = 0.6
   _mesh(sphere,TOWER+Vector3(cos(i*TAU/16)*10.4,0,sin(i*TAU/16)*10.4),COLORS[i%4],_world)
 else:
  var origin := Vector2(66,-50)
  for i in 6:
   var at := _ground(origin+Vector2(cos(i*TAU/6),sin(i*TAU/6))*24)
   var foam_only: bool=state.config.get("twist","standard")=="foam_only"
   _station(at,"foam" if foam_only else ["foam","paint","pickleball"][i%3],"%s station" % ("Foam" if foam_only else ["Foam","Paint","Pickleball"][i%3]))
   _station(_ground(origin+Vector2(cos((i+0.5)*TAU/6),sin((i+0.5)*TAU/6))*31),["bike","skates","scooter","longboard","bmx","bike"][i],"Borrow wheels · Interact")

func _station(at: Vector3, kind: String, title: String):
 stations.append({"at":at,"kind":kind})
 if kind in WEAPONS:
  var stand: Node3D = load("res://party/toy_visuals.gd").stand(kind)
  stand.position=at-Vector3.UP*1.2
  _world.add_child(stand)
 else:
  var box := BoxMesh.new()
  box.size = Vector3(1.4,1.1,1.4)
  _mesh(box,at,Color("e8c547"),_world)
 _sign(at,title)

@rpc("any_peer","call_remote","reliable")
func request_state():
 var sender:=multiplayer.get_remote_sender_id()
 if not _authority() or sender not in multiplayer.get_peers(): return
 var peer:=multiplayer.multiplayer_peer
 if peer is ENetMultiplayerPeer:
  var packet: ENetPacketPeer=peer.get_peer(sender)
  if packet==null or packet.get_channels()<=0: return
 receive_state.rpc_id(sender,state,scores)

@rpc("authority","call_remote","reliable")
func receive_state(s: Dictionary, totals: Dictionary):
 if s.is_empty():
  stop_round()
  scores = totals
  # A deliberate stop is already authoritative; avoid requesting it back during teardown.
  _request_wait=3.0
  return
 var fresh := state.is_empty() or int(state.get("round",-1)) != int(s.round)
 if fresh: _clear_stage()
 state = s.duplicate(true)
 scores = totals.duplicate(true)
 _prepare()

func _publish():
 _prepare()
 if multiplayer.has_multiplayer_peer(): receive_state.rpc(state,scores)

func _disconnected(peer: int):
 # ENet finishes removing its channels after the signal; publish on the next idle pass.
 _remove_rider.call_deferred(str(peer))

func _remove_rider(id: String):
 if not state.is_empty() and _authority():
  state.roster.erase(id)
  state.get("spectators",[]).erase(id)
  state.get("ranking",[]).erase(id)
  state.get("cup_ranking",[]).erase(id)
  projectiles=projectiles.filter(func(p): return p.owner!=id)
  if state.roster.is_empty(): stop_round(); return
  if state.phase=="playing" and state.kind=="bumper" and int(state.get("starting_count",state.roster.size()))>1 and state.roster.values().filter(func(d): return not d.eliminated).size()<=1:
   _finish()
   return
  _publish()

func drive_config(r: Node, base: Dictionary) -> Dictionary:
 if not active() or not state.roster.has(_id(r)): return base
 var m := base.duplicate()
 var cfg: Dictionary = r.party_stats
 for key in ["speed","accel","turn"]: m[key] = cfg.get(key,base[key])
 var d: Dictionary = state.roster[_id(r)]
 m.speed *= 1.35 if float(d.boost)>0 else (0.72 if float(d.slow)>0 else 1.0)
 return m

func rider_action(r: Node, action: String):
 if not active() or state.phase != "playing" or state.get("circuit_paused",false): return
 var id := _id(r)
 if _authority(): _action(id,action)
 else: action_up.rpc_id(1,action)

@rpc("any_peer","call_remote","reliable")
func action_up(action: String):
 if _authority(): _action(str(multiplayer.get_remote_sender_id()),action)

func _action(id: String, action: String):
 if not active() or state.phase != "playing" or state.get("circuit_paused",false) or get_tree().paused or not state.roster.has(id): return
 var r: Node = _riders().get(id)
 if r == null: return
 var d: Dictionary = state.roster[id]
 if d.eliminated: return
 if action == "rescue" and state.kind == "race":
  if float(d.ready)>_clock: return
  d.ready = _clock+3.0
  var at: Vector3 = rings[maxi(0,int(d.ring)-1)]
  d.last=[at.x,at.y,at.z]
  _effect(id,"rescue",at,Vector2.ZERO)
  return
 if action == "interact":
  if _clock < float(d.pickup): return
  for station in stations:
   if r.global_position.distance_to(station.at)>3.5: continue
   d.pickup = _clock+1.0
   if station.kind in WEAPONS: d.weapon = "foam" if state.config.get("twist","standard")=="foam_only" else station.kind; _effect(id,"vehicle",Vector3.ZERO,Vector2.ZERO,"walk")
   elif state.kind == "shootout": _effect(id,"vehicle",Vector3.ZERO,Vector2.ZERO,station.kind)
   return
 if action != "use" or _clock<float(d.ready): return
 if state.kind == "shootout":
  var w: Dictionary = WEAPONS[d.weapon]
  d.ready = _clock+float(w.cooldown)
  var origin: Vector3 = r.global_position+Vector3.UP*1.0
  var direction: Vector3 = -r.global_basis.z
  projectiles.append({"owner":id,"at":origin,"vel":direction*float(w.speed),"life":2.0,"weapon":d.weapon})
  _shot(origin,direction,d.weapon)
 elif state.kind == "race" and d.item != "":
  d.ready = _clock+0.5
  var item: String = d.item
  d.item = ""
  match item:
   "tailwind": d.boost = 5.0
   "bubble": d.shield = 8.0
   "confetti":
    for other in state.roster:
     if other==id: continue
     var target: Node = _riders().get(other)
     if target and target.global_position.distance_to(r.global_position)<14 and float(state.roster[other].shield)<=0:
      state.roster[other].slow = 2.0 if state.config.gentle else 3.0

func catchup_item(id: String) -> String:
 var lead := 0
 for d in state.roster.values(): lead = maxi(lead,int(d.ring))
 var behind := lead-int(state.roster[id].ring)
 if behind>=2: return "tailwind"
 return ["bubble","tailwind","confetti"][posmod(int(state.roster[id].ring)+int(state.round)+id.hash(),3)]

func _effect(id: String, kind: String, at: Vector3, push: Vector2, extra := ""):
 apply_effect(id,kind,at,push,extra)
 if multiplayer.has_multiplayer_peer(): apply_effect.rpc(id,kind,at,push,extra)

@rpc("authority","call_remote","reliable")
func apply_effect(id: String, kind: String, at: Vector3, push: Vector2, extra: String):
 var r: Node = _riders().get(id)
 if r == null or not r.is_multiplayer_authority(): return
 match kind:
  "hit":
   var sound:=get_node_or_null("PartyAudio")
   if sound: sound.impact()
   r.knock_t = 0.0
   r.knock(push)
   r._knock_vel = push
   r.velocity.y = 3.0
  "rescue", "respawn":
   r.global_position = at
   r.velocity = Vector3.ZERO
   r.speed = 0
   r.knock_t = 0
   r._cam_fresh = true
  "vehicle": r.mode = extra

func _shot(at: Vector3, dir: Vector3, weapon: String):
 shot_visual(at,dir,weapon)
 if multiplayer.has_multiplayer_peer(): shot_visual.rpc(at,dir,weapon)

@rpc("authority","call_remote","unreliable")
func shot_visual(at: Vector3, dir: Vector3, weapon: String):
 if not is_instance_valid(_world): return
 var sound:=get_node_or_null("PartyAudio")
 if sound: sound.shot(at,weapon)
 var sphere := SphereMesh.new()
 sphere.radius = 0.18 if weapon != "pickleball" else 0.3
 sphere.height = sphere.radius*2
 var m := _mesh(sphere,at,{"foam":Color("5fc9b8"),"paint":Color("f08a6c"),"pickleball":Color("e8c547")}[weapon],_world)
 var tween := _world.create_tween()
 tween.tween_property(m,"position",at+dir*float(WEAPONS[weapon].speed)*1.5,1.5)
 tween.tween_callback(m.queue_free)

func _physics_process(dt: float):
 if _authority() and not state.is_empty() and bool(state.get("circuit_paused",false))!=get_tree().paused:
  state.circuit_paused=get_tree().paused
  _publish()
 if get_tree().paused: return
 _clock += dt
 if multiplayer.has_multiplayer_peer() and not _authority() and state.is_empty():
  _request_wait-=dt
  if _request_wait<=0 and multiplayer.multiplayer_peer.get_connection_status()==MultiplayerPeer.CONNECTION_CONNECTED:
   _request_wait=3.0
   request_state.rpc_id(1)
 if state.is_empty(): return
 if _authority():
  var present:=_riders()
  for id in state.roster.keys():
   if str(id).begins_with("local") and participants.has(id) and not present.has(id): _remove_rider(id)
  if state.is_empty(): return
 _prepare()
 _hud_text()
 if not _authority(): return
 if state.phase=="results":
  if state.get("cup_complete",false):
   _sync_state(dt)
   return
  state.next_in=maxf(0,float(state.next_in)-dt)
  if state.next_in<=0:
   advance_stage()
   return
  _sync_state(dt)
  return
 if not active(): return
 if state.phase == "countdown":
  state.countdown = maxf(0,float(state.countdown)-dt)
  if state.countdown<=0: state.phase = "playing"; _publish()
  _sync_state(dt)
  return
 state.elapsed += dt
 state.remaining = maxf(0,float(state.remaining)-dt)
 var riders := _riders()
 for id in state.roster:
  var d: Dictionary = state.roster[id]
  for key in ["shield","boost","slow"]: d[key] = maxf(0,float(d[key])-dt)
  var r: Node3D = riders.get(id)
  if r==null or d.eliminated: continue
  if state.kind == "race": _race_tick(id,r,d,dt)
  elif state.kind == "bumper":
   if r.global_position.y<TOWER.y-3.5 or Vector2(r.global_position.x-TOWER.x,r.global_position.z-TOWER.z).length()>12:
    d.eliminated = true
    d.finish = state.elapsed
    _effect(id,"respawn",TOWER+Vector3(0,5,0),Vector2.ZERO)
  else:
   if r.global_position.distance_to(_ground(Vector2(66,-50)))>85:
    _respawn(id)
 if state.kind == "bumper": _bumper_tick(riders)
 if state.kind == "shootout": _projectile_tick(dt,riders)
 if state.remaining<=0 or (state.kind=="bumper" and int(state.get("starting_count",state.roster.size()))>1 and state.roster.values().filter(func(d): return not d.eliminated).size()<=1) or (state.kind=="race" and state.roster.values().any(func(d): return float(d.finish)>=0)) or (state.kind=="shootout" and state.roster.values().any(func(d): return int(d.points)>=int(state.config.score_target))):
  _finish()
 _sync_state(dt)

func _sync_state(dt: float):
 _sync -= dt
 if _sync<=0:
  _sync=0.2
  if multiplayer.has_multiplayer_peer(): receive_state.rpc(state,scores)

func advance_stage() -> bool:
 if not _authority() or state.get("phase","")!="results" or state.get("cup_complete",false): return false
 var course: String=_last_course
 if state.next_kind=="race": course=str(COURSES.keys()[(COURSES.keys().find(_last_course)+1)%COURSES.size()])
 return start_round(str(state.next_kind),course,_last_config,true)

func _race_tick(id: String, r: Node3D, d: Dictionary, dt: float):
 if float(d.finish)>=0: return
 # Reject checkpoint advancement after a large jump. Ordered checkpoints and sweep tests prevent skips/tunneling.
 var at: Vector3 = r.global_position
 var prev := at if d.last.is_empty() else Vector3(d.last[0],d.last[1],d.last[2])
 if at.distance_to(prev)>maxf(12,40*dt): return
 d.last = [at.x,at.y,at.z]
 var idx := int(d.ring)
 if idx >= rings.size(): return
 var goal: Vector3 = rings[idx]
 var seg := at-prev
 var t := clampf((goal-prev).dot(seg)/maxf(seg.length_squared(),0.001),0,1)
 if goal.distance_to(prev+seg*t)<4.5:
  d.ring += 1
  if d.ring >= rings.size():
   d.finish = state.elapsed
   d.points = 100-int(state.roster.values().filter(func(o): return float(o.finish)>=0).size())*10
  elif d.item=="": d.item = catchup_item(id)
 if at.y<goal.y-20: _action(id,"rescue")

func _bumper_tick(riders: Dictionary):
 var ids: Array = state.roster.keys()
 for i in ids.size():
  for j in range(i+1,ids.size()):
   var a: Node = riders.get(ids[i])
   var b: Node = riders.get(ids[j])
   if a==null or b==null or state.roster[ids[i]].eliminated or state.roster[ids[j]].eliminated: continue
   var da: Dictionary = state.roster[ids[i]]
   var db: Dictionary = state.roster[ids[j]]
   if _clock<float(da.ready) or _clock<float(db.ready) or da.shield>0 or db.shield>0: continue
   var delta: Vector3 = b.global_position-a.global_position
   if delta.length()>2.4: continue
   var push := Vector2(delta.x,delta.z).normalized()
   if push.length_squared()<0.1: push=Vector2.RIGHT
   var force := clampf((absf(a.speed)+absf(b.speed))*1.3+15,15,38)
   if state.config.gentle: force *=0.7
   da.ready = _clock+0.65
   db.ready = _clock+0.65
   _effect(ids[i],"hit",Vector3.ZERO,-push*force)
   _effect(ids[j],"hit",Vector3.ZERO,push*force)

func _respawn(id: String):
 var idx: int = state.roster.keys().find(id)
 state.roster[id].shield = 3.0
 _effect(id,"respawn",_spawn(id,idx),Vector2.ZERO)

func _projectile_tick(dt: float, riders: Dictionary):
 for p in projectiles.duplicate():
  if not state.roster.has(p.owner):
   projectiles.erase(p)
   continue
  var before: Vector3 = p.at
  p.at += p.vel*dt
  p.life -= dt
  var query := PhysicsRayQueryParameters3D.create(before,p.at,1)
  var exclude: Array[RID] = []
  for rider in riders.values():
   if rider is CollisionObject3D: exclude.append(rider.get_rid())
  query.exclude=exclude
  var hit_world := get_world_3d().direct_space_state.intersect_ray(query)
  if not hit_world.is_empty():
   p.at=hit_world.position
   p.life=0
  for id in state.roster:
   if id==p.owner or not riders.has(id) or state.roster[id].shield>0: continue
   var target: Vector3 = riders[id].global_position+Vector3.UP
   var seg: Vector3 = p.at-before
   var t := clampf((target-before).dot(seg)/maxf(seg.length_squared(),0.001),0,1)
   if target.distance_to(before+seg*t)>1.0: continue
   state.roster[p.owner].points += 1
   state.roster[id].hits += 1
   state.roster[id].shield = 2.3
   var push: Vector2 = Vector2(p.vel.x,p.vel.z).normalized()*float(WEAPONS[p.weapon].push)
   _effect(id,"hit",Vector3.ZERO,push)
   p.life=0
   break
  if p.life<=0: projectiles.erase(p)

func _ahead(a: String, b: String) -> bool:
 var aa: Dictionary=state.roster[a]
 var bb: Dictionary=state.roster[b]
 if state.kind=="race":
  if aa.ring!=bb.ring: return aa.ring>bb.ring
  if aa.finish>=0 and bb.finish>=0: return aa.finish<bb.finish
  return aa.finish>=0 and bb.finish<0
 if state.kind=="bumper": return (not aa.eliminated and bb.eliminated) or (aa.eliminated==bb.eliminated and aa.finish>bb.finish)
 return aa.points>bb.points

func _place(index: int) -> int:
 var ranked: Array=state.ranking
 var first:=index
 while first>0 and not _ahead(ranked[first-1],ranked[index]): first-=1
 return first+1

func _result_ranking() -> Array:
 return state.get("cup_ranking",[]) if state.get("cup_complete",false) else state.get("ranking",[])

func _result_place(index: int) -> int:
 if not state.get("cup_complete",false): return _place(index)
 var ranked:=_result_ranking()
 var first:=index
 while first>0 and int(scores.get(ranked[first-1],0))==int(scores.get(ranked[index],0)): first-=1
 return first+1

func result_headline() -> String:
 var ranked:=_result_ranking()
 if ranked.is_empty(): return "No riders finished"
 var winners: Array=[]
 for i in ranked.size():
  if _result_place(i)>1: break
  winners.append(state.roster[ranked[i]].name)
 if state.get("cup_complete",false): return "%s · Cup champion!" % winners[0] if winners.size()==1 else "Cup tie · %d champions" % winners.size()
 return "%s wins!" % winners[0] if winners.size()==1 else "Tie · %d riders" % winners.size()

func stage_goal(compact := false) -> String:
 if compact:
  return "First to %d tags wins" % int(state.config.score_target) if state.kind=="shootout" else "Rings in order · First finisher wins" if state.kind=="race" else "Stay on the roof · Last rider wins"
 return STAGE_GOALS.shootout % int(state.config.score_target) if state.kind=="shootout" else STAGE_GOALS[state.kind]

func _finish():
 if not _authority() or not active(): return
 state.phase="results"
 state.next_in=RESULTS_SECONDS
 state.next_kind=CIRCUIT[(CIRCUIT.find(state.kind)+1)%CIRCUIT.size()]
 var ranked: Array = state.roster.keys()
 ranked.sort_custom(_ahead)
 state.ranking=ranked
 for i in ranked.size(): scores[ranked[i]]=int(scores.get(ranked[i],0))+maxi(1,ranked.size()-_place(i)+1)
 if int(state.config.get("circuit_rounds",0))>0 and int(state.stage_number)>=int(state.config.circuit_rounds):
  state.cup_complete=true
  state.next_in=0.0
  var podium: Array=state.roster.keys()
  podium.sort_custom(func(a,b): return int(scores.get(a,0))>int(scores.get(b,0)))
  state.cup_ranking=podium
 _publish()
 _hud_text()
 if DisplayServer.get_name()!="headless": _show_result_controls()

func fire_prompt() -> String:
 var prompts = load("res://ui/input_prompts.gd")
 return ("Tap Item" if state.get("kind","")=="race" else "Tap Fire") if prompts.device()=="touch" else prompts.action("gear")

func pickup_prompt() -> String:
 return load("res://ui/input_prompts.gd").action("use")

func rider_status(rider: Node) -> String:
 var d: Dictionary=state.get("roster",{}).get(_id(rider),{})
 if d.is_empty(): return "Spectating"
 if state.kind=="race": return "%d/%d rings · %s" % [d.ring,rings.size(),str(d.item).capitalize() if d.item!="" else "No item"]
 if state.kind=="bumper": return "Out" if d.eliminated else "On the roof"
 return "%d tags · %s" % [d.points,str(d.weapon).capitalize()]

func local_hud_area() -> Rect2:
 var size:=get_viewport().get_visible_rect().size
 var count:int=main.local_riders().size() if main else 1
 var coop: Node=main.get("coop") if main else null
 if coop and coop.has_method("_rects"): return coop._rects(count,size)[0]
 if count<=1: return Rect2(Vector2.ZERO,size)
 var cols:int=3 if count>4 and size.x>=size.y else 2 if count>2 or size.x>=size.y else 1
 return Rect2(Vector2.ZERO,Vector2(size.x/cols,size.y/ceili(float(count)/cols)))

func _hud_text():
 if _label==null: return
 var results: bool=state.phase=="results"
 for decoration in [_result_card,_result_title,_result_accent]: decoration.visible=results
 _label.add_theme_constant_override("outline_size",2 if results else 7)
 _label.add_theme_color_override("font_color",Color("f4ead8") if results else Color.WHITE)
 _label.position=Vector2(20,70)
 _label.add_theme_font_size_override("font_size",19)
 _label.size.x=maxf(200,get_viewport().get_visible_rect().size.x-40)
 if results:
  var view:=get_viewport().get_visible_rect().size
  if view.y<=420: _label.add_theme_font_size_override("font_size",18)
  _label.position=Vector2(32,114)
  _label.size.x=minf(480,maxf(80,view.x-300)) if view.x>view.y else minf(480,view.x-64)
 var title: String = {"race":COURSES[state.course].name,"bumper":"Falls Tower bumper bikes","shootout":"Picnic playground shootout"}[state.kind]
 var cup: bool=int(state.config.get("circuit_rounds",0))>0
 if cup: title+=" · Cup %d/6" % int(state.stage_number)
 var lines := ["%s · %s" % [title,"GO IN %d" % ceili(state.countdown) if state.phase=="countdown" else "%ds" % ceili(state.remaining)]]
 for id in state.roster:
  var d: Dictionary = state.roster[id]
  var detail := "%d / %d rings · %s" % [d.ring,rings.size(),d.item if d.item!="" else "picnic surprise ahead"] if state.kind=="race" else ("Out" if d.eliminated else "On the roof") if state.kind=="bumper" else "%d tags · %s" % [d.points,d.weapon]
  lines.append("%s: %s" % [d.name,detail])
 lines.append(("%s: use surprise or fire · %s: borrow gear / race rescue" % [fire_prompt(),pickup_prompt()]) if state.kind!="bumper" else "Bump friends off the roof · Last rider wins")
 if state.phase=="countdown": lines.insert(1,stage_goal())
 if state.phase!="results" and main.local_riders().size()>1:
  var area:=local_hud_area()
  _label.position=area.position+Vector2(12,36)
  _label.size.x=maxf(80,area.size.x-24)
  _label.add_theme_font_size_override("font_size",15)
  var own: Node=main.me() if main.has_method("me") else main.local_riders()[0]
  var brief: String={"race":"Ring race","bumper":"Bumper bikes","shootout":"Toy shootout"}[state.kind]
  if cup: brief+=" · %d/6" % int(state.stage_number)
  var timer: String="GO IN %d" % ceili(state.countdown) if state.phase=="countdown" else "%ds" % ceili(state.remaining)
  var control: String="Last rider wins" if state.kind=="bumper" else "%s fire · %s gear" % [fire_prompt(),pickup_prompt()] if state.kind=="shootout" else "%s item · %s rescue" % [fire_prompt(),pickup_prompt()]
  if load("res://ui/input_prompts.gd").device()=="touch":
   control={"race":"Item · Use rescue","bumper":"Last rider wins","shootout":"Fire · Use gear"}[state.kind]
  lines=["%s · %s" % [brief,timer],"P1 · "+rider_status(own),control]
  if state.phase=="countdown": lines[1]=stage_goal(true)
 if state.phase=="results":
  lines=[result_headline()] if state.get("cup_complete",false) else ["%s · %s in %ds" % [result_headline(),STAGE_NAMES[state.next_kind],ceili(float(state.next_in))]]
  if get_tree().paused or state.get("circuit_paused",false): lines.append("Circuit paused · Resume when everyone is ready")
  var standings:=_result_ranking()
  for i in standings.size():
   var id: String=standings[i]
   lines.append("%d. %s · %d pts" % [_result_place(i),state.roster[id].name,scores[id]])
 if (state.phase=="results" or main.local_riders().size()<=1) and not state.get("spectators",[]).is_empty():
  lines.append("All 6 spots are filled · Extra friends spectate until a spot opens next stage")
 var me: Node=main.me() if main and main.has_method("me") else null
 if me and not state.roster.has(_id(me)): lines.append("You are spectating · A free spot joins you at the next stage")
 if state.get("circuit_paused",false) and not results: lines[lines.size()-1]="Host paused · Please wait"
 _label.text="\n".join(lines)
 _label.size.y=0
 if state.phase=="results": _layout_result_controls()

func _close_menu():
 if is_instance_valid(_menu_layer):
  _menu_layer.queue_free()
  get_tree().paused=_menu_was_paused
 _menu_layer=null
 panel=null

func open_menu(host: Control = null) -> Control:
 _close_menu()
 var layer := CanvasLayer.new()
 layer.layer=20
 layer.process_mode=Node.PROCESS_MODE_ALWAYS
 add_child(layer)
 _menu_layer=layer
 _menu_was_paused=get_tree().paused
 get_tree().paused=true
 panel=PanelContainer.new()
 panel.name="PartyGames"
 panel.set_meta("on_back",_close_menu)
 panel.add_to_group("coop_join_panel")
 var size: Vector2 = get_viewport().get_visible_rect().size
 panel.position=Vector2(16,16)
 panel.size=Vector2(minf(700,size.x-32),size.y-32)
 if main and main.get("menus"): panel.theme=main.menus.make_theme()
 layer.add_child(panel)
 var col := VBoxContainer.new()
 col.add_theme_constant_override("separation",10)
 var scroll := ScrollContainer.new()
 scroll.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED
 panel.add_child(scroll)
 col.size_flags_horizontal=Control.SIZE_EXPAND_FILL
 scroll.add_child(col)
 var title := Label.new()
 title.text="Party Mode · up to 6 friends"
 title.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
 title.add_theme_font_size_override("font_size",25)
 col.add_child(title)
 var note := Label.new()
 note.text="Same screen or online room. Everyone gets equal gear.\n%s to fire or use a surprise. %s to borrow gear or rescue a race.\nInvite friends or add controllers from Friends." % [fire_prompt(),pickup_prompt()]
 note.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
 col.add_child(note)
 if state.get("phase","")=="results":
  var next_note:=Label.new()
  next_note.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
  next_note.text="Cup complete · Restart for six fresh rounds, or return to exploring." if state.get("cup_complete",false) else "Circuit paused · Next: %s · Resume to continue in %ds" % [STAGE_NAMES[state.next_kind],ceili(float(state.next_in))]
  col.add_child(next_note)
  var standings:=_result_ranking()
  for i in standings.size():
   var line:=Label.new()
   var id: String=standings[i]
   line.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
   line.text="%d. %s · %d pts" % [_result_place(i),state.roster[id].name,scores[id]]
   col.add_child(line)
 var course := OptionButton.new()
 for c in COURSES: course.add_item(COURSES[c].name)
 col.add_child(course)
 var vehicle := OptionButton.new()
 for v in ["Bike","E-bike","Skates","Scooter","Cargo bike","Trishaw","Longboard","BMX"]: vehicle.add_item(v)
 col.add_child(vehicle)
 var build := OptionButton.new()
 for v in ["Balanced · 2 hops","Nimble · 3 hops","Cruiser · 1 hop"]: build.add_item(v)
 col.add_child(build)
 var tuning:=Label.new()
 tuning.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
 col.add_child(tuning)
 var explain:=func():
  var preset: Dictionary=LOADOUTS[LOADOUTS.keys()[build.selected]]
  var feel: Array = {"balanced":["Quick acceleration","Balanced handling"],"nimble":["Fast acceleration","Sharp handling"],"cruiser":["Steady acceleration","Wide turns"]}[LOADOUTS.keys()[build.selected]]
  tuning.text="Next round: ~%d mph top speed · %s · %s · %d hops" % [roundi(float(preset.speed)*2.23694),feel[0],feel[1],preset.hops]
 build.item_selected.connect(func(_index): explain.call())
 explain.call()
 var gentle := CheckButton.new()
 gentle.text="Gentle play"
 col.add_child(gentle)
 var format:=OptionButton.new()
 format.name="CircuitFormat"
 format.add_item("Endless circuit")
 format.add_item("Six-round cup")
 format.selected=1 if int(_last_config.get("circuit_rounds",0))>0 else 0
 col.add_child(format)
 var format_note:=Label.new()
 format_note.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
 format_note.text="Cup: two rounds of each game, fresh points, then a final podium. Endless: keep playing until you return."
 col.add_child(format_note)
 var twist:=OptionButton.new()
 twist.name="RoundTwist"
 for label in ["Standard rules","Extra hop","Foam-only shootout"]: twist.add_item(label)
 twist.selected=["standard","extra_hop","foam_only"].find(_last_config.get("twist","standard"))
 col.add_child(twist)
 var twist_note:=Label.new()
 twist_note.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
 col.add_child(twist_note)
 var explain_twist:=func(): twist_note.text=["Equal gear for everyone.","Everyone gets one extra air hop in all games.","Shootout stations offer foam launchers only. Race and bumper rules stay the same."][twist.selected]
 twist.item_selected.connect(func(_index): explain_twist.call())
 explain_twist.call()
 for rider in main.local_riders():
  var tune := Button.new()
  tune.text="Tune Player %d" % (rider.coop_index if rider.coop_index>0 else 1)
  col.add_child(tune)
  tune.pressed.connect(func():
   choose_loadout(rider,{"vehicle":["bike","ebike","skates","scooter","cargo_bike","trishaw","longboard","bmx"][vehicle.selected],"build":LOADOUTS.keys()[build.selected]})
   tune.text="P%d · %s · %s" % [rider.coop_index if rider.coop_index>0 else 1,vehicle.get_item_text(vehicle.selected),LOADOUTS.keys()[build.selected]])
 for pair in [["race","Ring race"],["bumper","Rooftop bumper bikes"],["shootout","Toy shootout"]]:
  var b := Button.new()
  b.text=pair[1]
  b.disabled=not _authority()
  col.add_child(b)
  b.pressed.connect(func():
   var c: Dictionary={"vehicle":["bike","ebike","skates","scooter","cargo_bike","trishaw","longboard","bmx"][vehicle.selected],"build":LOADOUTS.keys()[build.selected],"gentle":gentle.button_pressed,"circuit_rounds":6 if format.selected==1 else 0,"twist":["standard","extra_hop","foam_only"][twist.selected]}
   if not start_round(pair[0],COURSES.keys()[course.selected],c):
    note.text=notice if notice!="" else "Only the host can start a game once everyone has joined."
    return
   _close_menu()
   _resume_play())
 if not state.is_empty():
  var rem := Button.new()
  rem.text="Restart cup" if int(state.config.get("circuit_rounds",0))>0 else "Replay this stage"
  rem.disabled=not _authority()
  col.add_child(rem)
  rem.pressed.connect(func(): rematch(); _close_menu(); _resume_play())
  var leave := Button.new()
  leave.text="Return to exploring"
  leave.disabled=not _authority()
  col.add_child(leave)
  leave.pressed.connect(func(): stop_round(); _resume_play())
 var close := Button.new()
 close.text="Back"
 close.pressed.connect(_close_menu)
 col.add_child(close)
 close.grab_focus()
 return panel

func _show_result_controls():
 if is_instance_valid(_results_controls): _results_controls.queue_free()
 _results_controls=VBoxContainer.new()
 _results_controls.add_theme_constant_override("separation",8)
 _results_controls.custom_minimum_size.x=200
 if main and main.get("menus"): _results_controls.theme=main.menus.make_theme()
 _hud.add_child(_results_controls)
 if not _authority(): return
 var next:=Button.new()
 next.text="Restart cup" if state.get("cup_complete",false) else "Next stage"
 next.pressed.connect(func(): rematch() if state.get("cup_complete",false) else advance_stage())
 _results_controls.add_child(next)
 var pause_button:=Button.new()
 pause_button.text="Party menu" if state.get("cup_complete",false) else "Pause circuit"
 pause_button.pressed.connect(open_menu)
 _results_controls.add_child(pause_button)
 var leave:=Button.new()
 leave.text="Return"
 leave.pressed.connect(stop_round)
 _results_controls.add_child(leave)
 next.grab_focus()
 _layout_result_controls()
 call_deferred("_layout_result_controls")

func _layout_result_controls():
 var view:=get_viewport().get_visible_rect().size
 var bounds:=Rect2(_label.position,Vector2(_label.size.x,_label.get_minimum_size().y))
 if is_instance_valid(_results_controls):
  if view.x>view.y:
   _results_controls.position=Vector2(_label.position.x+_label.size.x+24,114)
  else:
   _results_controls.position=Vector2(32,_label.position.y+_label.get_minimum_size().y+20)
  if _results_controls.get_child_count()>0:
   bounds=bounds.merge(Rect2(_results_controls.position,_results_controls.size.max(_results_controls.get_combined_minimum_size())))
 _result_title.text="CUP COMPLETE" if state.get("cup_complete",false) else "ROUND RESULTS"
 _result_title.position=Vector2(32,66)
 _result_accent.position=Vector2(32,100)
 bounds=bounds.merge(Rect2(_result_title.position,_result_title.get_minimum_size()))
 _result_card.position=bounds.position-Vector2(16,14)
 _result_card.size=bounds.size+Vector2(32,30)

func _resume_play():
 if main and main.get("menus") and main.menus.pause_ui:
  main.menus.pause_ui.queue_free()
  main.menus.pause_ui=null
 get_tree().paused=false
