extends Node3D
# Session-only competitive games. The host owns checkpoints, pickups, hits, scores and round clock.
# Movement remains peer owned like co-op; authoritative effects are applied by the target's owner.
const SWATCH = preload("res://ui/palette.gd")
const TYPE = preload("res://ui/ui_fonts.gd")
const TOUCH_PATH := "res://ui/touch_controls.gd"
const TOUCH_SCROLL = preload("res://ui/touch_scroll.gd")
const SESSION_CONFIG = preload("res://party/session_config.gd")
const ARENA_CAMERA = preload("res://party/arena_camera.gd")
const PLAYLIST = preload("res://party/playlist.gd")
const KINDS = preload("res://party/game_kinds.gd") # per-kind descriptors + the module contract
const RESULTS_SECONDS := 6.0 # b93: was 7; awards + score fit, the replay caps at 6
const CONTINUE_COUNTDOWN := 2.5 # b93: later Party Games stages (riders already know the drill)
const DIVE_COOLDOWN := 1.6 # the hub's generic Dive (kinds whose descriptor says dive:"hub")
const DIVE_PUSH := 10.0
# Effect kinds that shove/knock a rider through bonks.gd: "bonk" = knockdown, "hit" = plain shove, "stagger" = brief stumble.
const KNOCK_EFFECTS := ["bonk","hit","stagger"]
const CUP=preload("res://party/greenville_cup.gd")
const CORE=PLAYLIST.CORE
const SEATS = preload("res://coop/seat_limits.gd")
const MAX_PLAYERS := SEATS.MAX_PLAYERS
const CIRCUIT := PLAYLIST.KINDS
const RACE_KIND := "greenville_race" # the kind the Greenville Cup format (three courses, individual points) runs
const LOADOUTS := {
 "balanced": {"speed":14.0,"accel":18.0,"turn":120.0,"hops":2},
 "nimble": {"speed":12.0,"accel":21.0,"turn":155.0,"hops":3},
 "cruiser": {"speed":16.0,"accel":14.0,"turn":95.0,"hops":1},
}
const WEAPONS := {"foam": {"speed":24.0,"cooldown":0.45,"push":9.0}} # dart visual speed (shot_visual); Foam Tag owns the rules
const COURSES := PLAYLIST.COURSES # course keys a round may name: "falls", "downtown", "unity"
const COLORS = SEATS.COLORS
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
var riders_built := 0 # profile counter: merged riders dictionaries built (tools/profile_b93_party_tick.gd)
var _riders_snapshot: Dictionary={}
var _riders_valid := false
var _in_tick := false
var _modules: Dictionary={} # module script path -> instance (several kinds may share one module)
var _toybox: Node
var _moments: Node
var _replay: Node
var _replay_round := -1
var _atmosphere=preload("res://party/round_atmosphere.gd").new()
var _last_kind: String = PLAYLIST.KINDS[0]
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
 if str(state.get("kind",""))=="duck_derby": return # it has just crowned its winner; a clip would show riders without their ducks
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
var _cup_start_kind: String = PLAYLIST.KINDS[0]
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
 var chase_radar:=preload("res://party/chase_radar.gd").new()
 chase_radar.party=self;_hud.add_child(chase_radar)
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

# Every rider on this peer by Party id (local seats, remote players, CPUs). READ ONLY.
# Inside a physics tick the merged dictionary is built once and shared by the hub, the module,
# bots and presenters (modules used to rebuild it dozens of times a tick); outside a tick every
# call is fresh. Anything that adds or removes a rider calls _riders_changed().
func riders() -> Dictionary:
 if _riders_valid: return _riders_snapshot
 var out:=_human_riders()
 if is_instance_valid(_bots): out.merge(_bots.actors)
 riders_built+=1
 if _in_tick: _riders_snapshot=out;_riders_valid=true
 return out

func _riders() -> Dictionary: return riders()

func _riders_changed(): _riders_valid=false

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
  stages=[{"kind":RACE_KIND,"course":"unity"},{"kind":RACE_KIND,"course":"downtown"},{"kind":RACE_KIND,"course":"falls"}]
 return {"format":"racing" if racing else "cup" if cup else "practice","practice":not cup and not racing,"warmup":c.get("warmup",false)==true,"crew_team":false,"items":racing,"participants":c.get("participants",[]).slice(0,MAX_PLAYERS) if c.get("participants",[]) is Array else [],"arena_camera":"split" if c.get("arena_camera","split" if racing else "shared")=="split" else "shared","playlist":stages,"course_vote":false,"build":build,"vehicle":vehicle,"duration":duration,"gentle":true,"score_target":12,"circuit_rounds":PLAYLIST.MAX_STAGES if cup else 3 if racing else 0,"twist":"standard","season":"summer"}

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
  if (main.get("trial") is Dictionary and not main.trial.is_empty()) or (main.get("trishaw") and main.trishaw.host != 0): notice="Finish the current ride or time trial before starting a party game."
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
 if bool(KINDS.of(kind).items) or _last_config.format=="racing": _last_config.items=true
 _ensure_bots().configure(_last_config.get("participants",config.get("participants",[])),riders)
 if _last_config.format=="cup": _balance_cup_roster(riders)
 _riders_changed()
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
  if riders[id].get_meta("party_bot",false): rider_name=load("res://party/party_bots.gd").NAMES[(int(str(id).trim_prefix("bot"))-1)%MAX_PLAYERS]+" · CPU"
  roster[id] = {"name":rider_name,"ring":0,"points":0,"item":"","weapon":"foam","ready":0.0,"shield":3.0,"boost":0.0,"slow":0.0,"eliminated":false,"finish":-1.0,"last":[],"hits":0,"pickup":0.0,"tuning":loadouts.get(id,_last_config).duplicate()}
  for card in _bots.cards:
   if card.id==id:
    roster[id].tuning=normalized_config(card)
    if card.type=="human" and loadouts.has(id) and not bool(KINDS.of(kind).foot): roster[id].tuning=normalized_config(loadouts[id])
    roster[id].appearance=card.appearance.duplicate(true)
    if str(card.get("name",""))!="": roster[id].name=card.name
    if card.type=="human" and _profile_choices.has(id):
     roster[id].name=_profile_choices[id].name if _profile_choices[id].name!="" else roster[id].name
     roster[id].appearance=_profile_choices[id].appearance.duplicate(true)
    if card.type=="bot": roster[id].bot=true; roster[id].bot_card=card.duplicate(true)
    break
  i += 1
 state = {"kind":kind,"course":course,"config":_last_config,"phase":"countdown","countdown":3.0,"remaining":_last_config.duration,"roster":roster,"starting_count":roster.size(),"round":_round,"stage_number":_stage_number,"elapsed":0.0,"spectators":spectators,"atmosphere":preload("res://party/round_atmosphere.gd").look_for(_round,kind)}
 if _last_config.get("warmup",false):state.countdown=.1
 elif continuing:state.countdown=CONTINUE_COUNTDOWN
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
 state.venue=load("res://party/venues.gd").select(kind,_round,course)
 var location:=venue_center()
 state.venue.at[1]=_ground(location).y-1.2
 state.atmosphere=preload("res://party/round_atmosphere.gd").look_for(_round,kind)
 state.remaining=KINDS.clock(kind,_last_config.format=="cup",float(_last_config.duration))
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
 if not bool(KINDS.of(str(state.get("kind",""))).stream) or not main: return
 var world: Node=main.get_node_or_null("World")
 if not is_instance_valid(world) or not ("stream_extra" in world): return
 if _stream_world and _stream_world.get_ref()!=world: _restore_streaming()
 if not _stream_world:
  _stream_world=weakref(world);_stream_original=world.stream_extra.duplicate()
 if _clock<_stream_until: return
 _stream_until=_clock+.5
 var wanted: Array=_stream_original.duplicate()
 var stream_bots: bool=KINDS.of(str(state.kind)).stream_bots
 for rider in _riders().values():
  # Racing CPUs already have the complete colliding track. Stream the city
  # around every human view; distant CPU scenery adds no visible detail.
  if not stream_bots and state.roster.get(_id(rider),{}).get("bot",false):continue
  if not rider.global_position.is_finite(): continue
  var at: Vector2=Vector2(rider.global_position.x,rider.global_position.z)
  if at not in wanted: wanted.append(at)
  if rider.get("velocity") is Vector3:
   var velocity: Vector3=rider.velocity
   if Vector2(velocity.x,velocity.z).length()>6: wanted.append(at+Vector2(velocity.x,velocity.z).limit_length(30)*2)
 world.stream_extra=wanted.slice(0,20)

func _clear_stage():
 var ending:=_game_module() if not state.is_empty() else null
 if ending and ending.has_method("teardown"): ending.teardown() # module-owned presentation leases (Foam Tag camera)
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
 for d in participants.values():
  var rider = d.ref.get_ref()
  if not is_instance_valid(rider): continue
  if ending and ending.has_method("release_rider"): ending.release_rider(rider) # module-owned helper nodes / flags (game_kinds.gd contract)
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
 _riders_changed()
 state = {}
 if main and main.has_method("sync_party_world"): main.sync_party_world()
 projectiles.clear()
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


func _ground(p: Vector2) -> Vector3:
 var at: Vector3 = main.ground(p) if main and main.has_method("ground") else Vector3(p.x,0,p.y)
 return at + Vector3.UP*1.2


func _game_module() -> RefCounted:
 var path:=KINDS.module_path(str(state.get("kind","")))
 if path=="": return null
 if not _modules.has(path): _modules[path]=load(path).new(self)
 return _modules[path]

func _spawn(id: String, index: int) -> Vector3:
 return _game_module().spawn(id,index)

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
 var team_event: bool=KINDS.team(str(state.kind))
 var ghosts: bool=module.has_method("rider_ghost")
 var locks: bool=module.has_method("rider_locked")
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
    r.mode = preload("res://party/vehicle_rules.gd").choices(str(state.kind),str(state.roster[id].tuning.vehicle)).back()
    r.allowed = [r.mode]
    r.global_position = _spawn(id,i)
    var yaw: float=module.spawn_yaw(id,r) if module.has_method("spawn_yaw") else NAN
    if is_finite(yaw): r.rotation.y=yaw
    elif module.has_method("guidance_target"):
     var objective: Dictionary=module.guidance_target(id)
     if objective.has("at"):
      var offset: Vector3=objective.at-r.global_position
      if Vector2(offset.x,offset.z).length_squared()>.01: r.rotation.y=atan2(-offset.x,-offset.z)
    r.velocity = Vector3.ZERO
    r.speed = 0.0
    r.knock_t = 0.0
    r._cam_fresh = true
    if module.has_method("reset_rider"): module.reset_rider(r,state.roster[id])
   r.party_stats = LOADOUTS[state.roster[id].tuning.build].duplicate()
   if state.config.get("twist","standard")=="extra_hop": r.party_stats.hops+=1
   r.air_hops_max = int(r.party_stats.hops)
  module.prepare_rider(r,state.roster[id])
  if team_event and r.get("free_play") is bool: r.free_play=true
  preload("res://party/vehicle_rules.gd").configure(r,str(state.kind),str(state.roster[id].tuning.vehicle))
  if r.is_multiplayer_authority() and r.mode not in r.allowed: r.mode=r.allowed.back()
  r.party_locked = state.phase != "playing" or bool(state.get("circuit_paused",false)) or bool(state.roster[id].eliminated)
  if ghosts and module.rider_ghost(id,state.roster[id]): r.collision_layer=0 # finished but still playing (Cup victory lap)
  if locks and module.rider_locked(id,state.roster[id]): r.party_locked=true
  i += 1
 if not is_instance_valid(_world): _build_world()
 if module.has_method("guidance_target") and get_node_or_null("RaceGuidance")==null:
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
 var venue=load("res://party/venues.gd").new()
 venue.party=self
 _world.add_child(venue)
 venue.build()
 _game_module().build_world()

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
 _riders_changed()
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
  state.get("spectators",[]).erase(id)
  state.get("ranking",[]).erase(id)
  state.get("cup_ranking",[]).erase(id)
  projectiles=projectiles.filter(func(p): return p.owner!=id)
  if state.roster.is_empty(): stop_round(); return
  if KINDS.team(str(state.kind)) and active() and state.get("starting_teams",[0,0]).all(func(count): return count>0):
   var teams: Array=[0,0]
   for row in state.roster.values(): teams[int(row.team)]+=1
   if 0 in teams:
    state.forfeit_winner=0 if int(teams[0])>0 else 1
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
 if _preparing: return
 if not active() or state.phase != "playing" or state.get("circuit_paused",false): return
 var id := _id(r)
 var aim: Vector3=-r.cam.global_basis.z if is_instance_valid(r.get("cam")) else -r.global_basis.z
 var module:=_game_module()
 # A module may aim for the seat (Foam Tag's target bracket, Fort Fight's launch arc): the local
 # presentation and the transmitted action use the same query; the host still resolves the result.
 if module.has_method("action_aim"):
  var own: Vector3=module.action_aim(r,action)
  if own.is_finite(): aim=own
 if _authority():
  r.set_meta("party_shot_aim",aim)
  _action(id,action)
  r.remove_meta("party_shot_aim")
 elif module.has_method("remote_action") and module.remote_action(r,id,action,aim): pass # the module sent its own validated up-RPC
 else: round_action_up.rpc_id(1,id,action,int(state.round),aim)

@rpc("any_peer","call_remote","reliable")
func round_action_up(id: String,action: String,round_id: int,aim: Vector3):
 if not _authority() or round_id!=int(state.get("round",-1)) or action not in ["use","use_release","use_cancel","interact","dive","rescue"] or not aim.is_finite() or aim.length_squared()<.8 or aim.length_squared()>1.2: return
 if action in ["use_release","use_cancel"] and not bool(KINDS.of(str(state.get("kind",""))).charge):return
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
 if not _authority() or not bool(KINDS.of(str(state.get("kind",""))).swing_rpc) or int(state.get("round",-1))!=round_id or not is_finite(estimated_elapsed) or not aim.is_finite() or aim.length_squared()<.8 or aim.length_squared()>1.2: return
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
 if not _authority() or not bool(KINDS.of(str(state.get("kind",""))).swing_rpc) or int(state.get("round",-1))!=round_id:return
 _game_module().baseball().receive_owned_shaft(multiplayer.get_remote_sender_id(),round_id,heat,seq,phase_name,at,base,tip,root_at,previous_at)




func _action(id: String, action: String):
 if _preparing: return
 if not active() or state.phase != "playing" or state.get("circuit_paused",false) or get_tree().paused or not state.roster.has(id): return
 var r: Node = _riders().get(id)
 if r == null: return
 var d: Dictionary = state.roster[id]
 var routes: Dictionary=KINDS.of(str(state.kind))
 var module:=_game_module()
 if action=="use_release" and not bool(routes.charge):return
 if action=="dive" and routes.dive=="module": module.action(id,"dive"); return # the module owns its own dive (Fort Fight dodge roll)
 if d.eliminated: return
 if action=="dive" and r.mode=="walk":
  if routes.dive=="use": module.action(id,"use")
  elif _clock>=float(d.get("dive_ready",0)):
   d.dive_ready=_clock+DIVE_COOLDOWN
   var forward: Vector3=-r.global_basis.z
   _effect(id,"dive",Vector3.ZERO,Vector2(forward.x,forward.z)*DIVE_PUSH)
  return
 if action=="interact":
  if routes.interact=="none": return
  if routes.interact=="toybox" and toybox().action(id,"interact",r.get_meta("party_shot_aim",-r.global_basis.z)): return
 module.action(id,action)

func _effect(id: String, kind: String, at: Vector3, push: Vector2, extra := ""):
 if _preparing: return
 apply_effect(id,kind,at,push,extra)
 if multiplayer.has_multiplayer_peer(): apply_effect.rpc(id,kind,at,push,extra)

@rpc("authority","call_remote","reliable")
func apply_effect(id: String, kind: String, at: Vector3, push: Vector2, extra: String):
 var r: Node = _riders().get(id)
 if r==null: return
 var module:=_game_module()
 # Module-owned effect kinds (duck_*, bounce_*, foam_tag ...) and per-game reactions come first.
 if module and module.has_method("apply_effect") and module.apply_effect(r,kind,at,push,extra): return
 if kind in KNOCK_EFFECTS:
  var vertical: float=r.velocity.y
  preload("res://party/bonks.gd").apply(r,push)
  # The game owns how long its knockdowns and staggers last: {"pose":s,"knock":s,"damp":k}.
  var response: Dictionary=module.knock_response(kind,extra) if module and module.has_method("knock_response") else {}
  if not response.is_empty():
   var pose: Node=r.get_node_or_null("PartyBonkPose")
   if pose: pose.duration=float(response.pose)
   if r.is_multiplayer_authority():
    r.knock_t=minf(float(r.knock_t),float(response.knock));r._knock_vel*=float(response.damp);r.velocity.y=maxf(vertical,r.velocity.y)
 if kind=="dive" and r.has_method("dive"): r.dive(push)
 if not r.is_multiplayer_authority(): return
 match kind:
  "rescue", "respawn":
   r.global_position = at
   r.velocity = Vector3.ZERO
   r.speed = 0
   r.knock_t = 0
   r._cam_fresh = true
   # Optional heading (extra) and carried speed (push), e.g. a Cup recovery back onto the racing line.
   if extra.is_valid_float() and is_finite(float(extra)): r.rotation.y=float(extra)
   if push!=Vector2.ZERO:
    r.speed=clampf(push.length(),0,14)
    r.velocity=Vector3(push.x,0,push.y)
  "trampoline":
   if r.has_method("trampoline_bounce"):r.trampoline_bounce(clampf(float(extra),0.0,32.0))
   else:
    r.velocity.y=clampf(float(extra),0.0,32.0)
    r.air_hops_used=0;r._jump_buf=0.0;r._jumped=true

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
 var dart:=CapsuleMesh.new();dart.radius=.09;dart.height=.52;dart.radial_segments=8;dart.rings=2
 var body:=_mesh(dart,Vector3.ZERO,Color("ffe6a7"),root);body.rotation.x=PI/2
 var tip:=SphereMesh.new();tip.radius=.145;tip.height=.29;tip.radial_segments=8;tip.rings=4
 _mesh(tip,Vector3(0,0,-.23),Color("ff9138"),root)
 var tween:=_world.create_tween()
 var speed:=float(WEAPONS.foam.speed);var flight:=1.95
 var endpoint:=at+dir*speed*flight
 var module:=_game_module()
 if module and module.has_method("aim_mask"): # stop the dart visual at the first wall the real dart would hit
  var exclusions: Array[RID]=[]
  for rider: Node3D in _riders().values():
   if rider is CollisionObject3D:exclusions.append(rider.get_rid())
  var wall:=get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(at,endpoint,module.aim_mask(),exclusions))
  if not wall.is_empty():endpoint=wall.position;flight=maxf(.01,at.distance_to(endpoint)/speed)
 tween.tween_property(root,"position",endpoint,flight)
 tween.tween_callback(root.queue_free)

func _physics_process(dt: float):
 var began:=Time.get_ticks_usec()
 _in_tick=true;_riders_valid=false
 _competition_tick(dt)
 _in_tick=false;_riders_valid=false
 PerfTelemetry.add(&"party_tick",Time.get_ticks_usec()-began)

func _competition_tick(dt: float):
 if _preparing:
  _hold_prepared_controls()
  return
 var charge_kind: bool=not state.is_empty() and bool(KINDS.of(str(state.get("kind",""))).charge) # hold-and-release Use (Soccer)
 if _authority() and not state.is_empty() and bool(state.get("circuit_paused",false))!=get_tree().paused:
  state.circuit_paused=get_tree().paused
  if get_tree().paused and charge_kind:_game_module().cancel_charges()
  _publish()
 # A guest's own menu does not pause the host. Cancel just that seat's held
 # shot on entry so a menu cannot accidentally release a full-power kick.
 var suspended: bool=charge_kind and (get_tree().paused or ControllerUI.blocks_gameplay())
 if suspended and not _sports_input_suspended and main:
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
  # The highlight covers the scores, so the clock waits for it. Practice waits for a button.
  if state.config.get("format","")!="practice" and not (is_instance_valid(_replay) and _replay.active()): state.next_in=maxf(0,float(state.next_in)-dt)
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
 var began:=Time.get_ticks_usec()
 module.tick(dt,riders)
 PerfTelemetry.add(&"party_game",Time.get_ticks_usec()-began)
 if KINDS.team(str(state.kind)): state.event_metrics=_event_metrics()
 for id in state.roster:
  var d: Dictionary = state.roster[id]
  for key in ["shield","boost","slow"]: d[key] = maxf(0,float(d.get(key,0))-dt)
 _clock_expired(module)
 if state.remaining<=0 or module.finished():
  _finish()
 _sync_state(dt)



# ---- round clock API for modules (they never write state.remaining themselves) ----
## Shorten the round: at most `seconds` remain (first Cup finisher's grace, the Derby's victory scene).
func cap_clock(seconds: float):
 if not state.is_empty(): state.remaining=minf(float(state.remaining),maxf(0.0,seconds))
## Replace the remaining time (a module that runs its own closing scene).
func set_clock(seconds: float):
 if not state.is_empty(): state.remaining=maxf(0.0,seconds)
# The clock reached zero: a module with overtime() may keep the round alive (Soccer's golden goal).
func _clock_expired(module: RefCounted):
 if float(state.remaining)>0 or module==null or not module.has_method("overtime"): return
 var extra: float=module.overtime()
 if is_finite(extra) and extra>0: state.remaining=extra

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
 return start_round(str(state.next_kind),str(state.get("scheduled_course",_last_course)),_last_config,true)





func _ahead(a: String, b: String) -> bool:
 if KINDS.team(str(state.get("kind",""))):
  var metrics: Array=state.get("event_metrics",[0,0])
  return float(metrics[team_of(a)])>float(metrics[team_of(b)])
 return _game_module().ahead(a,b)

func _place(index: int) -> int:
 var ranked: Array=state.ranking
 var first:=index
 while first>0 and not _ahead(ranked[first-1],ranked[index]): first-=1
 return first+1

func _result_ranking() -> Array:
 return state.get("cup_ranking",[]) if state.get("cup_complete",false) else state.get("ranking",[])

func _result_place(index: int) -> int:
 if KINDS.team(str(state.get("kind",""))):
  var rows:=_result_ranking()
  if index>=rows.size(): return 1
  var values: Array=CUP.totals(state.cup) if state.get("cup_complete",false) else state.get("event_metrics",[0,0])
  return 1 if float(values[team_of(str(rows[index]))])>=float(values[1-team_of(str(rows[index]))]) else 2
 if not state.get("cup_complete",false):
  var module:=_game_module()
  return module.result_place(str(_result_ranking()[index])) if module.has_method("result_place") else _place(index)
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
 if KINDS.team(str(state.get("kind",""))):
  var values: Array=CUP.totals(state.cup) if state.get("cup_complete",false) else state.get("event_metrics",[0,0])
  if is_equal_approx(float(values[0]),float(values[1])): return "Party Games · Shared champions" if state.get("cup_complete",false) else "Event tied"
  var name: String="Blue" if float(values[0])>float(values[1]) else "Gold"
  return name+" wins Party Games!" if state.get("cup_complete",false) else name+" wins · "+KINDS.display_name(str(state.kind))
 var ranked:=_result_ranking()
 if ranked.is_empty(): return "No riders finished"
 var winners: Array=[]
 for i in ranked.size():
  if _result_place(i)>1: break
  winners.append(participant_name(str(ranked[i])))
 if state.get("cup_complete",false): return "%s · Greenville Cup champion!" % winners[0] if winners.size()==1 else "Greenville Cup tie · %d champions" % winners.size()
 return "%s wins!" % winners[0] if winners.size()==1 else "Tie · %d riders" % winners.size()

func stage_goal(_compact := false) -> String:
 var module:=_game_module()
 return module.stage_goal() if module and module.has_method("stage_goal") else str(KINDS.of(str(state.kind)).stage_goal)

func _finish():
 if not _authority() or not active(): return
 if state.config.get("warmup",false):
  start_round(str(state.kind),str(state.course),state.config.duplicate(true))
  return
 var team_event: bool=KINDS.team(str(state.kind))
 var module:=_game_module()
 if team_event:
  state.event_metrics=_event_metrics()
  if state.has("forfeit_winner"): state.event_metrics=[1.0,0.0] if int(state.forfeit_winner)==0 else [0.0,1.0]
  state.cup=CUP.award(state.cup,str(state.stage_number)+":"+str(state.kind),state.event_metrics)
 moments().observe_events()
 state.phase="results"
 state.fun_awards=preload("res://party/round_awards.gd").compute(str(state.kind),state.roster) # b93 MVP callouts
 state.replay={}
 toybox().tick(0,_riders())
 state.next_in=RESULTS_SECONDS
 state.next_kind=state.kind
 state.scheduled_course=_last_course
 var playlist: Array=state.config.get("playlist",[])
 if int(state.stage_number)<playlist.size():
  var upcoming: Dictionary=playlist[int(state.stage_number)]
  state.next_kind=upcoming.kind
  state.scheduled_course=upcoming.course
 var ranked: Array = state.roster.keys()
 ranked.sort_custom(_ahead)
 state.ranking=ranked
 if module.has_method("series_awards"):
  var awards: Dictionary=module.series_awards(ranked,state.roster)
  for id in awards: scores[id]=int(scores.get(id,0))+int(awards[id])
  if state.has("race_series"):
   state.race_series.events.append({"course":state.course,"name":state.get("racing",{}).get("name",state.course),"ranking":ranked.duplicate(),"points":awards.duplicate()})
   state.race_series.totals=scores.duplicate()
 elif not team_event:
  for i in ranked.size(): scores[ranked[i]]=int(scores.get(ranked[i],0))+maxi(1,ranked.size()-_place(i)+1)
 if int(state.config.get("circuit_rounds",0))>0 and int(state.stage_number)>=int(state.config.circuit_rounds):
  state.cup_complete=true
  state.next_in=0.0
  var podium: Array=state.roster.keys()
  if not team_event: podium.sort_custom(func(a,b):return int(scores.get(a,0))>int(scores.get(b,0)))
  else: podium.sort_custom(func(a,b): return int(CUP.totals(state.cup)[team_of(a)])>int(CUP.totals(state.cup)[team_of(b)]))
  state.cup_ranking=podium
 _publish()
 _hud_text()
 if DisplayServer.get_name()!="headless": _show_result_controls()
 _observe_replay()



func rider_status(rider: Node) -> String:
 var id:=_id(rider)
 var d: Dictionary=state.get("roster",{}).get(id,{})
 if d.is_empty(): return "Spectating"
 var module:=_game_module()
 return module.rider_status(id) if module.has_method("rider_status") else module.status(id)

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
 result.set_color("font_color","Label",SWATCH.PAPER)
 # Retain the menu's font weights and states in every scoreboard, dialog
 # and setup screen. Only the padding changes for local multiplayer.
 result.set_stylebox("panel","PanelContainer",SWATCH.cover(dp,3.,21))
 for kind in ["Button","OptionButton"]:
  result.set_font_size("font_size",kind,roundi(19*dp))
  for state_name in ["normal","hover","pressed","hover_pressed","disabled","focus"]:
   var style: StyleBox=result.get_stylebox(state_name,kind).duplicate()
   style.content_margin_left=11*dp
   style.content_margin_right=11*dp
   style.content_margin_top=7*dp
   style.content_margin_bottom=7*dp
   result.set_stylebox(state_name,kind,style)
 _hud_theme=result;_hud_theme_key=key
 return result

func _touch_targets(node: Node, dp: float):
 if not load(TOUCH_PATH).wanted(): return
 if node is BaseButton or node is SpinBox:
  node.custom_minimum_size.y=maxf(node.custom_minimum_size.y,52*dp)
 for child in node.get_children(): _touch_targets(child,dp)

func _metric_text(value: float) -> String:
 # Whole points only: a fractional tiebreak (the Derby winner's +0.5) decides the event but is not shown as a point.
 return str(floori(value+.25))

## "tiebreak: winning duck" when the score line shows level whole points but a hidden fractional tiebreak
## (the descriptor's "tiebreak") split the event, so an equal-looking result that awards a win is explained.
func tiebreak_note() -> String:
 var reason: String=str(KINDS.of(str(state.get("kind",""))).get("tiebreak",""))
 var metric: Array=state.get("event_metrics",[])
 if reason=="" or metric.size()<2: return ""
 var a:=float(metric[0]);var b:=float(metric[1])
 if is_equal_approx(a,b) or _metric_text(a)!=_metric_text(b): return ""
 return "tiebreak: "+reason

func _event_score_line() -> String:
 var metric: Array=state.get("event_metrics",[0,0])
 var unit: String=str(KINDS.of(str(state.kind)).score_unit)
 return "Blue %s  ·  Gold %s  %s" % [_metric_text(float(metric[0])),_metric_text(float(metric[1])),unit]

func _hud_text():
 if _label==null or state.is_empty(): return
 var own_hud: bool=KINDS.of(str(state.kind)).hud_owner!=""
 var team_event: bool=KINDS.team(str(state.kind))
 if own_hud:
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
 if team_event:
  lines.append(_event_score_line())
  var tiebreak:=tiebreak_note()
  if tiebreak!="": lines.append(tiebreak)
  if state.config.get("format","")=="cup":
   var totals: Array=CUP.totals(state.cup)
   lines.append("PARTY GAMES · Blue %d  |  Gold %d" % [int(totals[0]),int(totals[1])])
   for event in state.cup.get("events",[]):
    var kind: String=str(event.id).get_slice(":",1)
    lines.append("%s · %d–%d" % [KINDS.display_name(kind),int(event.points[0]),int(event.points[1])])
   if not state.get("cup_complete",false): lines.append("Next: %s%s · %ds" % [KINDS.display_name(str(state.next_kind))," · FINALE x2" if CUP.finale_next(state.cup) else "",ceili(float(state.next_in))])
   else: lines.append("Win 3 · Tie 1 · Finale x2 · Same teams throughout")
  else: lines.append("Practice")
 else:
  for id in _result_ranking():
   lines.append(participant_name(str(id))+" · "+("%d Cup points" % int(scores.get(id,0)) if state.config.get("format","")=="racing" else rider_status(_riders().get(id))))
  if state.config.get("format","")=="racing":
   lines.push_front("GREENVILLE CUP · RACE %d / 3" % int(state.stage_number))
   if not state.get("cup_complete",false): lines.append("Next: "+str({"unity":"Unity Park","falls":"West End","downtown":"Main Street"}.get(state.get("scheduled_course","unity"),"Greenville"))+" · %ds" % ceili(float(state.next_in)))
 var awards: Array=preload("res://party/round_awards.gd").lines(state.get("fun_awards",[]),participant_name) # b93 MVP callouts
 for i in awards.size(): lines.insert(mini(1+i,lines.size()) if team_event else lines.size(),awards[i])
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
 if state.get("kind","")=="manhunt":
  var radar: Rect2=preload("res://party/chase_radar.gd").layout(area)
  width=minf(width,maxf(80*dp,radar.position.x-origin.x-8*dp))
 var intro: bool=state.phase=="countdown"
 var own: Node=main.me() if main and main.has_method("me") else null
 var module:=_game_module()
 var team_event: bool=KINDS.team(str(state.kind))
 # Optional module gauge under the match card (Fort Fight's role / heat / fort strip).
 var info: Dictionary=module.hud_gauge(_id(own),own) if own and module.has_method("hud_gauge") else {}
 var clock: String="WARM UP" if state.config.get("warmup",false) else "START %d" % ceili(state.countdown) if intro else "%ds" % ceili(state.remaining)
 var goal: String=venue_name()+" · "+stage_goal(true)
 if state.config.get("format","") in ["cup","racing"]: goal="%d/%d · " % [int(state.stage_number),int(state.config.get("circuit_rounds",PLAYLIST.MAX_STAGES if state.config.format=="cup" else 3))]+goal
 var own_status: String=rider_status(own) if own else "Spectating"
 var text: String=("Ready · "+("Blue" if own and team_of(_id(own))==0 else "Gold")) if intro else _event_score_line()+"\n"+own_status if team_event else own_status
 if not intro and module.has_method("hud_notice"):
  # The module replaces the per-seat status under the score with its own shared notice (Soccer: goal / kickoff).
  var notice_line: String=module.hud_notice()
  text=_event_score_line()+("\n"+notice_line if notice_line!="" else "")
 if state.get("circuit_paused",false): text="Host paused · Please wait"
 var descriptor: Dictionary=KINDS.of(str(state.kind))
 var entries: Array=module.hud_entries(own) if module.has_method("hud_entries") else descriptor.hud.duplicate()
 if intro: entries.append_array(descriptor.hud_intro)
 if not is_instance_valid(_launch_gauge):
  _launch_gauge=preload("res://party/launch_gauge.gd").new();_launch_gauge.name="LaunchGauge";_hud.add_child(_launch_gauge)
 _launch_gauge.visible=not info.is_empty() and not intro and not state.get("circuit_paused",false)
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
 _play_title.text=str(descriptor.title)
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

func _fit_lobby_panel():
 if not is_instance_valid(panel) or panel.is_queued_for_deletion(): return
 var view:=get_viewport().get_visible_rect().size
 var physical_scale:=maxf(0.01,get_viewport().get_final_transform().y.length())
 var dp:=minf(_party_dp(),1.25/physical_scale)
 var cards=panel.get_meta("participant_cards") if panel.has_meta("participant_cards") else null
 # Keep original density within an open menu; the content scrolls as the viewport changes.
 if cards: dp=cards.dp
 var target_width:=minf(load("res://party/racing_lobby.gd").max_width(panel)*dp,maxf(100,view.x-32*dp))
 if cards:
  cards.grid.columns=(3 if target_width/dp>=900 else 2 if target_width/dp>=560 else 1) if panel.get_meta("racing_format",false) else 2 if target_width/dp>=740 else 3 if target_width/dp>=640 else 2 if target_width/dp>=440 else 1
  cards.toolbar.columns=2 if target_width/dp>=740 else 4 if target_width/dp>=640 else 2
 var racing_lobby: Control=panel.find_child("RacingLobby",true,false)
 if racing_lobby: racing_lobby.fit(view)
 var top: BoxContainer=panel.find_child("PartyHeader",true,false)
 if top:
  top.vertical=target_width/dp<620
  top.visible=not panel.get_meta("racing_format",false)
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
 if formats:
  var race: bool=panel.get_meta("racing_format",false)
  var columns_gap:=panel.find_child("LobbyColumns",true,false)
  if columns_gap: columns_gap.add_theme_constant_override("separation",roundi((6 if race else 20)*dp))
  var practice: bool=not panel.get_meta("cup_format",false)
  formats.fit(race or practice,race and target_width/dp>=640)
 _place_lobby_panel()
 _place_lobby_panel.call_deferred()

func _place_lobby_panel():
 if not is_instance_valid(panel) or panel.is_queued_for_deletion(): return
 var view:=get_viewport().get_visible_rect().size
 var physical_scale:=maxf(0.01,get_viewport().get_final_transform().y.length())
 var cards=panel.get_meta("participant_cards") if panel.has_meta("participant_cards") else null
 var dp: float=cards.dp if cards else minf(_party_dp(),1.25/physical_scale)
 panel.size=Vector2(minf(load("res://party/racing_lobby.gd").max_width(panel)*dp,maxf(100,view.x-32*dp)),maxf(100,view.y-32*dp))
 panel.position=Vector2((view.x-panel.size.x)*0.5,16*dp)
 if cards: cards.fit_editor()


func open_menu(host: Control = null) -> Control:
 _close_menu()
 var layer := CanvasLayer.new()
 layer.layer=20
 layer.process_mode=Node.PROCESS_MODE_ALWAYS
 add_child(layer)
 _menu_layer=layer
 var park:=TextureRect.new()
 park.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
 park.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_COVERED
 park.texture=load("res://ui/loading/unity_park.png")
 park.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
 layer.add_child(park)
 var shade:=ColorRect.new()
 shade.name="PartyBackdrop"
 shade.color=Color(SWATCH.INK,.32)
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
 var top := BoxContainer.new()
 top.name="PartyHeader"
 top.add_theme_constant_override("separation",roundi(8*dp))
 lobby.add_child(top)
 var title := Label.new()
 title.text="Party Mode"
 title.add_theme_font_override("font",TYPE.heading())
 title.custom_minimum_size.x=215*dp
 title.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
 title.add_theme_font_size_override("font_size",roundi(32*dp))
 top.add_child(title)
 var seats := Label.new()
 seats.name="Players"
 seats.add_theme_font_size_override("font_size",roundi(16*dp))
 seats.add_theme_color_override("font_color",SWATCH.OAT)
 seats.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
 seats.size_flags_horizontal=Control.SIZE_EXPAND_FILL
 seats.size_flags_vertical=Control.SIZE_SHRINK_CENTER
 top.add_child(seats)
 var refresh_seats:=func():
  var count:=maxi(1,_riders().values().filter(func(rider): return not rider.get_meta("party_bot",false)).size())
  if main.me()==null and main.get("coop"): count+=main.coop.members.size()
  var guide := "Join with Start on another controller" if not load(TOUCH_PATH).wanted() else "Tap a rider to change their name or outfit"
  if not Input.get_connected_joypads().is_empty(): guide="Left stick to point   ·   A to choose   ·   Y to dress up   ·   Start to join"
  seats.text="%d of %d here  ·  %s" % [count,MAX_PLAYERS,guide]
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
 top.add_child(online_friends)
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
 game_heading.text="Pick a game"
 game_heading.add_theme_color_override("font_color",SWATCH.GOLD)
 game_heading.add_theme_font_override("font",TYPE.heading())
 game_heading.add_theme_font_size_override("font_size",roundi(22*dp))
 game_heading.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
 game_column.add_child(game_heading)
 var game_area:=BoxContainer.new()
 game_area.name="GamePreviewArea"
 game_area.vertical=true
 game_area.add_theme_constant_override("separation",roundi(16*dp))
 game_column.add_child(game_area)
 var detail:=HBoxContainer.new()
 detail.add_theme_constant_override("separation",roundi(12*dp))
 var preview:=TextureRect.new()
 preview.name="GameplayPreview"
 preview.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
 preview.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_CENTERED
 preview.custom_minimum_size=Vector2(128,92)*dp
 preview.mouse_filter=Control.MOUSE_FILTER_IGNORE
 detail.add_child(preview)
 var choices:=VBoxContainer.new()
 choices.size_flags_horizontal=Control.SIZE_EXPAND_FILL
 choices.add_theme_constant_override("separation",roundi(8*dp))
 game_area.add_child(choices)
 var format:=OptionButton.new()
 format.name="CircuitFormat"
 format.add_item("Party Games · Five events")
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
 for kind in CIRCUIT: game_picker.add_item(KINDS.title(kind))
 game_picker.selected=maxi(0,CIRCUIT.find(_last_kind))
 choices.add_child(game_picker)
 choices.add_child(detail)
 var goal:=Label.new()
 goal.size_flags_horizontal=Control.SIZE_EXPAND_FILL
 goal.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
 goal.add_theme_font_size_override("font_size",roundi(16*dp))
 detail.add_child(goal)
 var itinerary:=Label.new();itinerary.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
 itinerary.text="Fixed Blue and Gold teams · Win 3 Cup points, tie 1 · The finale counts x2"
 choices.add_child(itinerary)
 var events:=HBoxContainer.new()
 events.name="CupEvents"
 events.add_theme_constant_override("separation",roundi(7*dp))
 choices.add_child(events)
 var party_lineup: Array=PLAYLIST.party_games(_round/PLAYLIST.MAX_STAGES)
 for index in party_lineup.size():
  var kind: String=party_lineup[index].kind
  var card:=VBoxContainer.new()
  card.size_flags_horizontal=Control.SIZE_EXPAND_FILL
  card.add_theme_constant_override("separation",roundi(3*dp))
  events.add_child(card)
  var picture:=TextureRect.new()
  picture.custom_minimum_size.y=51*dp
  picture.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
  picture.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_COVERED
  var path: String="res://ui/party_previews/%s.png" % kind
  picture.texture=load(path) if ResourceLoader.exists(path) else null
  picture.tooltip_text="%d · %s\n%s" % [index+1,KINDS.title(kind),str(KINDS.of(kind).stage_goal)]
  card.add_child(picture)
  var caption:=Label.new()
  caption.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
  caption.add_theme_font_size_override("font_size",roundi(14*dp))
  caption.add_theme_font_override("font",TYPE.bold())
  caption.text={"soccer":"Soccer","shootout":"Foam Tag","platform_climb":"Bounce","baseball":"Fort Fight","duck_derby":"Ducks"}.get(kind,KINDS.title(kind))
  caption.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
  card.add_child(caption)
 var recommendation:=Label.new();recommendation.name="OpponentRecommendation";recommendation.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
 recommendation.add_theme_color_override("font_color",SWATCH.OAT)
 recommendation.add_theme_font_size_override("font_size",roundi(15*dp))
 recommendation.text="We’ll fill the last seat if the teams are uneven."
 var participant_cards=load("res://party/lobby_cards.gd").new(self,panel,lobby,margin,crew_column,dp)
 panel.set_meta("participant_cards",participant_cards)
 participant_cards.grid.columns=2 if not columns.vertical else participant_cards.grid.columns
 participant_cards.toolbar.columns=2 if not columns.vertical else participant_cards.toolbar.columns
 var racing_lobby: VBoxContainer=load("res://party/racing_lobby.gd").new()
 choices.add_child(racing_lobby);choices.move_child(racing_lobby,format_cards.get_index()+1)
 seat_timer.timeout.connect(participant_cards.refresh)
 var settings:=CheckButton.new();settings.size_flags_horizontal=Control.SIZE_SHRINK_CENTER;settings.name="OptionsToggle";settings.text="Match settings";choices.add_child(settings)
 var settings_box:=VBoxContainer.new();settings_box.visible=false;choices.add_child(settings_box)
 settings_box.add_child(recommendation)
 settings.toggled.connect(func(on):
  settings_box.visible=on
  if on: scroll.ensure_control_visible.call_deferred(settings_box)
 )
 var atmosphere_note:=Label.new();atmosphere_note.text="Seasons and daylight change automatically between matches.";atmosphere_note.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART;settings_box.add_child(atmosphere_note)
 var race_course:=OptionButton.new();race_course.name="RaceCourse"
 for route in ["unity","falls","downtown"]: race_course.add_item(str(preload("res://party/racing_routes.gd").TITLES[route]))
 race_course.selected=maxi(0,["unity","falls","downtown"].find(_last_course));choices.add_child(race_course)
 var bounce_venue:=OptionButton.new();bounce_venue.name="BounceVenue"
 bounce_venue.add_item("Unity Park Bounce Yard");bounce_venue.add_item("Downtown Rooftop Bounce")
 bounce_venue.selected=1 if KINDS.of(_last_kind).course_picker=="bounce" and _last_course=="downtown" else 0;choices.add_child(bounce_venue)
 var arena_view:=OptionButton.new();arena_view.name="ArenaCamera"
 arena_view.add_item("Shared camera");arena_view.add_item("Split screen")
 arena_view.selected=1 if _last_config.get("arena_camera","shared")=="split" else 0
 settings_box.add_child(arena_view)
 var duration:=OptionButton.new();duration.name="MatchDuration";duration.add_item("Soccer: 90 seconds");duration.add_item("Soccer: 120 seconds");duration.selected=1;settings_box.add_child(duration)
 var note:=Label.new();note.visible=false;note.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART;choices.add_child(note)
 var footer:=BoxContainer.new();footer.name="Footer";footer.vertical=panel.size.x/dp<440;lobby.add_child(footer)
 var primary:=Button.new();primary.name="StartParty";primary.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART;primary.custom_minimum_size.y=56*dp;primary.size_flags_horizontal=Control.SIZE_EXPAND_FILL;primary.disabled=not _authority();footer.add_child(primary)
 footer.add_theme_constant_override("separation",roundi(9*dp))
 settings.add_theme_font_size_override("font_size",roundi(17*dp))
 SWATCH.primary_button(primary,dp)
 racing_lobby.setup(self,panel,participant_cards,dp,{"title":title,"seats":seats,"itinerary":itinerary,"race_course":race_course,"preview":preview,"goal":goal,"primary":primary,"crew_column":crew_column,"game_picker":game_picker})
 seat_timer.timeout.connect(racing_lobby.tick)
 var refresh_format:=func():
  var cup: bool=format.selected==0
  var racing: bool=format.selected==1
  var practice: bool=format.selected==2
  var kind: String=RACE_KIND if racing else CIRCUIT[game_picker.selected]
  var copy: Dictionary=KINDS.of(kind)
  panel.set_meta("cup_format",cup)
  panel.set_meta("racing_format",racing or (practice and copy.course_picker=="race"))
  panel.set_meta("team_format",cup or (practice and bool(copy.team)))
  game_picker.disabled=not practice
  game_picker.visible=practice
  detail.visible=practice and copy.course_picker!="race"
  preview.visible=practice
  goal.visible=not cup and not racing
  var racing_lobby_shown: bool=panel.get_meta("racing_format") # Cup or a practice race: racing_lobby.gd owns the header
  game_heading.visible=not racing_lobby_shown
  crew_column.get_node("CrewHeading").visible=not racing_lobby_shown
  if racing_lobby_shown:
   if online_friends.get_parent()!=settings_box:online_friends.reparent(settings_box);settings_box.move_child(online_friends,0)

  else:
   if online_friends.get_parent()!=top:online_friends.reparent(top)
  if settings.get_parent()!=footer:settings.reparent(footer);footer.move_child(settings,mini(2,footer.get_child_count()-1))
  events.visible=cup
  race_course.visible=practice and copy.course_picker=="race"
  bounce_venue.visible=practice and copy.course_picker=="bounce"
  var path: String="res://ui/party_previews/%s.png" % kind
  preview.texture=load(path) if ResourceLoader.exists(path) else null
  preview.tooltip_text=str(copy.title)+" · Greenville"
  goal.text=str(copy.stage_goal)
  goal.tooltip_text=str(copy.description)
  itinerary.visible=cup or racing
  itinerary.text="Swamp Rabbit Trail → Main Street → Ballpark" if racing else "Blue vs. Gold   ·   3 points for a win, 1 for a tie"
  recommendation.visible=cup
  duration.visible=practice and float(copy.clock)<=0 # only kinds without a fixed clock offer a length
  arena_view.visible=true
  primary.text="Start Party Games" if cup else "Start Greenville Cup" if racing else "Play "+str(copy.title)
  participant_cards.refresh()
  racing_lobby.refresh(cup,racing,practice,kind)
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
  var kind: String=PLAYLIST.park_mix()[0].kind if cup else RACE_KIND if racing else CIRCUIT[game_picker.selected]
  var copy: Dictionary=KINDS.of(kind)
  var course: String=str(copy.course)
  if copy.course_picker=="race" and not racing: course=["unity","falls","downtown"][race_course.selected]
  elif copy.course_picker=="bounce": course="downtown" if bounce_venue.selected==1 else "unity"
  if main.me()==null and main.has_method("launch_party"):
   await main.launch_party(kind,course,c)
   return
  if not start_round(kind,course,c): note.visible=true;note.text=notice if notice!="" else "Only the room host can start.";return
  _close_menu();_resume_play()
 primary.pressed.connect(func():launch_choice.call(false))
 var warmup:=Button.new();warmup.name="WarmUp";warmup.text="Warm up";warmup.custom_minimum_size.x=130*dp
 warmup.disabled=not _authority();footer.add_child(warmup)
 footer.move_child(warmup,1)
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
 if not _authority():
  _touch_targets(_results_controls,dp)
  _layout_result_controls()
  return
 var next:=Button.new()
 var practice: bool=state.config.get("format","")=="practice"
 next.text=("Restart Cup" if state.get("cup_complete",false) else "Race again" if practice else "Next race") if KINDS.of(str(state.kind)).hud_owner!="" else "Play again" if practice else "Restart Party Games" if state.get("cup_complete",false) else "Next event"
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
 next.grab_focus()
 _layout_result_controls()
 call_deferred("_layout_result_controls")

func _layout_result_controls():
 var dp:=_party_dp()
 var view:=get_viewport().get_visible_rect().size
 if KINDS.of(str(state.get("kind",""))).hud_owner!="":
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






