# Audio autoload `Audio` (DESIGN.md "Sound"): volume settings per bus (user://settings.json, vol_* fields),
# ambience beds crossfaded by time of day, season and place, point sources at world nodes, rider audio
# (pedal cadence, freehub, tires by surface, breathing, footsteps, bell, jetpack, plane prop, touchdown),
# single bird calls from nearby perched birds, a quiet "trail life" layer of people (muted murmur near groups,
# the Cafe patio, the market and the Falls Park lawn; the odd laugh, snippet of talk, dog bark), the soft roll of Greenlink buses and the trolley (its bell as
# it pulls away), event one-shots (play_event) and the noon church bells. Reverb: SFX and Vehicle send to the
# "Tunnel" bus inside the Springer St tunnel and under bridge decks. Music: child audio/music.gd.
# Restraint (Bennett 2026-09-25: "peaceful and nature-focused", "WAY too many bird and water noises", the
# Firewatch reference; round 2: "too heavy on water and birds", "needs people sounds"): wind in the leaves is the
# quiet default; water only near the river (30 m) and the falls (100 m) on its own low-passed "Water" bus; birds
# as occasional single calls (each at most once per 20 s, at most 2 per 10 s, none at night); people at most
# -28 LUFS within 5 m, none 22:00-07:00; no traffic, horns or engines; at most MAX_BEDS beds and a fixed pool of event voices (no player is
# created per event). Levels: game/assets/v2/audio/manifest.json gain_db (tools/audio/mix.json targets).
# ponytail: it polls main (me(), env, content, save, wj, wildlife, World) instead of needing signals, so the
# game scripts only need the hook lines in README "Audio". Streams: tools/audio/synth.py, import_field.py.
extends Node

signal bell_rung(rider: Node)      # for whoever is waiting to hear it (content/trishaw_ride.gd)
const DIR := "res://assets/v2/audio/%s.ogg"
const QUIET = preload("res://world/quiet.gd")
const BED_EVERY := 0.06  # the sound beds fade over seconds: about fifteen steps a second are plenty
var _bed_t := 0.0
const LoadGate = preload("res://world/load_gate.gd")  # b33: threaded loads share one capped gate
const MANIFEST := "res://assets/v2/audio/manifest.json"
const SETTINGS := "user://settings.json"
const VOLS := {"master": "Master", "ambience": "Ambience", "sfx": "SFX", "vehicle": "Vehicle", "music": "Music", "ui": "UI"}
const VOL_LABEL := {"master": "Master volume", "ambience": "Ambience", "sfx": "Effects", "vehicle": "Vehicles", "music": "Music", "ui": "Interface"}
const BEDS := ["wind_light", "wind_mountain", "river_reach", "river_falls_near", "river_falls_far", "city_hum_day", "city_hum_night",
	"cicadas_summer_evening", "crickets_night", "spring_peepers_night", "rain_light", "leaves_rustle_fall"]
const OPTIONAL := ["trail_dusk", "trolley_stop"]  # beds that exist only as Bennett's own recordings (tools/audio/import_field.py)
const WATER := ["river_reach", "river_falls_near", "river_falls_far"]  # on the "Water" bus (low-passed with distance)
const MAX_BEDS := 5
const RIDER_LOOPS := ["freehub_click_loop", "chain_pedal_loop", "tire_asphalt", "tire_brick", "tire_grass", "tire_gravel", "tire_boards",
	"jetpack_thrust_loop", "prop_engine_loop"]
const GROUND_RIDER_LOOPS := ["freehub_click_loop", "chain_pedal_loop", "tire_asphalt", "tire_brick", "tire_grass", "tire_gravel", "tire_boards"]
const LOOPS := ["freehub_click_loop", "chain_pedal_loop", "tire_asphalt", "tire_brick", "tire_grass", "tire_gravel", "tire_boards",
	"jetpack_thrust_loop", "prop_engine_loop", "bus_roll_loop", "fountain_jets", "splash_pad",
	"playground_kids_distant", "market_crowd_distant", "people_murmur"]
const EVENTS := ["party_comic_bonk","party_comic_pow","party_comic_bop","party_explosion","party_turret_fire","party_turret_overheat","party_knockdown","party_zap","party_powerup","party_drift","party_drift_boost","party_final_lap","party_fort_down","party_overtime","party_duck_squeak","party_duck_quack","party_duck_splash","party_falls_roar","party_duck_fanfare","party_race_draft","party_race_carve","party_race_landing","party_spring","party_blaster_pew","party_race_boost","party_race_launch","party_race_hit","party_race_guard","party_race_pickup","party_race_lap","party_soccer_kick","party_soccer_bounce_soft","party_soccer_bounce_hard","party_soccer_goal","party_swing","party_bat_hit","party_bag_launch","party_bag_land","party_trail_warning","party_trail_penalty","party_countdown", "party_countdown_urgent", "party_finish", "party_shot_foam", "party_shot_paint", "party_shot_pickleball", "party_fall", "party_seek", "party_crown", "party_wave", "party_tick", "party_go", "party_ring", "party_pickup", "party_tag", "party_round", "party_cup", "party_pop", "party_bump", "freehub_click", "bus_door", "church_bell", "church_bell_noon", "ui_click", "ui_confirm", "ui_back", "coin_pickup",
	"quest_complete", "victory_chime", "park_discovered", "photo_shutter", "hammock_creak", "plane_touchdown", "bicycle_bell", "fireworks_burst",
	"thunder_distant", "trolley_bell", "demo_wrecking_ball", "demo_debris_crash", "demo_bulldozer_push", "demo_dump_truck_dump"]
# b37 DISTRICT demolition loops (Audio.sfx_loop; not beds: no entry in all_streams) and the parade crowd bed
const SFX_LOOPS := ["demo_bulldozer_loop", "demo_dump_truck_loop", "parade_crowd_cheer"]
const BIRD_SPECIES := ["cardinal", "blue_jay", "mockingbird", "wren", "robin", "chickadee", "titmouse", "dove"]
const VARIANTS := {"party_comic_bonk": 3, "party_comic_pow": 3, "party_comic_bop": 3, "party_explosion": 2, "party_turret_fire": 4, "party_drift": 3, "party_duck_squeak": 3, "party_duck_splash": 2, "party_round": 3, "party_cup": 3, "fireworks_burst": 3, "thunder_distant": 3, "trolley_bell": 2, "demo_wrecking_ball": 3, "demo_debris_crash": 3, "demo_bulldozer_push": 2, "laugh": 6, "chatter": 6, "dog_bark": 4}  # play_event picks <name>_1..N at random (and bird_<species>: 3)
const MUTED := ["horn"]  # traffic.gd honks at a blocking player: retired with the other traffic sounds (Bennett 2026-09-25)
const COOLDOWN := {"church_bell_noon": 50.0, "church_bell": 4.0, "bicycle_bell@": 10.0, "bicycle_bell": 0.4, "trolley_bell": 4.0, "bus_door": 3.0, "thunder_distant": 6.0,
	# b93 Party: rapid cues rattle instead of stacking; round-state stings never double up
	"party_turret_fire": 0.07, "party_comic_bonk": 0.05, "party_comic_pow": 0.05, "party_comic_bop": 0.05, "party_drift": 0.12,
	"party_turret_overheat": 0.6, "party_final_lap": 2.0, "party_fort_down": 2.0, "party_overtime": 2.0,
	"party_duck_squeak": 0.06, "party_duck_quack": 0.15, "party_duck_splash": 0.05, "party_falls_roar": 1.0, "party_duck_fanfare": 2.0}
const FAR := ["church", "fireworks", "thunder"]   # positional events heard across town
const POOL_2D := 4
const POOL_3D := 6
# A full couch should still hear hits and goals over a volley. This limit spans
# both spatial remote shots and the local, centered shot feedback.
const EVENT_VOICE_LIMITS := {"party_blaster_pew":2,"party_spring":2,"party_comic_bonk":3,"party_comic_pow":3,"party_comic_bop":3,"party_explosion":2,"party_turret_fire":3,"party_turret_overheat":1,"party_knockdown":2,"party_zap":3,"party_powerup":2,"party_drift":2,"party_drift_boost":2,"party_final_lap":1,"party_fort_down":1,"party_overtime":1,"party_duck_squeak":3,"party_duck_quack":2,"party_duck_splash":3,"party_falls_roar":1,"party_duck_fanfare":1}
const MAX_VOICES := 18                            # every playing player Audio owns (beds, loops, points, pools): check_audio.gd
const BIRD_CAP := 2                               # bird calls per 10 s, anywhere
const PEOPLE := ["laugh", "chatter", "dog_bark"]  # people one-shots (tools/audio/fetch_field.sh -> import_field.py --oneshots)
const PEOPLE_CAP := 2                             # people one-shots per 10 s
const QUIET_H := Vector2(22.0, 7.0)               # no people sounds from 22:00 to 07:00
const PEOPLE_R := 30.0                            # m: groups, pairs and dogs farther away stay quiet
const PEOPLE_BUS_DB := -10.0                      # the "People" bus level: players sit 10 dB hotter so max_db (>= -24) can stop
                                                  # the inverse-distance boost inside 5 m (people never exceed their level)
const BIRD_R := 45.0                              # m: perched birds farther away stay quiet
const SURFACES := ["grass", "asphalt", "boards", "gravel", "brick"]
const DAWN := Vector2(5.5, 7.5)
const DUSK := {"spring": Vector2(19.0, 21.0), "summer": Vector2(19.0, 21.5), "fall": Vector2(18.0, 20.5), "winter": Vector2(17.0, 19.0)}
const GROUND_M := 275.5  # data/heightmap_4m.json ground_m: world Y 0 (Liberty Bridge ground) in m above sea level
# ponytail: hand-drawn downtown outline around Main St from Heritage Green to Fluor Field (world x, z).
const DOWNTOWN := [Vector2(250, -1650), Vector2(850, -1650), Vector2(650, -900), Vector2(450, -300), Vector2(250, 200),
	Vector2(-300, 560), Vector2(-900, 560), Vector2(-850, 200), Vector2(-250, -100), Vector2(-100, -700), Vector2(80, -1200)]
# name fragment (collider or any ancestor, lowercase) -> surface
const SURFACE_KEYS := [["bridge", "boards"], ["deck", "boards"], ["boardwalk", "boards"], ["brick", "brick"], ["paver", "brick"],
	["main_st", "brick"], ["mulch", "mulch"], ["gravel", "gravel"], ["grass", "grass"], ["park", "grass"]]
const TIRE := {"boards": "tire_boards", "brick": "tire_brick", "mulch": "tire_gravel", "grass": "tire_grass", "gravel": "tire_gravel", "asphalt": "tire_asphalt"}
const TIRE_FULL := 8.0     # m/s where the tyre reaches its mix level (-24 LUFS); walking pace sits ~10 dB under it
const ASPHALT_TIRE_TRIM_DB := -10.0  # Bennett P20: the asphalt roll sits behind the outdoor soundscape
const SURFACE_HYSTERESIS := 0.3       # seconds of stable ray samples before swapping a tyre loop
const XFADE := 0.3         # s: rider loops crossfade (surface changes, pedal <-> freehub)
const STEP := {"boards": "boards", "grass": "grass", "mulch": "gravel", "gravel": "gravel", "brick": "brick", "asphalt": "asphalt"}  # b40: own brick steps; mulch / leaf litter crunches
const WHEELS := ["bike", "ebike", "trishaw", "bmx", "cargo_bike"]
const GEAR := {"bike": 2.8, "ebike": 3.6, "trishaw": 1.8, "bmx": 2.2, "cargo_bike": 2.6}  # wheel turns per crank turn; 2.1 m wheel circumference
const CADENCE_REF := 80.0  # rpm of chain_pedal_loop at pitch 1
# point sources: landmark id -> [stream, dB relative to its manifest gain, unit_size m, max_distance m]
const POINTS := {"unity_park_playground": ["playground_kids_distant", 0.0, 10.0, 120.0], "unity_park_splash_pad": ["splash_pad", 0.0, 6.0, 80.0]}

const SOUNDTRACKS := ["Full soundtrack", "Artist recordings only", "Nature sounds only"]
enum { FULL, ARTISTS, NATURE }
var soundtrack := FULL
signal soundtrack_changed
signal music_volume_changed

var vol := {"master": 1.0, "ambience": 0.8, "sfx": 0.9, "vehicle": 0.8, "music": 0.7, "ui": 0.7}
var rain := 0.0            # 0..1 for a later weather system
var ballgames := true      # hook: false to silence Fluor Field; game nights = spring/summer 18:30-22:30
var man := {}              # manifest.json: name -> {gain_db, lufs, tp, source, ...}
var beds := {}             # bed -> AudioStreamPlayer
var gains := {}            # bed -> current linear gain
var target := {}           # bed -> target linear gain (updated at 4 Hz)
var loops := {}            # rider loop -> AudioStreamPlayer
var loop_db := {}          # rider loop -> level (dB) while on
var loop_w := {}           # rider loop -> crossfade weight 0..1
var _loop_level := {}      # rider loop -> its last level (dB) while on: what it fades out from
var _bed_mix := {}         # the beds that play now or fade in, chosen from `target`
var people_log: Array[float] = []  # times of the recent people one-shots (PEOPLE_CAP per 10 s)
var _people_next := {}     # "laugh" / "chatter" / "dog_bark" -> earliest next time
var murmur_w := 0.0        # murmur target weight (0..1, by group size)
var surface := "asphalt"   # under the local rider, from the 10 Hz raycast
var _surface_candidate := "asphalt"
var _surface_candidate_s := 0.0
var tyre_switch_count := 0   # focused P20 cadence evidence (all tyre surfaces)
var tyre_start_offsets: Array[float] = []  # most recent 32 starts, seconds into the 4 s file
var _tyre_pitch_drift := {}  # each surface switch varies the roll by at most 2 %
var _surface_probe_bucket := -1
var _surface_probe_count := 0  # focused Low-tier cadence guard
var reverb := false
var water_db := -80.0      # Water bus volume (the loudest water bed's gain)
var water_hz := 16000.0    # Water bus low-pass cutoff (distance to the nearest water)
var place := {"falls_m": 1e9, "river_m": 1e9, "downtown_m": 1e9, "elev_m": 0.0}
var bird_boost := 0.0       # b40: 0..1 near Unity Park (more birdsong)
var bird_log: Array[float] = []  # times of the recent bird calls (BIRD_CAP per 10 s)
var _bird_next := {}       # bird key -> time of its next call
var _bird_ride := -1.0     # while she rides: time of the next call of whichever bird is nearest (-1 = not riding)
const BIRD_RIDE_V := 4.0   # m/s: from here on she counts as riding past
var _now := 0.0            # seconds of unpaused audio time
var _pool2d: Array[AudioStreamPlayer] = []
var _pool3d: Array[AudioStreamPlayer3D] = []
var _pts: Array[AudioStreamPlayer3D] = []  # point sources parented to world nodes
var _recent := {}          # event -> time last started (COOLDOWN)
var _rivers := []          # [PackedVector2Array, the box round it] per wj.river line
var _stops := []           # trolley stop kerb points (Vector2)
var _t := 0.0
var _ears_turn := false
var _step_t := 0.0
var _last := {}
var _interior_muted := false
var _menu_bus_mutes := {}
var _preview_key := ""       # the volume slider the player is dragging: its bus stays audible in a menu
var _preview_until := 0.0
var solo_music := false      # a story scene (Steve Eager's concert): Master + Music only, no world ambience
var _world: Node
var _cache := {}
var _warm_queue := []
var _warming := {}
var played: Array[String] = []  # last 32 events, for checks
var music: Node                  # audio/music.gd: the generative score on the Music bus

const GRASS_TIRE_TRIM_DB := -8.0

func _init():
	if AudioServer.get_bus_index("GrassTyre") < 0:
		AudioServer.add_bus()
		var bus := AudioServer.bus_count - 1
		AudioServer.set_bus_name(bus, "GrassTyre")
		AudioServer.set_bus_send(bus, "Vehicle")
		var filter := AudioEffectLowPassFilter.new()
		filter.cutoff_hz = 1800.0
		AudioServer.add_bus_effect(bus, filter)
	if AudioServer.get_bus_index("Rain") < 0:
		AudioServer.add_bus()
		var bus := AudioServer.bus_count - 1
		AudioServer.set_bus_name(bus, "Rain")
		AudioServer.set_bus_send(bus, "Ambience")
		AudioServer.set_bus_volume_db(bus, -5.0)
		var filter := AudioEffectLowPassFilter.new()
		filter.cutoff_hz = 2200.0
		AudioServer.add_bus_effect(bus, filter)
	music = load("res://audio/music.gd").new()
	music.name = "Music"
	add_child(music)
	var j = JSON.parse_string(FileAccess.get_file_as_string(MANIFEST)) if FileAccess.file_exists(MANIFEST) else null
	man = j if j is Dictionary else {}
	for n in RIDER_LOOPS:
		var p := AudioStreamPlayer.new()
		p.stream = stream(n)
		p.bus = "GrassTyre" if n == "tire_grass" else "SFX" if n.begins_with("breath") else ("AsphaltTyre" if n == "tire_asphalt" else "Vehicle")
		p.volume_db = -80.0
		add_child(p)
		loops[n] = p
		loop_db[n] = -80.0
		loop_w[n] = 0.0
	for i in POOL_2D:
		var p := AudioStreamPlayer.new()
		add_child(p)
		_pool2d.append(p)
	for i in POOL_3D:
		var p := AudioStreamPlayer3D.new()
		add_child(p)
		_pool3d.append(p)
	for n in all_streams():
		if not _cache.has(n): _warm_queue.append(n)

func _ready():
	process_mode = Node.PROCESS_MODE_ALWAYS
	load_settings()
	get_tree().node_added.connect(_on_node_added)
	get_viewport().size_changed.connect(_refit_focused_volume)
	get_viewport().gui_focus_changed.connect(_menu_tick)

# --- streams, events ------------------------------------------------------------------------------

func stream(n: String) -> AudioStream:
	if not _cache.has(n):
		var s: AudioStream
		if _warming.has(n):
			s = LoadGate.fetch(DIR % n)
			_warming.erase(n)
		elif ResourceLoader.exists(DIR % n): s = load(DIR % n)
		if s is AudioStreamOggVorbis:
			s.loop = n in BEDS or n in OPTIONAL or n in LOOPS or n in SFX_LOOPS
		_cache[n] = s
	return _cache[n]

# manifest gain (dB) that brings a file to its mix target; unknown files sit low
func gain(n: String) -> float:
	return float(man.get(n, {}).get("gain_db", -30.0))

# Warm sounds in small batches; disk reads and Ogg parsing run on workers.
func _warm_streams():
	if OS.get_name() == "Linux":
		return  # keep GDExtension registration on the main thread for native Linux builds
	for i in mini(2, _warm_queue.size()):
		if not LoadGate.room(): break  # world loads first; warming is opportunistic
		var n: String = _warm_queue.pop_front()
		if _cache.has(n): continue
		if ResourceLoader.exists(DIR % n) and LoadGate.request(DIR % n) == OK:
			_warming[n] = true
	var completed := 0
	for n in _warming.keys():
		var status := LoadGate.status(DIR % n)
		if status == ResourceLoader.THREAD_LOAD_LOADED:
			stream(n)
			completed += 1
		elif status == ResourceLoader.THREAD_LOAD_FAILED:
			_warming.erase(n)
			_cache[n] = null
		if completed >= 2: break

func all_streams() -> Array:
	var a: Array = BEDS + LOOPS
	for k in OPTIONAL:
		if ResourceLoader.exists(DIR % k):
			a.append(k)
	for k in EVENTS:
		if VARIANTS.has(k):
			for i in VARIANTS[k]:
				a.append("%s_%d" % [k, i + 1])
		else:
			a.append(k)
	for k in PEOPLE:
		for i in VARIANTS[k]:
			if ResourceLoader.exists(DIR % ("%s_%d" % [k, i + 1])):
				a.append("%s_%d" % [k, i + 1])
	for sp in BIRD_SPECIES:
		for i in 3:
			a.append("bird_%s_%d" % [sp, i + 1])
	for s in SURFACES:
		for i in 4:
			a.append("step_%s_%d" % [s, i + 1])
	return a

static func event_priority(event: String) -> int:
	if event.begins_with("party_cup") or event in ["party_finish","party_soccer_goal","quest_complete","victory_chime"]:return 100
	if event in ["party_final_lap","party_fort_down","party_overtime","party_duck_fanfare","party_falls_roar"]:return 100
	if event in ["party_race_hit","party_go","party_explosion","party_knockdown"]:return 80
	if event in ["party_comic_bonk","party_comic_pow","party_comic_bop","party_zap"]:return 70
	if event in ["party_powerup","party_drift_boost","party_turret_overheat"]:return 50
	if event in ["party_race_guard","party_race_lap","party_tag"]:return 70
	if event.begins_with("ui_"):return 60
	if event in ["party_race_landing","party_fall"]:return 50
	if event.begins_with("party_"):return 30
	return 10

func _voice(is3d: bool, priority:=0) -> Node:
	var pool: Array = _pool3d if is3d else _pool2d
	var best: Node = null
	var most := -1.0
	var lowest := 2147483647
	for p in pool:
		if not p.playing:
			return p
		var l: float = p.stream.get_length() if p.stream else 1.0
		var f: float = p.get_playback_position() / maxf(l, 0.01)
		var importance:=int(p.get_meta("event_priority",0))
		# Preserve the meaningful part of a goal, block or result cue when a
		# simultaneous volley fills the pool. Quieter incidental sounds wait.
		if importance>priority and f<.88:continue
		if importance<lowest or (importance==lowest and f>most):
			lowest=importance
			most = f
			best = p
	if best:best.stop()
	return best

# One-shot on the UI bus (ui_*) or SFX; positional when `at` is a Vector3. Returns the pooled player (or null
# when muted, on cooldown or missing). Peaks never exceed -6 dBFS whatever `db` a caller adds.
func play_event(n: String, at = null, db := 0.0, pitch := 1.0, importance: int=-1) -> Node:
	var base := n
	if base in MUTED:
		return null
	var key := base
	if base == "bicycle_bell" and at is Vector3:
		if pitch < 0.8:  # ponytail: the trolley rings bicycle_bell at pitch 0.55 (crowd/trolley.gd) -> its own bell
			base = "trolley_bell"
			key = base
			pitch = 1.0
		else:  # NPC cyclists passing: a soft, rare ding
			key = "bicycle_bell@"
			db -= 4.0
	if COOLDOWN.has(key) and _now - float(_recent.get(key, -1e9)) < COOLDOWN[key]:
		return null
	n = base
	if VARIANTS.has(n):
		n = "%s_%d" % [n, randi_range(1, VARIANTS[n])]
	elif n.begins_with("bird_") and not ResourceLoader.exists(DIR % n):
		n = "%s_%d" % [n, randi_range(1, 3)]
	var s := stream(n)
	if s == null:
		return null
	var priority:=event_priority(base) if importance<0 else clampi(importance,0,100)
	if EVENT_VOICE_LIMITS.has(base):
		var active:=0
		for voice in _pool2d+_pool3d:
			if voice.playing and voice.get_meta("event_name","")==base:active+=1
		if active>=int(EVENT_VOICE_LIMITS[base]):return null
	var p: Node = _voice(at is Vector3,priority)
	if p==null:return null
	p.set_meta("event_priority",priority)
	p.set_meta("event_name",base)
	_recent[key] = _now
	played.append(n)
	if played.size() > 32:
		played.remove_at(0)
	if music and music.FANFARE.has(n):
		music.fanfare(n, s.get_length())
	p.stream = s
	p.bus = "UI" if n.begins_with("ui_") else "SFX"
	p.volume_db = minf(gain(n) + db, -6.0 - float(man.get(n, {}).get("tp", -3.0)))
	p.pitch_scale = pitch
	if at is Vector3:
		p.global_position = at
		var far := FAR.any(func(f): return n.begins_with(f))
		var bird := n.begins_with("bird_")
		var person := PEOPLE.any(func(f): return n.begins_with(f)) or key == "bicycle_bell@"
		if person and AudioServer.get_bus_index("People") >= 0:
			p.bus = "People"
			p.volume_db -= PEOPLE_BUS_DB
		p.unit_size = 80.0 if far else (5.0 if bird or person else 8.0)  # people: their mix level holds out to 5 m, never louder
		p.max_distance = 3000.0 if far else (BIRD_R + 10.0 if bird else (PEOPLE_R + 15.0 if person else 150.0))
		p.max_db = clampf(p.volume_db, -24.0, 6.0)  # no boost when closer than unit_size (max_db floor: -24)
	p.play()
	return p

# b37: Audio.sfx(id, pos, db, pitch) is play_event under a friendlier name (demolition sounds: demo_wrecking_ball,
# demo_debris_crash, demo_bulldozer_push, demo_dump_truck_dump). Audio.sfx_loop(id, parent, db) starts a looping
# positional engine (demo_bulldozer_loop, demo_dump_truck_loop) that follows `parent` and fades in; sfx_stop fades it out.
func sfx(id: String, at = null, db := 0.0, pitch := 1.0) -> Node:
	return play_event(id, at, db, pitch)

func sfx_loop(id: String, parent: Node3D, db := 0.0) -> Node:
	var s := stream(id)
	if s == null or parent == null:
		return null
	var p := AudioStreamPlayer3D.new()
	p.stream = s
	p.bus = "SFX"
	p.unit_size = 10.0
	p.max_distance = 140.0
	p.volume_db = -60.0
	p.set_meta("sfx_db", gain(id) + db)
	parent.add_child(p)
	p.play()
	create_tween().tween_property(p, "volume_db", gain(id) + db, 0.8)
	return p

func sfx_stop(p: Node, fade := 0.6):
	if p == null or not is_instance_valid(p):
		return
	var tw := p.create_tween()
	tw.tween_property(p, "volume_db", -60.0, fade)
	tw.tween_callback(p.queue_free)

func _on_node_added(n: Node):  # every button in the game clicks; Back/Resume/Close go back, buy/start confirm
	if n is AudioStreamPlayer or n is AudioStreamPlayer3D or n is AudioStreamPlayer2D:
		if n.bus == "Master": n.bus = "SFX"
	if n is BaseButton:
		n.pressed.connect(func():
			var t: String = n.text.to_lower() if "text" in n else ""
			play_event("ui_back" if t in ["resume", "back", "close", "close (m)", "quit to title", "cancel"] else ("ui_confirm" if t.begins_with("buy") or t.begins_with("host co-op") or t in ["continue", "new game", "wear", "join", "offline"] else "ui_click")))
	if n is CharacterBody3D and n.has_signal("jump_started") and n.has_signal("landed"):  # a rider (player/player.gd), both on a shared screen
		# Moving a rider between the world and an interior fires node_added again.
		var hop := _hop.bind(n)
		var land := _landing.bind(n)
		if not n.jump_started.is_connected(hop): n.jump_started.connect(hop)
		if not n.landed.is_connected(land): n.landed.connect(land)

# Walking through a menu with the stick, the D-pad or the arrow keys ticks softly, one tick for each step. A menu that opens
# and picks its first button by itself stays quiet, and so does the mouse.
var _menu_tick_ms := 0
func _menu_tick(_control: Control):
	var now := Time.get_ticks_msec()
	if now - _menu_tick_ms < 70: return
	for step in ["ui_up", "ui_down", "ui_left", "ui_right", "ui_focus_next", "ui_focus_prev"]:
		if Input.is_action_pressed(step):
			_menu_tick_ms = now
			play_event("ui_click", null, -9.0, 1.3)
			return

# A hop and its landing, soft enough to stay behind the wind.
func _hop(rider: Node):
	if _hears(rider): play_event("party_spring", null, -9.0, randf_range(0.96, 1.05))

func _landing(impact: float, rider: Node):
	if _hears(rider) and impact < 8.0:  # a harder one is a fall, and that has its own sound (rider_fall)
		play_event("party_race_landing", null, clampf(impact - 14.0, -11.0, -6.0), randf_range(0.94, 1.04))

func _hears(rider: Node) -> bool:
	return rider.is_inside_tree() and rider.is_multiplayer_authority() and not get_tree().paused

# The player's bell (player.gd, the "bell" action: B, gamepad X/Square; a touch button calls it too): on
# wheels only, pitch 1.0, 0.4 s cooldown (COOLDOWN). It leaves the ways of the people unchanged, but somebody
# near may wave, call a hello or ring back (crowd/hello.gd). Every way to ring comes through here, for both riders.
func ring_bell(p: Node = null) -> bool:
	p = p if p else _me()
	if p == null or not ("mode" in p) or p.mode not in WHEELS + ["skates", "longboard", "scooter"]:
		return false
	if play_event("bicycle_bell", null, 0.0, 1.0) == null:
		return false
	var street := get_node_or_null("/root/Crowd")
	if street and street.has_method("bell_heard"): street.bell_heard(p)
	bell_rung.emit(p)
	return true

# A cyclist rings back (crowd/hello.gd): she hears it even if another bell rang on the trail a moment ago.
func bell_back(at: Vector3) -> Node:
	_recent.erase("bicycle_bell@")
	return play_event("bicycle_bell", at, 4.0, 1.14)

# Every playing player Audio owns, by kind (beds, loops, points, events) and in total.
func voices() -> Dictionary:
	var c := {"beds": 0, "loops": 0, "points": 0, "events": 0}
	for k in beds:
		c.beds += int(beds[k].playing)
	for k in loops:
		c.loops += int(loops[k].playing)
	for p in _pts:
		c.points += int(is_instance_valid(p) and p.playing)
	for p in _pool2d + _pool3d:
		c.events += int(p.playing)
	c.total = c.beds + c.loops + c.points + c.events
	return c

# --- settings (user://settings.json: vol_<bus> fields next to env.gd's quality) -------------------

func load_settings():
	var s = JSON.parse_string(FileAccess.get_file_as_string(SETTINGS)) if FileAccess.file_exists(SETTINGS) else null
	if s is Dictionary:
		soundtrack = clampi(int(s.get("soundtrack", FULL)), FULL, NATURE)
		for k in vol:
			vol[k] = clampf(float(s.get("vol_" + k, vol[k])), 0.0, 1.0)
	apply_volumes()

func save_settings():
	var s = JSON.parse_string(FileAccess.get_file_as_string(SETTINGS)) if FileAccess.file_exists(SETTINGS) else null
	if not s is Dictionary:
		s = {}
	s["soundtrack"] = soundtrack
	for k in vol:
		s["vol_" + k] = snappedf(vol[k], 0.01)
	var file := FileAccess.open(SETTINGS, FileAccess.WRITE)
	if file: file.store_string(JSON.stringify(s))  # a full disk: the setting still holds for this ride

# A seat with a view lowers Ambience and Music itself (interact/sit.gd) and later adds the same amount back. Closing the
# pause menu on that bench used to undo the first half only, and both stayed 5 dB too loud after she stood up.
var _bus_set := {}           # "ambience" / "music" -> the level last set here
func apply_volumes():
	for k in vol:
		var i := AudioServer.get_bus_index(VOLS[k])
		if i >= 0:
			var db := linear_to_db(maxf(vol[k], 0.0001))
			var seat := 0.0
			if k in ["ambience", "music"]:
				if _bus_set.has(k): seat = clampf(AudioServer.get_bus_volume_db(i) - float(_bus_set[k]), -12.0, 0.0)
				_bus_set[k] = db
			AudioServer.set_bus_volume_db(i, db + (seat if seat < -0.01 else 0.0))
			AudioServer.set_bus_mute(i, vol[k] <= 0.001 or (k == "music" and soundtrack == NATURE))
	if music != null:
		music.apply_volume_settings()

func set_soundtrack(mode: int):
	soundtrack = clampi(mode, FULL, NATURE)
	apply_volumes()
	save_settings()
	soundtrack_changed.emit()

func now_playing(main: Node) -> String:
	if soundtrack == NATURE: return "Nature sounds only"
	if vol.music <= 0.001 or vol.master <= 0.001: return "Music muted"
	var life = main.get("lifestyle")
	if life and life.backing and life.backing.playing: return "Greenville · Steve Eager"
	if music and soundtrack == FULL and music.story_id() != "":
		var id: String = music.story_id().get_file().get_basename()
		if id == "pinckney": return "The Long Way Home"
		if id == "noma": return "Under the Dogwoods"
		return str(music._score_manifest().get(id, {}).get("title", id.capitalize()))
	if life and life.mission_music:
		var track: String = life.mission_music.selected
		if track in ["gymnopedie", "liebestraume"]: return track.capitalize() + " · Ben Lord"
		if track != "" and soundtrack == FULL: return track.capitalize()
	if soundtrack == FULL and music:
		if music._box == 2: return "December Music Box"
		if music._score_rest <= 0 and music.mood != "" and not music.resting:
			return str(music._score_manifest().get(music.mood, {}).get("title", music.mood.capitalize()))
	return "Sounds of Greenville"

func set_volume(k: String, v: float):
	vol[k] = clampf(v, 0.0, 1.0)
	apply_volumes()
	if k in ["music","master"]: music_volume_changed.emit()
	save_settings()
	# A menu mutes every bus but Master and Music, so a slider changed in Settings was inaudible. Keep the bus
	# the player is dragging at its own level for a moment so the change can be heard (and adjusted).
	_preview_key = k
	_preview_until = Time.get_ticks_msec() / 1000.0 + 3.0

# The volume sliders for a settings panel (menus.gd adds this box).
func sliders() -> VBoxContainer:
	var menus: Script = load("res://ui/menus.gd")
	var box := VBoxContainer.new()
	box.name = "VolumeControls"
	box.add_theme_constant_override("separation", 6)
	for k in ["master", "ambience", "sfx", "vehicle", "music", "ui"]:
		var row := PanelContainer.new()
		row.name = "VolumeRow_" + k
		var normal: StyleBoxFlat = menus._box(Color(menus.INK, 0.28), Color(menus.ACCENT, 0.18), 1, 13, 16, 5)
		var selected: StyleBoxFlat = menus._box(Color(menus.ACCENT, 0.18), Color(menus.GOLD, 0.95), 2, 13, 16, 5)
		selected.border_width_left = 4
		row.add_theme_stylebox_override("panel", normal)
		var content := HBoxContainer.new()
		content.add_theme_constant_override("separation", 12)
		content.custom_minimum_size.y = 48
		var l := Label.new()
		l.name = "VolumeLabel"
		l.text = VOL_LABEL[k]
		l.custom_minimum_size.x = 134
		l.set_meta("nowrap",true)
		l.add_theme_font_override("font",preload("res://ui/ui_fonts.gd").bold())
		var percent := Label.new()
		percent.name = "Percent"
		percent.custom_minimum_size.x = 48
		percent.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		percent.text = "%d%%" % roundi(vol[k] * 100.0)
		percent.set_meta("nowrap",true)
		percent.add_theme_font_override("font",preload("res://ui/ui_fonts.gd").bold())
		var s := HSlider.new()
		s.name = "vol_" + k
		s.set_meta("volume_bus", k)
		s.set_meta("focus_row", row)
		s.max_value = 1.0
		s.step = 0.05
		s.value = vol[k]
		s.custom_minimum_size.y = 30
		s.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		s.scrollable = false  # Scrolling the Settings page must not change the volume.
		s.tooltip_text = "%s · Left / right to adjust · Up / down to choose" % VOL_LABEL[k]
		s.value_changed.connect(func(x):
			percent.text = "%d%%" % roundi(x * 100.0)
			set_volume(k, x))
		s.focus_entered.connect(func():
			row.add_theme_stylebox_override("panel", selected)
			row.set_meta("selected", true)
			l.add_theme_color_override("font_color", menus.GOLD)
			percent.add_theme_color_override("font_color", menus.GOLD)
			_ensure_volume_row.call_deferred(row, s))
		s.focus_exited.connect(func():
			row.add_theme_stylebox_override("panel", normal)
			row.set_meta("selected", false)
			l.remove_theme_color_override("font_color")
			percent.remove_theme_color_override("font_color"))
		content.add_child(l)
		content.add_child(s)
		content.add_child(percent)
		row.add_child(content)
		box.add_child(row)
	return box

func _ensure_volume_row(row: Control, slider: HSlider):
	# Follow-focus and container sorting can move the slider after focus_entered.
	# Reveal its whole labelled row once those GUI updates have settled.
	await get_tree().process_frame
	await get_tree().process_frame
	if not is_instance_valid(row) or not is_instance_valid(slider) or not slider.has_focus(): return
	var parent: Node = row.get_parent()
	while parent:
		if parent is ScrollContainer:
			var visible_rect: Rect2 = parent.get_global_rect()
			var row_rect := row.get_global_rect()
			if row_rect.position.y < visible_rect.position.y:
				parent.scroll_vertical -= ceili(visible_rect.position.y - row_rect.position.y)
			elif row_rect.end.y > visible_rect.end.y:
				parent.scroll_vertical += ceili(row_rect.end.y - visible_rect.end.y)
		parent = parent.get_parent()

func _refit_focused_volume():
	var slider := get_viewport().gui_get_focus_owner()
	if slider is HSlider and slider.has_meta("volume_bus") and slider.has_meta("focus_row"):
		_ensure_volume_row.call_deferred(slider.get_meta("focus_row"), slider)

func set_reverb(on: bool):
	if on == reverb and _last.has("reverb_set"):
		return
	reverb = on
	_last.reverb_set = true
	for b in ["SFX", "Vehicle"]:
		var i := AudioServer.get_bus_index(b)
		if i >= 0:
			AudioServer.set_bus_send(i, "Tunnel" if on else "Master")

# --- ambience: pure mixing rules (tools/check_audio.gd) ---------------------------------------------

static func _win(h: float, a: float, b: float, f := 0.5) -> float:  # 1 inside [a, b] hours (wraps), f-hour fades across the edges
	var x := fposmod(h - a + f / 2.0, 24.0)
	return clampf(minf(x / f, (fposmod(b - a, 24.0) + f - x) / f), 0.0, 1.0)

static func _ramp(x: float, from: float, to: float) -> float:
	return clampf((x - from) / (to - from), 0.0, 1.0)

static func time_beds(h: float, season: String) -> Dictionary:
	var dk: Vector2 = DUSK.get(season, DUSK.fall)
	var day := _win(h, DAWN.y, dk.x)
	var dusk := _win(h, dk.x, dk.y)
	var night := _win(h, dk.y, DAWN.x)
	var winter := season == "winter"
	return {"wind_light": minf(0.6 + 0.3 * day + (0.2 if winter else 0.0), 1.0),  # the quiet default: a breeze in the leaves
		"cicadas_summer_evening": dusk * float(season == "summer"),
		"leaves_rustle_fall": (dusk + 0.5 * day) * 0.7 * float(season == "fall"),
		"crickets_night": night * float({"summer": 1.0, "fall": 0.8, "spring": 0.2}.get(season, 0.0)) + dusk * float({"summer": 0.4, "fall": 0.4}.get(season, 0.0)),
		"spring_peepers_night": (night + 0.5 * dusk) * float(season == "spring"),
		"trail_dusk": dusk}

# Water: the falls within 100 m (the plunge pool bed inside 50 m, full inside 10 m), the river within 30 m of
# its banks, steep curves, silent beyond.
const FALLS_FAR_M := 160.0  # b40: the far roar begins this far out (was 100 m), so walking in it swells for longer
static func water(c: Dictionary) -> Dictionary:
	var near := pow(_ramp(c.falls_m, 50.0, 10.0), 1.5)
	return {"river_falls_near": near, "river_falls_far": pow(_ramp(c.falls_m, FALLS_FAR_M, 25.0), 2.0) * (1.0 - near),
		"river_reach": pow(_ramp(c.get("river_m", 1e9), 30.0, 5.0), 2.0) * (1.0 - near)}

# Water bus low-pass: open within 20 m of the water, then darker with distance (4.4 kHz at 50 m, 1.9 kHz at 100 m).
static func water_cutoff(c: Dictionary) -> float:
	var d := minf(c.falls_m, c.get("river_m", 1e9))
	return 16000.0 if d <= 20.0 else clampf(16000.0 * pow(20.0 / d, 1.4), 400.0, 16000.0)

# c: falls_m, river_m (to the nearest river line), downtown_m (0 inside), elev_m (above sea level), fluor_m,
# ballgame, stop_m (nearest trolley stop)
static func mix(h: float, season: String, c: Dictionary, rain_ := 0.0) -> Dictionary:
	var m := time_beds(h, season)
	var city := _ramp(c.downtown_m, 300.0, 0.0)
	var dayh := _win(h, 7.0, 21.0, 1.0)
	for k in m:
		m[k] *= 1.0 - (0.6 if k == "wind_light" else 0.5) * city
	m.merge(water(c), true)
	m.city_hum_day = city * dayh
	m.city_hum_night = city * (1.0 - dayh)
	m.wind_mountain = _ramp(c.elev_m, 420.0, 480.0)
	m.wind_light *= 1.0 - 0.7 * m.wind_mountain
	m.rain_light = rain_
	m.crowd_stadium = 0.0  # Ambient crowd beds are disabled; event music remains.
	m.trolley_stop = _ramp(c.get("stop_m", 1e9), 40.0, 8.0)
	return m

# Birds by the hour: {} = silent (night). period: s between one bird's calls; max: birds calling at once.
static func bird_window(h: float, season: String) -> Dictionary:
	var dk: Vector2 = DUSK.get(season, DUSK.fall)
	var slow := 1.6 if season == "winter" else 1.0
	if _win(h, DAWN.x, DAWN.y, 0.0) > 0.5:  # the dawn chorus, still sparse
		return {"period": Vector2(20.0, 35.0) * slow, "max": 2, "species": ["robin", "cardinal", "wren", "mockingbird", "titmouse"]}
	if _win(h, DAWN.y, dk.x, 0.0) > 0.5:
		return {"period": Vector2(25.0, 45.0) * slow, "max": 2, "species": ["cardinal", "blue_jay", "chickadee", "titmouse", "wren", "mockingbird", "dove"]}
	if _win(h, dk.x, dk.x + 1.0, 0.0) > 0.5:  # first hour of dusk: a last robin or cardinal
		return {"period": Vector2(30.0, 50.0) * slow, "max": 1, "species": ["robin", "cardinal", "wren"]}
	return {}

# One scheduling step for bird calls. spots: [[key, Vector3, species or ""]] nearest first (perched birds).
# Returns the calls started [[bird_species, Vector3, key]]; dry = do not play (checks). Global cap: BIRD_CAP per 10 s.
# riding: at trail speed she is past a bird before its own clock rings, so one clock serves all of them, no faster than
# the clock of a single bird, and the nearest one sings when it is due.
func bird_tick(now: float, h: float, season: String, spots: Array, dry := false, riding := false) -> Array:
	var w := bird_window(h, season)
	if bird_boost > 0.0 and not w.is_empty():  # b40: Unity Park's meadow and trees sing more (still under BIRD_CAP)
		w = w.duplicate()
		w.period *= 1.0 - 0.45 * bird_boost
		w.max += 1 if bird_boost > 0.5 else 0
	var out := []
	while bird_log.size() and now - bird_log[0] > 10.0:
		bird_log.remove_at(0)
	if w.is_empty() or rain > 0.4:
		_bird_next.clear()
		_bird_ride = -1.0
		return out
	if riding:
		_bird_next.clear()
		if _bird_ride < 0.0:
			_bird_ride = now + randf_range(0.2, 0.6) * w.period.x
		elif now >= _bird_ride and not spots.is_empty() and (bird_log.is_empty() or now - bird_log[-1] > 3.0):
			_bird_ride = now + randf_range(w.period.x, w.period.y)
			_bird_sings(now, spots[0], w, out, dry)
		return out
	_bird_ride = -1.0
	var live := {}
	for sp in spots.slice(0, w.max):
		var k = sp[0]
		live[k] = true
		if not _bird_next.has(k):
			_bird_next[k] = now + randf_range(0.2, 1.0) * w.period.y
		elif now >= _bird_next[k] and bird_log.size() < BIRD_CAP and (bird_log.is_empty() or now - bird_log[-1] > 3.0):
			_bird_next[k] = now + randf_range(w.period.x, w.period.y)
			_bird_sings(now, sp, w, out, dry)
	for k in _bird_next.keys():
		if not live.has(k):
			_bird_next.erase(k)
	return out

func _bird_sings(now: float, spot: Array, w: Dictionary, out: Array, dry: bool):
	var species: String = spot[2] if spot[2] in BIRD_SPECIES and randf() < 0.7 else w.species[randi() % w.species.size()]
	bird_log.append(now)
	out.append(["bird_" + species, spot[1], spot[0]])
	if not dry:
		play_event("bird_" + species, spot[1], 0.0, randf_range(0.97, 1.03))

# --- people ("trail life"): pure scheduling (tools/check_audio.gd) -----------------------------------

static func people_hours(h: float) -> bool:
	return h >= QUIET_H.y and h < QUIET_H.x

# groups: [[Vector3 centre, size]] of 3+ people within PEOPLE_R (nearest first); pairs: [Vector3] of two people
# talking; dogs: [Vector3]. Returns the one-shots started [[name, Vector3]]; dry = do not play.
func people_tick(now: float, h: float, groups: Array, pairs: Array, dogs: Array, dry := false) -> Array:
	var out := []
	while people_log.size() and now - people_log[0] > 10.0:
		people_log.remove_at(0)
	if not people_hours(h) or rain > 0.4:
		return out
	var want := []
	if dogs.size():
		want.append(["dog_bark", dogs[0], Vector2(40.0, 90.0)])
	for w in want:
		if not _people_next.has(w[0]):
			_people_next[w[0]] = now + randf_range(0.3, 1.0) * w[2].x
		elif now >= _people_next[w[0]] and people_log.size() < PEOPLE_CAP and (people_log.is_empty() or now - people_log[-1] > 2.0):
			_people_next[w[0]] = now + randf_range(w[2].x, w[2].y)
			people_log.append(now)
			var at: Vector3 = w[1] + Vector3(randf_range(-1.5, 1.5), 0.0, randf_range(-1.5, 1.5))
			out.append([w[0], at])
			if not dry:
				play_event(w[0], at, 0.0, randf_range(0.97, 1.03))
	for k in _people_next.keys():
		if not want.any(func(w): return w[0] == k):
			_people_next.erase(k)
	return out

# --- rider: pure state machine (tools/check_audio.gd) ----------------------------------------------

static func surface_of(n) -> String:  # "" = unknown, "terrain" = terrain collider
	var depth := 0
	while n is Node and depth < 8:
		var nm: String = n.name.to_lower()
		for kv in SURFACE_KEYS:
			if kv[0] in nm:
				return kv[1]
		if nm == "terrain" or n.get_class() == "Terrain3D":
			return "terrain"
		n = n.get_parent()
		depth += 1
	return ""

# s: mode, speed, top, throttle, sprinting, stamina, floor, surface, thrust (bool), thr (plane 0..1)
static func tire_gain(v: float) -> float:  # linear, 1 = the tyre's mix level (-24 LUFS) at TIRE_FULL m/s and up
	return pow(clampf(absf(v) / TIRE_FULL, 0.1, 1.0), 0.75)

static func rider_state(s: Dictionary) -> Dictionary:
	var mode: String = s.mode
	var v: float = absf(s.speed)
	var o := {"tire": "", "tire_gain": 0.0, "pedal": false, "cadence": 0.0, "freehub": false, "breath": "", "breath_db": -80.0,
		"step": "", "jet": bool(s.get("thrust", false)), "prop": -1.0}
	if mode == "plane":
		o.prop = s.get("thr", 0.0)
		return o
	var surf: String = s.surface if TIRE.has(s.surface) else "asphalt"
	if mode in WHEELS or mode in ["skates", "longboard", "scooter"]:
		if s.floor and v > 0.3:
			o.tire = TIRE[surf]
			o.tire_gain = tire_gain(v)
		if mode in WHEELS and s.floor and v > 0.3:  # airborne: wheels silent (no chain or freehub in the air)
			if s.throttle > 0.1:
				o.pedal = true
				o.cadence = v / (2.1 * GEAR[mode]) * 60.0
			else:
				o.freehub = true
	elif s.floor and v > 0.3:
		o.step = STEP[surf]
	# Sprint and stamina recovery are silent; footsteps and vehicle audio still follow movement.
	return o

# --- runtime ------------------------------------------------------------------------------------------

func _main() -> Node:
	var m := get_tree().current_scene
	return m if m and m.has_method("me") else null

func _me() -> Node:
	var m := _main()
	var p: Node = m.me() if m else null
	return p if p is Node3D and "mode" in p else null

func _process(dt: float):
	var _pt := Time.get_ticks_usec()
	_process_body(dt)
	PerfTelemetry.add(&"audio", Time.get_ticks_usec() - _pt)

func _menu_audio(m: Node):
	var menu := get_tree().paused or solo_music
	if m and m.get("menus"):
		menu = menu or (is_instance_valid(m.menus.title_ui) and not m.menus.title_ui.has_node("Sunday")) or is_instance_valid(m.menus.pause_ui)
	if menu:
		var now := Time.get_ticks_msec() / 1000.0
		var preview: String = VOLS.get(_preview_key, "") if now < _preview_until and not solo_music else ""
		for i in AudioServer.bus_count:
			var bus := AudioServer.get_bus_name(i)
			if bus in ["Master", "Music", "UI"]: continue  # UI: the clicks of the menu's own buttons
			if not _menu_bus_mutes.has(bus): _menu_bus_mutes[bus] = AudioServer.is_bus_mute(i)
			if bus == preview:
				AudioServer.set_bus_mute(i, vol.get(_preview_key, 1.0) <= 0.001)  # hear the slider you are dragging
			else:
				AudioServer.set_bus_mute(i, true)
	elif not _menu_bus_mutes.is_empty():
		for bus in _menu_bus_mutes:
			var i := AudioServer.get_bus_index(bus)
			if i >= 0: AudioServer.set_bus_mute(i, _menu_bus_mutes[bus])
		_menu_bus_mutes.clear()
		apply_volumes()

var _main_id := 0
func _process_body(dt: float):
	var scene := _main()
	var id := scene.get_instance_id() if scene else 0
	if id != _main_id:
		_main_id = id
		_bus_set.clear()  # a seat that went away with its world lets go of the buses
		apply_volumes()
	_menu_audio(scene)
	_warm_streams()
	if not get_tree().paused:
		_now += dt
	var m := _main()
	_world = m.get_node_or_null("World") if m else null
	var env = m.get("env") if m else null
	if env == null or not is_instance_valid(_world):
		for k in gains:
			target[k] = 0.0
		_fade_beds(dt)
		_rider_off()
		_loops(dt)
		return
	var p := _me()
	var cam := get_viewport().get_camera_3d()
	var pos: Vector3 = p.global_position if p else (cam.global_position if cam else Vector3.ZERO)
	var inside := bool(m.lifestyle.inside) if m.get("lifestyle") else false
	if inside != _interior_muted:
		_interior_muted = inside
		_t = 1.0 # refresh ambience immediately when the rider returns outdoors
		_ears_turn = false
	if _interior_muted:
		_mute_outdoors()
	_t += dt
	if not _interior_muted and QUIET.due(0.125 - _t):  # each half of the listening four times a second, in the pictures with room for it
		_t = 0.0
		_ears_turn = not _ears_turn
		if _ears_turn:
			_update_place(m, pos)
			target = mix(env.hour, env.season, place, rain)
			season = env.season
			_points(env, pos)
			_bells(m, env, pos)
			_choose_beds()
		else:
			_buses(m, pos)
			_birds(m, env, pos, p.velocity if p is CharacterBody3D else Vector3.ZERO)
			_people(m, env, pos)
			set_reverb(in_reverb(pos))
	_bed_t += dt
	if QUIET.due(BED_EVERY - _bed_t):
		_fade_beds(_bed_t, false)
		_bed_t = 0.0
	_poll_events(m, p)
	# parked (cutscenes, conversations, seats, photo mode): a cutscene keeps the rider's speed, so the chain or freehub
	# loop kept playing under it
	if p and not get_tree().paused and not bool(p.get("parked")):
		_rider(p, dt)
	else:
		_rider_off()
	_loops(dt)

func _mute_outdoors():
	# Ambient beds, birds, crowds and landmark sources belong to the outdoor world.
	# Stop them at entry so no water or animal sound leaks into a house.
	_bed_mix.clear()
	for k in beds:
		target[k] = 0.0
		gains[k] = 0.0
		beds[k].stop()
	for pl in _pts:
		if is_instance_valid(pl):
			pl.stop()
			pl.volume_db = -80.0
	for n in ["fountain_jets", "splash_pad", "playground_kids_distant", "market_crowd_distant", "people_murmur"]:
		if loop_db.has(n): loop_db[n] = -80.0
	for pl in _pool3d:
		if is_instance_valid(pl): pl.stop()
	water_db = -80.0
	var wi := AudioServer.get_bus_index("Water")
	if wi >= 0: AudioServer.set_bus_volume_db(wi, -80.0)

func _loops(dt: float):  # equal-length XFADE crossfades in gain: a surface change swaps tyres without a gap or a bump
	for n in loops:
		var pl: AudioStreamPlayer = loops[n]
		var on: bool = loop_db[n] > -79.0
		if on:
			_loop_level[n] = loop_db[n]
		elif loop_w[n] <= 0.0 and not pl.playing:
			continue
		loop_w[n] = move_toward(loop_w[n], 1.0 if on else 0.0, dt / XFADE)
		pl.volume_db = float(_loop_level.get(n, -80.0)) + linear_to_db(maxf(sin(loop_w[n] * PI / 2.0), 0.0001))
		if loop_w[n] > 0.0 and not pl.playing and pl.stream:
			var offset: float = randf() * pl.stream.get_length()
			if n.begins_with("tire_"):
				tyre_switch_count += 1
				tyre_start_offsets.append(offset)
				if tyre_start_offsets.size() > 32: tyre_start_offsets.pop_front()
				_tyre_pitch_drift[n] = randf_range(0.98, 1.02)
			pl.play(offset)
		elif loop_w[n] <= 0.0 and pl.playing:
			pl.stop()

# Crossfade the beds toward `target` (~4 s), at most MAX_BEDS at once (the loudest), and set the Water bus:
# its volume is the loudest water bed's gain (so it reads -80 dB away from the water), its low-pass the distance.
# Retired ambient human beds must stop immediately, including sources made before a world refresh.
const CROWD_AMBIENCE := ["people_murmur", "market_crowd_distant", "crowd_stadium", "playground_kids_distant", "parade_crowd_cheer", "parade_street_cheer"]
func _stop_crowd_ambience():
	for k in CROWD_AMBIENCE:
		target.erase(k)
		if loops.has(k):
			if loops[k].playing: loops[k].stop()
			if loops[k].volume_db != -80.0: loops[k].volume_db = -80.0
			loop_db[k] = -80.0
			loop_w[k] = 0.0
		if beds.has(k):
			if beds[k].playing: beds[k].stop()
			if beds[k].volume_db != -80.0: beds[k].volume_db = -80.0
			gains[k] = 0.0
	var old_people := get_node_or_null("audio_people")
	if old_people:
		if old_people.playing: old_people.stop()
		if old_people.volume_db != -80.0: old_people.volume_db = -80.0
	for pl in _pts:
		if is_instance_valid(pl) and pl.stream and pl.stream.resource_path.get_file().get_basename() in CROWD_AMBIENCE:
			if pl.playing: pl.stop()
			if pl.volume_db != -80.0: pl.volume_db = -80.0

# The choice changes with `target`, four times a second; the fading goes on every frame.
func _fade_beds(dt: float, choose := true):
	if choose: _choose_beds()
	var wmax := 0.0
	for k in beds:
		gains[k] = move_toward(gains[k], _bed_mix.get(k, 0.0), dt * 0.25)
		if k in WATER:
			wmax = maxf(wmax, gains[k])
	water_db = linear_to_db(wmax) if wmax > 0.001 else -80.0
	var wi := AudioServer.get_bus_index("Water")
	if wi >= 0:
		AudioServer.set_bus_volume_db(wi, water_db)
		var lp := AudioServer.get_bus_effect(wi, 0) if AudioServer.get_bus_effect_count(wi) > 0 else null
		if lp is AudioEffectLowPassFilter:
			water_hz = water_cutoff(place)
			lp.cutoff_hz = lerpf(lp.cutoff_hz, water_hz, clampf(dt * 2.0, 0.0, 1.0))
	for k in beds:
		var pl: AudioStreamPlayer = beds[k]
		if gains[k] <= 0.003 and not pl.playing: continue
		var g: float = gains[k] / wmax if k in WATER and wi >= 0 and wmax > 0.001 else gains[k]
		pl.volume_db = gain(k) + linear_to_db(maxf(g, 0.0001))
		if gains[k] > 0.003 and not pl.playing:
			pl.play(randf() * pl.stream.get_length())
		elif gains[k] <= 0.003 and pl.playing:
			pl.stop()

func _choose_beds():
	_stop_crowd_ambience()
	_bed_mix.clear()
	var order := target.keys().filter(func(k): return target[k] > 0.01 and stream(k) != null)
	order.sort_custom(func(a, b): return target[a] + gain(a) / 100.0 > target[b] + gain(b) / 100.0)
	for k in order.slice(0, MAX_BEDS):
		_bed_mix[k] = target[k]
	for k in _bed_mix:
		if not beds.has(k):
			var pl := AudioStreamPlayer.new()
			pl.stream = stream(k)
			pl.bus = "Rain" if k == "rain_light" else "Water" if k in WATER and AudioServer.get_bus_index("Water") >= 0 else "Ambience"
			pl.volume_db = -80.0
			add_child(pl)
			beds[k] = pl
			gains[k] = 0.0

func _update_place(m: Node, pos: Vector3):
	var xz := Vector2(pos.x, pos.z)
	var lm: Dictionary = m.get("lm") if m.get("lm") is Dictionary else {}
	place.falls_m = pos.distance_to(lm.reedy_river_falls) if lm.has("reedy_river_falls") else 1e9
	if _rivers.is_empty() and m.get("wj") is Dictionary:
		for line in m.wj.get("river", []):
			var pts := PackedVector2Array(line.map(func(q): return Vector2(q[0], q[1])))
			var box := Rect2(pts[0], Vector2.ZERO)
			for q in pts: box = box.expand(q)
			_rivers.append([pts, box])
	var best := 1e9
	for river in _rivers:
		var box: Rect2 = river[1]
		if xz.distance_to(xz.clamp(box.position, box.end)) >= best: continue
		var line: PackedVector2Array = river[0]
		for i in line.size() - 1:
			best = minf(best, xz.distance_to(Geometry2D.get_closest_point_to_segment(xz, line[i], line[i + 1])))
	place.river_m = best
	var poly := PackedVector2Array(DOWNTOWN)
	var d := 0.0
	if not Geometry2D.is_point_in_polygon(xz, poly):
		d = 1e9
		for i in poly.size():
			d = minf(d, xz.distance_to(Geometry2D.get_closest_point_to_segment(xz, poly[i], poly[(i + 1) % poly.size()])))
	place.downtown_m = d
	place.elev_m = pos.y + GROUND_M
	place.fluor_m = pos.distance_to(lm.fluor_field) if lm.has("fluor_field") else 1e9
	bird_boost = _ramp(pos.distance_to(lm.unity_park), 260.0, 90.0) if lm.has("unity_park") else 0.0  # b40
	var env = m.get("env")
	place.ballgame = ballgames and env != null and env.season in ["spring", "summer"] and env.hour >= 18.5 and env.hour < 22.5
	if _stops.is_empty() and ResourceLoader.exists(DIR % "trolley_stop"):
		var cr := get_node_or_null("/root/Crowd")
		var tr = cr.get("trolley") if cr else null
		if tr and tr.has_method("stop_points"):
			for sp in tr.stop_points():
				_stops.append(sp[0])
	place.stop_m = 1e9
	for q in _stops:
		place.stop_m = minf(place.stop_m, xz.distance_to(q))

func in_reverb(pos: Vector3) -> bool:
	var lms: Dictionary = _world.get("landmarks") if _world.get("landmarks") is Dictionary else {}
	for id in lms:
		var n: Node3D = lms[id]
		var l: Vector3 = n.global_transform.affine_inverse() * pos
		if id == "springer_street_tunnel" and absf(l.x) < 3.5 and absf(l.z) < 21.0 and l.y > -1.0 and l.y < 4.5:
			return true
		# ponytail: "under a bridge" = within 45 m of the bridge origin (deck height) and 2.5 m or more below it
		if "bridge" in id and Vector2(l.x, l.z).length() < 45.0 and l.y < -2.5 and l.y > -25.0:
			return true
	return false

func _points(env, pos: Vector3):  # Water landmark sources, only within earshot
	var lms: Dictionary = _world.get("landmarks") if _world.get("landmarks") is Dictionary else {}
	var h: float = env.hour
	var warm: bool = env.season in ["spring", "summer"]
	var on := {"unity_park_playground": _win(h, 8.0, 20.0) > 0.5 and not (env.season == "winter" and h > 17.0),
		"unity_park_splash_pad": warm and _win(h, 9.0, 19.0) > 0.5}
	for id in POINTS:
		if id == "unity_park_playground": continue  # No ambient human crowd loops.
		if lms.has(id):
			var pl := _point(lms[id], "audio_" + POINTS[id][0], POINTS[id])
			_gate(pl, on[id] and pl.global_position.distance_to(pos) < pl.max_distance, gain(POINTS[id][0]) + POINTS[id][1])
	var jets: Array = _world.get("jets") if _world.get("jets") is Array else []
	if jets.size() > 0 and is_instance_valid(jets[0]):
		var pl := _point(jets[0].get_parent(), "audio_fountain_jets", ["fountain_jets", 0.0, 5.0, 70.0])
		_gate(pl, pl.global_position.distance_to(pos) < 70.0 and _world.fountain_running(), gain("fountain_jets"))

func _point(parent: Node, nm: String, spec: Array) -> AudioStreamPlayer3D:
	var pl: AudioStreamPlayer3D = parent.get_node_or_null(nm)
	if pl == null:
		pl = AudioStreamPlayer3D.new()
		pl.name = nm
		pl.stream = stream(spec[0])
		pl.bus = "Ambience"
		pl.unit_size = spec[2]
		pl.max_distance = spec[3]
		pl.volume_db = -80.0
		parent.add_child(pl)
		pl.position = Vector3.UP * 1.5
		_pts.append(pl)
	return pl

func _gate(pl: AudioStreamPlayer3D, on: bool, db: float):  # ponytail: 4 Hz steps of 6 dB are a ~2 s fade
	pl.volume_db = move_toward(pl.volume_db, db if on else -80.0, 6.0)
	pl.max_db = clampf(db, -24.0, 6.0)  # no boost when closer than unit_size (as far as max_db's -24 floor allows)
	if pl.volume_db > -79.0 and not pl.playing and pl.stream:
		pl.play(randf() * pl.stream.get_length())
	elif pl.volume_db <= -79.0 and pl.playing:
		pl.stop()

func _bells(m: Node, env, pos: Vector3):  # noon peal from the nearest church / bell tower (one peal: COOLDOWN)
	var h: float = env.hour
	var was: float = _last.get("hour", h)
	_last.hour = h
	if not (was < 12.0 and h >= 12.0 and h - was < 0.25):
		return
	if not _last.has("bells"):
		var at: Array = []
		var lm: Dictionary = m.get("lm") if m.get("lm") is Dictionary else {}
		for id in lm:
			if "church" in id or "bell" in id:
				at.append(lm[id])
		var city:=m.get_node_or_null("World")
		# Actual tower anchors take precedence over legacy footprint centroids.
		if city and city.get("bells") is Array:
			at.append_array(city.bells)
		for q in (m.wj.get("churches", []) if m.get("wj") is Dictionary else []):  # church footprint centroids (tools/osm)
			var c := Vector2(q[0], q[1])
			if at.any(func(tower):return Vector2(tower.x,tower.z).distance_squared_to(c)<70.*70.): continue
			at.append(m.ground(c) + Vector3.UP * 20.0 if m.has_method("ground") else Vector3(c.x, 20.0, c.y))
		_last.bells = at
	var near: Array = _last.bells.filter(func(q): return q.distance_to(pos) < 3000.0)
	near.sort_custom(func(a, b): return a.distance_to(pos) < b.distance_to(pos))
	if near.size():
		play_event("church_bell_noon", near[0])

func _birds(m: Node, env, pos: Vector3, going := Vector3.ZERO):  # single calls from the nearest perched birds (world/wildlife.gd), else from the trees around
	var spots := []
	var riding := going.length() > BIRD_RIDE_V
	if riding: pos += going  # a call lasts a second or two: the bird she is about to pass, not the one she has left behind
	var wl = m.get("wildlife")
	if wl is Node and is_instance_valid(wl) and wl.get("birds") is Array:
		for b in wl.birds:
			if b.get("state") == "perch" and b.get("node") is Node3D and is_instance_valid(b.node):
				var d: float = b.node.global_position.distance_to(pos)
				if d < BIRD_R:
					spots.append([b.node.get_instance_id(), b.node.global_position, str(b.get("kind", "")).trim_prefix("carolina_"), d])  # bird_wren is a Carolina wren
		spots.sort_custom(func(a, b): return a[3] < b[3])
	elif place.downtown_m > 0.0:  # no wildlife system: a couple of unseen birds in the trees nearby
		for i in 3:
			var a := float(i) * 2.1 + floorf(_now / 60.0)
			spots.append(["v%d" % i, pos + Vector3(cos(a) * (18.0 + 6.0 * i), 7.0, sin(a) * (18.0 + 6.0 * i)), ""])
	if bird_boost > 0.3 and spots.size() < 3:  # b40: Unity Park: unseen birds in the trees and meadow around the listener
		for i in 3 - spots.size():
			var a := float(i) * 2.3 + 0.7 + floorf(_now / 45.0)
			spots.append(["u%d" % i, pos + Vector3(cos(a) * (14.0 + 7.0 * i), 6.0, sin(a) * (14.0 + 7.0 * i)), ""])
	if place.downtown_m <= 0.0:
		spots = spots.slice(0, 1)  # Main St: the odd bird, not a chorus
	for call: Array in bird_tick(_now, env.hour, env.season, spots, false, riding):
		if call[2] is int and wl.has_method("sing"): wl.sing(call[2], call[0])  # (no name: nobody to be seen) it opens its bill

# Ambient human crowd beds are disabled; nearby dogs keep their occasional barks.
func _people(m: Node, env, pos: Vector3):
	_stop_crowd_ambience()
	var xz := Vector2(pos.x, pos.z)
	var dogs := []
	var cr := get_node_or_null("/root/Crowd")
	if cr and cr.get("agents") is Array:
		for a in cr.agents:
			var q: Vector2 = a.get("xz", Vector2.INF)
			if a.get("type", "") == "dog" and q.distance_to(xz) <= PEOPLE_R:
				dogs.append(Vector3(q.x, pos.y + 0.5, q.y))
	var wl = m.get("wildlife")
	if wl is Node and is_instance_valid(wl) and wl.get("dogs") is Dictionary:
		for id in wl.dogs:
			var d = wl.dogs[id]
			if d is Dictionary and d.get("node") is Node3D and is_instance_valid(d.node) and d.node.global_position.distance_to(pos) < PEOPLE_R:
				dogs.append(d.node.global_position)
	murmur_w = 0.0
	people_tick(_now, env.hour, [], [], dogs)

func _poll_events(m: Node, p):
	var save: Dictionary = m.get("save") if m.get("save") is Dictionary else {}
	var c = m.get("content")
	var now := {"bucks": int(save.get("bucks", 0)), "done": save.get("done", []).size(), "found": save.get("found", []).size(),
		"photos": int(c.photos) if c else 0, "hammock": bool(c and not c.hammock.is_empty()),
		"landings": (p.landings + p.crashes) if p else 0, "player": p}
	if _last.has("bucks") and _last.player == p and p != null:
		if now.done > _last.done:
			# Content plays this at the beacon, including intermediate steps.
			# Keep the save-poll fallback for older award paths without doubling it.
			if _now - maxf(float(_recent.get("quest_complete", -1e9)), float(_recent.get("victory_chime", -1e9))) > 0.5:
				play_event("victory_chime")  # b95: a finished mission chimes (content.gd plays it at the last objective)
		elif now.found > _last.found:
			if _now - float(_recent.get("park_discovered", -1e9)) > 0.5:  # content.gd chimes with its own card
				play_event("park_discovered")
		elif now.bucks > _last.bucks:
			play_event("coin_pickup")
		if now.photos > _last.photos:
			play_event("photo_shutter")
		if now.landings > _last.landings:
			play_event("plane_touchdown")
		if now.hammock and (not _last.hammock or randf() < get_process_delta_time() / 9.0):
			play_event("hammock_creak", null, 0.0 if not _last.hammock else -6.0, randf_range(0.9, 1.1))
	_last.merge(now, true)

# Greenlink buses + the Crowd trolley: a soft roll while moving and near (electric: silent at the stops),
# a door sigh at the kerb, the trolley's bell as it pulls away. No engines.
func _buses(m: Node, pos: Vector3):
	var c = m.get("content")
	var list: Array = c.buses.duplicate() if c else []
	var cr := get_node_or_null("/root/Crowd")
	var tr = cr.get("trolley") if cr else null
	var trolley = tr.t if tr and tr.get("t") is Dictionary and tr.t.has("node") else null
	if trolley:
		list.append(trolley)
	for b in list:
		var node: Node3D = b.node
		if not is_instance_valid(node):
			continue
		var d := node.global_position.distance_to(pos)
		var stopped: bool = b.pause > 0.0
		var pl := _point(node, "audio_roll", ["bus_roll_loop", 0.0, 6.0, 80.0])
		pl.bus = "Vehicle"
		_gate(pl, not stopped and d < 80.0, gain("bus_roll_loop") - (3.0 if b == trolley else 0.0))
		if stopped != bool(node.get_meta("audio_stopped", false)):
			node.set_meta("audio_stopped", stopped)
			if b == trolley and not stopped and d < 150.0:
				play_event("trolley_bell", node.global_position + Vector3.UP * 3.0)
			elif b != trolley and d < 40.0:
				play_event("bus_door", node.global_position + node.global_basis * Vector3(1.9, 1.5, -4.7))

func walking_surface(collider: Node, point: Vector3) -> String:
	# Road decks are asphalt even if the collider's ancestors say bridge/deck.
	var main: Node = _main()
	var world: Node = main.get_node_or_null("World") if main else null
	if world and world.terrain:
		var xz := Vector2(point.x, point.z)
		if world.terrain.s_main_in_arch(xz, 0.0, 22.0) and absf(point.y - world.terrain.s_main_bridge_grade(xz).x) < 1.4: return "asphalt"
	if world and world.has_method("bridge_deck_top"):
		var road_y: float = world.bridge_deck_top(Vector2(point.x,point.z))
		if is_finite(road_y) and absf(point.y-road_y)<1.4: return "asphalt"
	var sampled := surface_of(collider)
	return sampled if sampled not in ["", "terrain"] else ("asphalt" if sampled == "" else ground_surface(point))

func _rider(p: Node3D, dt: float):
	var floor: bool = p.is_on_floor() and not bool(p.get("parked")) and not is_instance_valid(p.get("carried_by"))
	if not floor: _stop_ground_rider_loops()
	var probe_stride := maxi(1, roundi(float(Engine.physics_ticks_per_second) / 10.0))
	var bucket := floori(float(Engine.get_physics_frames()) / float(probe_stride))
	if bucket != _surface_probe_bucket:  # once per ~100 ms, even if two renders share a physics tick
		_surface_probe_bucket = bucket
		_surface_probe_count += 1
		var q := PhysicsRayQueryParameters3D.create(p.global_position + Vector3.UP * 0.5, p.global_position + Vector3.DOWN * 1.5)
		q.exclude = [p.get_rid()]
		var hit: Dictionary = preload("res://world/ground_ray.gd").intersect(p.get_world_3d().direct_space_state, q)
		if hit:
			_surface_sample(walking_surface(hit.collider, p.global_position), float(probe_stride) / float(Engine.physics_ticks_per_second))
	var fuel: float = p.fuel
	var st := rider_state({"mode": p.mode, "speed": p.speed, "top": p.MODES[p.mode].speed, "throttle": p.throttle, "sprinting": p.sprinting,
		"stamina": p.stamina, "floor": floor, "surface": surface, "thrust": p.mode == "jetpack" and fuel < _last.get("fuel", fuel), "thr": p.thr})
	_last.fuel = fuel
	var v := absf(p.speed)
	for n in loop_db:
		loop_db[n] = -80.0
	if st.tire:
		loop_db[st.tire] = gain(st.tire) + linear_to_db(st.tire_gain) + (ASPHALT_TIRE_TRIM_DB if st.tire == "tire_asphalt" else GRASS_TIRE_TRIM_DB if st.tire == "tire_grass" else 0.0)
		loops[st.tire].pitch_scale = clampf(0.8 + v / 20.0, 0.8, 1.3) * (1.15 if p.mode == "skates" else 1.0) * float(_tyre_pitch_drift.get(st.tire, 1.0))
	if st.pedal:
		loop_db.chain_pedal_loop = gain("chain_pedal_loop")
		loops.chain_pedal_loop.pitch_scale = clampf(st.cadence / CADENCE_REF, 0.5, 1.5)
	if st.freehub:
		loop_db.freehub_click_loop = gain("freehub_click_loop")
		loops.freehub_click_loop.pitch_scale = clampf(v / 3.0, 0.6, 1.3)
	if st.jet:
		loop_db.jetpack_thrust_loop = gain("jetpack_thrust_loop")
	if st.prop >= 0.0:
		loop_db.prop_engine_loop = gain("prop_engine_loop") + 10.0 * (st.prop - 0.5)
		loops.prop_engine_loop.pitch_scale = 0.55 + 0.9 * st.prop
	_step_t -= dt
	if st.step and _step_t <= 0.0:
		_step_t = clampf(0.95 - v * 0.07, 0.28, 0.6)
		play_event("step_%s_%d" % [st.step, randi_range(1, 4)], null, 3.0 if p.sprinting else 0.0, randf_range(0.95, 1.05))

func _surface_sample(sampled: String, sample_s: float) -> void:
	if sampled == surface:
		_surface_candidate = surface
		_surface_candidate_s = 0.0
	elif sampled != _surface_candidate:
		_surface_candidate = sampled
		_surface_candidate_s = 0.0
	else:
		_surface_candidate_s += sample_s
		if _surface_candidate_s >= SURFACE_HYSTERESIS - 0.001:
			surface = sampled
			_surface_candidate_s = 0.0

# b40 FEEL: the surface of plain terrain from the world's road data: a drawn carriageway is asphalt; the walks beside it
# are brick pavers downtown (Main St and the blocks around it) and asphalt / concrete elsewhere (the SRT too); open ground
# is grass, or crunchy leaf litter under trees in the fall.
var season := "summer"
func ground_surface(pos: Vector3) -> String:
	var xz := Vector2(pos.x, pos.z)
	if _world.has_method("in_carriageway") and _world.in_carriageway(xz):
		return "asphalt"
	if _on_road(pos):
		return "brick" if place.downtown_m <= 0.0 else "asphalt"
	if season == "fall" and _world.has_method("trees_near") and not _world.trees_near(xz, 4.0).is_empty():
		return "mulch"
	return "grass"

func _rider_off():
	_stop_ground_rider_loops()
	for n in loop_db:
		loop_db[n] = -80.0

func _stop_ground_rider_loops():
	# Surface crossfades are for rolling between surfaces, never for a tire in the air.
	for name in GROUND_RIDER_LOOPS:
		loop_db[name] = -80.0
		loop_w[name] = 0.0
		_loop_level[name] = -80.0
		var player: AudioStreamPlayer = loops.get(name)
		if player:
			if player.volume_db != -80.0: player.volume_db = -80.0
			if player.playing: player.stop()

func _on_road(pos: Vector3) -> bool:  # world_builder seg_grid: 32 m cells of [a, b, clearance, is_trail]
	if _world.has_method("on_road"):  # the world's own test (its grid is packed after the build)
		return _world.on_road(Vector2(pos.x, pos.z))
	var grid = _world.get("seg_grid")
	if not grid is Dictionary:
		return true
	var xz := Vector2(pos.x, pos.z)
	for sg in grid.get(Vector2i(floori(pos.x / 32.0), floori(pos.z / 32.0)), []):
		if xz.distance_to(Geometry2D.get_closest_point_to_segment(xz, sg[0], sg[1])) < sg[2]:
			return true
	return false

# Toy shots are soft, distinct timbres in the same bounded SFX pool and effects slider.
func play_toy_shot(weapon: String, at: Vector3, db := -2.0) -> Node:
	var event: String={"foam":"party_shot_foam", "paint":"party_shot_paint", "pickleball":"party_shot_pickleball"}.get(weapon,"party_shot_foam")
	return play_event(event,at,db)

# Actual hard landings and traffic tumbles only; ordinary hops and Party bonks stay quiet.
func rider_fall(rider: Node3D, impact: float, traffic := false) -> Node:
	if not is_instance_valid(rider) or get_tree().paused: return null
	if not traffic and (impact<8.0 or float(rider.get("knock_t"))>0): return null
	var now:=Time.get_ticks_msec()/1000.0
	if now-float(rider.get_meta("fall_sound_at",-1000.0))<0.45: return null
	rider.set_meta("fall_sound_at",now)
	return play_event("party_fall",rider.global_position,-2.0)
