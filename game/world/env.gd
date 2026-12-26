# Sky, sun, moon, fog and exposure for a ~85.5-real-minute day (DESIGN.md "Time and seasons") on top of
# res://world/golden_hour.tres (sky.gdshader, AgX, glow, warm grade; SSAO/SSR/volumetric fog switched on
# by apply() on Forward+ only; SDFGI on no tier since b95, see TIER_FX). The sun follows the real solar path at Greenville (34.85 N) for the season;
# game time runs at a different rate per band so days are long and night short: day 3240 s, evening golden
# hour + dusk (sun 15 .. -2 deg) 1080 s, dawn 360 s, night 450 s (b68: clock runs at one third the previous rate). One sky shader (sky.gdshader) covers day,
# twilight and night with moving clouds; its colours, the depth fog, the ambient light and the exposure come
# from one table keyed by sun elevation (LOOK), identical on Forward+ and Mobile: no auto exposure (Mobile has
# none, and on Forward+ it lit night foliage like noon). Stars once the sun is below -6. The moon is a second
# DirectionalLight3D. Quality Low/High/Ultra lives in user://settings.json (TIER_FX below; picked by a frame-time
# probe on first launch); any non-Forward+ renderer drops SDFGI, SSR, SSAO and volumetric fog. Ultra adds a far DOF.
extends Node3D

const ENV = "res://world/golden_hour.tres"
const SETTINGS = "user://settings.json"
const LEVELS = ["Basic", "Low", "High", "Ultra"]  # perf round: Medium dropped (Low is the Iris Xe / mobile-tier desktop tier)
const RENDER_RESOLUTIONS = ["Auto", "Native", "1080p", "720p", "480p"]
const SEASONS = ["spring", "summer", "fall", "winter"]
const LAT = 34.85
const DECL = {"spring": 8.0, "summer": 22.0, "fall": -8.0, "winter": -21.0}      # solar declination, deg
const NOON = {"spring": 13.45, "summer": 13.45, "fall": 13.4, "winter": 12.45}    # local clock (DST except winter)
const BAND_S = {"day": 3240.0, "dusk": 1080.0, "dawn": 360.0, "night": 450.0}       # real seconds per band; 85.5-minute day
# per season: depth fog density (1/m, summer haze thickest), cumulus cover, cirrus
const HAZE = {"spring": 0.00032, "summer": 0.0004, "fall": 0.0003, "winter": 0.00026}  # strong, Firewatch-like ridges
const COVER = {"spring": 0.4, "summer": 0.46, "fall": 0.36, "winter": 0.36}
const CIRRUS = {"spring": 0.3, "summer": 0.2, "fall": 0.35, "winter": 0.35}
const FOG_TINT = {"spring": Color(1, 1, 1), "summer": Color(1.0, 0.98, 0.94), "fall": Color(1.0, 0.98, 0.95), "winter": Color(0.95, 0.97, 1.03)}
const STARS = "res://assets/v2/sky/stars.png"  # Codex 4K equirect panorama (sRGB LDR, multiplier 1)
const MOON = "res://assets/v2/sky/moon.glb"     # Codex moon disk; the procedural sky moon is off when present
const MOON_DIST = 3000.0
const MOON_RADIUS = 36.0  # ~1.4 deg at 3 km, readable on screen like the procedural disk
const SUN_WARM = Color("ffc488")    # ~4000 K near the horizon
const SUN_HIGH = Color("ffecd1")
const MOON_COLOR = Color(0.62, 0.72, 1.0)
const NO_GI_FILL := 1.55  # ambient boost without SDFGI (every tier since b95): stands in for the bounce light
const SHADOW_OPACITY := 0.65  # sun cast shadow: < 1 fills it toward the sky/ambient (a softer, brighter shadow). 1.0 is ink-black
# The look, by sun elevation (deg), interpolated between rows: a painted palette per hour (DESIGN.md "Art
# direction": Firewatch / Sable / A Short Hike), graded for mood, not measured. Colours sRGB.
#  zenith, band, horizon: the sky's three stops (the fog takes the horizon: distance melts into the sky);
#  glow + glow_e: warm glow round the sun; sky_e: sky radiance; exp: camera exposure multiplier;
#  amb + amb_e: ambient light (a third of it from the sky radiance); c_lit / c_dark: cloud tops / bellies.
# Night uses a brighter blue-grey ambient floor so unlit paths and riders remain
# readable even at new moon, without extra lights or lifting the night sky.
# b39: the midday ambient rows (20 / 45 deg) are a little less blue (shaded asphalt and concrete read navy).
const LOOK := [
	{"e": -18.0, "zenith": Color(0.025, 0.05, 0.16), "band": Color(0.04, 0.07, 0.2), "horizon": Color(0.09, 0.11, 0.24), "glow": Color(0.3, 0.2, 0.3), "glow_e": 0.0, "sky_e": 1.0,
		"exp": 2.3, "amb": Color(0.38, 0.44, 0.62), "amb_e": 0.28, "c_lit": Color(0.1, 0.12, 0.2), "c_dark": Color(0.07, 0.08, 0.14)},
	{"e": -10.0, "zenith": Color(0.03, 0.06, 0.19), "band": Color(0.06, 0.09, 0.25), "horizon": Color(0.14, 0.14, 0.3), "glow": Color(0.5, 0.3, 0.4), "glow_e": 0.05, "sky_e": 1.0,
		"exp": 2.25, "amb": Color(0.39, 0.44, 0.62), "amb_e": 0.30, "c_lit": Color(0.13, 0.14, 0.24), "c_dark": Color(0.08, 0.09, 0.16)},
	{"e": -6.0, "zenith": Color(0.05, 0.09, 0.26), "band": Color(0.2, 0.16, 0.36), "horizon": Color(0.46, 0.28, 0.36), "glow": Color(0.85, 0.4, 0.32), "glow_e": 0.3, "sky_e": 1.0,
		"exp": 2.0, "amb": Color(0.42, 0.42, 0.62), "amb_e": 0.34, "c_lit": Color(0.42, 0.28, 0.38), "c_dark": Color(0.14, 0.13, 0.24)},
	{"e": -3.0, "zenith": Color(0.1, 0.16, 0.38), "band": Color(0.42, 0.3, 0.46), "horizon": Color(0.86, 0.48, 0.38), "glow": Color(1.0, 0.5, 0.3), "glow_e": 0.5, "sky_e": 1.0,
		"exp": 1.7, "amb": Color(0.46, 0.40, 0.56), "amb_e": 0.37, "c_lit": Color(0.92, 0.52, 0.46), "c_dark": Color(0.28, 0.22, 0.34)},
	{"e": 0.0, "zenith": Color(0.16, 0.26, 0.52), "band": Color(0.58, 0.46, 0.58), "horizon": Color(1.0, 0.62, 0.4), "glow": Color(1.0, 0.56, 0.3), "glow_e": 0.65, "sky_e": 1.0,
		"exp": 1.35, "amb": Color(0.62, 0.5, 0.5), "amb_e": 0.42, "c_lit": Color(1.0, 0.68, 0.5), "c_dark": Color(0.42, 0.34, 0.44)},
	{"e": 4.0, "zenith": Color(0.22, 0.34, 0.62), "band": Color(0.62, 0.58, 0.7), "horizon": Color(1.0, 0.76, 0.52), "glow": Color(1.0, 0.64, 0.35), "glow_e": 0.7, "sky_e": 1.0,
		"exp": 1.15, "amb": Color(0.78, 0.64, 0.54), "amb_e": 0.48, "c_lit": Color(1.0, 0.8, 0.6), "c_dark": Color(0.56, 0.48, 0.56)},
	{"e": 10.0, "zenith": Color(0.22, 0.39, 0.7), "band": Color(0.54, 0.62, 0.8), "horizon": Color(0.96, 0.84, 0.7), "glow": Color(1.0, 0.76, 0.48), "glow_e": 0.5, "sky_e": 1.0,
		"exp": 1.05, "amb": Color("c8c2cc"), "amb_e": 0.5, "c_lit": Color(1.0, 0.92, 0.8), "c_dark": Color(0.6, 0.6, 0.68)},
	{"e": 20.0, "zenith": Color("467cae"), "band": Color("9cb5d3"), "horizon": Color("ffe6c6"), "glow": Color(1.0, 0.92, 0.78), "glow_e": 0.3, "sky_e": 1.0,
		"exp": 1.0, "amb": Color("bac5d4"), "amb_e": 0.5, "c_lit": Color(1.0, 0.99, 0.96), "c_dark": Color(0.64, 0.7, 0.8)},
	{"e": 45.0, "zenith": Color("477ab3"), "band": Color("96b9d9"), "horizon": Color("ffefd5"), "glow": Color(1.0, 0.96, 0.88), "glow_e": 0.25, "sky_e": 1.0,
		"exp": 1.0, "amb": Color("b5c0d0"), "amb_e": 0.5, "c_lit": Color(1.0, 1.0, 1.0), "c_dark": Color(0.66, 0.72, 0.82)},
]
# per season, multiplied into the sky stops: summer hazier and paler, fall crisp and deep, winter pale and cool
const SEASON_SKY := {"spring": [Color(1.0, 1.0, 1.0), Color(1.0, 1.0, 0.98)], "summer": [Color(1.04, 1.02, 0.94), Color(1.02, 1.0, 0.94)],
	"fall": [Color(0.94, 0.97, 1.02), Color(1.02, 0.98, 0.94)], "winter": [Color(1.08, 1.06, 1.0), Color(0.97, 0.99, 1.04)]}

var world_env := WorldEnvironment.new()
var moon_disk := MeshInstance3D.new()
var _to_moon := Vector3.UP
var sun := DirectionalLight3D.new()
var moon := DirectionalLight3D.new()
var _sky_elapsed := 0.0
var _sky_refresh := 0.0
var sky_mat: ShaderMaterial      # sky.gdshader: day, twilight and night
var night_sky: ShaderMaterial    # the same material (older name; check_env reads use_tex off it)
var look := {}                   # the LOOK row for the current sun elevation (check_env, checkpoint table)
var hour := 18.5
var season := "fall"
var frozen := false       # held for a while: a scene, a seat, the camera, the title
var stopped := false      # by the player in the pause menu, until they let it run again
var day := 0
var night := 0.0          # 0 day .. 1 full night (lamps, windows); global shader uniform `night`
var lod_px := 4.0
var _band_hours := {}
signal changed            # hour or season moved (world re-tints, NPCs re-schedule)

func _init():
	name = "Env"
	process_mode = Node.PROCESS_MODE_ALWAYS  # the pause-menu slider still moves the sky
	world_env.environment = load(ENV).duplicate(true)
	sky_mat = world_env.environment.sky.sky_material
	night_sky = sky_mat
	sky_mat.set_shader_parameter("cloud_tex", cloud_texture())
	sky_mat.set_shader_parameter("use_clouds", true)
	if ResourceLoader.exists(STARS):
		sky_mat.set_shader_parameter("use_tex", true)
		sky_mat.set_shader_parameter("star_tex", load(STARS))
	world_env.camera_attributes = CameraAttributesPractical.new()
	world_env.camera_attributes.dof_blur_far_distance = 600.0
	world_env.camera_attributes.dof_blur_far_transition = 400.0
	world_env.camera_attributes.dof_blur_amount = 0.0
	world_env.camera_attributes.auto_exposure_enabled = false  # LOOK.exp by sun elevation instead, both renderers
	add_child(world_env)
	sun.light_temperature = 4200.0  # used only with physical light units
	sun.shadow_enabled = true
	# A broad sun disk softened the thin branches out of the street shadow.
	# Keep the penumbra short and attach the feet to the ground.
	sun.light_angular_distance = 0.105
	sun.shadow_bias = .076
	sun.shadow_normal_bias = 1.26
	add_child(sun)
	moon.light_color = MOON_COLOR
	moon.shadow_enabled = true
	moon.sky_mode = DirectionalLight3D.SKY_MODE_LIGHT_ONLY
	add_child(moon)
	if ResourceLoader.exists(MOON):
		var src: Node3D = load(MOON).instantiate()
		var mi: MeshInstance3D = src.find_children("*", "MeshInstance3D", true, false)[0]
		var sm: BaseMaterial3D = mi.get_active_material(0)
		moon_disk.mesh = mi.mesh
		moon_disk.material_override = ShaderMaterial.new()
		moon_disk.material_override.shader = load("res://world/moon.gdshader")
		moon_disk.material_override.set_shader_parameter("albedo_tex", sm.albedo_texture if sm and sm.albedo_texture else load("res://assets/v2/sky/moon_albedo.png"))
		moon_disk.material_override.set_shader_parameter("normal_tex", load("res://assets/v2/sky/moon_normal.png"))
		moon_disk.scale = Vector3.ONE * MOON_RADIUS
		moon_disk.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		moon_disk.extra_cull_margin = 16384.0
		src.free()
		add_child(moon_disk)
	sky_mat.set_shader_parameter("draw_moon", false)
	render_resolution = load_render_resolution()
	apply(load_quality())
	set_season(season)
	add_child(preload("res://world/city_paint.gd").new())

# Tiling FBM for the cloud deck: 512 px seamless simplex, generated once (NoiseTexture2D bakes on a thread).
static func cloud_texture() -> Texture2D:
	return load("res://assets/v2/sky/cloud_deck.png")

static var _deck_detected := -1
static func steam_deck() -> bool:
	if _deck_detected >= 0: return _deck_detected == 1
	var args := OS.get_cmdline_user_args()
	if args.has("--deck-unoptimized"): return false
	if args.has("--steam-deck") or args.has("--deck") or OS.get_environment("SteamDeck") == "1": return true
	if OS.get_name() != "Linux": return false
	var vendor := FileAccess.get_file_as_string("/sys/class/dmi/id/sys_vendor").strip_edges() if FileAccess.file_exists("/sys/class/dmi/id/sys_vendor") else ""
	var product := FileAccess.get_file_as_string("/sys/class/dmi/id/product_name").strip_edges() if FileAccess.file_exists("/sys/class/dmi/id/product_name") else ""
	_deck_detected = int(vendor == "Valve" and product in ["Jupiter", "Galileo"])
	return _deck_detected == 1

static func load_quality() -> String:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--quality="):
			var requested := arg.trim_prefix("--quality=")
			if requested in LEVELS: return effective_quality(requested)
	var s = JSON.parse_string(FileAccess.get_file_as_string(SETTINGS)) if FileAccess.file_exists(SETTINGS) else null
	if steam_deck() and OS.get_cmdline_user_args().has("--deck-default-ultra") and (not s is Dictionary or not s.get("deck_b12", false)):
		if not s is Dictionary: s = {}
		if s.get("quality") not in LEVELS:
			s.quality = "Ultra"
		s.deck_b12 = true
		FileAccess.open(SETTINGS, FileAccess.WRITE).store_string(JSON.stringify(s))
	# A missing preference uses the platform default. GPU probing must never write
	# Low into the user's settings, since that turns an automatic fallback into a
	# permanent choice and defeats the quality picker.
	return effective_quality(s.quality if s is Dictionary and s.get("quality") in LEVELS else ("Basic" if OS.has_feature("mobile") or OS.has_feature("web") else "High"))

# Preserve the player's quality choice on any supported device. Users may choose
# Ultra even on a lower-memory system; renderer-specific effects stay gated below.
static func effective_quality(q: String, gb := -1.0) -> String:
	return q
static func ultra_note(gb := -1.0) -> String:  # the Settings line under Quality ("" when Ultra is available)
	return ""

# Web exports omit RenderingDevice and adapter-type APIs entirely; avoid static references
# so the shared script also compiles in the browser engine.
static func _integrated_gpu() -> bool:
	if not RenderingServer.has_method("get_video_adapter_type") or not ClassDB.class_exists("RenderingDevice"):
		return false
	return int(RenderingServer.call("get_video_adapter_type")) == ClassDB.class_get_integer_constant("RenderingDevice", "DEVICE_TYPE_INTEGRATED_GPU")

static func save_quality(q: String):  # keep the other settings (Audio's volume sliders)
	var cur = JSON.parse_string(FileAccess.get_file_as_string(SETTINGS)) if FileAccess.file_exists(SETTINGS) else {}
	if not cur is Dictionary:
		cur = {}
	cur.quality = q
	if OS.has_feature("mobile") or (_desktop() and _integrated_gpu()):
		cur.perf_low_20260928 = true
	FileAccess.open(SETTINGS, FileAccess.WRITE).store_string(JSON.stringify(cur))
	renderer_for(q)

static func valid_resolution(choice: String) -> bool:
	if choice in RENDER_RESOLUTIONS: return true
	var parts := choice.split("x")
	return parts.size() == 2 and parts[0].is_valid_int() and parts[1].is_valid_int() and int(parts[0]) >= 320 and int(parts[0]) <= 16384 and int(parts[1]) >= 240 and int(parts[1]) <= 16384

static func resolution_options(output: Vector2i) -> Array:
	var options := [["Native", "Native · %d × %d" % [output.x, output.y]], ["Auto", "Auto · adaptive"]]
	var aspect := float(output.x) / maxf(1.0, output.y)
	for height in [2160, 1440, 1080, 900, 720, 480]:
		if height >= output.y or height < output.y * 0.25: continue
		var width := roundi(height * aspect / 2.0) * 2
		options.append(["%dx%d" % [width, height], "%d × %d" % [width, height]])
	return options

static func load_render_resolution() -> String:
	var settings = JSON.parse_string(FileAccess.get_file_as_string(SETTINGS)) if FileAccess.file_exists(SETTINGS) else null
	return settings.render_resolution if settings is Dictionary and valid_resolution(str(settings.get("render_resolution", ""))) else "Auto"

static func save_render_resolution(choice: String) -> void:
	if not valid_resolution(choice): return
	var settings = JSON.parse_string(FileAccess.get_file_as_string(SETTINGS)) if FileAccess.file_exists(SETTINGS) else {}
	if not settings is Dictionary: settings = {}
	settings.render_resolution = choice
	FileAccess.open(SETTINGS, FileAccess.WRITE).store_string(JSON.stringify(settings))

static func _desktop() -> bool:
	return not OS.has_feature("mobile") and not OS.has_feature("web") and DisplayServer.get_name() != "headless"

# World-content round (decision taken): desktop Low and High run the Mobile renderer (project.godot's default, so a
# first launch needs no restart), Ultra runs Forward+ from the next launch (the engine reads RENDERER_CFG at startup,
# before the renderer exists: application/config/project_settings_override). Not on phones (always Mobile) nor headless
# (checks share user://). own_thread: the next start also draws on a thread of its own (draw_thread.gd).
static var own_thread := false
static func renderer_for(q: String):
	if not _desktop():
		return
	if effective_quality(q) == "Ultra":
		var f := FileAccess.open(RENDERER_CFG, FileAccess.WRITE)
		if f:
			f.store_string("; written by world/env.gd: the Ultra tier on desktop uses the Forward+ renderer\n[rendering]\n\nrenderer/rendering_method=\"forward_plus\"\n" + ("driver/threads/thread_model=2\n" if own_thread else ""))
	elif FileAccess.file_exists(RENDERER_CFG):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(RENDERER_CFG))

# The renderer a tier wants on desktop.
static func renderer_of(q: String) -> String:
	return "forward_plus" if q == "Ultra" else "mobile"

# First launch on desktop, before the world is built (main._ready): an integrated GPU that is not Apple silicon (Intel
# Iris Xe / UHD, AMD APUs: Bennett's Lemur Pro) gets Low at once; others are left to auto_quality's frame-time probe
# (High or Low). Both are the Mobile renderer, the default: true only when a restart is needed (a launch forced onto
# Forward+ from the command line).
static func first_launch_tier() -> bool:
	if not _desktop() or has_quality():
		return false
	var integrated := _integrated_gpu()
	var name := RenderingServer.get_video_adapter_name() + " " + RenderingServer.get_video_adapter_vendor()
	if not integrated or name.to_lower().contains("apple"):
		return false
	return false

# true when this launch runs on a renderer other than the one its saved tier wants (Ultra on the Mobile renderer, or
# Low / High on Forward+): the Settings menu says "applies after a restart"
static func restart_pending() -> bool:
	if not _desktop():
		return false
	return RenderingServer.get_current_rendering_method() != renderer_of(load_quality())

# --- solar path --------------------------------------------------------------------------------

# [elevation deg, azimuth deg clockwise from north] of the sun at clock hour h.
func solar(h: float, s := season) -> Vector2:
	var H := deg_to_rad(15.0 * (h - NOON[s]))
	var d := deg_to_rad(DECL[s])
	var phi := deg_to_rad(LAT)
	var e := asin(sin(phi) * sin(d) + cos(phi) * cos(d) * cos(H))
	var az := atan2(sin(H), cos(H) * sin(phi) - tan(d) * cos(phi)) + PI
	return Vector2(rad_to_deg(e), fposmod(rad_to_deg(az), 360.0))

static func dir(e_deg: float, az_deg: float) -> Vector3:
	var e := deg_to_rad(e_deg)
	var a := deg_to_rad(az_deg)
	return Vector3(sin(a) * cos(e), sin(e), -cos(a) * cos(e))

func band(h: float) -> String:
	var e := solar(h).x
	return "night" if e < -2.0 else ("day" if e > 15.0 else ("dawn" if h < NOON[season] else "dusk"))

func secs_per_hour(h: float) -> float:
	var b := band(h)
	return BAND_S[b] / maxf(_band_hours[b], 0.05)

func sun_elevation() -> float:
	return solar(hour).x

func stars_alpha() -> float:  # visible only once the sun is below -6 deg
	return clampf((-6.0 - sun_elevation()) / 6.0, 0.0, 1.0)

func moon_phase() -> float:  # 0 new .. 0.5 full; one cycle per 29.5 game days, starts near full
	return fposmod(0.45 + day / 29.5, 1.0)

# --- state --------------------------------------------------------------------------------------

func state() -> Dictionary:
	return {"hour": snappedf(hour, 0.001), "season": season, "frozen": frozen or stopped, "stopped": stopped, "day": day}

# The clock stands, for whatever reason.
func still() -> bool: return frozen or stopped

func load_state(s):
	if s is Dictionary:
		day = int(s.get("day", 0))
		stopped = bool(s.get("stopped", false))
		frozen = bool(s.get("frozen", false)) and not stopped
		set_season(s.get("season", "fall") if s.get("season") in SEASONS else "fall")
		set_hour(float(s.get("hour", 18.5)))

func set_season(s: String):
	season = s
	_band_hours = {"day": 0.0, "dusk": 0.0, "dawn": 0.0, "night": 0.0}
	for i in 480:
		_band_hours[band(i * 0.05)] += 0.05
	set_hour(hour)

func set_hour(h: float):
	hour = fposmod(h, 24.0)
	_update()
	changed.emit()

func advance(dh: float):  # skip ahead (hammock rest, F2) and roll the calendar day past midnight like _process
	if hour + dh >= 24.0:
		day += 1
	set_hour(hour + dh)

func _place_moon():  # rides with the camera at MOON_DIST along the moon direction
	if not moon_disk.is_inside_tree():
		return
	var cam := get_viewport().get_camera_3d() if is_inside_tree() else null
	moon_disk.global_position = (cam.global_position if cam else Vector3.ZERO) + _to_moon * MOON_DIST

# Glow needs a mip chain on the render target; the first frames draw at a tiny size before the window settles
# (Mobile: "Index p_mipmap = 1 is out of bounds"), so glow waits for a real viewport.
func _glow_ok() -> bool:
	if not is_inside_tree():
		return false
	var sz := get_viewport().get_visible_rect().size
	return quality not in ["Basic", "Low"] and sz.x >= 256.0 and sz.y >= 256.0

func _process(dt):
	var _pt := Time.get_ticks_usec()
	_sync_cinematic_resolution()
	_adapt_scale(dt)
	_process_body(dt)
	PerfTelemetry.add(&"env", Time.get_ticks_usec() - _pt)

# World lettering uses transparent glyphs. Far DOF reads opaque scene depth,
# so letters over the sky blur differently from letters over a building.
# Keep the gameplay view in focus on every tier; labels retain normal occlusion.
func _process_body(dt):
	_sky_elapsed += dt
	_sky_refresh += dt
	if not world_env.environment.glow_enabled and _glow_ok():
		world_env.environment.glow_enabled = true
	if moon_disk.mesh and moon_disk.visible and is_inside_tree():
		_place_moon()
	if frozen or stopped or get_tree().paused:
		if _sky_refresh >= .25:
			_sky_refresh = 0.0
			_update()  # Weather continues while the clock is frozen.
		return
	var q := int(hour * 4)
	var h: float = hour + dt / secs_per_hour(hour)
	if h >= 24.0:
		day += 1
	hour = fposmod(h, 24.0)
	if _sky_refresh >= (.1 if quality == "Ultra" else .25):
		_sky_refresh = 0.0
		_update()
	if int(hour * 4) != q:
		changed.emit()  # quarter-hourly: listeners may be slow-ish

# LOOK interpolated at sun elevation e (deg): a Dictionary with the same keys.
static func look_at_elevation(e: float) -> Dictionary:
	if e <= LOOK[0].e:
		return LOOK[0].duplicate()
	for i in range(1, LOOK.size()):
		if e <= LOOK[i].e:
			var a: Dictionary = LOOK[i - 1]
			var b: Dictionary = LOOK[i]
			var t := smoothstep(0.0, 1.0, (e - a.e) / (b.e - a.e))
			var out := {}
			for k in a:
				out[k] = lerp(a[k], b[k], t)
			return out
	return LOOK[-1].duplicate()

func _update():
	sky_mat.set_shader_parameter("sky_time", _sky_elapsed)
	var sp := solar(hour)
	var e := sp.x
	var to_sun := dir(e, sp.y)
	sun.basis = Basis.looking_at(-to_sun, Vector3.UP)  # light shines along its -Z
	var up := clampf((e + 1.0) / 7.0, 0.0, 1.0)       # 0 at -1 deg .. 1 at 6 deg: golden hour keeps its sun
	sun.light_energy = lerpf(1.55, 2.12, smoothstep(4.0, 25.0, e)) * up
	sun.shadow_opacity = 0.58 if season == "winter" else SHADOW_OPACITY
	sun.shadow_blur = 1.22 if season == "winter" else 1.0
	sun.visible = e > -1.0
	sun.light_color = SUN_WARM.lerp(SUN_HIGH, clampf((e - 8.0) / 25.0, 0.0, 1.0))
	var to_moon := -to_sun  # ponytail: moon opposite the sun (a "full-ish" sky moon), phase only shades it
	to_moon.y = maxf(to_moon.y, 0.25)
	to_moon = to_moon.normalized()
	moon.basis = Basis.looking_at(-to_moon, Vector3.UP)
	_to_moon = to_moon
	if moon_disk.mesh:
		moon_disk.visible = e < -2.0
		moon_disk.material_override.set_shader_parameter("phase", moon_phase())
		_place_moon()
	var illum := 0.5 - 0.5 * cos(moon_phase() * TAU)
	night = clampf((2.0 - e) / 6.0, 0.0, 1.0)
	moon.visible = e < -2.0
	moon.light_energy = (0.16 + 0.16 * illum) * clampf((-2.0 - e) / 6.0, 0.0, 1.0)
	RenderingServer.global_shader_parameter_set("night", night)
	RenderingServer.global_shader_parameter_set("greenville_hour", hour)
	var L := look_at_elevation(e)
	var wx := get_node_or_null("/root/Weather") if is_inside_tree() else null  # weather/: fog, overcast, snow
	var oc := float(wx.overcast) if wx else 0.0
	var sn := float(wx.snow) if wx else 0.0
	var fogm := float(wx.fog_density) if wx else 1.0
	# overcast: the gradient flattens to a soft grey (lighter with snow), the sun dims, the deck closes
	var grey: Color = Color(0.62, 0.65, 0.7).lerp(Color(0.78, 0.8, 0.84), sn) * L.c_lit.v * 0.95
	var gk := clampf(oc * 0.85 + sn * 0.4, 0.0, 1.0)
	var zen: Color = (L.zenith * SEASON_SKY[season][0]).lerp(grey * 0.92, gk)
	var bnd: Color = (L.band * SEASON_SKY[season][0].lerp(SEASON_SKY[season][1], 0.5)).lerp(grey * 0.97, gk)
	var hor: Color = (L.horizon * SEASON_SKY[season][1]).lerp(grey * 1.02, gk)
	# Low winter sun warms the ground and the undersides of the clouds.
	# Keep the blue overhead and let overcast, snow and night take over.
	var clear_winter := 1.0 - gk if season == "winter" else 0.0
	var gold := clear_winter * smoothstep(-5.0, 0.0, e) * (1.0 - smoothstep(4.0, 16.0, e))
	if clear_winter > 0.0:
		var sunlight := Color("ffb475").lerp(Color("ffe0b8"), smoothstep(6.0, 33.0, e))
		sun.light_color = sun.light_color.lerp(sunlight, clear_winter)
		hor = hor.lerp(Color("ffaf76"), 0.42 * gold)
		bnd = bnd.lerp(Color("e89383"), 0.32 * gold)
		L.c_lit = L.c_lit.lerp(Color("ffb487"), 0.36 * gold)
		L.c_dark = L.c_dark.lerp(Color("b37077"), 0.30 * gold)
	sun.light_energy *= 1.0 - 0.65 * oc
	look = L
	sky_mat.set_shader_parameter("sun_dir", to_sun)
	sky_mat.set_shader_parameter("moon_dir", to_moon)
	sky_mat.set_shader_parameter("phase", moon_phase())
	sky_mat.set_shader_parameter("stars", stars_alpha() * (1.0 - oc))
	sky_mat.set_shader_parameter("zenith", zen)
	sky_mat.set_shader_parameter("horizon", hor)
	sky_mat.set_shader_parameter("band", bnd)
	sky_mat.set_shader_parameter("ground", L.horizon.lerp(Color(0.3, 0.3, 0.28), 0.6))
	var vp: Viewport = get_viewport() if is_inside_tree() else null
	var view_cam: Camera3D = vp.get_camera_3d() if vp else null
	var north_vista := clampf((-view_cam.global_position.z - 12500.0) / 1800.0, 0.0, 1.0) if view_cam else 0.0
	sky_mat.set_shader_parameter("north_vista", north_vista)
	sky_mat.set_shader_parameter("sky_energy", L.sky_e)
	sky_mat.set_shader_parameter("haze_k", lerpf(5.5, 2.0, oc))
	sky_mat.set_shader_parameter("sun_color", sun.light_color)
	sky_mat.set_shader_parameter("sun_disk", 30.0 * clampf((e + 0.8) / 2.0, 0.0, 1.0) * (1.0 - oc))
	sky_mat.set_shader_parameter("glow", L.glow)
	sky_mat.set_shader_parameter("glow_energy", L.glow_e * (1.0 - 0.8 * oc) * (1.0 + 0.15 * gold))
	sky_mat.set_shader_parameter("cover", minf(1.0, lerpf(COVER[season], 0.97, oc) + 0.5 * sn))  # snow: a closed deck
	sky_mat.set_shader_parameter("cirrus", CIRRUS[season])
	var soft := clampf(oc * 0.7 + sn * 0.3, 0.0, 1.0)  # overcast / snow: low-contrast grey deck
	sky_mat.set_shader_parameter("cloud_lit", L.c_lit.lerp(grey * 1.06, soft))
	sky_mat.set_shader_parameter("cloud_dark", L.c_dark.lerp(grey * lerpf(0.72, 0.86, sn), soft))
	var env := world_env.environment
	# depth fog on every renderer: distance melts into the horizon colour (a little of the sky behind it, aerial
	# perspective), strong enough that far ridges stack in paler bands (Godot height fog is distance-independent: unused)
	# Daylight lifts successive street blocks into the warm horizon. Keep the long
	# view across the mountains and the original night and weather visibility.
	var street_haze := up * (1.0 - north_vista) * (1.0 - oc) * (1.0 - 0.24 * clear_winter)
	env.fog_light_color = hor.lerp(bnd, 0.15) * FOG_TINT[season]
	env.fog_light_energy = 1.0
	env.fog_density = (HAZE[season] + 0.00038 * street_haze) * fogm * lerpf(1.0, 1.6, oc) * (MOBILE_FOG_MUL if OS.has_feature("mobile") else 1.0)
	env.fog_sun_scatter = 0.12 * (1.0 - oc)
	env.volumetric_fog_density = 0.0009 * fogm
	env.volumetric_fog_albedo = Color(0.85, 0.88, 0.92).lerp(Color(1.0, 0.86, 0.72), clampf(1.0 - absf(e - 4.0) / 10.0, 0.0, 1.0))
	env.volumetric_fog_emission = L.amb * 0.02 * L.amb_e
	env.ambient_light_color = L.amb.lerp(Color("ede6d8"), (.16 + .11 * clear_winter) * up).lerp(grey, oc * 0.5)
	env.ambient_light_energy = L.amb_e * lerpf(1.0, 1.25, up) * lerpf(1.0, 1.15, oc) * (1.0 if env.sdfgi_enabled else NO_GI_FILL)
	world_env.camera_attributes.exposure_multiplier = L.exp * lerpf(1.0, 1.12, oc)
	if wx:
		for k in ["weather_wetness", "weather_fog", "weather_overcast", "weather_snow"]:
			RenderingServer.global_shader_parameter_set(k, float(wx.get(k.trim_prefix("weather_").replace("fog", "fog_density"))))

# renderer: "mobile" (desktop Low / High, phones), "forward_plus" (desktop Ultra) or "gl_compatibility" (old GPUs).
# Desktop tiers (world-content round: High moved to the Mobile renderer, docs/CHECKPOINT-world.md; reference boxes: the
# M1 Mac Mini for High, an Intel Iris Xe laptop (System76 Lemur Pro) for Low; DESIGN.md "Art direction": 60 fps):
#   Ultra  Forward+ (from the next launch): SSR, full-res SSAO, volumetric fog (64^3), 2 shadow cascades to
#          240 m, 4096 shadow atlas, MSAA 2x, far DOF, the lamp pool lighting the trees: the look of the earlier rounds.
#          b95: no SDFGI. Inside its cascades the engine REPLACES the ambient term with SDFGI's own occluded sky
#          light (the painted sky's radiance, not LOOK.amb / NO_GI_FILL), so none of the ambient tuning above reached
#          Ultra: shade in streets and under trees rendered navy-black (5th percentile luma 0.015 where High gives
#          0.17, same place and hour, RTX 5060). Ultra now takes the same ambient fill as High; SSAO stays.
#   High   (default) the Mobile renderer with the full world (density 1): no SDFGI / SSR / SSAO / volumetric fog (the
#          renderer has none; ambient x NO_GI_FILL and a larger sky share stand in), one orthogonal shadow map over 80 m,
#          native 3D resolution; street and trail meshes cut into 64 m pieces (world_builder SPLIT_M) so each sees its
#          own 8 lamps at night. Measured 60-100 fps at 1080p on the M1 where Forward+ High held 47-76.
#   Low    the Mobile renderer with the mobile-tier world (world_builder density 0.5, impostors from 90 m), one
#          orthogonal shadow to 60 m, 3D at 80 % with FSR on desktop (phones, the Iris Xe laptop class).
# The Forward+-only settings below apply only when the renderer is Forward+.
const TIER_FX := {
	"Basic": {"sdfgi": false, "ssr": false, "vol": false, "ssao": false, "cascades": 1, "shadow_m": 0.0, "atlas": 512, "vol_size": [16, 16], "vol_len": 80.0, "aa": "fxaa"},
	"Low": {"sdfgi": false, "ssr": false, "vol": false, "ssao": false, "cascades": 1, "shadow_m": 60.0, "atlas": 1024, "vol_size": [32, 24], "vol_len": 120.0, "aa": "fxaa"},
	"High": {"sdfgi": false, "ssr": false, "vol": true, "ssao": false, "cascades": 1, "shadow_m": 80.0, "atlas": 2048, "vol_size": [48, 32], "vol_len": 180.0, "aa": "fxaa"},
	"Ultra": {"sdfgi": false, "ssr": true, "vol": true, "ssao": true, "cascades": 2, "shadow_m": 240.0, "atlas": 4096, "vol_size": [64, 64], "vol_len": 250.0, "aa": "msaa"},
}
# Mobile-only tuning (build 3 mobile pass; Pixel 8 Pro / Mali-G715 class, docs/PERF.md "Mobile"):
const MOBILE_SHADOW_M := 40.0
const MOBILE_SHADOW_ATLAS := 1024
const MOBILE_LOD_PX := 12.0
const MOBILE_FOG_MUL := 3.5  # phones: shorter draw ranges (buildings 450 m, tree cards 200 m), the haze hides the edge
const MOBILE_RENDER_H := 600.0  # internal 3D height on phones (bilinear upscale; the UI stays native)
const RENDERER_CFG := "user://renderer_override.cfg"
var quality := "High"
var render_resolution := "Auto"

# Ultra on the Steam Deck. No screen-space reflections and no contact shading there: measured with the engine's own
# timers on 22 December, both together take 3.5 ms of the 12 to 14.5 ms the graphics chip needs for a picture. Most of
# that is not the effects themselves: while either is on, the first pass has to work out the surface of every pixel
# (3.5 to 3.8 ms instead of 1.2 to 1.7). Side by side, in the street, at the falls, in rain and at night, the pictures
# with and without them could hardly be told apart, because almost everything here is matt and has its shading painted on.
const DECK_FX := {"sdfgi": false, "ssr": false, "ssao": false, "cascades": 2, "shadow_m": 140.0, "atlas": 2048, "vol_size": [48, 32], "vol_len": 180.0}

func _screen_fx():
	if not is_instance_valid(world_env) or RenderingServer.get_current_rendering_method()!="forward_plus":return
	world_env.environment.ssr_enabled=bool(TIER_FX[quality].ssr) and not steam_deck()  # never on the Deck: see DECK_FX
	world_env.environment.ssao_enabled=bool(TIER_FX[quality].ssao) and not steam_deck()

func set_render_resolution(choice: String) -> void:
	if not valid_resolution(choice): return
	render_resolution = choice
	save_render_resolution(choice)
	_apply_viewport()
func apply(q: String, renderer := RenderingServer.get_current_rendering_method()):
	quality = effective_quality(q)
	var i := maxi(0, ["Low", "High", "Ultra"].find(quality))
	var fx: Dictionary = TIER_FX[quality].duplicate(true)
	var deck_ultra := steam_deck() and quality == "Ultra"
	if deck_ultra:
		fx.merge(DECK_FX, true)
		print("DECK_ULTRA FSR Auto=75% shadows=2/140m GI=sky AO=off SSR=off fog=48x32")
	var env := world_env.environment
	var heavy := renderer == "forward_plus"
	if heavy:  # golden_hour.tres ships these off (Mobile warns at load otherwise); settings live here
		env.sdfgi_use_occlusion = true
		# Stylized city lighting does not need six sub-metre GI volumes or
		# half-kilometre, four-pass shadows. Keep the near lighting detailed and
		# let sky ambient carry distant blocks outside the active GI volume.
		env.sdfgi_cascades = 4
		env.sdfgi_min_cell_size = 1.0 if deck_ultra else 0.8
		env.sdfgi_energy = 0.9
		env.ssr_max_steps = 24 if deck_ultra else 48
		env.ssao_radius = 1.52
		env.ssao_intensity = 2.1
		env.ssao_light_affect = .36
		env.volumetric_fog_anisotropy = 0.7
		env.volumetric_fog_length = fx.vol_len
		env.volumetric_fog_sky_affect = 0.0
		RenderingServer.environment_set_volumetric_fog_volume_size(fx.vol_size[0], fx.vol_size[1])
		RenderingServer.environment_set_ssao_quality(RenderingServer.ENV_SSAO_QUALITY_HIGH if quality == "Ultra" and not deck_ultra else RenderingServer.ENV_SSAO_QUALITY_VERY_LOW,
			quality != "Ultra" or deck_ultra, 0.5, 2 if quality == "Ultra" and not deck_ultra else 1, 50.0, 300.0)
	if heavy or env.sdfgi_enabled:
		env.sdfgi_enabled = heavy and fx.sdfgi
	if heavy or env.ssr_enabled:
		env.ssr_enabled = heavy and fx.ssr
	if heavy or env.volumetric_fog_enabled:
		env.volumetric_fog_enabled = heavy and fx.vol
	if heavy or env.ssao_enabled:
		env.ssao_enabled = heavy and fx.ssao
	env.glow_enabled = _glow_ok()
	env.fog_enabled = true  # the same depth fog on every renderer; volumetric fog only adds light shafts
	# the sky shader uses TIME (drifting clouds, twinkling stars), which made Godot re-render its radiance cubemap every
	# frame; refresh it incrementally over a few frames (reflections and ambient lag the clouds
	# imperceptibly)
	if env.sky:
		env.sky.process_mode = Sky.PROCESS_MODE_INCREMENTAL
	# without SDFGI the sky carries more of the ambient (the painted sky's colour in the shadows, a baked look)
	# b39: 0.5 -> 0.4: shaded asphalt (the SRT under its canopy) read navy blue next to the references' grey
	env.ambient_light_sky_contribution = 0.25 if env.sdfgi_enabled else 0.28
	world_env.camera_attributes.dof_blur_far_enabled = false
	world_env.camera_attributes.dof_blur_near_enabled = false
	for l in [sun, moon]:
		l.directional_shadow_mode = {1: DirectionalLight3D.SHADOW_ORTHOGONAL, 2: DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS}.get(fx.cascades, DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS)
		# Keep High's single shadow map focused on nearby detail. The old Mobile
		# override covered 140 m despite the 80 m tier budget, reducing sharpness
		# and drawing distant trees into the shadow pass.
		l.directional_shadow_max_distance = fx.shadow_m if heavy or quality in ["Basic", "High"] else [50.0, 140.0, 250.0][i]
		l.directional_shadow_split_1 = (0.23 if deck_ultra else 0.15) if fx.cascades == 2 else 0.1
		l.directional_shadow_blend_splits = fx.cascades > 1
		l.directional_shadow_fade_start = 0.8
	moon.shadow_enabled = i >= 1
	if OS.has_feature("mobile"):  # phones (tile-based GPUs): one small shadow map, hard filter, 120 fps cap, cheap sky radiance
		for l in [sun, moon]:
			l.directional_shadow_max_distance = MOBILE_SHADOW_M
		moon.shadow_enabled = false
		if "--mob-noshadow" in preload("res://debug/user_args.gd").get_args():  # A/B on a device: adb shell setprop debug.srs.args
			sun.shadow_enabled = false
		RenderingServer.directional_shadow_atlas_set_size(MOBILE_SHADOW_ATLAS, true)
		RenderingServer.directional_soft_shadow_filter_set_quality(RenderingServer.SHADOW_QUALITY_HARD)
		Engine.max_fps = 120
		if env.sky:
			env.sky.radiance_size = Sky.RADIANCE_SIZE_32
	if heavy:
		RenderingServer.directional_shadow_atlas_set_size(fx.atlas, true)
		RenderingServer.directional_soft_shadow_filter_set_quality(RenderingServer.SHADOW_QUALITY_SOFT_MEDIUM if quality == "Ultra" else RenderingServer.SHADOW_QUALITY_SOFT_LOW)
	if quality == "Basic":
		sun.shadow_enabled = false
		moon.shadow_enabled = false
		env.glow_enabled = false
	else:
		sun.shadow_enabled = true
	lod_px = [8.0, 4.0, 2.0][i] if heavy else ({"Basic":16.0,"Low":MOBILE_LOD_PX,"High":8.0,"Ultra":4.0}.get(quality,MOBILE_LOD_PX) if OS.has_feature("mobile") else {"Basic": 16.0, "Low": 12.0}.get(quality, 8.0))  # mesh LOD change threshold, pixels
	if is_inside_tree():
		_apply_viewport()
	var w := get_node_or_null("/root/Main/World") if is_inside_tree() else null
	if w and w.has_method("set_quality"):
		w.set_quality(quality)

func _apply_viewport():
	var vp := get_viewport()
	PerfTelemetry.set_adaptive_gpu_timing(render_resolution=="Auto" and ADAPT_FLOOR.has(quality) and _desktop() and not PerfTelemetry.b39_off)
	vp.mesh_lod_threshold = maxf(lod_px, 6.0) if steam_deck() else lod_px
	var output_h := maxf(1.0, float(get_window().size.y))
	var renderer := RenderingServer.get_current_rendering_method()
	var sc := render_resolution_scale(render_resolution, quality, renderer, output_h, _desktop())
	# Godot's FSR 1 mode works only on Forward+; Mobile and Compatibility use
	# bilinear for explicit sub-native resolutions and retain native UI pixels.
	var fsr: bool = renderer == "forward_plus" and sc < 1.0
	vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_FSR if fsr else Viewport.SCALING_3D_MODE_BILINEAR
	vp.scaling_3d_scale = sc
	_adapt_base = sc  # b39: the adaptive scale works below this one (and restarts from it)
	_adapt_sc = sc
	_adapt_ft.clear()
	_adapt_gpu.clear()
	_cinematic_native = false  # a settings/resize refresh replaces the saved scale
	_sync_cinematic_resolution()
	print("RENDER_RESOLUTION choice=%s output_h=%.0f internal_h=%.0f scale=%.4f renderer=%s mode=%s" % [
		render_resolution, output_h, output_h * sc, sc, renderer, "FSR1" if fsr else "bilinear"])
	# Desktop High and Low use the Mobile renderer. On Deck, also filter
	# the cutout edges inside tree cards, which MSAA alone can't see.
	if renderer == "forward_plus" or (renderer == "mobile" and _desktop()):
		var aa: String = TIER_FX[quality].aa
		vp.msaa_3d = Viewport.MSAA_2X if aa == "msaa" else Viewport.MSAA_DISABLED
		vp.screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA if aa == "fxaa" or steam_deck() else Viewport.SCREEN_SPACE_AA_DISABLED
	_screen_fx()

# b39 PERF (owned by PERF this round): adaptive 3D resolution on desktop High and Low with the "Auto" render resolution.
# The UI keeps native pixels (only Viewport.scaling_3d_scale moves). Once a second it looks at the median frame time of
# that second: two seconds over the target while the GPU (not script) is the cause -> 0.05 lower, down to the floor;
# five seconds with headroom (< 72 % of the target) -> 0.05 back up, never above the tier's own scale. A change waits
# 3 s before the next. Ultra, an explicit 1080p / 720p / 480p choice, phones, loading screens and the map leave it alone.
# `-- --b39-off` turns it off (bench A/B).
const ADAPT_FLOOR := {"High": 0.7, "Low": 0.55}
const ADAPT_STEP := 0.05
var _adapt_base := 1.0
var _adapt_sc := 1.0
var _adapt_ft := PackedFloat32Array()
var _adapt_gpu := PackedFloat32Array()
var _adapt_t := 0.0
var _adapt_over := 0
var _adapt_under := 0
var _adapt_wait := 0.0
var _adapt_check := 0.0  # the median before the last step down (its effect is checked once the wait is over)
var _adapt_block := 0.0  # s: no step down (the last one did not help: script-bound)
var _cinematic_native := false
var _cinematic_scale := 1.0
var _cinematic_mode := Viewport.SCALING_3D_MODE_BILINEAR

func _sync_cinematic_resolution():
	var wanted := render_resolution=="Auto" and get_tree().get_first_node_in_group("cinematic_render")!=null
	var viewport := get_viewport()
	if wanted:
		if not _cinematic_native:
			_cinematic_scale=viewport.scaling_3d_scale
			_cinematic_mode=viewport.scaling_3d_mode
		viewport.scaling_3d_scale=1.0
		viewport.scaling_3d_mode=Viewport.SCALING_3D_MODE_BILINEAR
	elif _cinematic_native:
		viewport.scaling_3d_scale=_cinematic_scale
		viewport.scaling_3d_mode=_cinematic_mode
	_cinematic_native=wanted

func _adapt_scale(dt: float) -> void:
	if _cinematic_native:
		_adapt_ft.clear();_adapt_gpu.clear()
		return
	if PerfTelemetry.b39_off or render_resolution != "Auto" or not ADAPT_FLOOR.has(quality) or not _desktop() or not is_inside_tree():
		return
	var vp := get_viewport()
	if vp.disable_3d or get_tree().paused:
		_adapt_ft.clear()
		_adapt_gpu.clear()
		return
	_adapt_ft.append(dt * 1000.0)
	_adapt_gpu.append(RenderingServer.viewport_get_measured_render_time_gpu(vp.get_viewport_rid()))
	_adapt_t += dt
	_adapt_wait = maxf(0.0, _adapt_wait - dt)
	if _adapt_t < 1.0:
		return
	_adapt_t = 0.0
	var f := _adapt_ft.duplicate()
	var gpu := _adapt_gpu.duplicate()
	_adapt_ft.clear()
	_adapt_gpu.clear()
	if f.size() < 10:
		return
	f.sort()
	gpu.sort()
	var med: float = f[f.size() / 2]
	var gpu_med: float = gpu[gpu.size() / 2] if not gpu.is_empty() else 0.0
	# VSync on a 60/100 Hz monitor cannot reach the 120 FPS cap. Target the
	# presented refresh rate so Auto does not soften a healthy, capped picture.
	var target := 25.0 if steam_deck() else 1000.0 / preload("res://ui/display_prefs.gd").target_fps() * 1.08
	_adapt_block = maxf(0.0, _adapt_block - 1.0)
	if _adapt_check > 0.0 and _adapt_wait <= 0.0:  # the step down just made: did fewer pixels help? (not when script-bound)
		if med > _adapt_check * 0.95 and _adapt_sc < _adapt_base - 0.001:
			_adapt_set(minf(_adapt_base, _adapt_sc + ADAPT_STEP), med, "no gain, back up")
			_adapt_block = 20.0
			_adapt_check = 0.0
			return
		_adapt_check = 0.0
	# Do not lower resolution in response to CPU/streaming stalls. GPU timings
	# lag slightly, so use a whole second's median and retain trial/revert below.
	_adapt_over = _adapt_over + 1 if med > target and gpu_med > target * 0.8 else 0
	_adapt_under = _adapt_under + 1 if med < target * 0.72 else 0
	if _adapt_wait > 0.0:
		return
	var floor_sc: float = minf(_adapt_base, ADAPT_FLOOR[quality])
	if _adapt_over >= 2 and _adapt_sc > floor_sc + 0.001 and _adapt_block <= 0.0:
		_adapt_set(maxf(floor_sc, _adapt_sc - ADAPT_STEP), med, "over %.0f ms" % target)
		_adapt_check = med
	elif _adapt_under >= 5 and _adapt_sc < _adapt_base - 0.001:
		_adapt_set(minf(_adapt_base, _adapt_sc + ADAPT_STEP), med, "headroom")

func _adapt_set(sc: float, med: float, why: String) -> void:
	_adapt_sc = sc
	_adapt_over = 0
	_adapt_under = 0
	_adapt_wait = 2.0
	get_viewport().scaling_3d_scale = sc
	PerfTelemetry.log_line("RENDER_SCALE adaptive=%.2f base=%.2f median_ms=%.1f quality=%s (%s)" % [sc, _adapt_base, med, quality, why])

# 3D resolution scale (FSR 1 upscale below 1.0), desktop: Low 80 % (integrated GPUs); High on Forward+ 75 % at 1080p and
# above (the M1 at 1080p: the city poses were pixel-bound, 31-55 fps native; docs/CHECKPOINT-perf.md); Ultra native.
static func scale_3d(q: String, renderer: String, out_h: float) -> float:
	if q == "Basic":
		return 0.5
	if q == "Low":
		return 0.7
	if q == "High" and renderer == "forward_plus" and out_h >= 1000.0:
		return 0.75  # High forced onto Forward+ (command line): as the perf round
	return 1.0

static func render_resolution_scale(choice: String, q: String, renderer: String, out_h: float, desktop: bool) -> float:
	if choice == "Auto":
		if desktop:
			return 0.75 if steam_deck() and q == "Ultra" else scale_3d(q, renderer, out_h)
		# Phones keep native-size UI, but cap only the 3D buffer. This bounds the
		# leaf overdraw and lighting pixels on high-density Android displays.
		for a in preload("res://debug/user_args.gd").get_args():  # A/B on a device: --mob-h=540
			if a.begins_with("--mob-h="):
				return minf(1.0, float(a.get_slice("=", 1)) / maxf(out_h, 1.0))
		return minf(1.0, (480.0 if q == "Basic" else MOBILE_RENDER_H) / maxf(out_h, 1.0))
	var target_h: float = float(choice.get_slice("x", 1)) if valid_resolution(choice) and choice.contains("x") else float({"1080p": 1080.0, "720p": 720.0, "480p": 480.0}.get(choice, out_h))
	return clampf(target_h / maxf(out_h, 1.0), 0.25, 2.0)

# First launch (no quality in user://settings.json), desktop: pick the tier from a 2 s frame-time probe on High once the
# title's world has streamed in (or after 12 s): under 17.5 ms a frame High, else Low (its world density applies from
# the next launch; both run the Mobile renderer). Saved like a menu choice.
var probe := {}  # the last probe: {avg_ms, picked}
static func has_quality() -> bool:
	var s = JSON.parse_string(FileAccess.get_file_as_string(SETTINGS)) if FileAccess.file_exists(SETTINGS) else null
	return s is Dictionary and s.get("quality") in LEVELS

func auto_quality(world: Node = null) -> void:
	if has_quality() or not _desktop():
		return
	apply("High")
	var t0 := Time.get_ticks_msec()
	while world and world.has_method("stream_pending") and world.stream_pending() > 0 and Time.get_ticks_msec() - t0 < 12000:
		await get_tree().process_frame
	for i in 30:
		await get_tree().process_frame
	var n := 0
	var t1 := Time.get_ticks_usec()
	while Time.get_ticks_usec() - t1 < 2000000:
		await get_tree().process_frame
		n += 1
	var avg := (Time.get_ticks_usec() - t1) / 1000.0 / maxf(1.0, n)
	var q := "High" if avg < 17.5 else "Low"  # both on the Mobile renderer (no restart); Ultra (Forward+) is chosen by hand
	probe = {"avg_ms": snappedf(avg, 0.01), "picked": q}
	print("QUALITY probe: %.2f ms a frame on High -> %s" % [avg, q])
	apply(q)

func _ready():
	get_window().size_changed.connect(_apply_viewport)
	_apply_viewport()
