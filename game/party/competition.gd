extends Node3D
# Session-only competitive games. The host owns checkpoints, pickups, hits, scores and round clock.
# Movement remains peer owned like co-op; authoritative effects are applied by the target's owner.
const TOUCH_PATH := "res://ui/touch_controls.gd"
const TOUCH_SCROLL = preload("res://ui/touch_scroll.gd")
const SESSION_CONFIG = preload("res://party/session_config.gd")
const ARENA_CAMERA = preload("res://party/arena_camera.gd")
const PLAYLIST = preload("res://party/playlist.gd")
const RESULTS_SECONDS := 7.0
const CUP=preload("res://party/greenville_cup.gd")
const CORE=PLAYLIST.CORE
const RACING_PATH:="res://party/greenville_racing.gd"
# Compact trail hoops keep the complete rim above the path and below bridge arches.
const RACE_RING_LIFT := 1.4
const MAX_PLAYERS := 6
const FAIRGROUND := ["balloon_pop"]
const CIRCUIT := PLAYLIST.KINDS
const STAGE_NAMES := {"trail_sprint":"Swamp Rabbit Trail Ride","market_relay":"Main Street Market Relay","hot_potato":"Hot Potato","delivery_disaster":"Delivery Disaster","cart_race":"Shopping Cart Downhill","race":"Ring race","bumper":"Rooftop bumper bikes","shootout":"Unity Park Foam Tag","ctf":"Capture the flag","soccer":"Unity Park Soccer","jetpack_race":"Sky Treasure","jetpack_battle":"Jetpack toy battle","manhunt":"Downtown After Dark","crown_chase":"Crown Scramble","bulldog":"Sharks & Minnows","cornhole":"Cornhole","balloon_pop":"Balloon Pop","platform_climb":"Bounce Bump","baseball":"Fluor Field Fort Fight","rabbit_rally":"Rabbit Rally · 3 laps","greenville_race":"Greenville Cup Racing"}
const STAGE_GOALS := {"trail_sprint":"Race from Unity Park into Falls Park · Stay on the trail","market_relay":"Carry picnic baskets around the market route · Deliver for your team","hot_potato":"Grab, throw and pass the ticking potato · Avoid the blast!","delivery_disaster":"Carry or throw cargo into your colored delivery zone","cart_race":"Ride the downhill gates · Bump, hop and reach the finish","race":"Follow the rings in order · First to finish wins","bumper":"Dodge holes and the sweeper · Grab items · Last rider wins","shootout":"Tag the other team · Use cover · Most team tags wins","ctf":"Bring the rival flag into your colored home zone","soccer":"Score more goals · Kick into the rival net","jetpack_race":"Any hoop counts · Gold scores 3 · Hover and explore","jetpack_battle":"Fly and tag friends with toys · First to %d tags wins","manhunt":"TEAL runs · RED tags · Tagged runners join RED","crown_chase":"Steal the crown · Hold it to score · Throw its wearer!","bulldog":"Follow the arrow on GO · RED tags · Colored ends are safe","cornhole":"Six bags · Hole 3 points · Board 1 point","balloon_pop":"3 waves · Touch or aim and pop · Gold scores 3","platform_climb":"Gold landing +1 · Air bump +1 · Ring-out bonus +2","baseball":"Break rival defenses · Tag rivals with baseballs · Most points wins","rabbit_rally":"3 laps · Collect items · Ride boost strips · First to finish wins","greenville_race":"Finish two laps first · Use items to overtake"}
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
const SHOOTOUT_RADIUS := 50.0
const BUMPER_RADIUS := 20.0
const COURSES := {
 "falls": {"name":"Falls Park dash", "points":[Vector2(-128,-181.9),Vector2(-103.6,-126.4),Vector2(-75.8,-86.6),Vector2(-54,-54.4),Vector2(-26.7,-16.8),Vector2(-10.6,5.5),Vector2(-4.1,27.6),Vector2(-20.9,58.4),Vector2(-38,97.6),Vector2(-63.7,126)]},
 "downtown": {"name":"Main Street sprint", "points":[Vector2(1.2,-81.5),Vector2(12.6,-101.1),Vector2(19.5,-115),Vector2(59.8,-222.6),Vector2(70.1,-250.2),Vector2(80.2,-277.2),Vector2(96.3,-320.3),Vector2(103.2,-338.6),Vector2(116.2,-373.4),Vector2(135.9,-426.2),Vector2(149.2,-461.6)]},
 "unity": {"name":"Unity Park trail", "points":[Vector2(-843.8,-475),Vector2(-887.4,-478.3),Vector2(-934.1,-487),Vector2(-972.8,-507.3),Vector2(-1008.2,-543.1),Vector2(-1030.6,-589.5),Vector2(-1041,-624.7),Vector2(-1071.67,-665.0)]},
}
const COLORS := [Color("e8c547"),Color("5fc9b8"),Color("f08a6c"),Color("b59cf0"),Color("70baf0"),Color("ef96bf")]
var main: Node
var _launch_gauge: Control
var _waiting: Dictionary={}
var _profile_choices: Dictionary={}
var _profile_at: Dictionary={}
var state := {} # kind, phase, remaining, countdown, course, config, roster, projectile visuals
var scores := {}
var loadouts := {}
var _menu_was_paused := false
var _sports_input_suspended := false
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
var _hud_theme: Theme
var _hud_theme_key: Array=[]
var _hud_match_key: Array=[]
var _hud_gauge_key: Array=[]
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
var _mayhem_games: RefCounted
var _greenville_events: RefCounted
var _toybox: Node
var _moments: Node
var _replay: Node
var _replay_round := -1
var _bumper_hazards: RefCounted
var _arcade_games: RefCounted
var _ground_shootout: RefCounted
var _rally: RefCounted
var _greenville_racing: RefCounted
var _atmosphere=preload("res://party/round_atmosphere.gd").new()
var _bonks=preload("res://party/bonks.gd").new()
var _last_kind := "soccer"
var _last_course := "unity"
var _last_config := {}
var _playtest: Node

func _playtest_choice(action: String):
 if is_instance_valid(_playtest):_playtest.choice(action)

func toybox() -> Node:
 if not is_instance_valid(_toybox):
  _toybox=load("res://party/physics_toybox.gd").new()
  _toybox.name="PhysicsToybox"
  _toybox.party=self
  add_child(_toybox)
 return _toybox

func moments() -> Node:
 if not is_instance_valid(_moments):
  _moments=load("res://party/moments.gd").new()
  _moments.name="PartyMoments"
  _moments.party=self
  add_child(_moments)
 return _moments

func record_fun(id: String,kind: String,amount:=1.0):
 if _authority() and state.get("phase","")=="playing" and state.get("roster",{}).has(id): moments().record(id,kind,float(amount))

func _observe_replay():
 if state.get("phase","")!="results" or int(state.get("round",0))==_replay_round: return
 moments().observe_events(true)
 _replay_round=int(state.get("round",0))
 if DisplayServer.get_name()=="headless" or preload("res://player/feel_prefs.gd").reduce_motion(): return
 var clip: Dictionary=moments().finish().get("replay",{})
 if clip.is_empty():return
 if not is_instance_valid(_replay):
  _replay=load("res://party/moment_replay.gd").new()
  _replay.name="PartyReplay"
  _replay.party=self
  add_child(_replay)
 _replay.begin(clip)
var _round := 0
var _stage_number := 0
var _cup_start_kind := "soccer"
var _cup_start_course := "unity"
var _stream_world: WeakRef
var _stream_original: Array=[]
var _stream_until:=0.0
var _request_wait := 0.8
# A first event may be built while Main still covers the viewport. This hold is
# local preparation, never a paused/playing snapshot sent to another peer.
var _preparing := false
var _preparing_start := false
var _prepared_round := -1
var _prepared_valid := true
var _prepared_physics: Dictionary = {}
var _prepared_audio: Dictionary = {}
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

func set_profile(id: String,display_name: String,look: Dictionary) -> bool:
 var own: Node=main.me() if main and main.has_method("me") else null
 if not _authority() and (own==null or _id(own)!=id): return false
 var choice: Dictionary={"name":preload("res://party/profiles.gd").clean(display_name),"appearance":preload("res://player/player.gd").normalize(look)}
 _profile_choices[id]=choice
 var rider: Node=_riders().get(id)
 if rider: rider.set_meta("party_name",choice.name);rider.set_meta("party_look",choice.appearance)
 if not _authority(): profile_up.rpc_id(1,choice.name,choice.appearance)
 return true

@rpc("any_peer","call_remote","reliable")
func profile_up(display_name: String,look: Dictionary):
 if not _authority() or active(): return
 var id:=str(multiplayer.get_remote_sender_id())
 var now:=Time.get_ticks_msec()/1000.0
 if not _riders().has(id) or now<float(_profile_at.get(id,-1))+.25: return
 _profile_at[id]=now
 set_profile(id,display_name,look)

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
 if "--party-playtest" in OS.get_cmdline_user_args():
  _playtest=load("res://party/playtest_recorder.gd").new();_playtest.party=self;add_child(_playtest)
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
 var race_dashboard:=preload("res://party/racing_dashboard.gd").new()
 race_dashboard.name="RaceDashboard";race_dashboard.party=self
 _hud.add_child(race_dashboard)
 var warmup_coach: Control=load("res://party/warmup_coach.gd").new()
 warmup_coach.party=self;_hud.add_child(warmup_coach)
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
 var build:=str(c.get("build","balanced"))
 if not LOADOUTS.has(build): build="balanced"
 var vehicle:=str(c.get("vehicle","bike"))
 if vehicle not in ["bike","ebike","skates","scooter","cargo_bike","trishaw","longboard","bmx","cart"]: vehicle="bike"
 var requested:=str(c.get("format","cup" if not PLAYLIST.sanitize(c.get("playlist",[])).is_empty() else "practice"))
 var racing: bool=requested in ["racing","kart","greenville_cup"]
 var cup: bool=not racing and requested in ["cup","party","party_games","team","quick"] and not bool(c.get("practice",false))
 var duration:=120.0
 var raw=c.get("duration",120)
 if typeof(raw) in [TYPE_INT,TYPE_FLOAT] and is_finite(float(raw)): duration=clampf(float(raw),90,120)
 var stages: Array=PLAYLIST.park_mix() if cup else []
 if racing:
  stages=[{"kind":"greenville_race","course":"unity"},{"kind":"greenville_race","course":"downtown"},{"kind":"greenville_race","course":"falls"}]
 return {"format":"racing" if racing else "cup" if cup else "practice","practice":not cup and not racing,"warmup":c.get("warmup",false)==true,"crew_team":false,"items":racing,"participants":c.get("participants",[]).slice(0,6) if c.get("participants",[]) is Array else [],"arena_camera":"split" if c.get("arena_camera","split" if racing else "shared")=="split" else "shared","playlist":stages,"course_vote":false,"build":build,"vehicle":vehicle,"duration":duration,"gentle":true,"score_target":12,"circuit_rounds":PLAYLIST.MAX_STAGES if cup else 3 if racing else 0,"twist":"standard","season":"summer"}

func next_atmosphere(kind: String) -> Dictionary:
 return preload("res://party/round_atmosphere.gd").look_for(_round+1,kind)

func team_of(id: String) -> int:
 var row: Dictionary=state.get("roster",{}).get(id,{})
 return int(row.get("team",state.get("cup",{}).get("assignments",{}).get(id,0)))

func _event_metrics() -> Array:
 var module:=_game_module()
 var metrics: Array=[0.0,0.0]
 if module and module.has_method("team_score"):
  for team in 2:
   var value: float=float(module.team_score(team))
   metrics[team]=clampf(value,0,1000000) if is_finite(value) else 0.0
 return metrics

func _balance_cup_roster(riders: Dictionary):
 var active_count: int=_bots.cards.filter(func(card): return card.type in ["human","bot"]).size()
 if active_count%2==0: return
 for card in _bots.cards:
  if card.type=="open":
   card.type="bot";card.vehicle="bike";card.build="balanced";card.difficulty="normal"
   _bots.configure(_bots.cards.duplicate(true),riders)
   return

func preparing_round() -> bool:
 return _preparing

func _hold_prepared_controls():
 for rider in _riders().values():
  if not is_instance_valid(rider): continue
  var key: int=rider.get_instance_id()
  if not _prepared_physics.has(key): _prepared_physics[key]={"ref":weakref(rider),"physics":rider.is_physics_processing(),"had_physics_hold":rider.has_meta("party_physics_hold"),"physics_hold":rider.get_meta("party_physics_hold",false)}
  rider.set_meta("party_physics_hold",true)
  rider.set_physics_process(false)
 var sound: Node=get_node_or_null("PartyAudio")
 if is_instance_valid(sound):
  if _prepared_audio.is_empty(): _prepared_audio={"ref":weakref(sound),"process":sound.is_processing()}
  sound.set_process(false)

func _restore_prepared_controls():
 for saved: Dictionary in _prepared_physics.values():
  var rider: Node=saved.ref.get_ref()
  if is_instance_valid(rider):
   rider.set_physics_process(bool(saved.physics))
   if saved.get("had_physics_hold",false):rider.set_meta("party_physics_hold",saved.get("physics_hold",false))
   else:rider.remove_meta("party_physics_hold")
 _prepared_physics.clear()
 if not _prepared_audio.is_empty():
  var sound: Node=_prepared_audio.ref.get_ref()
  if is_instance_valid(sound): sound.set_process(bool(_prepared_audio.process))
 _prepared_audio.clear()
 _preparing=false;_preparing_start=false;_prepared_round=-1;_prepared_valid=true

# Build the selected real rigs, toys, arena, HUD and view once, under Main's
# loading cover. Countdown remains a supported construction phase for all games.
func prepare_round(kind: String,course: String,config: Dictionary) -> bool:
 if _preparing or engaged() or not _authority(): return false
 _preparing=true;_preparing_start=true;_prepared_valid=true
 _hold_prepared_controls()
 var started:=start_round(kind,course,config)
 _preparing_start=false
 if not started:
  _restore_prepared_controls()
  return false
 _prepared_round=int(state.round)
 _hold_prepared_controls()
 for rider in _riders().values():
  if not is_instance_valid(rider): continue
  if rider.has_method("_animate"): rider._animate(0.0)
  if rider.get("cam") is Camera3D and rider.has_method("_follow_cam"):
   rider._cam_fresh=true;rider._follow_cam(.25)
 if is_instance_valid(_arena_camera):
  _arena_camera.sync()
  if _arena_camera.enabled(): _arena_camera.frame()
 _hud_text()
 return true

func commit_prepared_round() -> bool:
 if not _preparing: return false
 if not _prepared_valid or state.is_empty() or int(state.get("round",-1))!=_prepared_round or state.get("phase","")!="countdown":
  cancel_prepared_round()
  return false
 # No stage/rig rebuild at handoff: the view warmed behind the cover is retained.
 state.countdown=.1 if state.config.get("warmup",false) else 3.0;state.elapsed=0.0
 if int(_last_config.get("circuit_rounds",0))>0: scores.clear()
 _restore_prepared_controls()
 _publish()
 _hud_text()
 SESSION_CONFIG.write_saved(_last_kind,_last_course,_last_config)
 return true

func cancel_prepared_round():
 if _preparing: stop_round()

func _exit_tree():
 # Scene replacement can bypass Main's explicit failure/cancel path.
 _restore_prepared_controls()

func start_round(kind: String, course := "falls", config := {}, continuing := false) -> bool:
 if _preparing and not _preparing_start: return false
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
 var previous_cup: Dictionary=state.get("cup",{}).duplicate(true) if continuing else {}
 var previous_racing: Dictionary=state.get("race_series",{}).duplicate(true) if continuing else {}
 _clear_stage()
 _last_config = normalized_config(config)
 if _camera_view_override!="": _last_config.arena_camera=_camera_view_override
 if _last_config.format=="cup": _last_config.playlist=PLAYLIST.party_games((_round/PLAYLIST.MAX_STAGES) if not continuing else maxi(0,(_round-_stage_number)/PLAYLIST.MAX_STAGES))
 if kind=="greenville_race" or _last_config.format=="racing": _last_config.items=true
 _ensure_bots().configure(_last_config.get("participants",config.get("participants",[])),riders)
 if _last_config.format=="cup": _balance_cup_roster(riders)
 riders=_riders()
 if not continuing and not _last_config.playlist.is_empty():
  kind = _last_config.playlist[0].kind
  course = _last_config.playlist[0].course
 _last_kind = kind
 _last_course = course
 _stage_number=_stage_number+1 if continuing else 1
 if not continuing and int(_last_config.circuit_rounds)>0:
  if not _preparing: scores.clear()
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
    if card.type=="human" and loadouts.has(id) and kind=="greenville_race": roster[id].tuning=normalized_config(loadouts[id])
    roster[id].appearance=card.appearance.duplicate(true)
    if str(card.get("name",""))!="": roster[id].name=card.name
    if card.type=="human" and _profile_choices.has(id):
     roster[id].name=_profile_choices[id].name if _profile_choices[id].name!="" else roster[id].name
     roster[id].appearance=_profile_choices[id].appearance.duplicate(true)
    if card.type=="bot": roster[id].bot=true; roster[id].bot_card=card.duplicate(true)
    break
  i += 1
 state = {"kind":kind,"course":course,"config":_last_config,"phase":"countdown","countdown":3.0,"remaining":_last_config.duration,"roster":roster,"starting_count":roster.size(),"round":_round,"stage_number":_stage_number,"elapsed":0.0,"spectators":spectators,"atmosphere":preload("res://party/round_atmosphere.gd").LOOKS[(_stage_number-1)%4].duplicate()}
 if _last_config.get("warmup",false):state.countdown=.1
 var assignments: Dictionary=CUP.assign(roster,previous_cup.get("assignments",{}))
 state.cup=previous_cup if continuing and _last_config.format=="cup" and not previous_cup.is_empty() else CUP.fresh(assignments)
 state.cup.assignments=assignments
 if _last_config.format=="racing":
  state.race_series=previous_racing if continuing and not previous_racing.is_empty() else {"events":[],"totals":{},"names":{}}
  for id in roster: state.race_series.names[id]=roster[id].name
 state.starting_teams=[0,0]
 for id in roster:
  roster[id].team=int(assignments.get(id,0))
  state.starting_teams[roster[id].team]+=1
 state.event_metrics=[0.0,0.0]
 state.venue=load("res://party/venues.gd").select(kind,_round)
 if kind=="platform_climb":
  var bounce=load("res://party/bounce_arena.gd")
  var bounce_at: Vector2=bounce.start_xz(_round,course)
  state.venue.at=[bounce_at.x,0,bounce_at.y];state.venue.name=bounce.title(course,_round)
 elif kind=="greenville_race":
  var race_at: Vector2=load(RACING_PATH).start_xz(course)
  state.venue.at=[race_at.x,0,race_at.y]
 var location:=venue_center()
 state.venue.at[1]=_ground(location).y-1.2
 state.atmosphere=preload("res://party/round_atmosphere.gd").look_for(_round,kind)
 if kind=="manhunt":
  state.remaining=240.0
  state.atmosphere.hour=21.0
  state.atmosphere.name="Downtown After Dark"
 elif kind=="baseball": state.remaining=90.0
 elif kind=="trail_sprint": state.remaining=180.0
 elif kind in ["platform_climb","shootout"]: state.remaining=90.0
 elif kind=="greenville_race": state.remaining=240.0
 elif _last_config.format=="cup": state.remaining=120.0
 _publish()
 if not continuing and not _preparing: SESSION_CONFIG.write_saved(kind,course,_last_config)
 return true

func rematch() -> bool:
 _playtest_choice("rematch")
 if int(_last_config.get("circuit_rounds",0))>0: return start_round(_cup_start_kind,_cup_start_course,_last_config)
 return start_round(_last_kind,_last_course,_last_config)

func _restore_streaming():
 var world: Node=_stream_world.get_ref() if _stream_world else null
 if is_instance_valid(world): world.stream_extra=_stream_original.duplicate()
 _stream_world=null;_stream_original.clear();_stream_until=0

func _sync_streaming():
 if state.get("kind","") not in CORE+["greenville_race"] or not main: return
 var world: Node=main.get_node_or_null("World")
 if not is_instance_valid(world) or not ("stream_extra" in world): return
 if _stream_world and _stream_world.get_ref()!=world: _restore_streaming()
 if not _stream_world:
  _stream_world=weakref(world);_stream_original=world.stream_extra.duplicate()
 if _clock<_stream_until: return
 _stream_until=_clock+.5
 var wanted: Array=_stream_original.duplicate()
 for rider in _riders().values():
  # Racing CPUs already have the complete colliding track. Stream the city
  # around every human view; distant CPU scenery adds no visible detail.
  if state.kind=="greenville_race" and state.roster.get(_id(rider),{}).get("bot",false):continue
  if not rider.global_position.is_finite(): continue
  var at: Vector2=Vector2(rider.global_position.x,rider.global_position.z)
  if at not in wanted: wanted.append(at)
  if rider.get("velocity") is Vector3:
   var velocity: Vector3=rider.velocity
   if Vector2(velocity.x,velocity.z).length()>6: wanted.append(at+Vector2(velocity.x,velocity.z).limit_length(30)*2)
 world.stream_extra=wanted.slice(0,20)

func _clear_stage():
 _restore_streaming()
 for id in _waiting.keys(): _release_waiting(str(id))
 if is_instance_valid(_replay): _replay.finish()
 if is_instance_valid(_toybox): _toybox.reset()
 if is_instance_valid(_moments): _moments.reset()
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
  if rider.party_stats.get("bounce_bump",false) and rider.has_method("reset_party_bounce"):rider.reset_party_bounce()
  if d.has("collision_layer"): rider.collision_layer=int(d.collision_layer)
  if d.has("collision_mask"): rider.collision_mask=int(d.collision_mask)
  if rider.has_method("_dive_drive"): rider._dive_t=0.0
  var dive_pose: Node=rider.get_node_or_null("PartyDivePose")
  if dive_pose: dive_pose.finish()
  var bonk_pose: Node=rider.get_node_or_null("PartyBonkPose")
  if bonk_pose: bonk_pose.finish()
  var physical_pose: Node=rider.get_node_or_null("PartyBodyPhysics")
  if physical_pose: physical_pose.finish()
  var bat_pose: Node=rider.get_node_or_null("PartyBatSwing")
  if bat_pose: bat_pose.finish()
  var racing_pose: Node=rider.get_node_or_null("PartyRacingHop")
  if racing_pose:
   if racing_pose.has_method("finish"): racing_pose.finish()
   rider.remove_child(racing_pose);racing_pose.queue_free()
  for helper_name in ["PartyRaceFinish","PartyRaceJetpack"]:
   var finish_pose: Node=rider.get_node_or_null(helper_name)
   if finish_pose:
    if finish_pose.has_method("finish"):finish_pose.finish()
    rider.remove_child(finish_pose);finish_pose.queue_free()
  for visual_name in ["PartyToy","PartyAim","PartyRaceCart","PartyBounceBumper"]:
   var toy: Node=rider.get_node_or_null(visual_name)
   if toy: rider.remove_child(toy); toy.queue_free()
 projectiles.clear()
 stations.clear()
 _weapon_positions.clear()
 _weapon_contacts.clear()
 rings.clear()
 if is_instance_valid(_world):
  # Release scenery/masks and old physical track before a replacement stage leases them.
  if _world.get_parent()==self: remove_child(_world)
  _world.queue_free()
 _world=null

func stop_round():
 var prepared: bool=_preparing
 _atmosphere.restore(self)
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
  preload("res://party/round_resources.gd").restore(r,d.get("round_resources",{}))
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
 if main and main.has_method("sync_party_world"): main.sync_party_world()
 projectiles.clear()
 stations.clear()
 rings.clear()
 if is_instance_valid(_world): _world.queue_free()
 _world = null
 if _label: _label.text = ""
 for decoration in [_result_card,_result_title,_result_accent,_play_card,_play_title,_play_goal,_play_clock,_play_controls]:
  if is_instance_valid(decoration): decoration.visible=false
 if not prepared and _authority() and multiplayer.has_multiplayer_peer(): receive_state.rpc(state,scores)
 _restore_prepared_controls()

func venue_center() -> Vector2:
 var at: Array=state.get("venue",{}).get("at",[-950,64,-455])
 return Vector2(float(at[0]),float(at[2]))

func venue_floor() -> float:
 return float(state.get("venue",{}).get("at",[-950,64,-455])[1])

func venue_name() -> String:
 return str(state.get("venue",{}).get("name","Unity Park"))

func venue_gravity() -> float:
 return .38 if state.get("venue",{}).get("theme","")=="moon" else 1.0

func bumper_origin() -> Vector3:
 return Vector3(venue_center().x,venue_floor()+.525,venue_center().y) if state.has("venue") else TOWER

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
 if kind=="greenville_race":
  if _greenville_racing==null: _greenville_racing=load(RACING_PATH).new(self)
  return _greenville_racing
 if kind in ["trail_sprint","market_relay"]:
  if _greenville_events==null: _greenville_events=load("res://party/greenville_events.gd").new(self)
  return _greenville_events
 if kind in ["hot_potato","delivery_disaster","cart_race"]:
  if _mayhem_games==null: _mayhem_games=load("res://party/mayhem_games.gd").new(self)
  return _mayhem_games
 if kind=="shootout":
  if _ground_shootout==null: _ground_shootout=load("res://party/ground_shootout.gd").new(self)
  return _ground_shootout
 if kind in ["baseball","platform_climb"]:
  if _arcade_games==null: _arcade_games=load("res://party/arcade_games.gd").new(self)
  return _arcade_games
 if kind=="rabbit_rally":
  if _rally==null: _rally=load("res://party/rabbit_rally.gd").new(self)
  return _rally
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

func _bumper_game() -> RefCounted:
 if _bumper_hazards==null: _bumper_hazards=load("res://party/bumper_games.gd").new(self)
 return _bumper_hazards

func _spawn(id: String, index: int) -> Vector3:
 var module:=_game_module()
 if module: return module.spawn(id,index)
 if state.kind == "bumper":
  return _bumper_game().spawn(index)
 if state.kind == "shootout":
  return _ground(SHOOTOUT_CENTER+Vector2(cos(index*TAU/maxi(2,state.roster.size())),sin(index*TAU/maxi(2,state.roster.size())))*(SHOOTOUT_RADIUS*0.55))
 var at := _race_ground(COURSES[state.course].points[0])
 var next: Vector3=_race_ground(COURSES[state.course].points[1])
 var forward: Vector3=(next-at).normalized()
 var side: Vector3=forward.cross(Vector3.UP).normalized()
 return at-forward*(7+floorf(index/3.0)*3)+side*((index%3-1)*2.0)

func _release_waiting(id: String):
 var saved: Dictionary=_waiting.get(id,{})
 if saved.is_empty(): return
 var rider: Node=saved.ref.get_ref()
 if is_instance_valid(rider):
  rider.collision_layer=saved.layer;rider.collision_mask=saved.mask;rider.visible=saved.visible
  rider.party_locked=saved.locked;rider.party_stats=saved.stats.duplicate(true);rider.global_position=saved.position;rider.velocity=saved.velocity;rider.speed=float(saved.speed)
  rider.remove_meta("party_waiting");rider._cam_fresh=true
 _waiting.erase(id)

func _hold_waiting(id: String,rider: Node3D,riders: Dictionary):
 if _waiting.has(id) and _waiting[id].ref.get_ref()!=rider: _release_waiting(id)
 if not _waiting.has(id):
  _waiting[id]={"ref":weakref(rider),"layer":int(rider.collision_layer),"mask":int(rider.collision_mask),"visible":rider.visible,"locked":bool(rider.party_locked),"stats":rider.party_stats.duplicate(true),"position":rider.global_position,"velocity":rider.velocity,"speed":float(rider.speed)}
 rider.set_meta("party_waiting",true);rider.party_locked=true;rider.party_stats={"speed":0.0,"stationary":true,"hops":0};rider.collision_layer=0;rider.collision_mask=0;rider.visible=false;rider.velocity=Vector3.ZERO;rider.speed=0.0
 for active_id in state.get("roster",{}):
  var target: Node3D=riders.get(active_id)
  if is_instance_valid(target) and target.global_position.is_finite():
   rider.global_position=target.global_position+Vector3.UP*2.5;break
 if _authority() and id not in state.get("spectators",[]): state.spectators.append(id)

func _prepare():
 var began:=Time.get_ticks_usec()
 _prepare_players()
 PerfTelemetry.add(&"party_prepare",Time.get_ticks_usec()-began)

func _prepare_players():
 _sync_streaming()
 if main and main.has_method("sync_party_world"): main.sync_party_world()
 _atmosphere.sync(self)
 toybox()
 moments()
 var riders := _riders()
 for id in riders:
  if state.get("roster",{}).has(id): _release_waiting(str(id))
  else: _hold_waiting(str(id),riders[id],riders)
 for id in _waiting.keys():
  if not riders.has(id): _release_waiting(str(id))
 var module = _game_module()
 var i := 0
 for id in state.roster:
  var r: Node = riders.get(id)
  if r == null: i += 1; continue
  if participants.has(id) and participants[id].ref.get_ref()!=r:
   participants.erase(id)
  if not participants.has(id):
   participants[id] = {"ref":weakref(r),"mode":r.mode,"allowed":r.allowed.duplicate(),"hops":r.air_hops_max,"speed_mult":r.speed_mult,"gear_speed":r.gear_speed,"gear_jump":r.gear_jump,"pos":r.global_position,"appearance":r.get("appearance").duplicate(true) if r.get("appearance") is Dictionary else null,"free_play":r.get("free_play"),"fuel":r.get("fuel"),"stage":-1,"collision_layer":int(r.collision_layer),"collision_mask":int(r.collision_mask),"round_resources":preload("res://party/round_resources.gd").capture(r)}
  if int(participants[id].get("stage",-1))!=int(state.round):
   participants[id].stage=state.round
   preload("res://party/round_resources.gd").begin(r)
   if r.get("free_play") is bool: r.free_play=false
   if r.get("appearance") is Dictionary and state.roster[id].get("appearance") is Dictionary:
    r.appearance=state.roster[id].appearance.duplicate(true)
   if r.is_multiplayer_authority():
    r.mode = "walk" if state.kind=="shootout" else preload("res://party/vehicle_rules.gd").choices(str(state.kind),str(state.roster[id].tuning.vehicle)).back()
    r.allowed = [r.mode]
    r.global_position = _spawn(id,i)
    if state.kind == "race":
     var next: Vector3 = _race_ground(COURSES[state.course].points[0])
     r.rotation.y = atan2(-(next.x-r.global_position.x),-(next.z-r.global_position.z))
    elif state.kind=="shootout":
     r.rotation.y=-PI/2 if team_of(id)==0 else PI/2
    elif state.kind=="greenville_race" and module:
     var forward: Vector3=module.forward_at(0.0)
     r.rotation.y=atan2(-forward.x,-forward.z)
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
  if state.kind=="shootout" and module==null: _shootout_stats(r)
  if module: module.prepare_rider(r,state.roster[id])
  if state.kind in CORE and r.get("free_play") is bool: r.free_play=true
  preload("res://party/vehicle_rules.gd").configure(r,str(state.kind),str(state.roster[id].tuning.vehicle))
  if r.is_multiplayer_authority() and r.mode not in r.allowed: r.mode=r.allowed.back()
  r.party_locked = state.phase != "playing" or bool(state.get("circuit_paused",false)) or bool(state.roster[id].eliminated)
  if state.kind=="greenville_race" and float(state.roster[id].get("finish",-1))>=0:
   r.party_locked=true;r.collision_layer=0 # Finishers cannot obstruct the line for racers still competing.
  if state.kind=="baseball" and module and module.has_method("phase_info"):
   var info: Dictionary=module.phase_info(id)
   if info.get("target_phase","") in ["flight","landed"] or info.get("phase","") in ["flight","result","complete"]: r.party_locked=true
  if state.kind=="bumper": r.collision_layer=0 if state.roster[id].eliminated else int(participants[id].get("collision_layer",r.collision_layer))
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
 if state.kind=="bumper": _bumper_game().sync_visuals()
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
 m.material_override = load("res://party/arena_art.gd").mat("foam" if mesh is BoxMesh else "metal",color) if mesh is BoxMesh or mesh is CylinderMesh else mat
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
 var venue=load("res://party/venues.gd").new()
 venue.party=self
 _world.add_child(venue)
 venue.build()
 var module:=_game_module()
 if module:
  module.build_world()
  if state.kind not in CIRCUIT: _add_springs(module)
  return
 if state.kind == "race":
  var pts: Array = COURSES[state.course].points
  for i in pts.size():
   var at := _race_ground(pts[i])
   rings.append(at)
   if state.config.get("items",true) and i>0 and i<pts.size()-1: _station(_race_ground(pts[i]+Vector2(1.65,0)),"gift","Picnic surprise")
  var route=load("res://party/route_visuals.gd").new()
  route.build(self,rings,false,_spawn("",0),RACE_RING_LIFT)
 elif state.kind == "bumper":
  _bumper_game().build_world()
 else:
  var origin := SHOOTOUT_CENTER
  for i in 6:
   var at := _ground(origin+Vector2(cos(i*TAU/6),sin(i*TAU/6))*(SHOOTOUT_RADIUS*0.72))
   var foam_only: bool=state.config.get("twist","standard")=="foam_only"
   _station(at,"foam" if foam_only else ["foam","paint","pickleball"][i%3],"%s station" % ("Foam" if foam_only else ["Foam","Paint","Pickleball"][i%3]))
   _station(_ground(origin+Vector2(cos((i+0.5)*TAU/6),sin((i+0.5)*TAU/6))*(SHOOTOUT_RADIUS*0.91)),"ride","Your chosen ride")

func _add_springs(module: RefCounted):
 var points: Array=[]
 var power:=12.0
 if state.kind in ["hot_potato","delivery_disaster"]:
  for side in [-1,1]: points.append(Vector3(venue_center().x+side*20,venue_floor()+.25,venue_center().y))
 elif state.kind=="soccer":
  for side in [-1,1]: points.append(_ground(venue_center()+Vector2(0,side*12))-Vector3.UP*.95)
 elif state.kind=="cart_race":
  var road: Array=module.cart_points()
  for i in [1,3,5]: points.append(road[i]+Vector3(5,.2,0))
  power=9.5
 for i in points.size():
  var pad=load("res://party/spring_pad.gd").new()
  _world.add_child(pad)
  pad.setup(self,points[i],COLORS[i%COLORS.size()],power)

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
 if _preparing: return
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
 toybox().receive_snapshot()
 _ensure_bots().receive(state)
 scores = totals.duplicate(true)
 _prepare()
 if state.get("phase","")=="results" and not is_instance_valid(_results_controls) and DisplayServer.get_name()!="headless": _show_result_controls()

func _publish():
 _prepare()
 if _preparing:
  _hold_prepared_controls()
  return
 if _authority() and is_instance_valid(_bots): state.bot_poses=_bots.poses()
 if multiplayer.has_multiplayer_peer(): receive_state.rpc(state,scores)

func _disconnected(peer: int):
 # ENet finishes removing its channels after the signal; publish on the next idle pass.
 _remove_rider.call_deferred(str(peer))

func _remove_rider(id: String):
 # A departure while materials are being drawn cannot award a hidden forfeit.
 # Keep the staged scene alive until Main's safe handoff/cancel point.
 if _preparing:
  if state.get("roster",{}).has(id): _prepared_valid=false
  return
 if id.is_valid_int() and id!="1": _profile_choices.erase(id);_profile_at.erase(id)
 if not state.is_empty() and _authority():
  state.roster.erase(id)
  state.get("votes",{}).erase(id)
  state.get("spectators",[]).erase(id)
  state.get("ranking",[]).erase(id)
  state.get("cup_ranking",[]).erase(id)
  projectiles=projectiles.filter(func(p): return p.owner!=id)
  if state.roster.is_empty(): stop_round(); return
  if state.kind in CORE and active() and state.get("starting_teams",[0,0]).all(func(count): return count>0):
   var teams: Array=[0,0]
   for row in state.roster.values(): teams[int(row.team)]+=1
   if 0 in teams:
    state.forfeit_winner=0 if int(teams[0])>0 else 1
    _finish()
    return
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
 if state.kind not in CIRCUIT and state.kind not in FAIRGROUND and state.kind not in ["manhunt","crown_chase","bulldog","jetpack_race","jetpack_battle","baseball","platform_climb","hot_potato","delivery_disaster","cart_race","trail_sprint","market_relay","soccer"]:
  cfg=preload("res://party/vehicle_rules.gd").drive(base,LOADOUTS[state.roster[_id(r)].tuning.build],LOADOUTS.balanced)
 for key in ["speed","accel","turn"]: m[key] = cfg.get(key,base[key])
 if state.kind=="rabbit_rally": m.speed*=1.18
 var d: Dictionary = state.roster[_id(r)]
 m.speed *= 2.2 if float(d.get("rocket",0))>0 else 1.35 if float(d.boost)>0 else (0.72 if float(d.slow)>0 else 1.0)
 if float(d.get("rocket",0))>0:
  m.speed=minf(m.speed,38.0) # retain checkpoint sweep headroom for jumping
  m.accel*=2.4
 return m

func rider_action(r: Node, action: String):
 if _preparing: return
 if not active() or state.phase != "playing" or state.get("circuit_paused",false): return
 var id := _id(r)
 var aim: Vector3=-r.cam.global_basis.z if is_instance_valid(r.get("cam")) else -r.global_basis.z
 if state.kind=="shootout":
  # The local target bracket and the transmitted shot use the same query.
  # The host still simulates the projectile and resolves physical contacts.
  aim=_game_module().local_aim_solution(r).aim
  aim=aim.normalized() if aim.is_finite() and aim.length_squared()>.0001 else Vector3.FORWARD
 if state.kind=="baseball" and action=="use":aim=_game_module().baseball().local_aim(r)
 if _authority():
  r.set_meta("party_shot_aim",aim)
  _action(id,action)
  r.remove_meta("party_shot_aim")
 elif state.kind=="baseball" and action=="use" and id==str(multiplayer.get_unique_id()):
  var estimated_elapsed: float=_game_module().visual_time()
  var swing: Node=r.get_node_or_null("PartyBatSwing")
  if swing and swing.has_method("predict_swing"):swing.predict_swing(estimated_elapsed)
  batting_swing_up.rpc_id(1,int(state.round),estimated_elapsed,aim)
 else: round_action_up.rpc_id(1,id,action,int(state.round),aim)

@rpc("any_peer","call_remote","reliable")
func round_action_up(id: String,action: String,round_id: int,aim: Vector3):
 if not _authority() or round_id!=int(state.get("round",-1)) or action not in ["use","use_release","use_cancel","interact","dive","rescue"] or not aim.is_finite() or aim.length_squared()<.8 or aim.length_squared()>1.2: return
 if action in ["use_release","use_cancel"] and state.get("kind","")!="soccer":return
 var rider: Node=_riders().get(id)
 if not is_instance_valid(rider) or rider.get_multiplayer_authority()!=multiplayer.get_remote_sender_id(): return
 if action=="use_cancel":
  _game_module().cancel_charges(id)
  return
 rider.set_meta("party_shot_aim",aim.normalized())
 _action(id,action)
 rider.remove_meta("party_shot_aim")

@rpc("any_peer","call_remote","reliable")
func batting_swing_up(round_id: int, estimated_elapsed: float,aim:=Vector3.FORWARD):
 if not _authority() or state.get("kind","")!="baseball" or int(state.get("round",-1))!=round_id or not is_finite(estimated_elapsed) or not aim.is_finite() or aim.length_squared()<.8 or aim.length_squared()>1.2: return
 var id:=str(multiplayer.get_remote_sender_id())
 var rider: Node=_riders().get(id)
 if not is_instance_valid(rider) or not state.roster.has(id) or rider.get_multiplayer_authority()!=multiplayer.get_remote_sender_id(): return
 # Compensate only a short receipt/input delay, never an arbitrary prior pitch.
 rider.set_meta("party_batting_at",clampf(estimated_elapsed,float(state.elapsed)-.35,float(state.elapsed)+.08))
 rider.set_meta("party_shot_aim",aim.normalized())
 _action(id,"use")
 rider.remove_meta("party_batting_at")
 rider.remove_meta("party_shot_aim")

@rpc("any_peer","call_remote","unreliable_ordered",2)
func batting_shaft_up(round_id: int,heat: int,seq: int,phase_name: String,at: float,base: Vector3,tip: Vector3,root_at: Vector3,previous_at: float):
 if not _authority() or state.get("kind","")!="baseball" or int(state.get("round",-1))!=round_id:return
 _game_module().baseball().receive_owned_shaft(multiplayer.get_remote_sender_id(),round_id,heat,seq,phase_name,at,base,tip,root_at,previous_at)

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
 if _preparing: return
 if not active() or state.phase != "playing" or state.get("circuit_paused",false) or get_tree().paused or not state.roster.has(id): return
 var r: Node = _riders().get(id)
 if r == null: return
 var d: Dictionary = state.roster[id]
 if action=="use_release" and state.kind!="soccer":return
 if action=="dive" and state.kind=="baseball": return
 if d.eliminated: return
 if action=="dive" and r.mode=="walk" and state.kind!="baseball":
  if state.kind in ["crown_chase","manhunt"]: _game_module().action(id,"use")
  elif _clock>=float(d.get("dive_ready",0)):
   d.dive_ready=_clock+1.6
   var forward: Vector3=-r.global_basis.z
   _effect(id,"dive",Vector3.ZERO,Vector2(forward.x,forward.z)*10)
  return
 if action=="interact" and state.kind in ["soccer","baseball"]: return
 if action=="interact" and state.kind not in ["hot_potato","delivery_disaster","cart_race","trail_sprint","market_relay","platform_climb","shootout","greenville_race"]:
  if toybox().action(id,"interact",r.get_meta("party_shot_aim",-r.global_basis.z)): return
  if state.kind in ["crown_chase","soccer","platform_climb","baseball"]: return
 var module:=_game_module()
 if module:
  module.action(id,action)
  return
 if state.kind=="bumper":
  _bumper_game().action(id,action)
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
  use_race_item(id)

func use_race_item(id: String):
 var d: Dictionary=state.roster[id]
 var r: Node3D=_riders().get(id)
 if not is_instance_valid(r) or d.item=="" or not state.config.get("items",true) or _clock<float(d.ready): return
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
 if state.kind not in ["race","rabbit_rally"] or not state.config.get("items",true): return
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
 if _preparing: return
 apply_effect(id,kind,at,push,extra)
 if multiplayer.has_multiplayer_peer(): apply_effect.rpc(id,kind,at,push,extra)

@rpc("authority","call_remote","reliable")
func apply_effect(id: String, kind: String, at: Vector3, push: Vector2, extra: String):
 var r: Node = _riders().get(id)
 if r==null: return
 if state.get("kind","")=="platform_climb":
  if kind=="bounce_fall":
   preload("res://party/bounce_impact.gd").fall(r,push)
   return
  if kind in ["rescue","respawn"]:preload("res://party/bounce_impact.gd").clear_fall(r)
 if kind=="bounce_bump" and r.has_method("party_bump"):
  r.party_bump(push,clampf(float(extra),0,8))
  return
 if kind in ["bonk","hit","foam_tag"]:
  var vertical: float=r.velocity.y
  preload("res://party/bonks.gd").apply(r,push)
  if kind=="foam_tag":
   var pose: Node=r.get_node_or_null("PartyBonkPose")
   if pose:pose.duration=.28
   if r.is_multiplayer_authority():
    r.knock_t=minf(float(r.knock_t),.2);r._knock_vel*=.3;r.velocity.y=maxf(vertical,r.velocity.y)
  elif state.get("kind","")=="baseball":
   var pose: Node=r.get_node_or_null("PartyBonkPose")
   if pose:pose.duration=.55
   if r.is_multiplayer_authority():
    r.knock_t=minf(float(r.knock_t),.55);r._knock_vel*=.55;r.velocity.y=maxf(vertical,r.velocity.y)
  elif state.get("kind","")=="platform_climb":
   var pose: Node=r.get_node_or_null("PartyBonkPose")
   if pose: pose.duration=.45
   if r.is_multiplayer_authority():
    r.knock_t=minf(float(r.knock_t),.42);r._knock_vel*=.4;r.velocity.y=maxf(vertical,r.velocity.y)
 if kind=="dive" and r.has_method("dive"): r.dive(push)
 if not r.is_multiplayer_authority(): return
 match kind:
  "rescue", "respawn":
   if state.get("kind","")=="platform_climb" and r.has_method("reset_party_bounce"):r.reset_party_bounce()
   r.global_position = at
   r.velocity = Vector3.ZERO
   r.speed = 0
   r.knock_t = 0
   r._cam_fresh = true
   if state.get("kind","")=="greenville_race":
    if extra.is_valid_float() and is_finite(float(extra)): r.rotation.y=float(extra)
    r.speed=clampf(push.length(),0,14)
    r.velocity=Vector3(push.x,0,push.y)
  "vehicle":
   if extra not in preload("res://party/vehicle_rules.gd").choices(str(state.kind),str(state.roster[id].tuning.vehicle)): return
   r.mode = extra
   if state.get("kind","")=="shootout": _shootout_stats(r)
  "trampoline":
   if r.has_method("trampoline_bounce"):r.trampoline_bounce(clampf(float(extra),0.0,32.0))
   else:
    r.velocity.y=clampf(float(extra),0.0,32.0)
    r.air_hops_used=0;r._jump_buf=0.0;r._jumped=true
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
 # Original soft darts have an obvious bright tip and tail. Cosmetic recoil is
 # resolved locally from the authoritative muzzle event, including remote riders.
 var nearest: Node3D
 var best:=9.0
 for actor: Node3D in _riders().values():
  var distance:=actor.global_position.distance_squared_to(at-Vector3.UP)
  if distance<best: nearest=actor;best=distance
 if sound: sound.shot(at,weapon,nearest in main.local_riders() if main and nearest else false)
 if nearest:
  var toy:=nearest.get_node_or_null("PartyToy")
  if toy and toy.has_method("fire"): toy.fire(dir)
 var root:=Node3D.new();root.position=at;_world.add_child(root)
 if dir.length_squared()>.1: root.quaternion=Quaternion(Vector3.FORWARD,dir.normalized())
 if weapon=="foam":
  var dart:=CapsuleMesh.new();dart.radius=.09;dart.height=.52;dart.radial_segments=8;dart.rings=2
  var body:=_mesh(dart,Vector3.ZERO,Color("ffe6a7"),root);body.rotation.x=PI/2
  var tip:=SphereMesh.new();tip.radius=.145;tip.height=.29;tip.radial_segments=8;tip.rings=4
  _mesh(tip,Vector3(0,0,-.23),Color("ff9138"),root)
 else:
  var sphere:=SphereMesh.new();sphere.radius=.20 if weapon!="pickleball" else .30;sphere.height=sphere.radius*2
  _mesh(sphere,Vector3.ZERO,Color("df70b2") if weapon=="paint" else Color("e8c547"),root)
 var tween:=_world.create_tween()
 var speed:=float(WEAPONS.get(weapon,WEAPONS.foam).speed);var flight:=1.95 if state.get("kind","")=="shootout" else 1.5
 var endpoint:=at+dir*speed*flight
 if state.get("kind","")=="shootout":
  var exclusions: Array[RID]=[]
  for rider: Node3D in _riders().values():
   if rider is CollisionObject3D:exclusions.append(rider.get_rid())
  var wall:=get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(at,endpoint,1,exclusions))
  if not wall.is_empty():endpoint=wall.position;flight=maxf(.01,at.distance_to(endpoint)/speed)
 tween.tween_property(root,"position",endpoint,flight)
 tween.tween_callback(root.queue_free)

func _physics_process(dt: float):
 var began:=Time.get_ticks_usec()
 _competition_tick(dt)
 PerfTelemetry.add(&"party_tick",Time.get_ticks_usec()-began)

func _competition_tick(dt: float):
 if _preparing:
  _hold_prepared_controls()
  return
 if _authority() and not state.is_empty() and bool(state.get("circuit_paused",false))!=get_tree().paused:
  state.circuit_paused=get_tree().paused
  if get_tree().paused and state.get("kind","")=="soccer":_game_module().cancel_charges()
  _publish()
 # A guest's own menu does not pause the host. Cancel just that seat's held
 # shot on entry so a menu cannot accidentally release a full-power kick.
 var suspended: bool=state.get("kind","")=="soccer" and (get_tree().paused or ControllerUI.blocks_gameplay())
 if suspended and not _sports_input_suspended and state.get("kind","")=="soccer" and main:
  for rider in main.local_riders():
   var id:=_id(rider)
   if _authority():_game_module().cancel_charges(id)
   elif multiplayer.has_multiplayer_peer():round_action_up.rpc_id(1,id,"use_cancel",int(state.round),Vector3.FORWARD)
 _sports_input_suspended=suspended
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
  if state.get("phase","")=="playing":moments().tick(dt,_riders())
  toybox().tick(dt,_riders())
  if module: module.tick(dt,_riders())
  _observe_replay()
  return
 if state.phase=="results":
  toybox().tick(dt,_riders())
  _observe_replay()
  if state.get("cup_complete",false):
   _sync_state(dt)
   return
  state.next_in=maxf(0,float(state.next_in)-dt)
  if state.next_in<=0:
   advance_stage("automatic")
   return
  _sync_state(dt)
  return
 if not active(): return
 if state.phase == "countdown":
  toybox().tick(dt,_riders())
  state.countdown = maxf(0,float(state.countdown)-dt)
  if state.countdown<=0:
   state.phase = "playing"
   _publish()
   PerfTelemetry.log_line("PARTY controls_ready at_ms=%d kind=%s round=%d local_seats=%d warmup=%s" % [Time.get_ticks_msec(),state.kind,int(state.round),main.local_riders().size() if main else 0,bool(state.config.get("warmup",false))])
  _sync_state(dt)
  return
 state.elapsed += dt
 state.remaining = maxf(0,float(state.remaining)-dt)
 if state.config.get("warmup",false):state.remaining=maxf(60,state.remaining)
 var riders := _riders()
 toybox().tick(dt,riders)
 if not state.config.get("warmup",false):moments().tick(dt,riders)
 _rocket_tick(riders)
 _weapon_pickup_tick(riders,dt)
 if module:
  var began:=Time.get_ticks_usec()
  module.tick(dt,riders)
  PerfTelemetry.add(&"party_game",Time.get_ticks_usec()-began)
 if state.kind in CORE: state.event_metrics=_event_metrics()
 for id in state.roster:
  var d: Dictionary = state.roster[id]
  for key in ["shield","boost","slow","rocket"]: d[key] = maxf(0,float(d.get(key,0))-dt)
  var r: Node3D = riders.get(id)
  if r==null or d.eliminated or module: continue
  if state.kind == "race": _race_tick(id,r,d,dt)
  elif state.kind == "bumper":
   if not r.global_position.is_finite() or r.global_position.y<bumper_origin().y-1.6 or Vector2(r.global_position.x-bumper_origin().x,r.global_position.z-bumper_origin().z).length()>BUMPER_RADIUS+1.5:
    d.eliminated = true
    r.collision_layer=0
    d.finish = state.elapsed
    _effect(id,"respawn",bumper_origin()+Vector3(0,5,0),Vector2.ZERO)
  else:
   if Vector2(r.global_position.x,r.global_position.z).distance_to(SHOOTOUT_CENTER)>SHOOTOUT_RADIUS+10.0:
    _respawn(id)
 if state.kind not in FAIRGROUND and state.kind not in ["bumper","manhunt","crown_chase","bulldog","baseball","platform_climb"]: _bonk_tick(riders,dt)
 if state.kind == "bumper":
  _bumper_game().tick(dt,riders)
  _bumper_tick(riders)
 if state.kind == "shootout" and module==null: _projectile_tick(dt,riders)
 if state.remaining<=0 or (module and module.finished()) or (state.kind=="bumper" and _bumper_game().finished()) or (state.kind=="race" and race_complete()):
  _finish()
 _sync_state(dt)

func race_complete() -> bool:
 var rows: Array = state.roster.values()
 if not rows.any(func(row): return float(row.finish)>=0): return false
 if not state.get("finish_sprint",false):
  state.finish_sprint=true
  state.remaining=minf(float(state.remaining),20.0)
 return rows.all(func(row): return float(row.finish)>=0)

func _bonk_tick(riders: Dictionary,dt: float):
 if state.get("kind","") in CIRCUIT: return
 for event in _bonks.contacts(riders,dt):
  if not state.roster.has(event.target) or not state.roster.has(event.attacker): continue
  var target: Dictionary=state.roster[event.target]
  var source: Dictionary=state.roster[event.attacker]
  if target.eliminated or source.eliminated or float(target.shield)>0: continue
  if state.kind in ["ctf","soccer"] and target.get("team",0)==source.get("team",0): continue
  record_fun(str(event.attacker),"prop_hit")
  _effect(event.target,"bonk",Vector3.ZERO,event.push)
  target.shield=1.5
  if state.kind in ["shootout","jetpack_battle"]: source.points+=1

func _sync_state(dt: float):
 if _preparing: return
 _sync -= dt
 if _sync<=0:
  _sync=0.2
  if multiplayer.has_multiplayer_peer():
   if is_instance_valid(_bots): state.bot_poses=_bots.poses()
   receive_state.rpc(state,scores)

func advance_stage(source: String="manual") -> bool:
 if not _authority() or state.get("phase","")!="results" or state.get("cup_complete",false): return false
 _playtest_choice("next_"+source)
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
   var a_ram: bool=float(da.get("ram_until",0))>float(state.elapsed)
   var b_ram: bool=float(db.get("ram_until",0))>float(state.elapsed)
   _effect(ids[i],"hit",Vector3.ZERO,-push*force*(1.5 if b_ram else 1.0)*(.6 if a_ram else 1.0))
   _effect(ids[j],"hit",Vector3.ZERO,push*force*(1.5 if a_ram else 1.0)*(.6 if b_ram else 1.0))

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
  var contact:="";var first:=INF
  for id: String in state.roster:
   if id==p.owner or not riders.has(id) or state.roster[id].shield>0 or state.roster[id].get("eliminated",false): continue
   if state.kind in ["shootout","platform_climb"] and team_of(id)==team_of(str(p.owner)): continue
   var target: Vector3 = riders[id].global_position+Vector3.UP
   var seg: Vector3 = p.at-before
   var t := clampf((target-before).dot(seg)/maxf(seg.length_squared(),0.001),0,1)
   if target.distance_to(before+seg*t)>1.0: continue
   if t<first:contact=id;first=t
  if contact!="":
   var id:=contact
   if state.kind=="shootout":_game_module().award_tag(str(p.owner),id)
   elif state.kind=="platform_climb":_game_module().award(str(p.owner),bool(p.get("airborne",false)),"tag")
   else:state.roster[p.owner].points+=1
   state.roster[id].hits += 1
   state.roster[id].shield = 1.6 if state.kind=="shootout" else 1.1 if state.kind=="platform_climb" else 2.3
   var push: Vector2 = Vector2(p.vel.x,p.vel.z).normalized()*(4.0 if state.kind=="shootout" else float(WEAPONS[p.weapon].push))
   _effect(id,"foam_tag" if state.kind=="shootout" else "hit",Vector3.ZERO,push)
   p.life=0
  if p.life<=0: projectiles.erase(p)

func _ahead(a: String, b: String) -> bool:
 if state.get("kind","") in CORE:
  var metrics: Array=state.get("event_metrics",[0,0])
  return float(metrics[team_of(a)])>float(metrics[team_of(b)])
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
 if state.get("kind","") in CORE:
  var rows:=_result_ranking()
  if index>=rows.size(): return 1
  var values: Array=CUP.totals(state.cup) if state.get("cup_complete",false) else state.get("event_metrics",[0,0])
  return 1 if float(values[team_of(str(rows[index]))])>=float(values[1-team_of(str(rows[index]))]) else 2
 if not state.get("cup_complete",false):
  if state.get("kind","")=="greenville_race":return _game_module()._place(str(_result_ranking()[index]))
  return _place(index)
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
 if not identity.is_empty():
  var label: String=str(identity.text)
  var clean_name:=rider_name.trim_suffix(" · CPU")
  if label==clean_name:return clean_name+(" · CPU" if state.roster.get(id,{}).get("bot",false) else "")
  if clean_name.begins_with("Player "):return label
  return "%s · %s" % [label,clean_name]
 return rider_name

func result_headline() -> String:
 if state.get("kind","") in CORE:
  var values: Array=CUP.totals(state.cup) if state.get("cup_complete",false) else state.get("event_metrics",[0,0])
  if is_equal_approx(float(values[0]),float(values[1])): return "Party Games · Shared champions" if state.get("cup_complete",false) else "Event tied"
  var name: String="Blue" if float(values[0])>float(values[1]) else "Gold"
  return name+" wins Party Games!" if state.get("cup_complete",false) else name+" wins · "+STAGE_NAMES[state.kind]
 if state.get("kind","") in ["ctf","soccer"] and not state.get("cup_complete",false):
  var goals: Array=state.get("team_game",{}).get("scores",[0,0])
  return "Team tie · %d – %d" % goals if goals[0]==goals[1] else "%s team wins · %d – %d" % ["Blue" if goals[0]>goals[1] else "Gold",goals[0],goals[1]]
 var ranked:=_result_ranking()
 if ranked.is_empty(): return "No riders finished"
 var winners: Array=[]
 for i in ranked.size():
  if _result_place(i)>1: break
  winners.append(participant_name(str(ranked[i])))
 if state.get("cup_complete",false): return "%s · Greenville Cup champion!" % winners[0] if winners.size()==1 else "Greenville Cup tie · %d champions" % winners.size()
 return "%s wins!" % winners[0] if winners.size()==1 else "Tie · %d riders" % winners.size()

func stage_goal(compact := false) -> String:
 if state.kind=="manhunt" and _game_module().pursuit_mode():return "Reach lit refuges · Tag runners · Take turns hunting"
 if state.kind=="shootout":return STAGE_GOALS.shootout
 if compact:
  return "First to %d tags wins" % int(state.config.score_target) if state.kind in ["shootout","jetpack_battle"] else "Rings in order · First finisher wins" if state.kind=="race" else STAGE_GOALS[state.kind]
 return STAGE_GOALS[state.kind] % int(state.config.score_target) if state.kind in ["shootout","jetpack_battle"] else STAGE_GOALS[state.kind]

func _finish():
 if not _authority() or not active(): return
 if state.config.get("warmup",false):
  start_round(str(state.kind),str(state.course),state.config.duplicate(true))
  return
 if state.kind in CORE:
  state.event_metrics=_event_metrics()
  if state.has("forfeit_winner"): state.event_metrics=[1.0,0.0] if int(state.forfeit_winner)==0 else [0.0,1.0]
  state.cup=CUP.award(state.cup,str(state.stage_number)+":"+str(state.kind),state.event_metrics)
 moments().observe_events()
 state.phase="results"
 state.fun_awards=[]
 state.replay={}
 toybox().tick(0,_riders())
 state.next_in=RESULTS_SECONDS
 state.next_kind=state.kind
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
 if state.kind=="greenville_race":
  var awards: Dictionary=_game_module().series_awards(ranked,state.roster)
  for id in awards: scores[id]=int(scores.get(id,0))+int(awards[id])
  if state.has("race_series"):
   state.race_series.events.append({"course":state.course,"name":state.get("racing",{}).get("name",state.course),"ranking":ranked.duplicate(),"points":awards.duplicate()})
   state.race_series.totals=scores.duplicate()
 elif state.kind not in CORE:
  for i in ranked.size(): scores[ranked[i]]=int(scores.get(ranked[i],0))+maxi(1,ranked.size()-_place(i)+1)
 if int(state.config.get("circuit_rounds",0))>0 and int(state.stage_number)>=int(state.config.circuit_rounds):
  state.cup_complete=true
  state.vote_open=false
  state.next_in=0.0
  var podium: Array=state.roster.keys()
  if state.kind=="greenville_race": podium.sort_custom(func(a,b):return int(scores.get(a,0))>int(scores.get(b,0)))
  else: podium.sort_custom(func(a,b): return int(CUP.totals(state.cup)[team_of(a)])>int(CUP.totals(state.cup)[team_of(b)]))
  state.cup_ranking=podium
 _publish()
 _hud_text()
 if DisplayServer.get_name()!="headless": _show_result_controls()
 _observe_replay()

func fire_prompt() -> String:
 var prompts = load("res://ui/input_prompts.gd")
 return ("Tap Item" if state.get("kind","")=="race" else "Tap Fire") if prompts.device()=="touch" else "Left click or "+prompts.key("gear") if prompts.device()=="kb" else prompts.action("gear")

func pickup_prompt() -> String:
 return load("res://ui/input_prompts.gd").action("use")

func rider_status(rider: Node) -> String:
 var id:=_id(rider)
 var d: Dictionary=state.get("roster",{}).get(id,{})
 if d.is_empty(): return "Spectating"
 if state.kind in FAIRGROUND or state.kind in ["manhunt","crown_chase","bulldog","baseball","platform_climb","shootout","rabbit_rally","jetpack_race","hot_potato","delivery_disaster","cart_race","trail_sprint","market_relay","greenville_race"]: return _game_module().status(id)
 if state.kind=="race":
  var item: String={"tailwind":"Tailwind","bubble":"Bubble","confetti":"Confetti","snack":"Picnic snack"}.get(str(d.item),str(d.item).capitalize()) if d.item!="" else "No item"
  return ("ROCKET! · " if float(d.get("rocket",0))>0 else "")+"%d/%d rings" % [d.ring,rings.size()]+(" · "+item if state.kind=="race" and state.config.get("items",true) else "")
 if state.kind=="bumper": return _bumper_game().status(id)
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
 var touch: bool=load(TOUCH_PATH).wanted()
 var physical_scale:=maxf(0.01,get_viewport().get_final_transform().y.length())
 var key: Array=[main.menus.get_instance_id(),dp,touch,physical_scale]
 if _hud_theme!=null and key==_hud_theme_key: return _hud_theme
 var result: Theme=main.menus.touch_theme(dp) if touch else main.menus.make_theme()
 if touch:
  # Round upward so small physical viewports retain the 14px body-text floor.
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
 _hud_theme=result;_hud_theme_key=key
 return result

func _touch_targets(node: Node, dp: float):
 if not load(TOUCH_PATH).wanted(): return
 if node is BaseButton or node is SpinBox:
  node.custom_minimum_size.y=maxf(node.custom_minimum_size.y,52*dp)
 for child in node.get_children(): _touch_targets(child,dp)

func _metric_text(value: float) -> String:
 return str(roundi(value))

func _event_score_line() -> String:
 var metric: Array=state.get("event_metrics",[0,0])
 if state.kind=="soccer": metric=state.get("team_game",{}).get("scores",metric)
 var unit: String={"trail_sprint":"race points","soccer":"goals","baseball":"points","market_relay":"market points"}.get(str(state.kind),"points")
 return "Blue %s  ·  Gold %s  %s" % [_metric_text(float(metric[0])),_metric_text(float(metric[1])),unit]

func _hud_text():
 if _label==null or state.is_empty(): return
 if state.kind=="greenville_race":
  # The racing dashboard owns this presentation. Do not show/hide legacy
  # controls each physics tick: visibility changes trigger layout work.
  for decoration in [_label,_result_card,_result_title,_result_accent,_play_card,_play_title,_play_goal,_play_clock,_play_controls,_launch_gauge]:
   if is_instance_valid(decoration) and decoration.visible:decoration.hide()
  if state.phase=="results":_layout_result_controls()
  return
 var dp:=_party_dp()
 var results: bool=state.phase=="results"
 if is_instance_valid(_launch_gauge) and results: _launch_gauge.hide()
 for decoration in [_result_card,_result_title,_result_accent]: decoration.visible=results
 for decoration in [_play_card,_play_clock,_play_controls]: decoration.visible=not results
 if results: _play_title.hide();_play_goal.hide()
 var theme:=_party_theme(dp)
 if _label.theme!=theme:
  _label.theme=theme
  _label.add_theme_constant_override("outline_size",0)
  _label.add_theme_color_override("font_color",Color("f4ead8"))
  _label.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
 _label.show()
 if not results:
  _layout_match_hud(dp)
  return
 _hud_match_key.clear()
 var lines: Array=[]
 if state.kind in CORE:
  lines.append(_event_score_line())
  if state.config.get("format","")=="cup":
   var totals: Array=CUP.totals(state.cup)
   lines.append("PARTY GAMES · Blue %d  |  Gold %d" % [int(totals[0]),int(totals[1])])
   for event in state.cup.get("events",[]):
    var kind: String=str(event.id).get_slice(":",1)
    lines.append("%s · %d–%d" % [STAGE_NAMES.get(kind,kind),int(event.points[0]),int(event.points[1])])
   if not state.get("cup_complete",false): lines.append("Next: %s · %ds" % [STAGE_NAMES[state.next_kind],ceili(float(state.next_in))])
   else: lines.append("Win 3 · Tie 1 · Same teams throughout")
  else: lines.append("Practice · Next round in %ds" % ceili(float(state.next_in)))
 else:
  for id in _result_ranking():
   lines.append(participant_name(str(id))+" · "+("%d Cup points" % int(scores.get(id,0)) if state.config.get("format","")=="racing" else rider_status(_riders().get(id))))
  if state.config.get("format","")=="racing":
   lines.push_front("GREENVILLE CUP · RACE %d / 3" % int(state.stage_number))
   if not state.get("cup_complete",false): lines.append("Next: "+str({"unity":"Unity Park","falls":"West End","downtown":"Main Street"}.get(state.get("scheduled_course","unity"),"Greenville"))+" · %ds" % ceili(float(state.next_in)))
 if state.get("circuit_paused",false): lines.append("Host paused · Please wait")
 _label.text="\n".join(lines)
 var view:=get_viewport().get_visible_rect().size
 _label.position=Vector2(32,114)*dp
 _label.size=Vector2(minf(520*dp,view.x-(300*dp if view.x>view.y else 64*dp)),0)
 _label.add_theme_font_size_override("font_size",roundi(18*dp))
 _layout_result_controls()

func _hud_bindings_key(entries: Array) -> Array:
 # InputMap changes immediately on rebind/reset. Inspect its events instead of
 # reopening accessibility preferences for every unchanged hint each frame.
 var key: Array=[preload("res://ui/input_prompts.gd").device()]
 for entry in entries:
  var action: String={"party_fire":"gear","board":"interact"}.get(str(entry[0]),str(entry[0]))
  key.append(action)
  if not InputMap.has_action(action): continue
  for event in InputMap.action_get_events(action): key.append([event.get_instance_id(),event.as_text()])
 return key

func _layout_match_hud(dp: float):
 var area:=local_hud_area()
 var width:=minf(340*dp,maxf(80*dp,area.size.x-20*dp))
 var origin:=area.position+Vector2(10,10)*dp
 var intro: bool=state.phase=="countdown"
 var own: Node=main.me() if main and main.has_method("me") else null
 var info: Dictionary=_game_module().phase_info(_id(own)) if state.kind=="baseball" and own and _game_module().has_method("phase_info") else {}
 var clock: String="WARM UP" if state.config.get("warmup",false) else "START %d" % ceili(state.countdown) if intro else "%ds" % ceili(state.remaining)
 if not intro and not info.is_empty() and info.get("phase","")!="attack": clock="FLIGHT" if info.get("target_phase","")=="flight" else "LANDED" if info.get("target_phase","")=="landed" else "%ds" % ceili(float(info.get("seconds",0)))
 var goal: String=venue_name()+" · "+stage_goal(true)
 if state.config.get("format","") in ["cup","racing"]: goal="%d/%d · " % [int(state.stage_number),int(state.config.get("circuit_rounds",4 if state.config.format=="cup" else 3))]+goal
 var own_status: String=rider_status(own) if own else "Spectating"
 var text: String=("Ready · "+("Blue" if own and team_of(_id(own))==0 else "Gold")) if intro else _event_score_line()+"\n"+own_status if state.kind in CORE else own_status
 if intro and state.kind=="greenville_race": text="Two laps · "+str(preload("res://party/vehicle_rules.gd").race_profile(str(state.roster.get(_id(own),{}).get("tuning",{}).get("vehicle","bike"))).name)
 if not intro and state.kind=="soccer":
  var game: Dictionary=state.get("team_game",{})
  text=_event_score_line()
  if float(game.get("reset",0))>0: text+="\nGOAL · "+str(game.get("notice","Kickoff"))
 if state.get("circuit_paused",false): text="Host paused · Please wait"
 var entries: Array=[]
 match str(state.kind):
  "trail_sprint": entries=[["jump","Hop"],["use","Return to trail"]]
  "soccer": entries=[["party_fire","Tap pass / Hold shot"],["bell","Dive"]]
  "baseball": entries=[["party_fire","Swing"],["jump","Jump"],["use","Return"]]
  "platform_climb": entries=[["jump","Pump / Hop"],["bell","Dive"],["use","Return"]]
  "shootout": entries=[["party_fire","Fire"],["bell","Dive"],["use","Return"]]
  "greenville_race": entries=[["jump","Hop"],["party_fire","Item"],["use","Return to route"]]
  "market_relay": entries=[["use","Pick up / Pass"],["jump","Jump"]]
  "manhunt": entries=[["bell","Dive"],["jump","Jump"],["use","Return"]]
 if intro and state.kind in ["soccer","market_relay"]: entries.append(["bell","Dive"])
 if not is_instance_valid(_launch_gauge):
  _launch_gauge=preload("res://party/launch_gauge.gd").new();_launch_gauge.name="LaunchGauge";_hud.add_child(_launch_gauge)
 _launch_gauge.visible=state.kind=="baseball" and not intro and not state.get("circuit_paused",false) and info.get("phase","") in ["rally","launch","attack"] and info.get("target_phase","") in ["rally","launch","attack"]
 if _launch_gauge.visible:
  var gauge_key: Array=[info.get("phase",""),info.get("power",0),info.get("combo",0),info.get("timing",0),info.get("ball_phase",""),snappedf(float(info.get("angle",0)),.1),snappedf(float(info.get("seconds",0)),.1),info.get("team",0),width,dp]
  if gauge_key!=_hud_gauge_key:
   _hud_gauge_key=gauge_key;_launch_gauge.configure(info,width-18*dp,dp)
  else: _launch_gauge.info=info
 # Clock text, scores and status still update immediately. Geometry and hint
 # layout only change when a visible input changes, including viewport/rebinds.
 var key: Array=[state.get("round",-1),state.kind,intro,dp,area,_label.theme,clock,float(state.remaining)>15,goal,text,entries,_hud_bindings_key(entries),_launch_gauge.visible,_launch_gauge.size,_label.get_minimum_size(),_play_clock.get_minimum_size(),_play_goal.get_minimum_size(),_play_controls.size]
 if key==_hud_match_key: return
 _hud_match_key=key.duplicate(true)
 _play_title.visible=intro;_play_goal.visible=intro
 _play_title.theme=_label.theme;_play_goal.theme=_label.theme;_play_clock.theme=_label.theme
 _play_title.text=_game_copy(state.kind).title
 _play_title.add_theme_font_size_override("font_size",roundi(17*dp))
 _play_clock.text=clock
 _play_clock.add_theme_font_size_override("font_size",roundi(18*dp))
 _play_clock.add_theme_color_override("font_color",Color("f4ce89") if float(state.remaining)>15 else Color("f0a16e"))
 _play_clock.size=Vector2.ZERO
 var clock_width:=_play_clock.get_minimum_size().x
 _play_clock.position=origin+Vector2(width-clock_width-9*dp,8*dp)
 _play_title.position=origin+Vector2(9,8)*dp
 _play_title.size=Vector2(maxf(30*dp,width-clock_width-25*dp),0)
 _play_goal.text=goal
 _play_goal.add_theme_font_size_override("font_size",roundi(14*dp))
 _play_goal.position=origin+Vector2(9,34)*dp
 _play_goal.size=Vector2(width-18*dp,0)
 _label.text=text
 _label.position=origin+Vector2(9*dp,39*dp+_play_goal.get_minimum_size().y if intro else 8*dp)
 _label.size=Vector2(width-18*dp if intro else maxf(40*dp,width-clock_width-24*dp),0)
 _label.add_theme_font_size_override("font_size",roundi(14*dp))
 _play_controls.configure(entries,width-18*dp,dp)
 _play_controls.position=Vector2(origin.x+9*dp,_label.position.y+maxf(_label.get_minimum_size().y,_play_clock.get_minimum_size().y)+5*dp)
 if _launch_gauge.visible:
  _launch_gauge.position=_play_controls.position;_play_controls.position.y+=_launch_gauge.size.y+5*dp
 _play_card.position=origin
 _play_card.size=Vector2(width,_play_controls.position.y-origin.y+_play_controls.size.y+7*dp)
 if _play_card.size.y>area.size.y-16*dp and intro:
  _play_title.hide();_play_goal.hide();_label.text=stage_goal(true)
  _label.position=origin+Vector2(9,8)*dp
  _label.size.x=maxf(40*dp,width-clock_width-24*dp)
  _play_controls.position.y=_label.position.y+_label.get_minimum_size().y+5*dp
  _play_card.size.y=_play_controls.position.y-origin.y+_play_controls.size.y+7*dp

func _close_menu():
 if is_instance_valid(_menu_layer):
  _menu_layer.queue_free()
  get_tree().paused=_menu_was_paused
 _menu_layer=null
 panel=null

func _game_copy(kind: String) -> Dictionary:
 return {
  "trail_sprint":{"family":"Trail","title":"Swamp Rabbit Trail Ride","description":"Race from Unity Park along the river into Falls Park. Brake, draft and hop. Brief excursions are forgiven; staying off the trail costs time and returns you to the last checkpoint.","goal":"Reach Falls Park · Stay on the trail"},
  "soccer":{"family":"Park","title":"Unity Park Soccer","description":"One big ball, two teams and a walled pitch. Tap to pass, hold and release for power, or bounce a pass off the boards. Dive across a shot to save your goal.","goal":"Pass, shoot and defend your goal"},
  "baseball":{"family":"Ballpark","title":"Fluor Field Fort Fight","description":"Swing baseballs across Fluor Field to knock down the rival fort. Aim low to break cover or loft over it to tag opponents. Unlimited swings; most team points wins.","goal":"Break rival cover · Tag opponents · Protect your team"},
  "platform_climb":{"family":"Bounce","title":"Bounce Bump","description":"Bounce between trampolines and contest the gold pad for four seconds. Each rider can claim it once; bump rivals away and aim your landings. Jump near contact for extra height.","goal":"Land on gold · Bump rivals away"},
  "shootout":{"family":"Park","title":"Unity Park Foam Tag","description":"A ground-level Blue and Gold shootout. Aim with the crosshair, tag rivals with soft foam darts and move between cover. The team with the most tags after 90 seconds wins.","goal":"Aim · Use cover · Tag the other team"},
  "greenville_race":{"family":"City racing","title":"Greenville Cup","description":"Flow along the trail, carve through Main Street and choose your line around the ballpark. Draft behind rivals, land straight for speed, and save your item for an opening. Nine vehicles, three courses, two laps each.","goal":"Ride clean · Use items · Finish first"},
  "market_relay":{"family":"Main Street","title":"Main Street Market Relay","description":"Carry a picnic basket to Produce, Flowers and back to the depot. Pass it to a nearby teammate. Complete more market routes together.","goal":"Visit the stands · Return the baskets"},
  "manhunt":{"family":"After Dark","title":"Downtown Chase","description":"Race through downtown alleys to lit refuges while a hunter pursues you. Everyone takes a turn hunting; caught runners rejoin. Online players on separate screens play hide-and-seek instead.","goal":"Reach refuges · Chase rivals · Take turns hunting"}
 }.get(kind,{"family":"Greenville","title":kind.capitalize(),"description":"Play together in Greenville.","goal":"Play together"})


func _fit_lobby_panel():
 if not is_instance_valid(panel) or panel.is_queued_for_deletion(): return
 var view:=get_viewport().get_visible_rect().size
 var physical_scale:=maxf(0.01,get_viewport().get_final_transform().y.length())
 var dp:=minf(_party_dp(),1.25/physical_scale)
 var cards=panel.get_meta("participant_cards",null)
 # Keep original density within an open menu; the content scrolls as the viewport changes.
 if cards: dp=cards.dp
 var target_width:=minf(1100*dp,maxf(100,view.x-32*dp))
 if cards:
  cards.grid.columns=(3 if target_width/dp>=900 else 2 if target_width/dp>=560 else 1) if panel.get_meta("racing_format",false) else 2 if target_width/dp>=740 else 3 if target_width/dp>=640 else 2 if target_width/dp>=440 else 1
  cards.toolbar.columns=2 if target_width/dp>=740 else 4 if target_width/dp>=640 else 2
 var footer: BoxContainer=panel.find_child("Footer",true,false)
 if footer: footer.vertical=target_width/dp<440
 var preview_area: BoxContainer=panel.find_child("GamePreviewArea",true,false)
 if preview_area: preview_area.vertical=true
 var columns: BoxContainer=panel.find_child("LobbyColumns",true,false)
 if columns:
  columns.vertical=panel.get_meta("racing_format",false) or target_width/dp<740
  var first: Node=columns.get_node_or_null("PlayerSetup" if columns.vertical and not panel.get_meta("racing_format",false) else "EventSetup")
  if first: columns.move_child(first,0)
 var formats: Control=panel.find_child("FormatCards",true,false)
 if formats:formats.fit(panel.get_meta("racing_format",false),target_width/dp>=640)
 _place_lobby_panel()
 _place_lobby_panel.call_deferred()

func _place_lobby_panel():
 if not is_instance_valid(panel) or panel.is_queued_for_deletion(): return
 var view:=get_viewport().get_visible_rect().size
 var physical_scale:=maxf(0.01,get_viewport().get_final_transform().y.length())
 var cards=panel.get_meta("participant_cards",null)
 var dp: float=cards.dp if cards else minf(_party_dp(),1.25/physical_scale)
 panel.size=Vector2(minf(1100*dp,maxf(100,view.x-32*dp)),maxf(100,view.y-32*dp))
 panel.position=Vector2((view.x-panel.size.x)*0.5,16*dp)
 if cards: cards.fit_editor()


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
 title.text="Greenville with friends"
 title.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
 title.add_theme_font_size_override("font_size",roundi(28*dp))
 lobby.add_child(title)
 var seats := Label.new()
 seats.name="Players"
 seats.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
 lobby.add_child(seats)
 var refresh_seats:=func():
  var count:=maxi(1,_riders().values().filter(func(rider): return not rider.get_meta("party_bot",false)).size())
  if main.me()==null and main.get("coop"): count+=main.coop.members.size()
  seats.text="%d / 6 players · Press Start to join · Y to customize your own rider" % count
  var coop: Node = main.get("coop")
  if coop:
   seats.tooltip_text = "P1 · " + (Input.get_joy_name(coop.host_device()) if coop.host_device() >= 0 else "Keyboard / touch")
   for member in coop.members:
    seats.tooltip_text += "\nP%d · %s" % [member.index, "Disconnected · Press Start to reconnect" if member.get("disconnected",false) else Input.get_joy_name(member.device)]
    if member.get("disconnected",false):seats.text += " · P%d reconnect with Start" % member.index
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
 var game_column:=VBoxContainer.new();game_column.name="EventSetup"
 game_column.size_flags_horizontal=Control.SIZE_EXPAND_FILL
 game_column.size_flags_stretch_ratio=0.85
 game_column.add_theme_constant_override("separation",roundi(10*dp))
 columns.add_child(game_column)
 var crew_column:=VBoxContainer.new();crew_column.name="PlayerSetup"
 crew_column.size_flags_horizontal=Control.SIZE_EXPAND_FILL
 crew_column.add_theme_constant_override("separation",roundi(8*dp))
 columns.add_child(crew_column)
 if columns.vertical: columns.move_child(crew_column,0)
 var game_heading:=Label.new()
 game_heading.text="Choose your competition"
 game_heading.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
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
 var format:=OptionButton.new()
 format.name="CircuitFormat"
 format.add_item("Party Games · Four events")
 format.add_item("Greenville Cup · City racing")
 format.add_item("Practice · One event")
 format.selected={"cup":0,"racing":1,"practice":2}.get(_last_config.get("format","cup"),0)
 choices.add_child(format)
 format.hide()
 var format_cards: VBoxContainer=load("res://party/lobby_formats.gd").new()
 choices.add_child(format_cards)
 format_cards.setup(format,dp)
 var game_picker:=OptionButton.new()
 game_picker.name="GameChoice"
 for kind in CIRCUIT: game_picker.add_item(_game_copy(kind).title)
 game_picker.selected=maxi(0,CIRCUIT.find(_last_kind))
 choices.add_child(game_picker)
 var goal:=Label.new();goal.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART;choices.add_child(goal)
 var itinerary:=Label.new();itinerary.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
 itinerary.text="Fixed Blue and Gold teams · Win 3 Cup points, tie 1"
 choices.add_child(itinerary)
 var events:=VBoxContainer.new();events.name="CupEvents";events.add_theme_constant_override("separation",roundi(10*dp));choices.add_child(events)
 var party_lineup: Array=PLAYLIST.party_games(_round/PLAYLIST.MAX_STAGES)
 for index in party_lineup.size():
  var kind: String=party_lineup[index].kind
  var row:=HBoxContainer.new();row.add_theme_constant_override("separation",roundi(9*dp));events.add_child(row)
  var picture:=TextureRect.new();picture.custom_minimum_size=Vector2(84,56)*dp;picture.expand_mode=TextureRect.EXPAND_IGNORE_SIZE;picture.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_CENTERED
  var path: String="res://ui/party_previews/%s.png" % kind
  picture.texture=load(path) if ResourceLoader.exists(path) else null;row.add_child(picture)
  var copy:=Label.new();copy.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART;copy.size_flags_horizontal=Control.SIZE_EXPAND_FILL;copy.add_theme_font_size_override("font_size",roundi(15*dp))
  copy.text="%d · %s\n%s" % [index+1,_game_copy(kind).title,STAGE_GOALS[kind]];row.add_child(copy)
 var recommendation:=Label.new();recommendation.name="OpponentRecommendation";recommendation.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
 recommendation.text="An extra CPU joins an odd seat so teams start even. Join another controller with Start."
 choices.add_child(recommendation)
 var participant_cards=load("res://party/lobby_cards.gd").new(self,panel,lobby,margin,crew_column,dp)
 panel.set_meta("participant_cards",participant_cards)
 participant_cards.grid.columns=2 if not columns.vertical else participant_cards.grid.columns
 participant_cards.toolbar.columns=2 if not columns.vertical else participant_cards.toolbar.columns
 seat_timer.timeout.connect(participant_cards.refresh)
 var settings:=CheckButton.new();settings.size_flags_horizontal=Control.SIZE_SHRINK_CENTER;settings.name="OptionsToggle";settings.text="Match settings";choices.add_child(settings)
 var settings_box:=VBoxContainer.new();settings_box.visible=false;choices.add_child(settings_box)
 settings.toggled.connect(func(on): settings_box.visible=on)
 var atmosphere_note:=Label.new();atmosphere_note.text="Seasons and daylight change automatically between matches.";atmosphere_note.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART;settings_box.add_child(atmosphere_note)
 var race_course:=OptionButton.new();race_course.name="RaceCourse"
 for route in ["unity","falls","downtown"]: race_course.add_item(str(preload("res://party/racing_routes.gd").TITLES[route]))
 race_course.selected=maxi(0,["unity","falls","downtown"].find(_last_course));choices.add_child(race_course)
 var bounce_venue:=OptionButton.new();bounce_venue.name="BounceVenue"
 bounce_venue.add_item("Unity Park Bounce Yard");bounce_venue.add_item("Downtown Rooftop Bounce")
 bounce_venue.selected=1 if _last_kind=="platform_climb" and _last_course=="downtown" else 0;choices.add_child(bounce_venue)
 var arena_view:=OptionButton.new();arena_view.name="ArenaCamera"
 arena_view.add_item("Shared camera");arena_view.add_item("Split screen")
 arena_view.selected=1 if _last_config.get("arena_camera","shared")=="split" else 0
 settings_box.add_child(arena_view)
 var duration:=OptionButton.new();duration.name="MatchDuration";duration.add_item("Soccer: 90 seconds");duration.add_item("Soccer: 120 seconds");duration.selected=1;settings_box.add_child(duration)
 var note:=Label.new();note.visible=false;note.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART;choices.add_child(note)
 var footer:=BoxContainer.new();footer.name="Footer";footer.vertical=panel.size.x/dp<440;lobby.add_child(footer)
 var primary:=Button.new();primary.name="StartParty";primary.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART;primary.custom_minimum_size.y=56*dp;primary.size_flags_horizontal=Control.SIZE_EXPAND_FILL;primary.disabled=not _authority();footer.add_child(primary)
 var refresh_format:=func():
  var cup: bool=format.selected==0
  var racing: bool=format.selected==1
  var practice: bool=format.selected==2
  var kind: String="greenville_race" if racing else CIRCUIT[game_picker.selected]
  panel.set_meta("cup_format",cup)
  panel.set_meta("racing_format",racing or (practice and kind=="greenville_race"))
  panel.set_meta("team_format",cup or (practice and kind in CORE))
  game_picker.disabled=not practice
  game_picker.visible=practice
  preview.visible=practice
  goal.visible=not cup and not racing
  game_heading.visible=not racing
  crew_column.get_node("CrewHeading").visible=not racing
  if racing:
   if online_friends.get_parent()!=settings_box:online_friends.reparent(settings_box);settings_box.move_child(online_friends,0)
   if settings.get_parent()!=footer:settings.reparent(footer);footer.move_child(settings,2)
  else:
   if online_friends.get_parent()!=overview:online_friends.reparent(overview);overview.move_child(online_friends,0)
   if settings.get_parent()!=choices:settings.reparent(choices);choices.move_child(settings,mini(6,choices.get_child_count()-1))
  events.visible=cup
  race_course.visible=practice and kind=="greenville_race"
  bounce_venue.visible=practice and kind=="platform_climb"
  var path: String="res://ui/party_previews/%s.png" % kind
  preview.texture=load(path) if ResourceLoader.exists(path) else null
  preview.tooltip_text=_game_copy(kind).title+" · Greenville"
  goal.text="Three city circuits · Pick your ride · Hops, boost strips and items · Individual points carry across races" if racing else _game_copy(kind).description
  itinerary.visible=cup or racing
  itinerary.text="Swamp Rabbit Trail → Main Street → Ballpark · Two laps each" if racing else "Blue and Gold teams · Win 3 points, tie 1"
  recommendation.visible=cup
  duration.visible=practice and kind=="soccer"
  arena_view.visible=true
  primary.text="Start Party Games" if cup else "Start Greenville Cup" if racing else "Play "+_game_copy(kind).title
  participant_cards.refresh()
  _fit_lobby_panel()
 format.item_selected.connect(func(_index): refresh_format.call())
 game_picker.item_selected.connect(func(_index): refresh_format.call())
 refresh_format.call()
 var launch_choice:=func(warmup: bool):
  if participant_cards.seat_controls.pending():
   note.visible=true;note.text="Finish choosing your riders · A ready or B undo"
   return
  var cup: bool=format.selected==0
  var racing: bool=format.selected==1
  var c: Dictionary={"format":"cup" if cup else "racing" if racing else "practice","practice":format.selected==2,"duration":90 if duration.selected==0 else 120,"participants":participant_cards.config(),"arena_camera":"split" if arena_view.selected==1 else "shared","build":"balanced","vehicle":"bike"}
  _camera_view_override=c.arena_camera
  c.warmup=warmup
  var kind: String="soccer" if cup else "greenville_race" if racing else CIRCUIT[game_picker.selected]
  var course: String=["unity","falls","downtown"][race_course.selected] if kind=="greenville_race" and not racing else "downtown" if kind=="manhunt" else "unity"
  if kind=="platform_climb": course="downtown" if bounce_venue.selected==1 else "unity"
  if main.me()==null and main.has_method("launch_party"):
   await main.launch_party(kind,course,c)
   return
  if not start_round(kind,course,c): note.visible=true;note.text=notice if notice!="" else "Only the room host can start.";return
  _close_menu();_resume_play()
 primary.pressed.connect(func():launch_choice.call(false))
 var warmup:=Button.new();warmup.name="WarmUp";warmup.text="Warm up";warmup.custom_minimum_size.x=130*dp
 warmup.disabled=not _authority();footer.add_child(warmup)
 warmup.pressed.connect(func():launch_choice.call(true))
 if not state.is_empty():
  var restart:=Button.new();restart.text="Restart Party Games" if state.config.get("format","")=="cup" else "Restart Greenville Cup" if state.config.get("format","")=="racing" else "Replay event";restart.disabled=not _authority();overview.add_child(restart)
  restart.pressed.connect(func(): rematch();_close_menu();_resume_play())
  var leave:=Button.new();leave.text="Return to Greenville";leave.disabled=not _authority();overview.add_child(leave);leave.pressed.connect(func(): stop_round();_close_menu();_resume_play())
 var close:=Button.new();close.name="BackLobby";close.text="Back";close.custom_minimum_size.x=100*dp;footer.add_child(close);close.pressed.connect(leave_setup)
 _touch_targets(panel,dp)
 if not _authority():
  title.text="Party Mode · Waiting for host";game_column.hide();primary.text="Waiting for host";primary.disabled=true
  for control in panel.find_children("*","BaseButton",true,false): control.disabled=true
  close.disabled=false;close.text="Leave party";close.grab_focus()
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
 var practice: bool=state.config.get("format","")=="practice"
 next.text=("Restart Cup" if state.get("cup_complete",false) else "Race again" if practice else "Next race") if state.kind=="greenville_race" else "Play again" if practice else "Restart Party Games" if state.get("cup_complete",false) else "Next event"
 next.pressed.connect(func(): rematch() if practice or state.get("cup_complete",false) else advance_stage())
 _results_controls.add_child(next)
 var pause_button:=Button.new()
 pause_button.text="Change event" if practice else "Party menu" if state.get("cup_complete",false) else "Pause circuit"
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
 if state.get("kind","")=="greenville_race":
  if is_instance_valid(_results_controls):
   var scale_value:=minf(1.3,minf(view.x/960.0,view.y/600.0))
   var width:=maxf(190*scale_value,view.x*.24)
   _results_scroll.position=Vector2(view.x-width-24*scale_value,24*scale_value)
   _results_scroll.size=Vector2(width,maxf(60,view.y-48*scale_value))
  return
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
