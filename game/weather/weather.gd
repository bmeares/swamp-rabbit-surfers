# Weather autoload: light, relaxing weather. States clear, hazy (summer afternoon), fog (morning river fog over
# the Reedy reaches and Furman Lake, 05:30..08:30 spring/fall, lifted by 09:00), overcast, rain (light),
# storm (distant summer evening thunderstorm: horizon flashes, thunder 3..8 s later, never strikes) and snow
# (rare, gentle winter dusting). A seeded daily plan per season picks the states; values ease over 2..5 minutes.
# Outputs: state, wetness, fog_density (multiplier for env fog), overcast, snow, crowd_mult, and the global
# shader parameters weather_wetness / weather_fog / weather_overcast / weather_snow. Host-owned in co-op
# (Net sends snapshot() in world_state; clients apply_remote()). Works without Main (tools/check_weather.gd).
extends Node

const QUIET := preload("res://world/quiet.gd")
const STATES := ["clear", "hazy", "fog", "overcast", "rain", "storm", "thunderstorm", "snow"]
const LABEL := {"clear": "Clear", "hazy": "Hazy afternoon", "fog": "Morning river fog", "overcast": "Overcast", "rain": "Light rain",
	"storm": "Distant thunderstorm", "thunderstorm": "Overhead thunderstorm", "snow": "Light snow"}
# state -> targets: fog (env fog multiplier), overcast 0..1, rain 0..1 (particles, ambience), snow 0..1, crowd multiplier
const TARGET := {
	"clear": {"fog": 1.0, "overcast": 0.0, "rain": 0.0, "snow": 0.0, "crowd": 1.0, "patch": 0.0},
	"hazy": {"fog": 1.6, "overcast": 0.1, "rain": 0.0, "snow": 0.0, "crowd": 1.0, "patch": 0.0},
	"fog": {"fog": 1.3, "overcast": 0.2, "rain": 0.0, "snow": 0.0, "crowd": 0.9, "patch": 1.0},
	"overcast": {"fog": 1.3, "overcast": 0.7, "rain": 0.0, "snow": 0.0, "crowd": 0.85, "patch": 0.0},
	"rain": {"fog": 1.8, "overcast": 0.85, "rain": 1.0, "snow": 0.0, "crowd": 0.4, "patch": 0.0},
	"storm": {"fog": 1.3, "overcast": 0.5, "rain": 0.0, "snow": 0.0, "crowd": 0.8, "patch": 0.0},
	"thunderstorm": {"fog": 1.9, "overcast": 0.98, "rain": 1.0, "snow": 0.0, "crowd": 0.2, "patch": 0.0},
	"snow": {"fog": 1.5, "overcast": 0.6, "rain": 0.0, "snow": 1.0, "crowd": 0.6, "patch": 0.0}}
const FOG_HOURS := Vector3(5.5, 8.5, 9.0)  # fog on, starts lifting, gone
const PATCH_R := 150.0                     # m from the river / 300 m from Furman Lake center
const PATCH_GAIN := 3.0                    # fog_density adds this x patch strength near the camera
const RAIN_HOURS := Vector2(0.5, 1.25)  # short showers: 30–75 game minutes
const DRY_S := 300.0                       # real s from soaked to dry

var state := "clear"
var cur: Dictionary = TARGET.clear.duplicate()
var wetness := 0.0
var fog_density := 1.0
var overcast := 0.0
var snow := 0.0
var snow_cover := 0.0            # gradual light dusting on roads, roofs and foliage
var crowd_mult := 1.0
var wx_seed := 20260925
var forced = null          # state name, or null for the daily plan
var _final_weather := {}  # clock and override borrowed by the last mission
var remote := false        # client: the host's snapshot drives us
var transition_s := 180.0
var hour := 12.0           # standalone clock (no env)
var day := 0
var season := "fall"
var flashes := 0
var thunders := 0
var _flash_t := 5.0
var _flash_left := 0.0
var _river := {}           # Vector2i (64 m cell) -> PackedVector2Array river points
var _lake := Vector2.INF
var _plan_day := -99999
var _plan := []
var rain_fx: GPUParticles3D
var storm_fx: GPUParticles3D
var snow_fx: GPUParticles3D
var rig := Node3D.new()
var flash := DirectionalLight3D.new()
var _labels := []

func _ready():
	name = "Weather"
	process_mode = Node.PROCESS_MODE_ALWAYS
	for g in ["weather_wetness", "weather_fog", "weather_overcast", "weather_snow"]:
		if not ProjectSettings.has_setting("shader_globals/" + g):  # runtime globals only when project.godot lacks them
			RenderingServer.global_shader_parameter_add(g, RenderingServer.GLOBAL_VAR_TYPE_FLOAT, 1.0 if g == "weather_fog" else 0.0)
	rig.name = "WeatherRig"
	add_child(rig)
	rain_fx = _fx(1400, 1.1, Vector3(0, -18, 0), Vector2(0.007, 0.5), Color(0.78, 0.82, 0.9, 0.3), 16.0, 10.0)
	storm_fx = _fx(2600, 0.85, Vector3(0, -25, 0), Vector2(0.012, 0.75), Color(0.78, 0.85, 0.94, 0.48), 20.0, 13.0)
	snow_fx = _fx(2200, 7.0, Vector3(0, -1.4, 0), Vector2(0.032, 0.052), Color(0.95, 0.97, 1.0, 0.85), 9.5, 8.0)
	snow_fx.draw_pass_1.material.set_shader_parameter("room", 8.0)
	snow_fx.visibility_aabb = AABB(Vector3(-4000, -400, -4000), Vector3(8000, 800, 8000))  # round every eye, player two's as well
	snow_fx.draw_pass_1.material.set_shader_parameter("after_dark", 0.6)  # flakes catch the light of the street, rain does not
	flash.light_energy = 0.0
	flash.light_color = Color(0.8, 0.85, 1.0)
	flash.visible = false
	rig.add_child(flash)
	var w = JSON.parse_string(FileAccess.get_file_as_string("res://data/world.json"))
	for line in w.get("river", []):
		for q in line:
			var v := Vector2(q[0], q[1])
			var k := Vector2i(floori(v.x / 64), floori(v.y / 64))
			if not _river.has(k): _river[k] = PackedVector2Array()
			_river[k].append(v)
	for l in JSON.parse_string(FileAccess.get_file_as_string("res://data/landmarks.json")):
		if l.id == "furman_lake": _lake = Vector2(l.x, l.z)

# Precipitation: soft, streaked, camera-facing quads (world/precip.gdshader) that fade with distance, so only the
# nearest ~10 m read (emitted over a box_m half-size square round the camera); size = streak width x length in
# metres (the length is the motion blur of one frame).
func _fx(n: int, life: float, vel: Vector3, size: Vector2, c: Color, fade_m: float, box_m: float) -> GPUParticles3D:
	var p := GPUParticles3D.new()
	p.amount = n
	p.lifetime = life
	p.emitting = false
	p.visibility_aabb = AABB(Vector3(-20, -30, -20), Vector3(40, 45, 40))
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var m := ParticleProcessMaterial.new()
	m.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	m.emission_box_extents = Vector3(box_m, 1, box_m)  # a small box round the eye: flakes where they read
	m.direction = vel.normalized()
	m.spread = 4.0 if vel.y < -5 else 30.0
	m.initial_velocity_min = vel.length() * 0.9
	m.initial_velocity_max = vel.length() * 1.1
	m.gravity = Vector3.ZERO
	m.scale_min = 0.7
	m.scale_max = 1.2
	if vel.y > -5:
		m.turbulence_enabled = true
		m.turbulence_noise_strength = 0.6
	p.process_material = m
	var mesh := QuadMesh.new()
	mesh.size = Vector2.ONE
	var mat := ShaderMaterial.new()
	mat.shader = load("res://world/precip.gdshader")
	mat.set_shader_parameter("size", size)
	mat.set_shader_parameter("tint", c)
	mat.set_shader_parameter("fade_start", fade_m * 0.4)
	mat.set_shader_parameter("fade_end", fade_m)
	mesh.material = mat
	p.draw_pass_1 = mesh
	p.position.y = minf(12.0, -vel.y * life * 0.75)  # spawn high enough to fall past the eye within a lifetime
	rig.add_child(p)
	return p

# --- clock, plan -----------------------------------------------------------------------------------

func env() -> Node:
	var m := get_tree().root.get_node_or_null("Main")
	return m.env if m and m.env else null

func now_hour() -> float: return env().hour if env() else hour
func now_day() -> int: return env().day if env() else day
func now_season() -> String: return env().season if env() else season

# [[start hour, state], ...] for a day; the same wx_seed and day give the same weather on every peer.
func plan(d: int, s: String) -> Array:
	var r := RandomNumberGenerator.new()
	r.seed = hash([wx_seed, d])
	var p := [[0.0, "clear"]]
	match s:
		"spring", "fall":
			var base: String = "clear" if r.randf() < 0.55 else ("overcast" if r.randf() < 0.55 else "rain")
			if r.randf() < 0.45:
				p.append([FOG_HOURS.x, "fog"])
			p.append([FOG_HOURS.y, "overcast" if base == "rain" else base])
			if base == "rain":
				var a := 12.0 + r.randf() * 4.0
				p.append([a, "rain"])
				p.append([a + r.randf_range(RAIN_HOURS.x, RAIN_HOURS.y), "overcast" if r.randf() < 0.4 else "clear"])
		"summer":
			if r.randf() < 0.6: p.append([12.5, "hazy"])
			if r.randf() < 0.1:
				p.append([15.0, "rain"])
				p.append([15.0 + r.randf_range(RAIN_HOURS.x, RAIN_HOURS.y), "hazy"])
			if r.randf() < 0.25:
				p.append([19.0, "storm"])
				p.append([19.0 + r.randf_range(RAIN_HOURS.x, RAIN_HOURS.y), "clear"])
			p.append([22.5, "clear"])
		"winter":
			var base: String = "clear" if r.randf() < 0.5 else ("overcast" if r.randf() < 0.8 else "rain")
			p.append([7.0, "overcast" if base == "rain" else base])
			if base == "rain":
				var a := 10.0 + r.randf() * 3.0
				p.append([a, "rain"])
				p.append([a + r.randf_range(RAIN_HOURS.x, RAIN_HOURS.y), "overcast"])
			if r.randf() < 0.08:
				p.append([9.0 + r.randf() * 3.0, "snow"])
				p.append([15.5, "overcast"])
	p.sort_custom(func(a, b): return a[0] < b[0])
	return p

func planned(h: float) -> String:
	if now_day() != _plan_day:
		_plan_day = now_day()
		_plan = plan(_plan_day, now_season())
	var s := "clear"
	for e in _plan:
		if h >= e[0]: s = e[1]
	return s

func force(s, instant := true) -> bool:  # a state name, or null to go back to the plan
	if remote or not multiplayer.is_server() or (s != null and s not in STATES):
		return false
	forced = s
	_at_once = true
	if s != null:
		_retarget(s)
		if instant:
			cur = TARGET[s].duplicate()
			wetness = 1.0 if s in ["rain", "thunderstorm"] else 0.0
			if s == "snow": snow_cover = maxf(snow_cover, 0.15)
			elif s == "clear": snow_cover = 0.0
			_derive()
	return true

func _retarget(s: String):
	if s != state:
		state = s
		var r := RandomNumberGenerator.new()
		r.seed = hash([wx_seed, now_day(), s])
		transition_s = r.randf_range(120.0, 300.0)

# --- fog patches -------------------------------------------------------------------------------------

func fog_hours_k(h: float) -> float:  # 1 while fog may sit, easing to 0 by 09:00
	if h < FOG_HOURS.x or h >= FOG_HOURS.z: return 0.0
	return 1.0 if h < FOG_HOURS.y else 1.0 - (h - FOG_HOURS.y) / (FOG_HOURS.z - FOG_HOURS.y)

func water_k(q: Vector2) -> float:  # 1 on the Reedy / Furman Lake .. 0 at PATCH_R away
	var best := q.distance_to(_lake) - 150.0 if _lake != Vector2.INF else INF
	var c := Vector2i(floori(q.x / 64), floori(q.y / 64))
	for dx in range(-3, 4):
		for dz in range(-3, 4):
			for v in _river.get(c + Vector2i(dx, dz), PackedVector2Array()):
				best = minf(best, q.distance_to(v))
	return clampf(1.0 - best / PATCH_R, 0.0, 1.0)

func fog_at(q: Vector2) -> float:  # patch strength at a place, now
	return float(cur.patch) * fog_hours_k(now_hour()) * water_k(q)

# --- per frame -----------------------------------------------------------------------------------------

func _process(dt: float):
	var _pt := Time.get_ticks_usec()
	_process_body(dt)
	PerfTelemetry.add(&"weather", Time.get_ticks_usec() - _pt)

# Keep the final chapter, its queued conclusion and the whole finale in the same sunny afternoon.
# Restore the normal clock and weather override once the scene chain has finished.
func _final_daylight():
	var m := get_tree().root.get_node_or_null("Main")
	var locked := false
	if m and m.get("content"):
		var c = m.content
		var cs = m.get("cutscenes")
		locked = c.st().quests.has("q_knox_district")
		if cs:
			locked = locked or cs.playing in ["pre:q_knox_district", "post:q_knox_district", "finale"]
			locked = locked or (c.quest_completed("q_knox_district") and cs.wants_finale())
	var e := env()
	if locked and e:
		if _final_weather.is_empty():
			_final_weather = {"hour": e.hour, "frozen": e.frozen, "forced": forced}
		if absf(e.hour - 14.0) > 0.001: e.set_hour(14.0)
		e.frozen = true
		force("clear")
		_flash_left = 0.0
		if flash: flash.visible = false
	elif not _final_weather.is_empty():
		if e:
			e.set_hour(float(_final_weather.hour))
			e.frozen = _final_weather.frozen
		forced = _final_weather.forced
		_final_weather.clear()

const STEP := 0.08  # rain, fog and wetness change over seconds: about twelve steps a second; only a flash of lightning needs every picture
var _step_dt := 0.0
var _at_once := false  # somebody just chose the weather: the next picture shows it
func _process_body(dt: float):
	_step_dt += dt
	if _flash_left <= 0.0 and not _at_once and not QUIET.due(STEP - _step_dt):
		if (rain_fx.emitting or snow_fx.emitting) and rig.visible:
			var eye := get_viewport().get_camera_3d() if is_inside_tree() else null
			if eye: rig.global_position = eye.global_position
		return
	dt = _step_dt
	_step_dt = 0.0
	_at_once = false
	if not remote: _final_daylight()
	var h := now_hour()
	if not remote:
		var s: String = forced if forced != null else planned(h)
		if s == "fog" and fog_hours_k(h) <= 0.0 and forced == null:
			s = "clear"
		_retarget(s)
		var k := clampf(dt / transition_s, 0.0, 1.0) * 4.0  # ~98% of the way in one transition
		for key in cur:
			cur[key] = lerpf(cur[key], TARGET[state][key], clampf(k, 0.0, 1.0))
		if cur.rain > 0.3:
			wetness = minf(1.0, wetness + dt * cur.rain / 90.0)
		else:
			wetness = maxf(0.0, wetness - dt / DRY_S)
		snow_cover = move_toward(snow_cover, 0.65 if cur.snow > 0.02 else 0.0, dt / (180.0 if cur.snow > 0.02 else 240.0))
	var cam := get_viewport().get_camera_3d() if is_inside_tree() else null
	if cam:
		rig.global_position = cam.global_position
	_derive()
	var inn := indoors()  # b36: no rain or snow inside any interior; the weather is only heard, muffled
	rig.visible = not inn
	rain_fx.emitting = cur.rain > 0.02 and not inn
	rain_fx.amount_ratio = clampf(cur.rain, 0.0, 1.0)
	storm_fx.emitting = state == "thunderstorm" and cur.rain > 0.02 and not inn
	storm_fx.amount_ratio = clampf(cur.rain, 0.0, 1.0)
	snow_fx.emitting = cur.snow > 0.02 and not inn
	snow_fx.amount_ratio = clampf(cur.snow, 0.0, 1.0)
	var audio := get_node_or_null("/root/Audio")
	if audio and "rain" in audio:
		audio.rain = cur.rain * (INDOOR_RAIN if inn else 1.0)  # the existing rain_light ambience bed, muffled indoors
	_storm(dt, h)
	_attach()

# b36: any interior. The lifestyle interiors (home cottage, shops, panels via lifestyle.enter / leave) set
# main.lifestyle.inside; anything else can join group "indoors" (a node there counts while it is visible in the tree,
# or set meta "active" false to switch it off), or set main.indoors = true.
const INDOOR_RAIN := 0.18
func indoors() -> bool:
	var m := get_tree().root.get_node_or_null("Main") if is_inside_tree() else null
	if m:
		var life = m.get("lifestyle")
		if life and life.get("inside") == true: return true
		if m.get("indoors") == true: return true
	if is_inside_tree():
		for n in get_tree().get_nodes_in_group("indoors"):
			if n.get_meta("active", true) == false: continue
			if n is CanvasItem and not (n as CanvasItem).is_visible_in_tree(): continue
			if n is Node3D and not (n as Node3D).is_visible_in_tree(): continue
			return true
	return false

func _derive():
	fog_density = float(cur.fog) + PATCH_GAIN * fog_at(Vector2(rig.global_position.x, rig.global_position.z))
	overcast = cur.overcast
	snow = snow_cover
	crowd_mult = cur.crowd
	_publish()

func _publish():
	RenderingServer.global_shader_parameter_set("weather_wetness", wetness)
	RenderingServer.global_shader_parameter_set("weather_fog", fog_density)
	RenderingServer.global_shader_parameter_set("weather_overcast", overcast)
	RenderingServer.global_shader_parameter_set("weather_snow", snow)

func _storm(dt: float, h: float):
	if _flash_left > 0.0:
		_flash_left -= dt
		flash.visible = _flash_left > 0.0 and not indoors()
	var overhead := state == "thunderstorm"
	if not overhead and (state != "storm" or h < 17.0):
		return
	_flash_t -= dt
	if _flash_t <= 0.0:
		_flash_t = randf_range(4.0, 9.0) if overhead else randf_range(8.0, 20.0)
		flashes += 1
		flash.rotation = Vector3(deg_to_rad(-70.0 if overhead else -4.0), randf() * TAU, 0)
		flash.light_energy = randf_range(2.0, 3.5) if overhead else randf_range(0.2, 0.5)
		flash.visible = not indoors()
		_flash_left = 0.18 if overhead else 0.12
		get_tree().create_timer(randf_range(0.5, 2.0) if overhead else randf_range(3.0, 8.0)).timeout.connect(_thunder.bind(overhead))

func _thunder(overhead := false):
	if state != ("thunderstorm" if overhead else "storm"):
		return
	thunders += 1
	var audio := get_node_or_null("/root/Audio")
	if audio:  # the same recorded thunder, louder and sooner when directly overhead
		var db := (randf_range(1.0, 4.0) if overhead else randf_range(-6.0, 0.0)) - (12.0 if indoors() else 0.0)  # muffled through walls
		audio.play_event("thunder_distant", null, db, randf_range(0.9, 1.05) if overhead else randf_range(0.8, 1.0))

# --- forecast, UI ----------------------------------------------------------------------------------------

static func _tod(h: float) -> String:
	return "morning" if h < 12.0 else ("this afternoon" if h < 17.0 else ("evening" if h < 21.0 else "tonight"))

func forecast() -> String:
	var h := now_hour()
	var s := state
	planned(h)
	for e in _plan:
		if e[0] > h and e[1] != s and forced == null and not remote:
			var nx: String = e[1]
			if nx in ["clear", "hazy"] and s in ["rain", "overcast", "fog", "snow", "storm"]:
				return "%s, clearing by %s" % [LABEL[s], _tod(e[0])]
			return "%s, %s by %s" % [LABEL[s], LABEL[nx].to_lower(), _tod(e[0])]
	return "%s%s" % [LABEL[s], " through tonight" if h >= 17.0 else " all day"]

func _attach():  # a weather line on the map (M) and the pause screen
	var m := get_tree().root.get_node_or_null("Main")
	if m == null: return
	if m.get("map") and not m.map.has_node("WeatherLine"):
		var l := Label.new()
		l.name = "WeatherLine"
		l.position = Vector2(20, 16)
		m.map.add_child(l)
		_labels.append(l)
	if m.menus and m.menus.pause_ui and not m.menus.pause_ui.has_meta("wx"):
		m.menus.pause_ui.set_meta("wx", true)
		var location: Node = m.menus.pause_ui.find_child("Weather",true,false)
		if location:
			var l := Label.new()
			l.name = "WeatherLine"
			l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
			l.add_theme_color_override("font_color",Color(preload("res://ui/palette.gd").PAPER,.8))
			location.add_child(l)
			_labels.append(l)
	var f := forecast()
	for l in _labels.duplicate():
		if is_instance_valid(l): l.text = f
		else: _labels.erase(l)

# --- co-op -----------------------------------------------------------------------------------------------

func snapshot() -> Dictionary:
	return {"state": state, "cur": cur, "wet": wetness, "snow_cover": snow_cover, "wx_seed": wx_seed, "forced": forced}

func apply_remote(s: Dictionary):
	remote = true
	state = s.state
	wx_seed = int(s.wx_seed)
	forced = s.forced
	for k in s.cur:  # ponytail: 1 Hz snapshots; the host already eased them
		cur[k] = float(s.cur[k])
	wetness = float(s.wet)
	snow_cover = float(s.get("snow_cover", s.cur.get("snow", 0.0) * 0.65))
	_derive()
