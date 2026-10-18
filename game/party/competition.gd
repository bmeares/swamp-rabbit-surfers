extends Node3D
# Session-only competitive games. The host owns checkpoints, pickups, hits, scores and round clock.
# Movement remains peer owned like co-op; authoritative effects are applied by the target's owner.
const TOUCH_PATH := "res://ui/touch_controls.gd"
const TOUCH_SCROLL = preload("res://ui/touch_scroll.gd")
const SESSION_CONFIG = preload("res://party/session_config.gd")
const ARENA_CAMERA = preload("res://party/arena_camera.gd")
const PLAYLIST = preload("res://party/playlist.gd")
const RESULTS_SECONDS := 4.0
# Compact trail hoops keep the complete rim above the path and below bridge arches.
const RACE_RING_LIFT := 1.4
const MAX_PLAYERS := 6
const FAIRGROUND := ["cornhole","balloon_pop","platform_climb"]
const CIRCUIT := ["race","bumper","shootout","ctf","soccer","jetpack_race","jetpack_battle","manhunt","crown_chase","bulldog","cornhole","balloon_pop","platform_climb"]
const STAGE_NAMES := {"race":"Ring race","bumper":"Rooftop bumper bikes","shootout":"Toy shootout","ctf":"Capture the flag","soccer":"Playground soccer","jetpack_race":"Jetpack ring race","jetpack_battle":"Jetpack toy battle","manhunt":"Manhunt","crown_chase":"Crown Chase","bulldog":"Sharks & Minnows","cornhole":"Cornhole","balloon_pop":"Balloon Pop","platform_climb":"Trampoline Tower"}
const STAGE_GOALS := {"race":"Follow the rings in order · First to finish wins","bumper":"Bump friends off the roof · Last rider wins","shootout":"Touch toy racks to collect · First to %d tags wins","ctf":"Bring the rival flag into your colored home zone","soccer":"Get near the ball · Kick toward the rival goal","jetpack_race":"Fly through rings in order · First to finish wins","jetpack_battle":"Fly and tag friends with toys · First to %d tags wins","manhunt":"TEAL runs · RED tags · Tagged runners join RED","crown_chase":"Contact or dive to steal · Hold the crown when time runs out","bulldog":"Follow the arrow on GO · RED tags · Colored ends are safe","cornhole":"Six bags · Hole 3 points · Board 1 point","balloon_pop":"3 waves · Touch or aim and pop · Gold scores 3","platform_climb":"Jump to numbered platforms · Trampoline catches falls"}
const LOADOUTS := {
 "balanced": {"speed":14.0,"accel":18.0,"turn":120.0,"hops":2},
 "nimble": {"speed":12.0,"accel":21.0,"turn":155.0,"hops":3},
 "cruiser": {"speed":16.0,"accel":14.0,"turn":95.0,"hops":1},
}
const WEAPONS := {"foam": {"speed":24.0,"cooldown":0.45,"push":9.0}, "paint": {"speed":32.0,"cooldown":0.7,"push":12.0}, "pickleball": {"speed":19.0,"cooldown":0.3,"push":7.0}}
const RACE_ITEMS := {"tailwind":"Tailwind · speed boost", "bubble":"Bubble · block confetti", "confetti":"Confetti · slow nearby friends", "snack":"Picnic snack · clear slowdown + quick boost"}
const TOWER_ROOF_Y := 76.68
# The temporary raised deck clears the roof terrace trees (crest ~80.23m).
const TOWER := Vector3(51, 82.6, -87)
# Open Unity Park lawn; all stations/spawns stay inside this playable footprint.
const SHOOTOUT_CENTER := Vector2(-950,-455)
const SHOOTOUT_RADIUS := 40.0
const COURSES := {
 "falls": {"name":"Falls Park dash", "points":[Vector2(-128,-181.9),Vector2(-103.6,-126.4),Vector2(-75.8,-86.6),Vector2(-54,-54.4),Vector2(-26.7,-16.8),Vector2(-10.6,5.5),Vector2(-4.1,27.6),Vector2(-20.9,58.4),Vector2(-38,97.6),Vector2(-63.7,126)]},
 "downtown": {"name":"Main Street sprint", "points":[Vector2(1.2,-81.5),Vector2(12.6,-101.1),Vector2(19.5,-115),Vector2(59.8,-222.6),Vector2(70.1,-250.2),Vector2(80.2,-277.2),Vector2(96.3,-320.3),Vector2(103.2,-338.6),Vector2(116.2,-373.4),Vector2(135.9,-426.2),Vector2(149.2,-461.6)]},
 "unity": {"name":"Unity Park trail", "points":[Vector2(-843.8,-475),Vector2(-887.4,-478.3),Vector2(-934.1,-487),Vector2(-972.8,-507.3),Vector2(-1008.2,-543.1),Vector2(-1030.6,-589.5),Vector2(-1041,-624.7),Vector2(-1071.67,-665.0)]},
}
const COLORS := [Color("e8c547"),Color("5fc9b8"),Color("f08a6c"),Color("b59cf0"),Color("70baf0"),Color("ef96bf")]
var main: Node
var state := {} # kind, phase, remaining, countdown, course, config, roster, projectile visuals
var scores := {}
var loadouts := {}
var _menu_was_paused := false
var _bots: Node
var participants := {} # id -> weak rider reference, original mode/hops/stats/allowed/position
var rings: Array = []
var stations: Array = []
var _weapon_positions := {}
var _weapon_contacts := {}
var projectiles: Array = []
var _world: Node3D
var _hud: CanvasLayer
var _label: Label
var _play_card: Panel
var _play_title: Label
var _play_goal: Label
var _play_clock: Label
var _play_controls: Control
var _hud_result_round := -1
var panel: Control
var _menu_layer: CanvasLayer
var _results_controls: VBoxContainer
var _results_scroll: ScrollContainer
var _result_card: Panel
var _result_title: Label
var _result_accent: ColorRect
var _sync := 0.0
var _clock := 0.0
var _arena_camera: Node
var _camera_view_override := "" # This device may change views without changing host rules.
var _playground_games: RefCounted
var _team_games: RefCounted
var _jetpack_games: RefCounted
var _fairground_games: RefCounted
var _bonks=preload("res://party/bonks.gd").new()
var _last_kind := "race"
var _last_course := "falls"
var _last_config := {}
var _round := 0
var _stage_number := 0
var _cup_start_kind := "race"
var _cup_start_course := "falls"
var _request_wait := 0.8
var notice := ""
var _vote_selection := {}
var _vote_preview := {}
var _vote_rows := {}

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

# Camera choice is local presentation; online peers retain their own selection.
func camera_view() -> String:
 if _camera_view_override != "": return _camera_view_override
 var config: Dictionary = state.get("config", _last_config)
 return str(config.get("arena_camera", "shared"))

func set_camera_view(view: String):
 _camera_view_override = "split" if view == "split" else "shared"
 _last_config["arena_camera"] = _camera_view_override
 if is_instance_valid(_arena_camera): _arena_camera.sync()


func _ready():
 name = "Party"
 var remembered := SESSION_CONFIG.read_saved()
 if not remembered.is_empty():
  _last_config=normalized_config(remembered.config)
  _last_kind=remembered.kind
  _last_course=remembered.course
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
 _play_card=Panel.new()
 _play_card.name="MatchCard"
 _play_card.mouse_filter=Control.MOUSE_FILTER_IGNORE
 var match_style:=card_style.duplicate()
 match_style.bg_color=Color(0.055,0.085,0.074,0.94)
 match_style.border_color=Color("5fc9b8")
 match_style.set_border_width_all(1)
 _play_card.add_theme_stylebox_override("panel",match_style)
 _play_card.hide()
 _hud.add_child(_play_card)
 _play_title=Label.new()
 _play_title.name="MatchTitle"
 _play_title.add_theme_color_override("font_color",Color("f4ce89"))
 _play_title.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
 _play_goal=Label.new()
 _play_goal.name="MatchGoal"
 _play_goal.add_theme_color_override("font_color",Color("83d4c1"))
 _play_goal.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
 _play_clock=Label.new()
 _play_clock.name="MatchClock"
 _play_clock.add_theme_color_override("font_color",Color("f4ce89"))
 for text_node in [_play_title,_play_goal,_play_clock]:
  text_node.mouse_filter=Control.MOUSE_FILTER_IGNORE
  text_node.hide()
  _hud.add_child(text_node)
 _play_controls=preload("res://ui/party_controls.gd").new()
 _play_controls.name="PartyButtonHints"
 _play_controls.mouse_filter=Control.MOUSE_FILTER_IGNORE
 _play_controls.hide()
 _hud.add_child(_play_controls)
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

func _ensure_bots() -> Node:
 if not is_instance_valid(_bots):
  _bots=load("res://party/party_bots.gd").new()
  _bots.name="Opponents"; _bots.party=self; add_child(_bots)
 return _bots

func configure_participants(raw) -> Array:
 return load("res://party/party_bots.gd").normalized_participants(raw,_human_riders())

func _human_riders() -> Dictionary:
 var out := {}
 if not main: return out
 if main.get("players"):
  for r in main.players.get_children():
   if r is CharacterBody3D: out[_id(r)] = r
 for r in main.local_riders():
  out["local%d" % r.coop_index if int(r.coop_index) > 0 else str(r.name)] = r
 return out

func _riders() -> Dictionary:
 var out:=_human_riders()
 if is_instance_valid(_bots): out.merge(_bots.actors)
 return out

func _id(r: Node) -> String:
 if not is_instance_valid(r): return ""
 if r.get_meta("party_bot",false): return str(r.name)
 return "local%d" % r.coop_index if int(r.coop_index) > 0 else str(r.name)

static func normalized_config(c: Dictionary) -> Dictionary:
 var build := str(c.get("build","balanced"))
 if not LOADOUTS.has(build): build = "balanced"
 var vehicle := str(c.get("vehicle","bike"))
 if vehicle not in ["bike","ebike","skates","scooter","cargo_bike","trishaw","longboard","bmx"]: vehicle = "bike"
 var twist:=str(c.get("twist","standard"))
 if twist not in ["standard","extra_hop","foam_only"]: twist="standard"
 var playlist := PLAYLIST.sanitize(c.get("playlist",[]))
 return {"items":bool(c.get("items",true)),"participants":c.get("participants",[]).slice(0,6) if c.get("participants",[]) is Array else [],"arena_camera":"split" if c.get("arena_camera","shared")=="split" else "shared","playlist":playlist,"course_vote":bool(c.get("course_vote",true)),"build":build,"vehicle":vehicle,"duration":clampf(float(c.get("duration",120)),90,300),"gentle":bool(c.get("gentle",false)),"score_target":clampi(int(c.get("score_target",3)),3,30),"circuit_rounds":playlist.size() if not playlist.is_empty() else int(c.get("circuit_rounds",0)) if int(c.get("circuit_rounds",0)) in [6,CIRCUIT.size()*2] else 0,"twist":twist}

func start_round(kind: String, course := "falls", config := {}, continuing := false) -> bool:
 if not _authority() or kind not in CIRCUIT: return false
 if not COURSES.has(course): return false
 var riders := _human_riders()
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
 if not continuing: _camera_view_override = ""
 _last_config = normalized_config(config)
 _ensure_bots().configure(_last_config.get("participants",config.get("participants",[])),riders)
 riders=_riders()
 if not continuing and not _last_config.playlist.is_empty():
  kind = _last_config.playlist[0].kind
  course = _last_config.playlist[0].course
 _last_kind = kind
 _last_course = course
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
  if riders[id].get_meta("party_bot",false): rider_name=load("res://party/party_bots.gd").NAMES[(int(str(id).trim_prefix("bot"))-1)%6]+" · CPU"
  roster[id] = {"name":rider_name,"ring":0,"points":0,"item":"","weapon":"foam","ready":0.0,"shield":3.0,"boost":0.0,"rocket":0.0,"rocket_ready":0.0,"slow":0.0,"eliminated":false,"finish":-1.0,"last":[],"hits":0,"pickup":0.0,"tuning":loadouts.get(id,_last_config).duplicate()}
  for card in _bots.cards:
   if card.id==id:
    roster[id].tuning=normalized_config(card)
    roster[id].appearance=card.appearance.duplicate(true)
    if card.type=="bot": roster[id].bot=true; roster[id].bot_card=card.duplicate(true)
    break
  i += 1
 state = {"kind":kind,"course":course,"config":_last_config,"phase":"countdown","countdown":3.0,"remaining":_last_config.duration,"roster":roster,"starting_count":roster.size(),"round":_round,"stage_number":_stage_number,"elapsed":0.0,"spectators":spectators}
 _publish()
 if not continuing: SESSION_CONFIG.write_saved(kind,course,_last_config)
 return true

func rematch() -> bool:
 if int(_last_config.get("circuit_rounds",0))>0: return start_round(_cup_start_kind,_cup_start_course,_last_config)
 return start_round(_last_kind,_last_course,_last_config)

func _clear_stage():
 var guidance:=get_node_or_null("RaceGuidance")
 if guidance: remove_child(guidance); guidance.queue_free()
 _close_menu()
 if is_instance_valid(_results_scroll): _results_scroll.queue_free()
 elif is_instance_valid(_results_controls): _results_controls.queue_free()
 _results_scroll=null
 _results_controls=null
 _vote_selection.clear()
 _vote_preview.clear()
 _vote_rows.clear()
 for d in participants.values():
  var rider = d.ref.get_ref()
  if not is_instance_valid(rider): continue
  for visual_name in ["PartyToy","PartyAim"]:
   var toy: Node=rider.get_node_or_null(visual_name)
   if toy: rider.remove_child(toy); toy.queue_free()
 projectiles.clear()
 stations.clear()
 _weapon_positions.clear()
 _weapon_contacts.clear()
 rings.clear()
 if is_instance_valid(_world): _world.queue_free()
 _world=null

func stop_round():
 if is_instance_valid(_arena_camera): _arena_camera.stop()
 _clear_stage()
 for id in participants:
  var d: Dictionary = participants[id]
  var r = d.ref.get_ref()
  if not is_instance_valid(r): continue
  var toy: Node = r.get_node_or_null("PartyToy")
  if toy: toy.queue_free()
  if d.get("appearance") is Dictionary and r.get("appearance") is Dictionary: r.appearance=d.appearance.duplicate(true)
  if d.get("free_play") is bool: r.free_play=d.free_play
  if typeof(d.get("fuel")) in [TYPE_INT,TYPE_FLOAT]: r.fuel=d.fuel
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
 if is_instance_valid(_bots): _bots.clear()
 state = {}
 projectiles.clear()
 stations.clear()
 rings.clear()
 if is_instance_valid(_world): _world.queue_free()
 _world = null
 if _label: _label.text = ""
 for decoration in [_result_card,_result_title,_result_accent,_play_card,_play_title,_play_goal,_play_clock,_play_controls]:
  if is_instance_valid(decoration): decoration.visible=false
 if _authority() and multiplayer.has_multiplayer_peer(): receive_state.rpc(state,scores)

func _ground(p: Vector2) -> Vector3:
 var at: Vector3 = main.ground(p) if main and main.has_method("ground") else Vector3(p.x,0,p.y)
 return at + Vector3.UP*1.2

func _race_ground(p: Vector2) -> Vector3:
 # Falls Park follows the riverside trail beneath Main Street, rather than
 # switching to the street deck when the two routes cross in plan view.
 var world: Node = main.get_node_or_null("World") if main else null
 if state.get("course","")=="falls" and world and world.has_method("ground_y"):
  return Vector3(p.x,world.ground_y(p,true),p.y)+Vector3.UP*1.2
 return _ground(p)

func _game_module() -> RefCounted:
 var kind: String=state.get("kind","")
 if kind in FAIRGROUND:
  if _fairground_games==null: _fairground_games=load("res://party/fairground_games.gd").new(self)
  return _fairground_games
 if kind in ["manhunt","crown_chase","bulldog"]:
  if _playground_games==null: _playground_games=load("res://party/playground_games.gd").new(self)
  return _playground_games
 if kind in ["ctf","soccer"]:
  if _team_games==null: _team_games=load("res://party/team_games.gd").new(self)
  return _team_games
 if kind in ["jetpack_race","jetpack_battle"]:
  if _jetpack_games==null: _jetpack_games=load("res://party/jetpack_games.gd").new(self)
  return _jetpack_games
 return null

func _spawn(id: String, index: int) -> Vector3:
 var module:=_game_module()
 if module: return module.spawn(id,index)
 if state.kind == "bumper":
  return TOWER + Vector3(cos(index*TAU/maxi(2,state.roster.size()))*5,0,sin(index*TAU/maxi(2,state.roster.size()))*5)
 if state.kind == "shootout":
  return _ground(SHOOTOUT_CENTER+Vector2(cos(index*TAU/maxi(2,state.roster.size())),sin(index*TAU/maxi(2,state.roster.size())))*(SHOOTOUT_RADIUS*0.55))
 var at := _race_ground(COURSES[state.course].points[0])
 return at + Vector3((index%4-1.5)*2.2,0,3.0+floorf(index/4.0)*3)

func _prepare():
 var riders := _riders()
 var module = _game_module()
 var i := 0
 for id in state.roster:
  var r: Node = riders.get(id)
  if r == null: i += 1; continue
  if participants.has(id) and participants[id].ref.get_ref()!=r:
   participants.erase(id)
  if not participants.has(id):
   participants[id] = {"ref":weakref(r),"mode":r.mode,"allowed":r.allowed.duplicate(),"hops":r.air_hops_max,"speed_mult":r.speed_mult,"gear_speed":r.gear_speed,"gear_jump":r.gear_jump,"pos":r.global_position,"appearance":r.get("appearance").duplicate(true) if r.get("appearance") is Dictionary else null,"free_play":r.get("free_play"),"fuel":r.get("fuel"),"stage":-1}
  if int(participants[id].get("stage",-1))!=int(state.round):
   participants[id].stage=state.round
   if r.get("appearance") is Dictionary and state.roster[id].get("appearance") is Dictionary:
    r.appearance=state.roster[id].appearance.duplicate(true)
   if r.is_multiplayer_authority():
    r.mode = "walk" if state.kind=="shootout" else preload("res://party/vehicle_rules.gd").choices(str(state.kind),str(state.roster[id].tuning.vehicle)).back()
    r.allowed = [r.mode]
    r.global_position = _spawn(id,i)
    if state.kind == "race":
     var next: Vector3 = _race_ground(COURSES[state.course].points[1])
     r.rotation.y = atan2(-(next.x-r.global_position.x),-(next.z-r.global_position.z))
    elif module and module.has_method("guidance_target"):
     var objective: Dictionary=module.guidance_target(id)
     if objective.has("at"):
      var offset: Vector3=objective.at-r.global_position
      if Vector2(offset.x,offset.z).length_squared()>.01: r.rotation.y=atan2(-offset.x,-offset.z)
    r.velocity = Vector3.ZERO
    r.speed = 0.0
    r.knock_t = 0.0
    r._cam_fresh = true
   r.party_stats = LOADOUTS[state.roster[id].tuning.build].duplicate()
   if state.config.get("twist","standard")=="extra_hop": r.party_stats.hops+=1
   r.air_hops_max = int(r.party_stats.hops)
  if state.kind=="shootout": _shootout_stats(r)
  if module: module.prepare_rider(r,state.roster[id])
  preload("res://party/vehicle_rules.gd").configure(r,str(state.kind),str(state.roster[id].tuning.vehicle))
  if r.is_multiplayer_authority() and r.mode not in r.allowed: r.mode=r.allowed.back()
  r.party_locked = state.phase != "playing" or bool(state.get("circuit_paused",false)) or bool(state.roster[id].eliminated)
  if state.kind=="manhunt" and state.roster[id].get("searcher",false) and float(state.get("playground",{}).get("headstart",0))>0: r.party_locked=true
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
 if not is_instance_valid(_world): _build_world()
 if (state.kind in ["race","jetpack_race"] or (module and module.has_method("guidance_target"))) and get_node_or_null("RaceGuidance")==null:
  var guide:=CanvasLayer.new(); guide.name="RaceGuidance"; guide.layer=4; add_child(guide)
  var drawing: Control=load("res://party/race_guidance.gd").new(); drawing.party=self; guide.add_child(drawing)
 if not is_instance_valid(_arena_camera):
  _arena_camera=ARENA_CAMERA.new()
  add_child(_arena_camera)
  _arena_camera.start(self)
 _arena_camera.sync()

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
 l.modulate=Color("f5eacb")
 l.outline_modulate=Color("25394b")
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
 var module:=_game_module()
 if module:
  module.build_world()
  return
 if state.kind == "race":
  var pts: Array = COURSES[state.course].points
  for i in pts.size():
   var at := _race_ground(pts[i])
   rings.append(at)
   var torus := TorusMesh.new()
   torus.inner_radius = 1.75
   torus.outer_radius = 2.0
   var m := _mesh(torus,at+Vector3.UP*RACE_RING_LIFT,COLORS[i%4],_world)
   m.rotation.x = PI/2
   if i+1 < pts.size():
    var delta: Vector3 = _race_ground(pts[i+1])-at
    m.rotation.y = atan2(delta.x,delta.z)
   _sign(at,"%d / %d%s" % [i+1,pts.size()," · FINISH" if i==pts.size()-1 else ""])
   if state.config.get("items",true) and i>0 and i<pts.size()-1: _station(_race_ground(pts[i]+Vector2(1.65,0)),"gift","Picnic surprise")
 elif state.kind == "bumper":
  var body := StaticBody3D.new()
  body.name="BumperPlatform"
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
  # Visible load-bearing posts attach the session deck to the existing rooftop.
  # The solid play surface separates riders from furniture below. The edge
  # stays open so every rider can be bumped off equally.
  var support_height := TOWER.y-0.875-TOWER_ROOF_Y
  for index in 6:
   var support := CylinderMesh.new()
   support.top_radius=0.28
   support.bottom_radius=0.40
   support.height=support_height
   _mesh(support,Vector3(TOWER.x+cos(index*TAU/6)*6,TOWER_ROOF_Y+support_height*0.5,TOWER.z+sin(index*TAU/6)*6),Color("384b52"),_world)
  var rim := TorusMesh.new()
  rim.inner_radius=10.15
  rim.outer_radius=10.35
  _mesh(rim,TOWER-Vector3.UP*0.50,Color("e8c547"),_world)
  for i in 16:
   var sphere := SphereMesh.new()
   sphere.radius = 0.3
   sphere.height = 0.6
   _mesh(sphere,TOWER+Vector3(cos(i*TAU/16)*10.4,0,sin(i*TAU/16)*10.4),COLORS[i%4],_world)
 else:
  var origin := SHOOTOUT_CENTER
  for i in 6:
   var at := _ground(origin+Vector2(cos(i*TAU/6),sin(i*TAU/6))*(SHOOTOUT_RADIUS*0.72))
   var foam_only: bool=state.config.get("twist","standard")=="foam_only"
   _station(at,"foam" if foam_only else ["foam","paint","pickleball"][i%3],"%s station" % ("Foam" if foam_only else ["Foam","Paint","Pickleball"][i%3]))
   _station(_ground(origin+Vector2(cos((i+0.5)*TAU/6),sin((i+0.5)*TAU/6))*(SHOOTOUT_RADIUS*0.91)),"ride","Your chosen ride")

func _station(at: Vector3, kind: String, title: String):
 var visuals: Node3D=load("res://party/toy_visuals.gd").stand(kind) if kind in WEAPONS else load("res://party/pickup_visuals.gd").station(kind)
 visuals.position=at-Vector3.UP*1.2
 _world.add_child(visuals)
 var tag: Node3D=load("res://party/station_tag.gd").new()
 tag.position=at+Vector3.UP*1.45
 _world.add_child(tag)
 tag.configure(title)
 stations.append({"at":at,"kind":kind,"title":title,"tag":tag,"model":visuals})

func _station_prompts():
 var local: Array=main.local_riders() if main else []
 for station in stations:
  if not is_instance_valid(station.get("tag")): continue
  var nearby:=false
  var reach: float=3.5 if station.kind=="ride" else 4.5
  for rider in local:
   if rider.global_position.distance_to(station.at)<=reach: nearby=true; break
  var prompts=load("res://ui/input_prompts.gd")
  var automatic: bool=station.kind=="gift" or station.kind in WEAPONS
  var verb: String="Touch to collect" if automatic else "Borrow"
  if station.kind=="ride":
   verb="Mount chosen ride"
   for rider in local:
    var row: Dictionary=state.get("roster",{}).get(_id(rider),{})
    if rider.global_position.distance_to(station.at)<=reach and not row.is_empty():
     verb="Mount "+str(row.tuning.vehicle).replace("_"," ").capitalize()
     break
  if station.kind=="gift":
   for rider in local:
    var row: Dictionary=state.get("roster",{}).get(_id(rider),{})
    if rider.global_position.distance_to(station.at)<=reach and row.get("item","")!="": verb="Collected · %s to use" % prompts.key("gear"); break
  station.tag.prompt("" if automatic else prompts.key("use"),verb,nearby,prompts.device()=="pad")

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
 if fresh:
  _close_menu()
  _clear_stage()
 state = s.duplicate(true)
 _ensure_bots().receive(state)
 scores = totals.duplicate(true)
 _prepare()
 if state.get("phase","")=="results" and not is_instance_valid(_results_controls) and DisplayServer.get_name()!="headless": _show_result_controls()

func _publish():
 _prepare()
 if _authority() and is_instance_valid(_bots): state.bot_poses=_bots.poses()
 if multiplayer.has_multiplayer_peer(): receive_state.rpc(state,scores)

func _disconnected(peer: int):
 # ENet finishes removing its channels after the signal; publish on the next idle pass.
 _remove_rider.call_deferred(str(peer))

func _remove_rider(id: String):
 if not state.is_empty() and _authority():
  state.roster.erase(id)
  state.get("votes",{}).erase(id)
  state.get("spectators",[]).erase(id)
  state.get("ranking",[]).erase(id)
  state.get("cup_ranking",[]).erase(id)
  projectiles=projectiles.filter(func(p): return p.owner!=id)
  if state.roster.is_empty(): stop_round(); return
  if state.phase=="playing" and state.kind=="bumper" and int(state.get("starting_count",state.roster.size()))>1 and state.roster.values().filter(func(d): return not d.eliminated).size()<=1:
   _finish()
   return
  _publish()

func _shootout_stats(r: Node):
 var modes: Dictionary=load("res://player/player.gd").MODES
 var base: Dictionary=modes.get(r.mode,modes.walk)
 r.party_stats={"speed":5.8,"accel":20.0,"turn":200.0,"hops":1} if r.mode=="walk" else {"speed":base.speed,"accel":base.accel,"turn":base.turn,"hops":2}
 if state.config.get("twist","standard")=="extra_hop": r.party_stats.hops+=1
 r.air_hops_max=int(r.party_stats.hops)
 preload("res://party/vehicle_rules.gd").configure(r,"shootout",str(state.roster[_id(r)].tuning.vehicle))

func drive_config(r: Node, base: Dictionary) -> Dictionary:
 if not active() or not state.roster.has(_id(r)): return base
 var m := base.duplicate()
 var cfg: Dictionary = r.party_stats
 if state.kind not in FAIRGROUND and state.kind not in ["manhunt","crown_chase","bulldog","jetpack_race","jetpack_battle"]:
  cfg=preload("res://party/vehicle_rules.gd").drive(base,LOADOUTS[state.roster[_id(r)].tuning.build],LOADOUTS.balanced)
 for key in ["speed","accel","turn"]: m[key] = cfg.get(key,base[key])
 var d: Dictionary = state.roster[_id(r)]
 m.speed *= 2.2 if float(d.get("rocket",0))>0 else 1.35 if float(d.boost)>0 else (0.72 if float(d.slow)>0 else 1.0)
 if float(d.get("rocket",0))>0:
  m.speed=minf(m.speed,38.0) # retain checkpoint sweep headroom for jumping
  m.accel*=2.4
 return m

func rider_action(r: Node, action: String):
 if not active() or state.phase != "playing" or state.get("circuit_paused",false): return
 var id := _id(r)
 if _authority():
  if action=="use" and state.kind=="shootout" and preload("res://player/feel_prefs.gd").first_person() and is_instance_valid(r.cam):
   r.set_meta("party_shot_aim",-r.cam.global_basis.z)
  _action(id,action)
  if r.has_meta("party_shot_aim"): r.remove_meta("party_shot_aim")
 elif state.kind in FAIRGROUND or state.kind in ["manhunt","crown_chase","bulldog"]:
  playground_action_up.rpc_id(1,id,action,int(state.round))
 elif state.kind in ["shootout","jetpack_battle"] and action=="use":
  var aim: Vector3=-r.cam.global_basis.z if is_instance_valid(r.cam) and (state.kind=="jetpack_battle" or preload("res://player/feel_prefs.gd").first_person()) else -r.global_basis.z
  flight_shot_up.rpc_id(1,aim.normalized())
 else: action_up.rpc_id(1,action)

@rpc("any_peer","call_remote","reliable")
func playground_action_up(id: String, action: String, round_id: int):
 if not _authority() or (state.get("kind","") not in FAIRGROUND and state.get("kind","") not in ["manhunt","crown_chase","bulldog"]) or int(state.get("round",-1))!=round_id: return
 var rider: Node=_riders().get(id)
 if not is_instance_valid(rider) or rider.get_multiplayer_authority()!=multiplayer.get_remote_sender_id(): return
 _action(id,action)

@rpc("any_peer","call_remote","reliable")
func action_up(action: String):
 if state.get("kind","") in FAIRGROUND or state.get("kind","") in ["manhunt","crown_chase","bulldog"]: return
 if _authority(): _action(str(multiplayer.get_remote_sender_id()),action)

@rpc("any_peer","call_remote","reliable")
func flight_shot_up(aim: Vector3):
 if not _authority() or state.get("kind","") not in ["shootout","jetpack_battle"] or not aim.is_finite() or aim.length_squared()<.8 or aim.length_squared()>1.2: return
 var id:=str(multiplayer.get_remote_sender_id())
 var rider: Node=_riders().get(id)
 if rider==null: return
 # The peer supplies only its look direction; identity, origin, cooldown and hits stay host-owned.
 rider.set_meta("party_shot_aim",aim.normalized())
 _action(id,"use")
 rider.remove_meta("party_shot_aim")

func _action(id: String, action: String):
 if not active() or state.phase != "playing" or state.get("circuit_paused",false) or get_tree().paused or not state.roster.has(id): return
 var r: Node = _riders().get(id)
 if r == null: return
 var d: Dictionary = state.roster[id]
 if d.eliminated: return
 var module:=_game_module()
 if module:
  module.action(id,action)
  return
 if action == "rescue" and state.kind == "race":
  if float(d.ready)>_clock: return
  d.ready = _clock+3.0
  var at: Vector3 = rings[maxi(0,int(d.ring)-1)]
  d.last=[at.x,at.y,at.z]
  _effect(id,"rescue",at,Vector2.ZERO)
  return
 if action == "interact":
  if state.kind=="race":
   _race_pickup(id,r.global_position)
   return
  if _clock < float(d.pickup): return
  for station in stations:
   if r.global_position.distance_to(station.at)>3.5: continue
   d.pickup = _clock+1.0
   if station.kind in WEAPONS: d.weapon = "foam" if state.config.get("twist","standard")=="foam_only" else station.kind
   elif state.kind == "shootout" and station.kind=="ride": _effect(id,"vehicle",Vector3.ZERO,Vector2.ZERO,str(d.tuning.vehicle))
   return
 if action != "use" or _clock<float(d.ready): return
 if state.kind == "shootout":
  var w: Dictionary = WEAPONS[d.weapon]
  d.ready = _clock+float(w.cooldown)
  var origin: Vector3 = r.global_position+Vector3.UP*1.0
  var direction: Vector3 = r.get_meta("party_shot_aim",-r.global_basis.z)
  projectiles.append({"owner":id,"at":origin,"vel":direction*float(w.speed),"life":2.0,"weapon":d.weapon})
  _shot(origin,direction,d.weapon)
 elif state.kind == "race" and state.config.get("items",true) and d.item != "":
  d.ready = _clock+0.5
  var item: String = d.item
  d.item = ""
  match item:
   "tailwind": d.boost = 5.0
   "bubble": d.shield = 8.0
   "snack":
    d.slow = 0.0
    d.boost = maxf(float(d.boost),2.5)
   "confetti":
    for other in state.roster:
     if other==id: continue
     var target: Node = _riders().get(other)
     if target and target.global_position.distance_to(r.global_position)<14 and float(state.roster[other].shield)<=0:
      state.roster[other].slow = 2.0 if state.config.gentle else 3.0

func _rocket_tick(riders: Dictionary):
 if state.kind not in ["race","jetpack_race"] or not state.config.get("items",true): return
 var lead:=0
 for row in state.roster.values(): lead=maxi(lead,int(row.ring))
 for id in state.roster:
  var row: Dictionary=state.roster[id]
  var behind: int=lead-int(row.ring)
  # No teleporting or checkpoint skips: the rider keeps steering with ordinary
  # collision physics, briefly faster and protected while catching the pack.
  if behind<=0: row.rocket=0.0
  if behind<2 or float(row.get("rocket_ready",0))>_clock or not is_instance_valid(riders.get(id)): continue
  row.rocket=8.0; row.rocket_ready=_clock+22.0
  row.slow=0.0; row.shield=maxf(float(row.shield),8.0)

func catchup_item(id: String) -> String:
 var lead := 0
 for d in state.roster.values(): lead = maxi(lead,int(d.ring))
 var behind := lead-int(state.roster[id].ring)
 if behind>=2: return "tailwind"
 if float(state.roster[id].slow)>0: return "snack"
 return RACE_ITEMS.keys()[posmod(int(state.roster[id].ring)+int(state.round)+id.hash(),RACE_ITEMS.size())]

func _race_pickup(id: String, at: Vector3, previous: Variant = null) -> bool:
 if not _authority() or state.get("phase","")!="playing" or get_tree().paused or state.get("circuit_paused",false): return false
 var d: Dictionary=state.roster[id]
 if not state.config.get("items",true): return false
 for station in stations:
  if station.kind!="gift": continue
  var contact: Vector3=at if previous==null else Geometry3D.get_closest_point_to_segment(station.at,previous,at)
  if station.at.distance_to(contact)>4.5: continue
  # Touching a basket preserves held items and its refill cooldown.
  if d.item!="" or _clock<float(d.pickup): return true
  d.item=catchup_item(id)
  d.pickup=_clock+3.0
  return true
 return false

func _weapon_pickup_tick(riders: Dictionary, dt: float):
 if not _authority() or state.get("phase","")!="playing" or get_tree().paused or state.get("circuit_paused",false) or state.get("kind","") not in ["shootout","jetpack_battle"]: return
 for id in state.roster:
  var rider: Node3D=riders.get(id)
  if not is_instance_valid(rider): continue
  var at: Vector3=rider.global_position
  var previous: Vector3=_weapon_positions.get(id,at)
  var old: Array=_weapon_contacts.get(id,[])
  var touching: Array=[]
  var chosen: Dictionary={}
  var nearest:=INF
  var valid_step: bool=at.distance_to(previous)<=maxf(12.0,40.0*dt)
  for index in stations.size():
   var station: Dictionary=stations[index]
   if station.kind not in WEAPONS: continue
   if at.distance_to(station.at)<=2.0: touching.append(index)
   if not valid_step or index in old: continue
   var contact:=Geometry3D.get_closest_point_to_segment(station.at,previous,at)
   var distance: float=contact.distance_to(station.at)
   if distance<=2.0 and distance<nearest: chosen=station; nearest=distance
  _weapon_positions[id]=at
  _weapon_contacts[id]=touching
  var row: Dictionary=state.roster[id]
  # Only entering a rack changes gear. Cooldown contact is consumed too, so
  # adjacent racks cannot swap the rider's weapon later while they stand still.
  if chosen.is_empty() or row.eliminated or float(row.pickup)>_clock: continue
  var weapon: String="foam" if state.config.get("twist","")=="foam_only" else chosen.kind
  if row.weapon==weapon: continue
  row.weapon=weapon
  row.pickup=_clock+1.0
  if state.kind=="jetpack_battle":
   var toy: Node=rider.get_node_or_null("PartyToy")
   if toy: rider.remove_child(toy); toy.queue_free()

func _effect(id: String, kind: String, at: Vector3, push: Vector2, extra := ""):
 apply_effect(id,kind,at,push,extra)
 if multiplayer.has_multiplayer_peer(): apply_effect.rpc(id,kind,at,push,extra)

@rpc("authority","call_remote","reliable")
func apply_effect(id: String, kind: String, at: Vector3, push: Vector2, extra: String):
 var r: Node = _riders().get(id)
 if r==null: return
 if kind in ["bonk","hit"]: preload("res://party/bonks.gd").apply(r,push)
 if kind=="dive" and r.has_method("dive"): r.dive(push)
 if not r.is_multiplayer_authority(): return
 match kind:
  "rescue", "respawn":
   r.global_position = at
   r.velocity = Vector3.ZERO
   r.speed = 0
   r.knock_t = 0
   r._cam_fresh = true
  "vehicle":
   if extra not in preload("res://party/vehicle_rules.gd").choices(str(state.kind),str(state.roster[id].tuning.vehicle)): return
   r.mode = extra
   if state.get("kind","")=="shootout": _shootout_stats(r)
  "trampoline":
   r.velocity.y=clampf(float(extra),0.0,32.0)
   r.air_hops_used=0
   r._jump_buf=0.0
   r._jumped=true
  "flight_ceiling":
   r.global_position.y=minf(r.global_position.y,at.y)
   r.velocity.y=minf(r.velocity.y,0.0)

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
 _station_prompts()
 if _authority():
  var present:=_riders()
  for id in state.roster.keys():
   if str(id).begins_with("local") and participants.has(id) and not present.has(id): _remove_rider(id)
  if state.is_empty(): return
 _prepare()
 _hud_text()
 var module:=_game_module()
 if not _authority():
  if module: module.tick(dt,_riders())
  return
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
 _rocket_tick(riders)
 _weapon_pickup_tick(riders,dt)
 if module: module.tick(dt,riders)
 for id in state.roster:
  var d: Dictionary = state.roster[id]
  for key in ["shield","boost","slow","rocket"]: d[key] = maxf(0,float(d.get(key,0))-dt)
  var r: Node3D = riders.get(id)
  if r==null or d.eliminated or module: continue
  if state.kind == "race": _race_tick(id,r,d,dt)
  elif state.kind == "bumper":
   if r.global_position.y<TOWER.y-1.6 or Vector2(r.global_position.x-TOWER.x,r.global_position.z-TOWER.z).length()>12:
    d.eliminated = true
    d.finish = state.elapsed
    _effect(id,"respawn",TOWER+Vector3(0,5,0),Vector2.ZERO)
  else:
   if Vector2(r.global_position.x,r.global_position.z).distance_to(SHOOTOUT_CENTER)>SHOOTOUT_RADIUS+10.0:
    _respawn(id)
 if state.kind not in FAIRGROUND and state.kind not in ["bumper","manhunt","crown_chase","bulldog"]: _bonk_tick(riders,dt)
 if state.kind == "bumper": _bumper_tick(riders)
 if state.kind == "shootout": _projectile_tick(dt,riders)
 if state.remaining<=0 or (module and module.finished()) or (state.kind=="bumper" and int(state.get("starting_count",state.roster.size()))>1 and state.roster.values().filter(func(d): return not d.eliminated).size()<=1) or (state.kind=="race" and state.roster.values().any(func(d): return float(d.finish)>=0)) or (state.kind=="shootout" and state.roster.values().any(func(d): return int(d.points)>=int(state.config.score_target))):
  _finish()
 _sync_state(dt)

func _bonk_tick(riders: Dictionary,dt: float):
 for event in _bonks.contacts(riders,dt):
  if not state.roster.has(event.target) or not state.roster.has(event.attacker): continue
  var target: Dictionary=state.roster[event.target]
  var source: Dictionary=state.roster[event.attacker]
  if target.eliminated or source.eliminated or float(target.shield)>0: continue
  if state.kind in ["ctf","soccer"] and target.get("team",0)==source.get("team",0): continue
  _effect(event.target,"bonk",Vector3.ZERO,event.push)
  target.shield=1.5
  if state.kind in ["shootout","jetpack_battle"]: source.points+=1

func _sync_state(dt: float):
 _sync -= dt
 if _sync<=0:
  _sync=0.2
  if multiplayer.has_multiplayer_peer():
   if is_instance_valid(_bots): state.bot_poses=_bots.poses()
   receive_state.rpc(state,scores)

func advance_stage() -> bool:
 if not _authority() or state.get("phase","")!="results" or state.get("cup_complete",false): return false
 var course: String=state.get("scheduled_course",_last_course)
 if state.get("vote_open",false): course=PLAYLIST.winner(state.get("votes",{}),state.roster,course)
 return start_round(str(state.next_kind),course,_last_config,true)

func _race_tick(id: String, r: Node3D, d: Dictionary, dt: float):
 if float(d.finish)>=0: return
 # Reject checkpoint advancement after a large jump. Ordered checkpoints and sweep tests prevent skips/tunneling.
 var at: Vector3 = r.global_position
 var prev := at if d.last.is_empty() else Vector3(d.last[0],d.last[1],d.last[2])
 d.last = [at.x,at.y,at.z]
 # Rebase after a correction without accepting the impossible swept segment.
 # Otherwise one relocation poisons every later legitimate movement sample.
 if at.distance_to(prev)>maxf(12,40*dt): return
 _race_pickup(id,at,prev)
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
 var module:=_game_module()
 if module: return module.ahead(a,b)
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

func participant_name(id: String) -> String:
 var local_ids: Array=[]
 if main:
  for rider in main.local_riders(): local_ids.append(_id(rider))
 var identity: Dictionary=preload("res://party/participant_labels.gd").identities(state.get("roster",{}),local_ids).get(id,{})
 var rider_name: String=str(state.get("roster",{}).get(id,{}).get("name","Rider"))
 if identity.get("text","").begins_with("CPU"): rider_name=rider_name.trim_suffix(" · CPU")
 return "%s · %s" % [identity.text,rider_name] if not identity.is_empty() else rider_name

func result_headline() -> String:
 if state.get("kind","") in ["ctf","soccer"] and not state.get("cup_complete",false):
  var goals: Array=state.get("team_game",{}).get("scores",[0,0])
  return "Team tie · %d – %d" % goals if goals[0]==goals[1] else "%s team wins · %d – %d" % ["Blue" if goals[0]>goals[1] else "Gold",goals[0],goals[1]]
 var ranked:=_result_ranking()
 if ranked.is_empty(): return "No riders finished"
 var winners: Array=[]
 for i in ranked.size():
  if _result_place(i)>1: break
  winners.append(participant_name(str(ranked[i])))
 if state.get("cup_complete",false): return "%s · Cup champion!" % winners[0] if winners.size()==1 else "Cup tie · %d champions" % winners.size()
 return "%s wins!" % winners[0] if winners.size()==1 else "Tie · %d riders" % winners.size()

func stage_goal(compact := false) -> String:
 if compact:
  return "First to %d tags wins" % int(state.config.score_target) if state.kind in ["shootout","jetpack_battle"] else "Rings in order · First finisher wins" if state.kind in ["race","jetpack_race"] else STAGE_GOALS[state.kind]
 return STAGE_GOALS[state.kind] % int(state.config.score_target) if state.kind in ["shootout","jetpack_battle"] else STAGE_GOALS[state.kind]

func _finish():
 if not _authority() or not active(): return
 state.phase="results"
 state.next_in=RESULTS_SECONDS
 state.next_kind=CIRCUIT[(CIRCUIT.find(state.kind)+1)%CIRCUIT.size()]
 state.scheduled_course=str(COURSES.keys()[(COURSES.keys().find(_last_course)+1)%COURSES.size()]) if state.next_kind=="race" else _last_course
 var playlist: Array=state.config.get("playlist",[])
 if int(state.stage_number)<playlist.size():
  var upcoming: Dictionary=playlist[int(state.stage_number)]
  state.next_kind=upcoming.kind
  state.scheduled_course=upcoming.course
 state.votes={}
 state.vote_open=bool(state.config.get("course_vote",true)) and state.next_kind=="race"
 var ranked: Array = state.roster.keys()
 ranked.sort_custom(_ahead)
 state.ranking=ranked
 for i in ranked.size(): scores[ranked[i]]=int(scores.get(ranked[i],0))+maxi(1,ranked.size()-_place(i)+1)
 if int(state.config.get("circuit_rounds",0))>0 and int(state.stage_number)>=int(state.config.circuit_rounds):
  state.cup_complete=true
  state.vote_open=false
  state.next_in=0.0
  var podium: Array=state.roster.keys()
  podium.sort_custom(func(a,b): return int(scores.get(a,0))>int(scores.get(b,0)))
  state.cup_ranking=podium
 _publish()
 _hud_text()
 if DisplayServer.get_name()!="headless": _show_result_controls()

func fire_prompt() -> String:
 var prompts = load("res://ui/input_prompts.gd")
 return ("Tap Item" if state.get("kind","")=="race" else "Tap Fire") if prompts.device()=="touch" else "Left click or "+prompts.key("gear") if prompts.device()=="kb" else prompts.action("gear")

func pickup_prompt() -> String:
 return load("res://ui/input_prompts.gd").action("use")

func rider_status(rider: Node) -> String:
 var id:=_id(rider)
 var d: Dictionary=state.get("roster",{}).get(id,{})
 if d.is_empty(): return "Spectating"
 if state.kind in FAIRGROUND or state.kind in ["manhunt","crown_chase","bulldog"]: return _game_module().status(id)
 if state.kind in ["race","jetpack_race"]:
  var item: String={"tailwind":"Tailwind","bubble":"Bubble","confetti":"Confetti","snack":"Picnic snack"}.get(str(d.item),str(d.item).capitalize()) if d.item!="" else "No item"
  return ("ROCKET! · " if float(d.get("rocket",0))>0 else "")+"%d/%d rings" % [d.ring,rings.size()]+(" · "+item if state.kind=="race" and state.config.get("items",true) else "")
 if state.kind=="bumper": return "Out" if d.eliminated else "On the roof"
 if state.kind in ["ctf","soccer"]:
  var team:=int(d.get("team",0))
  var side: String="Blue" if team==0 else "Gold"
  var game: Dictionary=state.get("team_game",{})
  if state.kind=="ctf":
   var flags: Array=game.get("flags",[])
   var carrying:=flags.size()>1 and str(flags[1-team].get("carrier",""))==id
   return side+" · "+("Bring flag to your end zone" if carrying else "Steal the rival flag")
  return side+" · %d goals" % int(game.get("scores",[0,0])[team])
 return "%d tags · %s" % [d.points,str(d.weapon).capitalize()]

func local_hud_area() -> Rect2:
 var size:=get_viewport().get_visible_rect().size
 var count:int=main.local_riders().size() if main else 1
 var coop: Node=main.get("coop") if main else null
 if coop and coop.has_method("effective_shared") and coop.effective_shared(): return Rect2(Vector2.ZERO,size)
 if coop and coop.has_method("_rects"): return coop._rects(count,size)[0]
 if count<=1: return Rect2(Vector2.ZERO,size)
 var cols:int=3 if count>4 and size.x>=size.y else 2 if count>2 or size.x>=size.y else 1
 return Rect2(Vector2.ZERO,Vector2(size.x/cols,size.y/ceili(float(count)/cols)))

func _party_dp() -> float:
 return TOUCH_SCROLL.dp(get_viewport()) if load(TOUCH_PATH).wanted() else 1.0

func _party_theme(dp: float) -> Theme:
 if not main or not main.get("menus"): return null
 var result: Theme=main.menus.touch_theme(dp) if load(TOUCH_PATH).wanted() else main.menus.make_theme()
 if load(TOUCH_PATH).wanted():
  # Round upward so small physical viewports retain the 14px body-text floor.
  var physical_scale:=maxf(0.01,get_viewport().get_final_transform().y.length())
  var body_size:=maxi(ceili(15*dp),ceili(14.0/physical_scale))
  result.default_font_size=body_size
  result.set_font_size("font_size","Label",body_size)
  result.set_font_size("font_size","LineEdit",ceili(17*dp))
 result.set_color("font_color","Label",Color("f4ead8"))
 var background:=StyleBoxFlat.new()
 background.bg_color=Color("14241f")
 background.border_color=Color("567d69")
 background.set_border_width_all(1)
 background.set_corner_radius_all(roundi(18*dp))
 result.set_stylebox("panel","PanelContainer",background)
 for kind in ["Button","OptionButton"]:
  for state_name in ["normal","hover","pressed","focus"]:
   var style:=StyleBoxFlat.new()
   style.bg_color=Color("233b31") if state_name=="normal" else Color("375743")
   style.border_color=Color("f4ce89") if state_name=="focus" else Color("53775f")
   style.set_border_width_all(roundi(3*dp) if state_name=="focus" else 1)
   style.set_corner_radius_all(roundi(10*dp))
   style.content_margin_left=12*dp
   style.content_margin_right=12*dp
   style.content_margin_top=8*dp
   style.content_margin_bottom=8*dp
   if state_name=="focus": style.bg_color=Color(0,0,0,0)
   result.set_stylebox(state_name,kind,style)
  result.set_color("font_color",kind,Color("f4ead8"))
  result.set_color("font_focus_color",kind,Color("f4ce89"))
 return result

func _touch_targets(node: Node, dp: float):
 if not load(TOUCH_PATH).wanted(): return
 if node is BaseButton or node is SpinBox:
  node.custom_minimum_size.y=maxf(node.custom_minimum_size.y,52*dp)
 for child in node.get_children(): _touch_targets(child,dp)

func _hud_text():
 if _label==null: return
 var dp:=_party_dp()
 var results: bool=state.phase=="results"
 for decoration in [_result_card,_result_title,_result_accent]: decoration.visible=results
 for decoration in [_play_card,_play_title,_play_goal,_play_clock,_play_controls]: decoration.visible=not results
 _label.add_theme_constant_override("outline_size",0)
 _label.add_theme_color_override("font_color",Color("f4ead8"))
 _label.theme=_party_theme(dp)
 _label.position=Vector2(20,70)*dp
 _label.add_theme_font_size_override("font_size",roundi(19*dp))
 _label.size.x=maxf(200*dp,get_viewport().get_visible_rect().size.x-40*dp)
 if results:
  var view:=get_viewport().get_visible_rect().size
  if view.y/dp<=420: _label.add_theme_font_size_override("font_size",roundi(18*dp))
  _label.position=Vector2(32,114)*dp
  _label.size.x=minf(480*dp,maxf(80*dp,view.x-300*dp)) if view.x>view.y else minf(480*dp,view.x-64*dp)
 var title: String = COURSES[state.course].name if state.kind=="race" else _game_copy(state.kind).title
 var cup: bool=int(state.config.get("circuit_rounds",0))>0
 if cup: title+=" · Cup %d/%d" % [int(state.stage_number),int(state.config.circuit_rounds)]
 var lines := ["%s · %s" % [title,"GO IN %d" % ceili(state.countdown) if state.phase=="countdown" else "%ds" % ceili(state.remaining)]]
 for id in state.roster:
  var d: Dictionary = state.roster[id]
  var detail := "%d / %d rings · %s" % [d.ring,rings.size(),d.item if d.item!="" else "picnic surprise ahead"] if state.kind=="race" else ("Out" if d.eliminated else "On the roof") if state.kind=="bumper" else "%d tags · %s" % [d.points,d.weapon]
  if state.kind in FAIRGROUND or state.kind in ["manhunt","crown_chase","bulldog"]: detail=_game_module().status(str(id))
  lines.append("%s: %s" % [participant_name(str(id)),detail])
 lines.append(("%s: use surprise or fire · %s: mount vehicles / race rescue" % [fire_prompt(),pickup_prompt()]) if state.kind!="bumper" else "Bump friends off the roof · Last rider wins")
 if state.phase=="countdown": lines.insert(1,stage_goal())
 if state.phase!="results" and main.local_riders().size()>1:
  var area:=local_hud_area()
  _label.position=area.position+Vector2(12,36)*dp
  _label.size.x=maxf(80*dp,area.size.x-24*dp)
  _label.add_theme_font_size_override("font_size",roundi((17 if load(TOUCH_PATH).wanted() else 15)*dp))
  var own: Node=main.me() if main.has_method("me") else main.local_riders()[0]
  var brief: String=_game_copy(state.kind).title
  if cup: brief+=" · %d/%d" % [int(state.stage_number),int(state.config.circuit_rounds)]
  var timer: String="GO IN %d" % ceili(state.countdown) if state.phase=="countdown" else "%ds" % ceili(state.remaining)
  var control: String="Last rider wins" if state.kind=="bumper" else "Touch toys · %s fire · %s mount" % [fire_prompt(),pickup_prompt()] if state.kind=="shootout" else "%s item · %s rescue" % [fire_prompt(),pickup_prompt()]
  if load("res://ui/input_prompts.gd").device()=="touch":
   control="Touch toys · Fire" if state.kind in ["shootout","jetpack_battle"] else "Touch baskets · Item" if state.kind=="race" else "Play · Rescue"
  lines=["%s · %s" % [brief,timer],"P1 · "+rider_status(own),control]
  if state.phase=="countdown": lines[1]=stage_goal(true)
 if state.phase=="results":
  lines=["Final standings" if state.get("cup_complete",false) else "%s in %ds" % [STAGE_NAMES[state.next_kind],ceili(float(state.next_in))]]
  if get_tree().paused or state.get("circuit_paused",false): lines.append("Circuit paused · Resume when everyone is ready")
  if state.get("vote_open",false):
   lines.append("Vote next race · %s · %d/%d voted" % [COURSES[PLAYLIST.winner(state.votes,state.roster,state.scheduled_course)].name,state.votes.size(),state.roster.values().filter(func(row): return not row.get("bot",false)).size()])
  var standings:=_result_ranking()
  for i in standings.size():
   var id: String=standings[i]
   lines.append("%d. %s · %d pts" % [_result_place(i),participant_name(str(id)),scores[id]])
 if (state.phase=="results" or main.local_riders().size()<=1) and not state.get("spectators",[]).is_empty():
  lines.append("All 6 spots are filled · Extra friends spectate until a spot opens next stage")
 var me: Node=main.me() if main and main.has_method("me") else null
 if me and not state.roster.has(_id(me)): lines.append("You are spectating · A free spot joins you at the next stage")
 if state.get("circuit_paused",false) and not results: lines[lines.size()-1]="Host paused · Please wait"
 if not results and is_instance_valid(_arena_camera) and _arena_camera.fallback_reason!="": lines.append(_arena_camera.fallback_reason)
 if not results:
  var own: Node=main.me() if main and main.has_method("me") else null
  var ranked: Array=state.roster.keys()
  ranked.sort_custom(_ahead)
  var leader: String=str(state.roster[ranked[0]].name) if not ranked.is_empty() else ""
  var own_status: String=rider_status(own) if own else "Waiting for rider"
  var prompts=load("res://ui/input_prompts.gd")
  var controls: String="[%s] Hop · Bump rivals" % prompts.key("jump") if state.kind=="bumper" else "Touch toys · [%s] Fire · [%s] Mount" % [prompts.key("gear"),prompts.key("use")] if state.kind=="shootout" else "Touch baskets · [%s] Item · [%s] Rescue" % [prompts.key("gear"),prompts.key("use")] if state.config.get("items",true) else "[%s] Rescue · [%s] Jump" % [prompts.key("use"),prompts.key("jump")]
  if state.kind in ["manhunt","crown_chase","bulldog"]: controls="[%s] Dive · [%s] Hop · Touch to tag" % [prompts.key("gear"),prompts.key("jump")]
  if state.kind in ["jetpack_race","jetpack_battle"]: controls="[%s] Climb · [%s] Descend" % [prompts.key("jump"),prompts.key("sprint")]+(" · [%s] Fire" % prompts.key("gear") if state.kind=="jetpack_battle" else "")
  elif state.kind=="ctf": controls="Steal flag · Ride it home · [%s] Rescue" % prompts.key("use")
  elif state.kind=="soccer": controls="[%s] Kick · [%s] Rescue" % [prompts.key("gear"),prompts.key("use")]
  elif state.kind=="cornhole": controls="Aim at board · [%s] Charge / Toss · [%s] Reset" % [prompts.key("gear"),prompts.key("use")]
  elif state.kind=="balloon_pop": controls="Touch balloons · [%s] Pop · [%s] Jump" % [prompts.key("gear"),prompts.key("jump")]
  elif state.kind=="platform_climb": controls="[%s] Jump · Numbered platforms in order · [%s] Restart" % [prompts.key("jump"),prompts.key("use")]
  lines=["Ready · %d riders" % state.roster.size() if state.phase=="countdown" else "You · "+own_status,"Leading · "+leader if state.kind!="bumper" else "%d riders left" % state.roster.values().filter(func(row): return not row.eliminated).size(),controls]
  if state.kind in ["ctf","soccer"]:
   var team_scores: Array=state.get("team_game",{}).get("scores",[0,0])
   lines[1]="Blue %d  ·  Gold %d" % [int(team_scores[0]),int(team_scores[1])]
  if state.get("circuit_paused",false): lines[2]="Host paused · Please wait"
 _label.text="\n".join(lines)
 _label.size.y=0
 if not results: _layout_match_hud(dp)
 if state.phase=="results":
  _refresh_vote_rows()
  _layout_result_controls()
  if _hud_result_round!=int(state.get("round",0)):
   _hud_result_round=int(state.get("round",0))
   _result_title.modulate=Color.WHITE
   if not preload("res://player/feel_prefs.gd").reduce_motion():
    _result_title.modulate.a=0.0
    create_tween().tween_property(_result_title,"modulate:a",1.0,0.28)

func _layout_match_hud(dp: float):
 # The objective is an introduction. During play only status, clock and controls remain.
 var area:=local_hud_area()
 var compact:=area.size.x<600*dp
 var margin:=10*dp
 var width:=minf(390*dp,maxf(80*dp,area.size.x-2*margin))
 var origin:=area.position+Vector2(margin,(8 if compact else 18)*dp)
 var intro: bool=state.phase=="countdown" or float(state.get("elapsed",0.0))<3.0
 _play_title.visible=intro
 _play_goal.visible=intro
 _play_controls.visible=true
 _play_title.theme=_label.theme
 _play_goal.theme=_label.theme
 _play_clock.theme=_label.theme
 _play_title.text=_game_copy(state.kind).title
 _play_title.add_theme_font_size_override("font_size",roundi((16 if compact else 19)*dp))
 _play_clock.text="GO IN %d" % ceili(state.countdown) if state.phase=="countdown" else "GO!" if float(state.get("elapsed",0.0))<0.8 else "%ds" % ceili(state.remaining)
 _play_clock.add_theme_font_size_override("font_size",roundi(19*dp))
 var urgent: bool=state.phase=="playing" and float(state.remaining)<=10.0
 _play_clock.add_theme_color_override("font_color",Color("f08a6c") if urgent else Color("f4ce89"))
 _play_clock.size=Vector2.ZERO
 var clock_width:=_play_clock.get_minimum_size().x
 _play_clock.position=origin+Vector2(width-clock_width-10*dp,8*dp)
 _play_title.position=origin+Vector2(10,8)*dp
 _play_title.size=Vector2(maxf(50*dp,width-clock_width-30*dp),0)
 var title_height:=maxf(_play_title.get_minimum_size().y,_play_clock.get_minimum_size().y)
 _play_goal.text=stage_goal(true)
 if int(state.config.get("circuit_rounds",0))>0: _play_goal.text="%d/%d · " % [int(state.stage_number),int(state.config.circuit_rounds)]+_play_goal.text
 _play_goal.add_theme_font_size_override("font_size",roundi(14*dp))
 _play_goal.position=origin+Vector2(10*dp,title_height+12*dp)
 _play_goal.size=Vector2(width-20*dp,0)
 var own: Node=main.me() if main and main.has_method("me") else null
 var status: String=rider_status(own) if own else "Spectating"
 _label.text="Ready · %d riders" % state.roster.size() if state.phase=="countdown" else status
 if state.kind in ["ctf","soccer"]:
  var goals: Array=state.get("team_game",{}).get("scores",[0,0])
  _label.text+="\nBlue %d · Gold %d" % [int(goals[0]),int(goals[1])]
 if state.get("circuit_paused",false): _label.text="Host paused · Please wait"
 var text_width:=width-20*dp if intro else maxf(40*dp,width-clock_width-30*dp)
 _label.size=Vector2(text_width,0)
 _label.add_theme_font_size_override("font_size",roundi(14*dp))
 _label.position=origin+Vector2(10*dp,title_height+_play_goal.get_minimum_size().y+18*dp if intro else 8*dp)
 var entries: Array=[["gear","Item"],["use","Rescue"]]
 if state.kind in ["shootout","jetpack_battle"]: entries=[["party_fire","Fire"],["use","Mount"],["sprint","Sprint"]]
 elif state.kind=="bumper": entries=[["jump","Hop"]]
 elif state.kind in ["manhunt","crown_chase","bulldog"]: entries=[["gear","Dive"],["jump","Hop"]]
 elif state.kind=="ctf": entries=[["use","Rescue"],["jump","Hop"]]
 elif state.kind=="soccer": entries=[["gear","Kick"],["use","Rescue"]]
 elif state.kind=="jetpack_race": entries=[["jump","Climb"],["sprint","Descend"]]
 if state.kind=="cornhole": entries=[["gear","Charge / Toss"],["use","Reset"]]
 elif state.kind=="balloon_pop": entries=[["gear","Pop"],["jump","Jump"]]
 elif state.kind=="platform_climb": entries=[["jump","Jump"],["use","Restart climb"]]
 if state.kind=="jetpack_battle": entries=[["gear","Fire"],["jump","Climb"],["sprint","Descend"]]
 _play_controls.configure(entries,width-20*dp,dp)
 var status_height:=maxf(_label.get_minimum_size().y,_play_clock.get_minimum_size().y) if not intro else _label.get_minimum_size().y
 _play_controls.position=Vector2(origin.x+10*dp,_label.position.y+status_height+5*dp)
 _play_card.position=origin
 _play_card.size=Vector2(width,_play_controls.position.y-origin.y+_play_controls.size.y+6*dp)
 # Tiny split panes prioritize the controls over introduction copy.
 if _play_card.size.y>area.size.y-16*dp and intro:
  _play_title.hide()
  _play_goal.hide()
  _label.position=origin+Vector2(10,8)*dp
  _label.size.x=maxf(40*dp,width-clock_width-30*dp)
  _play_controls.position.y=_label.position.y+maxf(_label.get_minimum_size().y,_play_clock.get_minimum_size().y)+5*dp
  _play_card.size.y=_play_controls.position.y-origin.y+_play_controls.size.y+6*dp


func _close_menu():
 if is_instance_valid(_menu_layer):
  _menu_layer.queue_free()
  get_tree().paused=_menu_was_paused
 _menu_layer=null
 panel=null

func _game_copy(kind: String) -> Dictionary:
 return {
  "race":{"family":"Ground","title":"Ring race","description":"Follow the rings. First to the finish wins!","goal":"Rings in order · First to finish"},
  "bumper":{"family":"Arena","title":"Bumper bikes","description":"Bump rivals off the rooftop. Last rider wins!","goal":"Last rider on the roof wins"},
  "shootout":{"family":"Arena","title":"Toy shootout","description":"Touch a toy rack to collect a launcher and tag your rivals!","goal":"First to %d tags wins"},
  "ctf":{"family":"Team","title":"Capture the flag","description":"Steal the other team's flag and bring it home!","goal":"Bring the rival flag home"},
  "soccer":{"family":"Team","title":"Soccer","description":"Touch the ball to dribble. Press Kick nearby for an assisted shot into the wide rival goal!","goal":"Score in the rival goal"},
  "jetpack_race":{"family":"Flight","title":"Jetpack ring race","description":"Climb and dive through the rings. First to finish wins!","goal":"Fly through every ring in order"},
  "jetpack_battle":{"family":"Flight","title":"Jetpack toy battle","description":"Fly above the lawn and tag rivals with toy launchers!","goal":"First to %d tags wins"},
  "manhunt":{"family":"Playground","title":"Manhunt","description":"Hiders get a four-second headstart! Every tagged friend joins the search. Last hider or timer survivors win; solo has a foam seeker.","goal":"TEAL runs · RED tags · Survive"},
  "crown_chase":{"family":"Playground","title":"Crown Chase","description":"Chase on foot, touch or dive to steal the crown, then dodge around foam blocks! Whoever wears it at the buzzer wins.","goal":"Hold the crown when the clock ends"},
  "cornhole":{"family":"Targets","title":"Cornhole","description":"Six bags each. Press to charge, then press again to toss. Aim at the board: landing scores 1, the hole scores 3.","goal":"Six bags · Most points wins"},
  "balloon_pop":{"family":"Targets","title":"Balloon Pop","description":"Three waves! Touch balloons or aim and pop. Gold balloons score 3. Most points wins.","goal":"Pop balloons · Gold scores 3"},
  "platform_climb":{"family":"Adventure","title":"Trampoline Tower","description":"Climb numbered platforms to the summit. Falling lands you on a giant trampoline for another leap!","goal":"Reach the summit · First to finish wins"},
  "bulldog":{"family":"Playground","title":"Sharks & Minnows","description":"Follow the arrow to the colored safe end on GO. Red sharks tag teal runners. Wait safely for the next crossing; everyone returns next heat.","goal":"3 heats · Most points wins"}
 }.get(kind,{"family":"Party","title":kind.capitalize(),"description":"Choose a game and play together.","goal":"Play together"})


func _fit_lobby_panel():
 if not is_instance_valid(panel) or panel.is_queued_for_deletion(): return
 var view:=get_viewport().get_visible_rect().size
 var physical_scale:=maxf(0.01,get_viewport().get_final_transform().y.length())
 var dp:=minf(_party_dp(),1.25/physical_scale)
 var cards=panel.get_meta("participant_cards",null)
 # Keep original density within an open menu; the content scrolls as the viewport changes.
 if cards: dp=cards.dp
 panel.size=Vector2(minf(1100*dp,maxf(100,view.x-32*dp)),maxf(100,view.y-32*dp))
 panel.position=Vector2((view.x-panel.size.x)*0.5,16*dp)
 if cards:
  cards.grid.columns=2 if panel.size.x/dp>=740 else 3 if panel.size.x/dp>=640 else 2 if panel.size.x/dp>=440 else 1
  cards.toolbar.columns=2 if panel.size.x/dp>=740 else 4 if panel.size.x/dp>=640 else 2
 var preview_area: BoxContainer=panel.find_child("GamePreviewArea",true,false)
 if preview_area: preview_area.vertical=true
 var columns: BoxContainer=panel.find_child("LobbyColumns",true,false)
 if columns: columns.vertical=panel.size.x/dp<740


func open_menu(host: Control = null) -> Control:
 _close_menu()
 var layer := CanvasLayer.new()
 layer.layer=20
 layer.process_mode=Node.PROCESS_MODE_ALWAYS
 add_child(layer)
 _menu_layer=layer
 var shade:=ColorRect.new()
 shade.name="PartyBackdrop"
 shade.color=Color(0.025,0.055,0.043,0.96)
 shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
 layer.add_child(shade)
 _menu_was_paused=get_tree().paused
 get_tree().paused=true
 panel=PanelContainer.new()
 panel.name="PartyGames"
 var leave_setup:=func():
  if is_instance_valid(panel) and panel.get_meta("inviting_online",false): return
  if main.has_method("cancel_party_setup") and main.me()==null and bool(main.get("party_session")): main.cancel_party_setup()
  elif bool(main.get("party_session")) and state.is_empty():
   _close_menu()
   main.to_title()
  else: _close_menu()
 panel.set_meta("on_back",leave_setup)
 panel.add_to_group("coop_join_panel")
 var size: Vector2 = get_viewport().get_visible_rect().size
 if not get_viewport().size_changed.is_connected(_fit_lobby_panel): get_viewport().size_changed.connect(_fit_lobby_panel)
 # Keep tablet / Deck touch controls comfortable without doubling the entire lobby.
 var physical_scale:=maxf(0.01,get_viewport().get_final_transform().y.length())
 var dp:=minf(_party_dp(),1.25/physical_scale)
 panel.size=Vector2(minf(1100*dp,size.x-32*dp),size.y-32*dp)
 panel.position=Vector2((size.x-panel.size.x)*0.5,16*dp)
 panel.theme=_party_theme(dp)
 layer.add_child(panel)
 var margin := MarginContainer.new()
 for edge in ["left","right","top","bottom"]: margin.add_theme_constant_override("margin_"+edge,roundi(14*dp))
 panel.add_child(margin)
 var lobby := VBoxContainer.new()
 lobby.name="Lobby"
 lobby.add_theme_constant_override("separation",roundi(10*dp))
 margin.add_child(lobby)
 var title := Label.new()
 title.text="Party lobby"
 title.add_theme_font_size_override("font_size",roundi(28*dp))
 lobby.add_child(title)
 var seats := Label.new()
 seats.name="Players"
 seats.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
 lobby.add_child(seats)
 var refresh_seats:=func():
  var count:=maxi(1,_riders().values().filter(func(rider): return not rider.get_meta("party_bot",false)).size())
  if main.me()==null and main.get("coop"): count+=main.coop.members.size()
  seats.text="%d / 6 human players" % count
 refresh_seats.call()
 var seat_timer:=Timer.new()
 seat_timer.wait_time=0.25
 seat_timer.autostart=true
 seat_timer.timeout.connect(refresh_seats)
 panel.add_child(seat_timer)
 var scroll: ScrollContainer = TOUCH_SCROLL.new() if load(TOUCH_PATH).wanted() else ScrollContainer.new()
 scroll.name="LobbyScroll"
 scroll.follow_focus=true
 scroll.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED
 scroll.size_flags_vertical=Control.SIZE_EXPAND_FILL
 lobby.add_child(scroll)
 var overview:=VBoxContainer.new()
 overview.size_flags_horizontal=Control.SIZE_EXPAND_FILL
 overview.add_theme_constant_override("separation",roundi(6*dp))
 scroll.add_child(overview)
 var online_friends=load("res://party/lobby_online.gd").new()
 overview.add_child(online_friends)
 online_friends.setup(self,dp)
 var columns:=BoxContainer.new()
 columns.name="LobbyColumns"
 columns.vertical=panel.size.x/dp<740
 columns.add_theme_constant_override("separation",roundi(20*dp))
 overview.add_child(columns)
 var game_column:=VBoxContainer.new()
 game_column.size_flags_horizontal=Control.SIZE_EXPAND_FILL
 game_column.size_flags_stretch_ratio=0.85
 game_column.add_theme_constant_override("separation",roundi(10*dp))
 columns.add_child(game_column)
 var crew_column:=VBoxContainer.new()
 crew_column.size_flags_horizontal=Control.SIZE_EXPAND_FILL
 crew_column.add_theme_constant_override("separation",roundi(8*dp))
 columns.add_child(crew_column)
 var game_heading:=Label.new()
 game_heading.text="Choose your game"
 game_column.add_child(game_heading)
 var game_area:=BoxContainer.new()
 game_area.name="GamePreviewArea"
 game_area.vertical=true
 game_area.add_theme_constant_override("separation",roundi(16*dp))
 game_column.add_child(game_area)
 var preview:=TextureRect.new()
 preview.name="GameplayPreview"
 preview.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
 preview.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_CENTERED
 preview.custom_minimum_size=Vector2(0 if game_area.vertical else 260*dp,130*dp)
 preview.size_flags_horizontal=Control.SIZE_EXPAND_FILL
 preview.mouse_filter=Control.MOUSE_FILTER_IGNORE
 game_area.add_child(preview)
 var choices:=VBoxContainer.new()
 choices.size_flags_horizontal=Control.SIZE_EXPAND_FILL
 choices.add_theme_constant_override("separation",roundi(10*dp))
 game_area.add_child(choices)
 var game_picker:=OptionButton.new()
 game_picker.name="GameChoice"
 game_picker.tooltip_text="Choose a game"
 for kind in CIRCUIT: game_picker.add_item("%s · %s" % [_game_copy(kind).family,_game_copy(kind).title])
 game_picker.selected=maxi(0,CIRCUIT.find(_last_kind))
 choices.add_child(game_picker)
 var goal:=Label.new()
 goal.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
 choices.add_child(goal)
 var explain_game:=func():
  var kind: String=CIRCUIT[game_picker.selected]
  var path: String="res://ui/party_previews/%s.png" % kind
  preview.texture=load(path) if ResourceLoader.exists(path) else null
  preview.tooltip_text=STAGE_NAMES[kind]+" · Gameplay preview"
  goal.text=_game_copy(kind).description
 game_picker.item_selected.connect(func(_index): explain_game.call())
 explain_game.call()
 var format:=OptionButton.new()
 format.name="CircuitFormat"
 format.add_item("Keep playing · all games")
 format.add_item("Cup · two rounds of every game")
 format.add_item("Custom playlist")
 format.selected=2 if not _last_config.get("playlist",[]).is_empty() else 1 if int(_last_config.get("circuit_rounds",CIRCUIT.size()*2))>0 else 0
 choices.add_child(format)
 var recommendation:=Label.new()
 recommendation.name="OpponentRecommendation"
 recommendation.visible=false
 recommendation.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
 recommendation.add_theme_font_size_override("font_size",roundi(14*dp))
 game_column.add_child(recommendation)
 var participant_cards=load("res://party/lobby_cards.gd").new(self,panel,lobby,margin,crew_column,dp)
 panel.set_meta("participant_cards",participant_cards)
 participant_cards.grid.columns=2 if not columns.vertical else participant_cards.grid.columns
 participant_cards.toolbar.columns=2 if not columns.vertical else participant_cards.toolbar.columns
 seat_timer.timeout.connect(participant_cards.refresh)
 var recommend:=func():
  var count: int=participant_cards.cards.filter(func(card): return card.get("type","") in ["human","bot"]).size()
  var kind: String=CIRCUIT[game_picker.selected]
  recommendation.text="Solo practice ready · Add a CPU or join a friend for competition" if count<2 else "Your crew is ready · Humans and CPUs share the same match rules"
  if count<2 and kind in ["ctf","soccer","manhunt","crown_chase","bulldog"]: recommendation.text="Recommended: 2+ riders for this game · Solo practice is available"
 game_picker.item_selected.connect(func(_index): recommend.call())
 seat_timer.timeout.connect(recommend)
 recommend.call()
 var options:=Button.new()
 options.name="OptionsToggle"
 options.text="Game settings ▸"
 options.toggle_mode=true
 game_column.add_child(options)
 var col := VBoxContainer.new()
 col.name="Options"
 col.visible=false
 col.add_theme_constant_override("separation",roundi(10*dp))
 col.size_flags_horizontal=Control.SIZE_EXPAND_FILL
 overview.add_child(col)
 options.toggled.connect(func(open):
  col.visible=open
  options.text="Game settings ▾" if open else "Game settings ▸")
 var note := Label.new()
 note.name="Notice"
 note.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
 note.visible=false
 lobby.add_child(note)
 if state.get("phase","")=="results":
  var next_note:=Label.new()
  next_note.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
  next_note.text="Cup complete · Restart for fresh rounds, or return to exploring." if state.get("cup_complete",false) else "Circuit paused · Next: %s · Resume to continue in %ds" % [STAGE_NAMES[state.next_kind],ceili(float(state.next_in))]
  col.add_child(next_note)
  var standings:=_result_ranking()
  for i in standings.size():
   var line:=Label.new()
   var id: String=standings[i]
   line.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
   line.text="%d. %s · %d pts" % [_result_place(i),participant_name(str(id)),scores[id]]
   col.add_child(line)
 var course_label:=Label.new()
 course_label.text="Race course / flight arena · Team games use the Unity lawn"
 course_label.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
 col.add_child(course_label)
 var course := OptionButton.new()
 for c in COURSES: course.add_item(COURSES[c].name)
 course.selected=COURSES.keys().find(_last_course)
 col.add_child(course)
 var vehicle := OptionButton.new()
 for v in ["Bike","E-bike","Skates","Scooter","Cargo bike","Trishaw","Longboard","BMX"]: vehicle.add_item(v)
 vehicle.selected=["bike","ebike","skates","scooter","cargo_bike","trishaw","longboard","bmx"].find(_last_config.get("vehicle","bike"))
 var vehicle_label:=Label.new()
 vehicle_label.text="Default ride"
 col.add_child(vehicle_label)
 col.add_child(vehicle)
 var build := OptionButton.new()
 for v in ["Balanced · 2 hops","Nimble · 3 hops","Cruiser · 1 hop"]: build.add_item(v)
 build.selected=LOADOUTS.keys().find(_last_config.get("build","balanced"))
 var build_label:=Label.new()
 build_label.text="Default handling"
 col.add_child(build_label)
 col.add_child(build)
 var tuning:=Label.new()
 tuning.name="RideTuning"
 tuning.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
 col.add_child(tuning)
 var explain:=func():
  var preset: Dictionary=LOADOUTS[LOADOUTS.keys()[build.selected]]
  var feel: Array = {"balanced":["Quick acceleration","Balanced handling"],"nimble":["Fast acceleration","Sharp handling"],"cruiser":["Steady acceleration","Wide turns"]}[LOADOUTS.keys()[build.selected]]
  var ride: String=load("res://party/lobby_cards.gd").VEHICLES[vehicle.selected]
  var stats: Dictionary=preload("res://party/vehicle_rules.gd").drive(load("res://player/player.gd").MODES[ride],preset,LOADOUTS.balanced)
  tuning.text="Default ride: ~%d mph · %s · %s · %d hops" % [roundi(float(stats.speed)*2.23694),feel[0],feel[1],preset.hops]
 build.item_selected.connect(func(_index): explain.call())
 vehicle.item_selected.connect(func(_index): explain.call())
 explain.call()
 var match_label:=Label.new()
 match_label.text="Match rules"
 col.add_child(match_label)
 var items:=CheckButton.new()
 items.name="PartyItems"
 items.text="Race items"
 items.button_pressed=bool(_last_config.get("items",true))
 col.add_child(items)
 var rule_times:=HBoxContainer.new()
 rule_times.add_theme_constant_override("separation",roundi(8*dp))
 col.add_child(rule_times)
 var duration:=SpinBox.new()
 duration.name="MatchDuration"
 duration.min_value=90
 duration.max_value=300
 duration.step=15
 duration.value=float(_last_config.get("duration",120))
 duration.prefix="Time: "
 duration.suffix=" s"
 duration.size_flags_horizontal=Control.SIZE_EXPAND_FILL
 rule_times.add_child(duration)
 var target:=SpinBox.new()
 target.name="TagTarget"
 target.min_value=3
 target.max_value=30
 target.step=1
 target.value=float(_last_config.get("score_target",3))
 target.prefix="Tags: "
 target.size_flags_horizontal=Control.SIZE_EXPAND_FILL
 rule_times.add_child(target)
 var update_target:=func():
  var kind: String=CIRCUIT[game_picker.selected]
  target.visible=kind in ["shootout","ctf","soccer","jetpack_battle"]
  target.prefix="Flags: " if kind=="ctf" else "Goals: " if kind=="soccer" else "Tags: "
 game_picker.item_selected.connect(func(_selection): update_target.call())
 update_target.call()
 var gentle := CheckButton.new()
 gentle.text="Gentle play"
 gentle.button_pressed=bool(_last_config.get("gentle",false))
 col.add_child(gentle)
 var format_note:=Label.new()
 format_note.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
 format_note.text="Cup: two rounds of each game, then a final podium. Keep playing: all games repeat until you return."
 col.add_child(format_note)
 var vote_toggle:=CheckButton.new()
 vote_toggle.text="Vote next race during results"
 vote_toggle.button_pressed=bool(_last_config.get("course_vote",true))
 col.add_child(vote_toggle)
 var arena_view:=OptionButton.new()
 arena_view.name="ArenaCamera"
 arena_view.tooltip_text="Frames human players only. Solo follows you closely. Widely separated humans use split screen so riders stay readable."
 arena_view.add_item("Single shared view")
 arena_view.add_item("Split screen")
 arena_view.selected=1 if _last_config.get("arena_camera","shared")=="split" else 0
 var arena_view_label:=Label.new()
 arena_view_label.text="Camera · all games"
 col.add_child(arena_view_label)
 col.add_child(arena_view)
 var playlist_box:=VBoxContainer.new()
 playlist_box.name="CustomPlaylist"
 col.add_child(playlist_box)
 var playlist_rows: Array=[]
 var stage_count:=SpinBox.new()
 stage_count.min_value=2
 stage_count.max_value=PLAYLIST.MAX_STAGES
 stage_count.step=1
 stage_count.value=maxi(2,_last_config.get("playlist",[]).size())
 stage_count.prefix="Stages: "
 playlist_box.add_child(stage_count)
 for index in PLAYLIST.MAX_STAGES:
  var row:=BoxContainer.new()
  row.vertical=load(TOUCH_PATH).wanted() and size.x/dp<760
  row.add_theme_constant_override("separation",roundi(6*dp))
  var stage_label:=Label.new()
  stage_label.text="%d." % (index+1)
  row.add_child(stage_label)
  var game_choice:=OptionButton.new()
  for game in CIRCUIT: game_choice.add_item(STAGE_NAMES[game])
  game_choice.selected=index%CIRCUIT.size()
  row.add_child(game_choice)
  var course_choice:=OptionButton.new()
  for c in COURSES: course_choice.add_item(COURSES[c].name)
  row.add_child(course_choice)
  var previous: Array=_last_config.get("playlist",[])
  if index<previous.size():
   game_choice.selected=CIRCUIT.find(previous[index].kind)
   course_choice.selected=COURSES.keys().find(previous[index].course)
  var explain_course:=func():
   course_choice.disabled=CIRCUIT[game_choice.selected] not in ["race","jetpack_race","jetpack_battle"]
   if course_choice.disabled:
    course_choice.text="Fixed arena · "+_game_copy(CIRCUIT[game_choice.selected]).family
   else:
    course_choice.text=course_choice.get_item_text(course_choice.selected)
  game_choice.item_selected.connect(func(_selection): explain_course.call())
  if index==0:
   game_choice.item_selected.connect(func(selection):
    if format.selected==2:
     game_picker.selected=selection
     explain_game.call())
  explain_course.call()
  playlist_box.add_child(row)
  playlist_rows.append({"row":row,"game":game_choice,"course":course_choice})
 var update_playlist:=func():
  if format.selected==2:
   game_picker.selected=playlist_rows[0].game.selected
   explain_game.call()
  playlist_box.visible=format.selected==2
  course.visible=format.selected!=2 and CIRCUIT[game_picker.selected] in ["race","jetpack_race","jetpack_battle"]
  course_label.visible=course.visible
  format_note.text="Custom Cup: 2–16 stages in this order, fresh points, then a final podium. Course choices apply to ground races and flight games. Voting can replace the next race course; turn voting off to keep every authored course." if format.selected==2 else "Cup: two rounds of every game, then a final podium. Keep playing repeats all games. Course choices affect ground races; team and flight games use their own arenas."
  for index in playlist_rows.size(): playlist_rows[index].row.visible=index<int(stage_count.value)
 game_picker.item_selected.connect(func(_index): update_playlist.call())
 format.item_selected.connect(func(_index): update_playlist.call())
 stage_count.value_changed.connect(func(_value): update_playlist.call())
 update_playlist.call()
 var twist:=OptionButton.new()
 twist.name="RoundTwist"
 for label in ["Standard rules","Extra hop","Foam-only shootout"]: twist.add_item(label)
 twist.selected=["standard","extra_hop","foam_only"].find(_last_config.get("twist","standard"))
 var twist_label:=Label.new()
 twist_label.text="Round rules"
 col.add_child(twist_label)
 col.add_child(twist)
 var twist_note:=Label.new()
 twist_note.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
 col.add_child(twist_note)
 var explain_twist:=func(): twist_note.text=["Equal gear for everyone.","Everyone gets one extra air hop in all games.","Shootout stations offer foam launchers only. Race and bumper rules stay the same."][twist.selected]
 twist.item_selected.connect(func(_index): explain_twist.call())
 explain_twist.call()
 var start_selected:=func(kind: String):
  var c: Dictionary={"vehicle":["bike","ebike","skates","scooter","cargo_bike","trishaw","longboard","bmx"][vehicle.selected],"build":LOADOUTS.keys()[build.selected],"gentle":gentle.button_pressed,"circuit_rounds":CIRCUIT.size()*2 if format.selected==1 else 0,"twist":["standard","extra_hop","foam_only"][twist.selected]}
  c.participants=participant_cards.config()
  c.items=items.button_pressed
  c.duration=duration.value
  c.score_target=int(target.value)
  c.course_vote=vote_toggle.button_pressed
  c.arena_camera="split" if arena_view.selected==1 else "shared"
  if format.selected==2:
   c.playlist=[]
   for index in int(stage_count.value):
    c.playlist.append({"kind":CIRCUIT[playlist_rows[index].game.selected],"course":COURSES.keys()[playlist_rows[index].course.selected]})
  if main.me()==null and main.has_method("launch_party"):
   await main.launch_party(kind,COURSES.keys()[course.selected],c)
   return
  if not start_round(kind,COURSES.keys()[course.selected],c):
   note.visible=true
   note.text=notice if notice!="" else "Only the room host can start a game."
   return
  _close_menu()
  _resume_play()
 var primary:=Button.new()
 primary.name="StartParty"
 primary.custom_minimum_size.y=56*dp
 primary.disabled=not _authority()
 primary.pressed.connect(func(): start_selected.call(CIRCUIT[game_picker.selected]))
 var footer:=HBoxContainer.new()
 footer.name="Footer"
 lobby.add_child(footer)
 primary.size_flags_horizontal=Control.SIZE_EXPAND_FILL
 footer.add_child(primary)
 var update_start:=func():
  primary.text="Start custom Cup" if format.selected==2 else "Start Cup" if format.selected==1 else "Let's play!"
  game_picker.disabled=format.selected==2
  if format.selected==2 and not options.button_pressed: options.button_pressed=true
 format.item_selected.connect(func(_index): update_start.call())
 update_start.call()
 if not state.is_empty():
  var rem := Button.new()
  rem.text="Restart cup" if int(state.config.get("circuit_rounds",0))>0 else "Replay this stage"
  rem.disabled=not _authority()
  overview.add_child(rem)
  rem.pressed.connect(func(): rematch(); _close_menu(); _resume_play())
  var leave := Button.new()
  leave.text="Return to exploring"
  leave.disabled=not _authority()
  overview.add_child(leave)
  leave.pressed.connect(func(): stop_round(); _resume_play())
 var close := Button.new()
 close.name="BackLobby"
 close.text="Back"
 close.pressed.connect(leave_setup)
 close.custom_minimum_size.x=100*dp
 footer.add_child(close)
 _touch_targets(panel,dp)
 if not _authority():
  title.text="Party lobby · Waiting for host"
  game_column.hide()
  primary.text="Waiting for host to start"
  for control in panel.find_children("*","BaseButton",true,false): control.disabled=true
  close.disabled=false
  close.text="Leave party"
  close.grab_focus()
 else: primary.grab_focus()
 return panel

func _show_result_controls():
 if is_instance_valid(_results_scroll): _results_scroll.queue_free()
 elif is_instance_valid(_results_controls): _results_controls.queue_free()
 _results_scroll=TOUCH_SCROLL.new() if load(TOUCH_PATH).wanted() else ScrollContainer.new()
 _results_scroll.follow_focus=true
 _results_scroll.name="ResultActions"
 _results_scroll.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED
 _hud.add_child(_results_scroll)
 _results_controls=VBoxContainer.new()
 var dp:=_party_dp()
 _results_controls.add_theme_constant_override("separation",roundi(8*dp))
 _results_controls.custom_minimum_size.x=200*dp
 _results_controls.theme=_party_theme(dp)
 _results_controls.size_flags_horizontal=Control.SIZE_EXPAND_FILL
 _results_scroll.add_child(_results_controls)
 _add_vote_controls()
 if not _authority():
  _touch_targets(_results_controls,dp)
  _layout_result_controls()
  return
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
 _touch_targets(_results_controls,dp)
 if not state.get("vote_open",false): next.grab_focus()
 _layout_result_controls()
 call_deferred("_layout_result_controls")

func _layout_result_controls():
 var dp:=_party_dp()
 var view:=get_viewport().get_visible_rect().size
 _result_title.text=result_headline()
 _result_title.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
 _result_title.size=Vector2(maxf(80*dp,view.x-64*dp),0)
 _result_title.add_theme_font_size_override("font_size",roundi((24 if view.x<600*dp else 30)*dp))
 _label.position.y=66*dp+_result_title.get_minimum_size().y+30*dp
 var bounds:=Rect2(_label.position,Vector2(_label.size.x,_label.get_minimum_size().y))
 if is_instance_valid(_results_controls):
  if view.x>view.y:
   _results_scroll.position=Vector2(_label.position.x+_label.size.x+24*dp,_label.position.y)
  else:
   _results_scroll.position=Vector2(32*dp,_label.position.y+_label.get_minimum_size().y+20*dp)
  var available:=Vector2(maxf(120*dp,view.x-_results_scroll.position.x-32*dp),maxf(50*dp,view.y-_results_scroll.position.y-28*dp))
  _results_scroll.size=Vector2(minf(320*dp,available.x),minf(_results_controls.get_combined_minimum_size().y,available.y))
  if _results_controls.get_child_count()>0:
   bounds=bounds.merge(Rect2(_results_scroll.position,_results_scroll.size))
 _result_title.position=Vector2(32,66)*dp
 _result_accent.position=Vector2(32*dp, _result_title.position.y+_result_title.get_minimum_size().y+8*dp)
 _result_accent.size=Vector2(52,3)*dp
 bounds=bounds.merge(Rect2(_result_title.position,_result_title.get_minimum_size()))
 _result_card.position=bounds.position-Vector2(16,14)*dp
 _result_card.size=bounds.size+Vector2(32,30)*dp

func _resume_play():
 if main and main.get("menus") and main.menus.pause_ui:
  main.menus.pause_ui.queue_free()
  main.menus.pause_ui=null
 get_tree().paused=false

# Ballots carry the round token: delayed packets never vote in another stage.
func vote_course(rider: Node, course: String) -> bool:
 if not is_instance_valid(rider) or not rider.is_multiplayer_authority(): return false
 var id := _id(rider)
 if not state.get("vote_open",false) or not state.roster.has(id) or not COURSES.has(course): return false
 if _authority(): return _cast_vote(id,course,int(state.round),multiplayer.get_unique_id())
 vote_up.rpc_id(1,id,course,int(state.round))
 return true

@rpc("any_peer","call_remote","reliable")
func vote_up(id: String, course: String, round_id: int):
 if _authority(): _cast_vote(id,course,round_id,multiplayer.get_remote_sender_id())

func _cast_vote(id: String, course: String, round_id: int, sender: int) -> bool:
 if not _authority() or state.get("phase","")!="results" or not state.get("vote_open",false): return false
 if int(state.round)!=round_id or float(state.next_in)<=0 or not state.roster.has(id) or not COURSES.has(course): return false
 if state.roster[id].get("bot",false): return false
 var rider: Node=_riders().get(id)
 if not is_instance_valid(rider) or rider.get_multiplayer_authority()!=sender: return false
 state.votes[id]=course
 _publish()
 return true

func _add_vote_controls():
 if not state.get("vote_open",false): return
 var hint := Label.new()
 hint.text="Choose the next race course for each rider.\nChange during results." if load(TOUCH_PATH).wanted() else "Vote next race · ← / → then A\nKeyboard: 1 / 2 / 3 · Change during results"
 hint.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
 _results_controls.add_child(hint)
 for rider in main.local_riders():
  var id := _id(rider)
  if not state.roster.has(id) or not rider.is_multiplayer_authority(): continue
  var row := OptionButton.new()
  row.name="CourseVote_"+id
  row.clip_text=true
  row.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS
  for c in COURSES: row.add_item(COURSES[c].name)
  row.selected=COURSES.keys().find(state.scheduled_course)
  _vote_selection[id]=row.selected
  _vote_rows[id]=row
  _results_controls.add_child(row)
  row.item_selected.connect(func(index):
   _vote_selection[id]=index
   _vote_preview.erase(id)
   vote_course(rider,str(COURSES.keys()[index])))
 _refresh_vote_rows()

func _refresh_vote_rows():
 for id in _vote_rows:
  var row: OptionButton=_vote_rows[id]
  if not is_instance_valid(row): continue
  row.disabled=not state.roster.has(id)
  if not row.disabled:
   var voted: String=state.get("votes",{}).get(id,"")
   row.text="%s · %s" % [state.roster[id].name,COURSES[voted].name if voted!="" else "Vote"]
   row.tooltip_text="%s · %s" % [state.roster[id].name,COURSES[voted].name if voted!="" else "Choose the next race course"]
   if _vote_preview.has(id):
    var preview: String=str(COURSES.keys()[int(_vote_preview[id])])
    row.text="%s · %s · A to vote" % [state.roster[id].name,COURSES[preview].name]
    row.tooltip_text=row.text

func _input(event: InputEvent):
 if state.get("phase","")!="results" or not state.get("vote_open",false) or is_instance_valid(panel) or get_tree().paused: return
 var rider: Node=null
 if event is InputEventJoypadButton and event.pressed:
  var coop: Node=main.get("coop")
  if coop:
   for member in coop.members:
    if int(member.device)==event.device: rider=member.rider
  if rider==null and event.device==int(Engine.get_meta("coop_host_device",0)): rider=main.me()
  if rider==null or not state.roster.has(_id(rider)):
   if event.button_index in [JOY_BUTTON_A,JOY_BUTTON_DPAD_LEFT,JOY_BUTTON_DPAD_RIGHT]: get_viewport().set_input_as_handled()
   return
  var id:=_id(rider)
  var index:int=int(_vote_selection.get(id,COURSES.keys().find(state.scheduled_course)))
  if event.button_index in [JOY_BUTTON_DPAD_LEFT,JOY_BUTTON_DPAD_RIGHT]:
   index=posmod(index+(-1 if event.button_index==JOY_BUTTON_DPAD_LEFT else 1),COURSES.size())
   _vote_selection[id]=index
   _vote_preview[id]=index
   if _vote_rows.has(id): _vote_rows[id].selected=index
   _refresh_vote_rows()
  elif event.button_index==JOY_BUTTON_A:
   _vote_preview.erase(id)
   vote_course(rider,str(COURSES.keys()[index]))
  else: return
  get_viewport().set_input_as_handled()
 elif event is InputEventKey and event.pressed and not event.echo:
  var keys: Array=[KEY_1,KEY_2,KEY_3]
  if event.keycode in keys:
   vote_course(main.me(),str(COURSES.keys()[keys.find(event.keycode)]))
   get_viewport().set_input_as_handled()
