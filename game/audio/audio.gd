# Audio autoload `Audio` (DESIGN.md "Sound"): volume settings per bus (user://settings.json, vol_* fields),
# ambience beds crossfaded by time of day, season and place, point sources at world nodes, rider audio
# (pedal cadence, freehub, tires by surface, breathing, footsteps, bell, jetpack, plane prop, touchdown),
# single bird calls from nearby perched birds, the soft roll of Greenlink buses and the trolley (its bell as
# it pulls away), event one-shots (play_event) and the noon church bells. Reverb: SFX and Vehicle send to the
# "Tunnel" bus inside the Springer St tunnel and under bridge decks. Music: child audio/music.gd.
# Restraint (Bennett 2026-09-25: "peaceful and nature-focused", "WAY too many bird and water noises", the
# Firewatch reference): wind in the leaves is the quiet default; water only near the river (60 m) and the falls
# (150 m) on its own low-passed "Water" bus; birds as occasional single calls (at most 3 per 10 s, none at
# night); no traffic, horns or engines; at most MAX_BEDS beds and a fixed pool of event voices (no player is
# created per event). Levels: game/assets/v2/audio/manifest.json gain_db (tools/audio/mix.json targets).
# ponytail: it polls main (me(), env, content, save, wj, wildlife, World) instead of needing signals, so the
# game scripts only need the hook lines in README "Audio". Streams: tools/audio/synth.py, import_field.py.
extends Node

const DIR := "res://assets/v2/audio/%s.ogg"
const MANIFEST := "res://assets/v2/audio/manifest.json"
const SETTINGS := "user://settings.json"
const VOLS := {"master": "Master", "ambience": "Ambience", "sfx": "SFX", "vehicle": "Vehicle", "music": "Music", "ui": "UI"}
const VOL_LABEL := {"master": "Master volume", "ambience": "Ambience", "sfx": "Effects", "vehicle": "Vehicles", "music": "Music", "ui": "Interface"}
const BEDS := ["wind_light", "wind_mountain", "river_reach", "river_falls_near", "river_falls_far", "city_hum_day", "city_hum_night",
	"cicadas_summer_evening", "crickets_night", "spring_peepers_night", "rain_light", "leaves_rustle_fall", "crowd_stadium"]
const OPTIONAL := ["trail_dusk", "trolley_stop"]  # beds that exist only as Bennett's own recordings (tools/audio/import_field.py)
const WATER := ["river_reach", "river_falls_near", "river_falls_far"]  # on the "Water" bus (low-passed with distance)
const MAX_BEDS := 5
const LOOPS := ["freehub_click_loop", "chain_pedal_loop", "tire_asphalt", "tire_brick", "tire_mulch", "tire_boards", "breath_normal_loop",
	"breath_hard_loop", "jetpack_thrust_loop", "prop_engine_loop", "bus_roll_loop", "fountain_jets", "splash_pad",
	"playground_kids_distant", "market_crowd_distant"]
const EVENTS := ["freehub_click", "bus_door", "church_bell", "church_bell_noon", "ui_click", "ui_confirm", "ui_back", "coin_pickup",
	"quest_complete", "park_discovered", "photo_shutter", "hammock_creak", "plane_touchdown", "bicycle_bell", "fireworks_burst",
	"thunder_distant", "trolley_bell"]
const BIRD_SPECIES := ["cardinal", "blue_jay", "mockingbird", "wren", "robin", "chickadee", "titmouse", "dove"]
const VARIANTS := {"fireworks_burst": 3, "thunder_distant": 3, "trolley_bell": 2}  # play_event picks <name>_1..N at random (and bird_<species>: 3)
const MUTED := ["horn"]  # traffic.gd honks at a blocking player: retired with the other traffic sounds (Bennett 2026-09-25)
const COOLDOWN := {"church_bell_noon": 50.0, "church_bell": 4.0, "bicycle_bell@": 6.0, "trolley_bell": 4.0, "bus_door": 3.0, "thunder_distant": 6.0}
const FAR := ["church", "fireworks", "thunder"]   # positional events heard across town
const POOL_2D := 4
const POOL_3D := 6
const MAX_VOICES := 18                            # every playing player Audio owns (beds, loops, points, pools): check_audio.gd
const BIRD_CAP := 3                               # bird calls per 10 s, anywhere
const BIRD_R := 45.0                              # m: perched birds farther away stay quiet
const SURFACES := ["grass", "asphalt", "boards", "gravel"]
const DAWN := Vector2(5.5, 7.5)
const DUSK := {"spring": Vector2(19.0, 21.0), "summer": Vector2(19.0, 21.5), "fall": Vector2(18.0, 20.5), "winter": Vector2(17.0, 19.0)}
const GROUND_M := 275.5  # data/heightmap_4m.json ground_m: world Y 0 (Liberty Bridge ground) in m above sea level
# ponytail: hand-drawn downtown outline around Main St from Heritage Green to Fluor Field (world x, z).
const DOWNTOWN := [Vector2(250, -1650), Vector2(850, -1650), Vector2(650, -900), Vector2(450, -300), Vector2(250, 200),
	Vector2(-300, 560), Vector2(-900, 560), Vector2(-850, 200), Vector2(-250, -100), Vector2(-100, -700), Vector2(80, -1200)]
# name fragment (collider or any ancestor, lowercase) -> surface
const SURFACE_KEYS := [["bridge", "boards"], ["deck", "boards"], ["boardwalk", "boards"], ["brick", "brick"], ["paver", "brick"],
	["main_st", "brick"], ["mulch", "mulch"], ["gravel", "gravel"], ["grass", "grass"], ["park", "grass"]]
const TIRE := {"boards": "tire_boards", "brick": "tire_brick", "mulch": "tire_mulch", "grass": "tire_mulch", "gravel": "tire_mulch", "asphalt": "tire_asphalt"}
const STEP := {"boards": "boards", "grass": "grass", "mulch": "grass", "gravel": "gravel", "brick": "asphalt", "asphalt": "asphalt"}
const WHEELS := ["bike", "ebike", "trishaw"]
const GEAR := {"bike": 2.8, "ebike": 3.6, "trishaw": 1.8}  # wheel turns per crank turn; 2.1 m wheel circumference
const CADENCE_REF := 80.0  # rpm of chain_pedal_loop at pitch 1
# point sources: landmark id -> [stream, dB relative to its manifest gain, unit_size m, max_distance m]
const POINTS := {"unity_park_playground": ["playground_kids_distant", 0.0, 10.0, 120.0], "unity_park_splash_pad": ["splash_pad", 0.0, 6.0, 80.0]}

var vol := {"master": 1.0, "ambience": 0.8, "sfx": 0.9, "vehicle": 0.8, "music": 0.7, "ui": 0.7}
var rain := 0.0            # 0..1 for a later weather system
var ballgames := true      # hook: false to silence Fluor Field; game nights = spring/summer 18:30-22:30
var man := {}              # manifest.json: name -> {gain_db, lufs, tp, source, ...}
var beds := {}             # bed -> AudioStreamPlayer
var gains := {}            # bed -> current linear gain
var target := {}           # bed -> target linear gain (updated at 4 Hz)
var loops := {}            # rider loop -> AudioStreamPlayer
var loop_db := {}          # rider loop -> target dB
var surface := "asphalt"   # under the local rider, from the 10 Hz raycast
var reverb := false
var water_db := -80.0      # Water bus volume (the loudest water bed's gain)
var water_hz := 16000.0    # Water bus low-pass cutoff (distance to the nearest water)
var place := {"falls_m": 1e9, "river_m": 1e9, "downtown_m": 1e9, "elev_m": 0.0}
var bird_log: Array[float] = []  # times of the recent bird calls (BIRD_CAP per 10 s)
var _bird_next := {}       # bird key -> time of its next call
var _now := 0.0            # seconds of unpaused audio time
var _pool2d: Array[AudioStreamPlayer] = []
var _pool3d: Array[AudioStreamPlayer3D] = []
var _pts: Array[AudioStreamPlayer3D] = []  # point sources parented to world nodes
var _recent := {}          # event -> time last started (COOLDOWN)
var _rivers := []          # PackedVector2Array per wj.river line
var _stops := []           # trolley stop kerb points (Vector2)
var _t := 0.0
var _step_t := 0.0
var _last := {}
var _world: Node
var _cache := {}
var played: Array[String] = []  # last 32 events, for checks
var music: Node                  # audio/music.gd: the generative score on the Music bus

func _init():
	music = load("res://audio/music.gd").new()
	music.name = "Music"
	add_child(music)
	var j = JSON.parse_string(FileAccess.get_file_as_string(MANIFEST)) if FileAccess.file_exists(MANIFEST) else null
	man = j if j is Dictionary else {}
	for n in LOOPS.slice(0, 10):
		var p := AudioStreamPlayer.new()
		p.stream = stream(n)
		p.bus = "SFX" if n.begins_with("breath") else "Vehicle"
		p.volume_db = -80.0
		add_child(p)
		loops[n] = p
		loop_db[n] = -80.0
	for i in POOL_2D:
		var p := AudioStreamPlayer.new()
		add_child(p)
		_pool2d.append(p)
	for i in POOL_3D:
		var p := AudioStreamPlayer3D.new()
		add_child(p)
		_pool3d.append(p)
	for n in all_streams():  # load every stream up front (behind the loading screen), never mid-ride
		stream(n)

func _ready():
	process_mode = Node.PROCESS_MODE_ALWAYS
	load_settings()
	get_tree().node_added.connect(_on_node_added)

# --- streams, events ------------------------------------------------------------------------------

func stream(n: String) -> AudioStream:
	if not _cache.has(n):
		var s: AudioStream = load(DIR % n) if ResourceLoader.exists(DIR % n) else null
		if s is AudioStreamOggVorbis:
			s.loop = n in BEDS or n in OPTIONAL or n in LOOPS
		_cache[n] = s
	return _cache[n]

# manifest gain (dB) that brings a file to its mix target; unknown files sit low
func gain(n: String) -> float:
	return float(man.get(n, {}).get("gain_db", -30.0))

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
	for sp in BIRD_SPECIES:
		for i in 3:
			a.append("bird_%s_%d" % [sp, i + 1])
	for s in SURFACES:
		for i in 4:
			a.append("step_%s_%d" % [s, i + 1])
	return a

func _voice(is3d: bool) -> Node:  # a free pooled player, or the one closest to finishing
	var pool: Array = _pool3d if is3d else _pool2d
	var best: Node = null
	var most := -1.0
	for p in pool:
		if not p.playing:
			return p
		var l: float = p.stream.get_length() if p.stream else 1.0
		var f: float = p.get_playback_position() / maxf(l, 0.01)
		if f > most:
			most = f
			best = p
	best.stop()
	return best

# One-shot on the UI bus (ui_*) or SFX; positional when `at` is a Vector3. Returns the pooled player (or null
# when muted, on cooldown or missing). Peaks never exceed -6 dBFS whatever `db` a caller adds.
func play_event(n: String, at = null, db := 0.0, pitch := 1.0) -> Node:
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
	_recent[key] = _now
	played.append(n)
	if played.size() > 32:
		played.remove_at(0)
	if music and music.FANFARE.has(n):
		music.fanfare(n, s.get_length())
	var p: Node = _voice(at is Vector3)
	p.stream = s
	p.bus = "UI" if n.begins_with("ui_") else "SFX"
	p.volume_db = minf(gain(n) + db, -6.0 - float(man.get(n, {}).get("tp", -3.0)))
	p.pitch_scale = pitch
	if at is Vector3:
		p.global_position = at
		var far := FAR.any(func(f): return n.begins_with(f))
		var bird := n.begins_with("bird_")
		p.unit_size = 80.0 if far else (5.0 if bird else 8.0)
		p.max_distance = 3000.0 if far else (BIRD_R + 10.0 if bird else 150.0)
		p.max_db = p.volume_db  # no boost when closer than unit_size
	p.play()
	return p

func _on_node_added(n: Node):  # every button in the game clicks; Back/Resume/Close go back, buy/start confirm
	if n is BaseButton:
		n.pressed.connect(func():
			var t: String = n.text.to_lower() if "text" in n else ""
			play_event("ui_back" if t in ["resume", "back", "close", "close (m)", "quit to title", "cancel"] else ("ui_confirm" if t.begins_with("buy") or t.begins_with("host co-op") or t in ["continue", "new game", "wear", "join", "offline"] else "ui_click")))

func _unhandled_input(e: InputEvent):
	if e is InputEventKey and e.pressed and not e.echo and e.physical_keycode == KEY_B:
		var p := _me()
		if p and p.mode in WHEELS + ["skates"]:
			play_event("bicycle_bell", null, 0.0, randf_range(0.98, 1.02))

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
		for k in vol:
			vol[k] = clampf(float(s.get("vol_" + k, vol[k])), 0.0, 1.0)
	apply_volumes()

func save_settings():
	var s = JSON.parse_string(FileAccess.get_file_as_string(SETTINGS)) if FileAccess.file_exists(SETTINGS) else null
	if not s is Dictionary:
		s = {}
	for k in vol:
		s["vol_" + k] = snappedf(vol[k], 0.01)
	FileAccess.open(SETTINGS, FileAccess.WRITE).store_string(JSON.stringify(s))

func apply_volumes():
	for k in vol:
		var i := AudioServer.get_bus_index(VOLS[k])
		if i >= 0:
			AudioServer.set_bus_volume_db(i, linear_to_db(maxf(vol[k], 0.0001)))
			AudioServer.set_bus_mute(i, vol[k] <= 0.001)

func set_volume(k: String, v: float):
	vol[k] = clampf(v, 0.0, 1.0)
	apply_volumes()
	save_settings()

# The volume sliders for a settings panel (menus.gd adds this box).
func sliders() -> VBoxContainer:
	var box := VBoxContainer.new()
	for k in ["master", "ambience", "sfx", "vehicle", "music", "ui"]:
		var l := Label.new()
		l.text = VOL_LABEL[k]
		var s := HSlider.new()
		s.name = "vol_" + k
		s.max_value = 1.0
		s.step = 0.05
		s.value = vol[k]
		s.custom_minimum_size.x = 220
		s.value_changed.connect(func(x): set_volume(k, x))
		box.add_child(l)
		box.add_child(s)
	return box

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

# Water: the falls within 150 m (the plunge pool bed inside 70 m), the river within 60 m, steep curves, silent beyond.
static func water(c: Dictionary) -> Dictionary:
	var near := pow(_ramp(c.falls_m, 70.0, 12.0), 1.5)
	return {"river_falls_near": near, "river_falls_far": pow(_ramp(c.falls_m, 150.0, 35.0), 2.0) * (1.0 - near),
		"river_reach": pow(_ramp(c.get("river_m", 1e9), 60.0, 6.0), 2.0) * (1.0 - near)}

# Water bus low-pass: open within 30 m of the water, then darker with distance (5 kHz at 60 m, 1.3 kHz at 150 m).
static func water_cutoff(c: Dictionary) -> float:
	var d := minf(c.falls_m, c.get("river_m", 1e9))
	return 16000.0 if d <= 30.0 else clampf(16000.0 * pow(30.0 / d, 1.6), 400.0, 16000.0)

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
	m.crowd_stadium = _ramp(c.get("fluor_m", 1e9), 500.0, 60.0) * float(c.get("ballgame", false))
	m.trolley_stop = _ramp(c.get("stop_m", 1e9), 40.0, 8.0)
	return m

# Birds by the hour: {} = silent (night). period: s between one bird's calls; max: birds calling at once.
static func bird_window(h: float, season: String) -> Dictionary:
	var dk: Vector2 = DUSK.get(season, DUSK.fall)
	var slow := 1.6 if season == "winter" else 1.0
	if _win(h, DAWN.x, DAWN.y, 0.0) > 0.5:  # the dawn chorus, still sparse
		return {"period": Vector2(10.0, 20.0) * slow, "max": 3, "species": ["robin", "cardinal", "wren", "mockingbird", "titmouse"]}
	if _win(h, DAWN.y, dk.x, 0.0) > 0.5:
		return {"period": Vector2(15.0, 30.0) * slow, "max": 2, "species": ["cardinal", "blue_jay", "chickadee", "titmouse", "wren", "mockingbird", "dove"]}
	if _win(h, dk.x, dk.x + 1.0, 0.0) > 0.5:  # first hour of dusk: a last robin or cardinal
		return {"period": Vector2(20.0, 40.0) * slow, "max": 2, "species": ["robin", "cardinal", "wren"]}
	return {}

# One scheduling step for bird calls. spots: [[key, Vector3, species or ""]] nearest first (perched birds).
# Returns the calls started [[bird_species, Vector3]]; dry = do not play (checks). Global cap: BIRD_CAP per 10 s.
func bird_tick(now: float, h: float, season: String, spots: Array, dry := false) -> Array:
	var w := bird_window(h, season)
	var out := []
	while bird_log.size() and now - bird_log[0] > 10.0:
		bird_log.remove_at(0)
	if w.is_empty() or rain > 0.4:
		_bird_next.clear()
		return out
	var live := {}
	for sp in spots.slice(0, w.max):
		var k = sp[0]
		live[k] = true
		if not _bird_next.has(k):
			_bird_next[k] = now + randf_range(0.2, 1.0) * w.period.y
		elif now >= _bird_next[k] and bird_log.size() < BIRD_CAP and (bird_log.is_empty() or now - bird_log[-1] > 1.5):
			var species: String = sp[2] if sp[2] in BIRD_SPECIES and randf() < 0.7 else w.species[randi() % w.species.size()]
			bird_log.append(now)
			_bird_next[k] = now + randf_range(w.period.x, w.period.y)
			out.append(["bird_" + species, sp[1]])
			if not dry:
				play_event("bird_" + species, sp[1], 0.0, randf_range(0.97, 1.03))
	for k in _bird_next.keys():
		if not live.has(k):
			_bird_next.erase(k)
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
static func rider_state(s: Dictionary) -> Dictionary:
	var mode: String = s.mode
	var v: float = absf(s.speed)
	var o := {"tire": "", "tire_gain": 0.0, "pedal": false, "cadence": 0.0, "freehub": false, "breath": "", "breath_db": -80.0,
		"step": "", "jet": bool(s.get("thrust", false)), "prop": -1.0}
	if mode == "plane":
		o.prop = s.get("thr", 0.0)
		return o
	var surf: String = s.surface if TIRE.has(s.surface) else "asphalt"
	if mode in WHEELS or mode == "skates":
		if s.floor and v > 0.3:
			o.tire = TIRE[surf]
			o.tire_gain = clampf(v / 8.0, 0.08, 1.0)
		if mode in WHEELS and v > 0.3:
			if s.throttle > 0.1:
				o.pedal = true
				o.cadence = v / (2.1 * GEAR[mode]) * 60.0
			else:
				o.freehub = true
	elif s.floor and v > 0.3:
		o.step = STEP[surf]
	if s.sprinting or s.stamina < 0.6:
		o.breath = "breath_hard_loop"
		o.breath_db = lerpf(-12.0, -3.0, clampf((1.0 - s.stamina) / 0.8, 0.0, 1.0)) + (2.0 if s.sprinting else 0.0)
	elif o.pedal or v > s.top * 0.6:
		o.breath = "breath_normal_loop"
		o.breath_db = -14.0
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
	_t += dt
	if _t >= 0.25:
		_t = 0.0
		_update_place(m, pos)
		target = mix(env.hour, env.season, place, rain)
		_points(env, pos)
		_bells(m, env, pos)
		_buses(m, pos)
		_birds(m, env, pos)
		set_reverb(in_reverb(pos))
	_fade_beds(dt)
	_poll_events(m, p)
	if p and not get_tree().paused:
		_rider(p, dt)
	else:
		_rider_off()
	_loops(dt)

func _loops(dt: float):
	for n in loops:
		var pl: AudioStreamPlayer = loops[n]
		pl.volume_db = move_toward(pl.volume_db, loop_db[n], 60.0 * dt)
		if pl.volume_db > -60.0 and not pl.playing and pl.stream:
			pl.play(randf() * pl.stream.get_length())
		elif pl.volume_db <= -79.0 and pl.playing:
			pl.stop()

# Crossfade the beds toward `target` (~4 s), at most MAX_BEDS at once (the loudest), and set the Water bus:
# its volume is the loudest water bed's gain (so it reads -80 dB away from the water), its low-pass the distance.
func _fade_beds(dt: float):
	var want := {}
	var order := target.keys().filter(func(k): return target[k] > 0.01 and stream(k) != null)
	order.sort_custom(func(a, b): return target[a] + gain(a) / 100.0 > target[b] + gain(b) / 100.0)
	for k in order.slice(0, MAX_BEDS):
		want[k] = target[k]
	for k in want:
		if not beds.has(k):
			var pl := AudioStreamPlayer.new()
			pl.stream = stream(k)
			pl.bus = "Water" if k in WATER and AudioServer.get_bus_index("Water") >= 0 else "Ambience"
			pl.volume_db = -80.0
			add_child(pl)
			beds[k] = pl
			gains[k] = 0.0
	var wmax := 0.0
	for k in beds:
		gains[k] = move_toward(gains[k], want.get(k, 0.0), dt * 0.25)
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
		var g: float = gains[k] / wmax if k in WATER and wi >= 0 and wmax > 0.001 else gains[k]
		pl.volume_db = gain(k) + linear_to_db(maxf(g, 0.0001))
		if gains[k] > 0.003 and not pl.playing:
			pl.play(randf() * pl.stream.get_length())
		elif gains[k] <= 0.003 and pl.playing:
			pl.stop()

func _update_place(m: Node, pos: Vector3):
	var xz := Vector2(pos.x, pos.z)
	var lm: Dictionary = m.get("lm") if m.get("lm") is Dictionary else {}
	place.falls_m = pos.distance_to(lm.reedy_river_falls) if lm.has("reedy_river_falls") else 1e9
	if _rivers.is_empty() and m.get("wj") is Dictionary:
		for line in m.wj.get("river", []):
			_rivers.append(PackedVector2Array(line.map(func(q): return Vector2(q[0], q[1]))))
	var best := 1e9
	for line in _rivers:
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

func _points(env, pos: Vector3):  # landmark point sources + fountain jets + Saturday Market, only within earshot
	var lms: Dictionary = _world.get("landmarks") if _world.get("landmarks") is Dictionary else {}
	var h: float = env.hour
	var warm: bool = env.season in ["spring", "summer"]
	var on := {"unity_park_playground": _win(h, 8.0, 20.0) > 0.5 and not (env.season == "winter" and h > 17.0),
		"unity_park_splash_pad": warm and _win(h, 9.0, 19.0) > 0.5}
	for id in POINTS:
		if lms.has(id):
			var pl := _point(lms[id], "audio_" + POINTS[id][0], POINTS[id])
			_gate(pl, on[id] and pl.global_position.distance_to(pos) < pl.max_distance, gain(POINTS[id][0]) + POINTS[id][1])
	var jets: Array = _world.get("jets") if _world.get("jets") is Array else []
	if jets.size() > 0 and is_instance_valid(jets[0]):
		var pl := _point(jets[0].get_parent(), "audio_fountain_jets", ["fountain_jets", 0.0, 5.0, 70.0])
		_gate(pl, pl.global_position.distance_to(pos) < 70.0 and jets.any(func(j): return is_instance_valid(j) and j.emitting), gain("fountain_jets"))
	var tents: Array = _world.get("market_tents") if _world.get("market_tents") is Array else []
	if tents.size() > 0 and is_instance_valid(tents[tents.size() / 2]):
		var pl := _point(tents[tents.size() / 2], "audio_market", ["market_crowd_distant", 0.0, 15.0, 200.0])
		_gate(pl, tents[0].visible and pl.global_position.distance_to(pos) < 200.0, gain("market_crowd_distant"))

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
	pl.max_db = maxf(db, -24.0)  # no boost when closer than unit_size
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
		for q in (m.wj.get("churches", []) if m.get("wj") is Dictionary else []):  # church footprint centroids (tools/osm)
			var c := Vector2(q[0], q[1])
			at.append(m.ground(c) + Vector3.UP * 20.0 if m.has_method("ground") else Vector3(c.x, 20.0, c.y))
		_last.bells = at
	var near: Array = _last.bells.filter(func(q): return q.distance_to(pos) < 3000.0)
	near.sort_custom(func(a, b): return a.distance_to(pos) < b.distance_to(pos))
	if near.size():
		play_event("church_bell_noon", near[0])

func _birds(m: Node, env, pos: Vector3):  # single calls from the nearest perched birds (world/wildlife.gd), else from the trees around
	var spots := []
	var wl = m.get("wildlife")
	if wl is Node and is_instance_valid(wl) and wl.get("birds") is Array:
		for b in wl.birds:
			if b.get("state") == "perch" and b.get("node") is Node3D and is_instance_valid(b.node):
				var d: float = b.node.global_position.distance_to(pos)
				if d < BIRD_R:
					spots.append([b.node.get_instance_id(), b.node.global_position, str(b.get("kind", "")), d])
		spots.sort_custom(func(a, b): return a[3] < b[3])
	elif place.downtown_m > 0.0:  # no wildlife system: a couple of unseen birds in the trees nearby
		for i in 3:
			var a := float(i) * 2.1 + floorf(_now / 60.0)
			spots.append(["v%d" % i, pos + Vector3(cos(a) * (18.0 + 6.0 * i), 7.0, sin(a) * (18.0 + 6.0 * i)), ""])
	if place.downtown_m <= 0.0:
		spots = spots.slice(0, 1)  # Main St: the odd bird, not a chorus
	bird_tick(_now, env.hour, env.season, spots)

func _poll_events(m: Node, p):
	var save: Dictionary = m.get("save") if m.get("save") is Dictionary else {}
	var c = m.get("content")
	var now := {"bucks": int(save.get("bucks", 0)), "done": save.get("done", []).size(), "found": save.get("found", []).size(),
		"photos": int(c.photos) if c else 0, "hammock": bool(c and not c.hammock.is_empty()),
		"landings": (p.landings + p.crashes) if p else 0, "player": p}
	if _last.has("bucks") and _last.player == p and p != null:
		if now.done > _last.done:
			play_event("quest_complete")
		elif now.found > _last.found:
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

func _rider(p: Node3D, dt: float):
	if Engine.get_physics_frames() % 6 == 0:  # ~10 Hz surface probe
		var q := PhysicsRayQueryParameters3D.create(p.global_position + Vector3.UP * 0.5, p.global_position + Vector3.DOWN * 1.5)
		q.exclude = [p.get_rid()]
		var hit := p.get_world_3d().direct_space_state.intersect_ray(q)
		if hit:
			var s := surface_of(hit.collider)
			surface = s if s not in ["", "terrain"] else ("asphalt" if s == "" or _on_road(p.global_position) else "grass")
	var fuel: float = p.fuel
	var st := rider_state({"mode": p.mode, "speed": p.speed, "top": p.MODES[p.mode].speed, "throttle": p.throttle, "sprinting": p.sprinting,
		"stamina": p.stamina, "floor": p.is_on_floor(), "surface": surface, "thrust": p.mode == "jetpack" and fuel < _last.get("fuel", fuel), "thr": p.thr})
	_last.fuel = fuel
	var v := absf(p.speed)
	for n in loop_db:
		loop_db[n] = -80.0
	if st.tire:
		loop_db[st.tire] = gain(st.tire) + linear_to_db(st.tire_gain)
		loops[st.tire].pitch_scale = clampf(0.7 + v / 15.0, 0.7, 1.4) * (1.3 if p.mode == "skates" else 1.0)
	if st.pedal:
		loop_db.chain_pedal_loop = gain("chain_pedal_loop")
		loops.chain_pedal_loop.pitch_scale = clampf(st.cadence / CADENCE_REF, 0.5, 1.5)
	if st.freehub:
		loop_db.freehub_click_loop = gain("freehub_click_loop")
		loops.freehub_click_loop.pitch_scale = clampf(v / 3.0, 0.5, 2.0)
	if st.breath:  # rider_state: hard -12..-1 dB, normal -14 dB; relative to the loop's mix level
		loop_db[st.breath] = gain(st.breath) + st.breath_db + (6.0 if st.breath == "breath_hard_loop" else 14.0)
	if st.jet:
		loop_db.jetpack_thrust_loop = gain("jetpack_thrust_loop")
	if st.prop >= 0.0:
		loop_db.prop_engine_loop = gain("prop_engine_loop") + 10.0 * (st.prop - 0.5)
		loops.prop_engine_loop.pitch_scale = 0.55 + 0.9 * st.prop
	_step_t -= dt
	if st.step and _step_t <= 0.0:
		_step_t = clampf(0.95 - v * 0.07, 0.28, 0.6)
		play_event("step_%s_%d" % [st.step, randi_range(1, 4)], null, 3.0 if p.sprinting else 0.0, randf_range(0.95, 1.05))

func _rider_off():
	for n in loop_db:
		loop_db[n] = -80.0

func _on_road(pos: Vector3) -> bool:  # world_builder seg_grid: 32 m cells of [a, b, clearance, is_trail]
	var grid = _world.get("seg_grid")
	if not grid is Dictionary:
		return true
	var xz := Vector2(pos.x, pos.z)
	for sg in grid.get(Vector2i(floori(pos.x / 32.0), floori(pos.z / 32.0)), []):
		if xz.distance_to(Geometry2D.get_closest_point_to_segment(xz, sg[0], sg[1])) < sg[2]:
			return true
	return false
