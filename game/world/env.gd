# Sky, sun, moon, fog and exposure for a 20-real-minute day (DESIGN.md "Time and seasons") on top of
# res://world/golden_hour.tres (PhysicalSky, AgX, SDFGI, SSAO, SSR, glow, volumetric fog, warm grade).
# The sun follows the real solar path at Greenville (34.85 N) for the season; game time runs at a
# different rate per band so dusk is long and night short: day 540 s, evening golden hour + dusk
# (sun 15 .. -2 deg) 300 s, dawn 120 s, night 240 s. Below -4 deg a night sky shader replaces the
# PhysicalSky (stars once the sun is below -6). The moon is a second DirectionalLight3D.
# Quality Low/Medium/High/Ultra lives in user://settings.json; Low, or any non-Forward+ renderer,
# drops SDFGI, SSR, SSAO and volumetric fog. Ultra adds a subtle far DOF.
extends Node3D

const ENV = "res://world/golden_hour.tres"
const SETTINGS = "user://settings.json"
const LEVELS = ["Low", "Medium", "High", "Ultra"]
const SEASONS = ["spring", "summer", "fall", "winter"]
const LAT = 34.85
const DECL = {"spring": 8.0, "summer": 22.0, "fall": -8.0, "winter": -21.0}      # solar declination, deg
const NOON = {"spring": 13.45, "summer": 13.45, "fall": 13.4, "winter": 12.45}    # local clock (DST except winter)
const BAND_S = {"day": 540.0, "dusk": 300.0, "dawn": 120.0, "night": 240.0}       # real seconds per band
const TURBIDITY = {"spring": 9.0, "summer": 14.0, "fall": 10.0, "winter": 6.0}
const FOG_TINT = {"spring": Color(1, 1, 1), "summer": Color(1.0, 0.97, 0.9), "fall": Color(1.0, 0.95, 0.88), "winter": Color(0.9, 0.95, 1.05)}
const STARS = "res://assets/v2/sky/stars.png"  # Codex 4K equirect panorama (sRGB LDR, multiplier 1)
const MOON = "res://assets/v2/sky/moon.glb"     # Codex moon disk; the procedural sky moon is off when present
const MOON_DIST = 3000.0
const MOON_RADIUS = 36.0  # ~1.4 deg at 3 km, readable on screen like the procedural disk
const SUN_WARM = Color(1.0, 0.81, 0.65)   # ~4200 K near the horizon
const SUN_HIGH = Color(1.0, 0.96, 0.9)
const MOON_COLOR = Color(0.62, 0.72, 1.0)

var world_env := WorldEnvironment.new()
var moon_disk := MeshInstance3D.new()
var _to_moon := Vector3.UP
var sun := DirectionalLight3D.new()
var moon := DirectionalLight3D.new()
var phys: PhysicalSkyMaterial
var night_sky := ShaderMaterial.new()
var hour := 18.5
var season := "fall"
var frozen := false
var day := 0
var night := 0.0          # 0 day .. 1 full night (lamps, windows); global shader uniform `night`
var lod_px := 4.0
var _band_hours := {}
signal changed            # hour or season moved (world re-tints, NPCs re-schedule)

func _init():
	name = "Env"
	process_mode = Node.PROCESS_MODE_ALWAYS  # the pause-menu slider still moves the sky
	world_env.environment = load(ENV).duplicate(true)
	phys = world_env.environment.sky.sky_material
	night_sky.shader = load("res://world/night_sky.gdshader")
	if ResourceLoader.exists(STARS):
		night_sky.set_shader_parameter("use_tex", true)
		night_sky.set_shader_parameter("star_tex", load(STARS))
	world_env.camera_attributes = CameraAttributesPractical.new()
	world_env.camera_attributes.dof_blur_far_distance = 600.0
	world_env.camera_attributes.dof_blur_far_transition = 400.0
	world_env.camera_attributes.dof_blur_amount = 0.04
	world_env.camera_attributes.auto_exposure_enabled = true  # exposure adapts between noon and moonlight
	world_env.camera_attributes.auto_exposure_scale = 0.35
	world_env.camera_attributes.auto_exposure_speed = 0.4
	add_child(world_env)
	sun.light_temperature = 4200.0  # used only with physical light units
	sun.shadow_enabled = true
	sun.light_angular_distance = 0.6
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
		night_sky.set_shader_parameter("draw_moon", false)
	apply(load_quality())
	set_season(season)

static func load_quality() -> String:
	var s = JSON.parse_string(FileAccess.get_file_as_string(SETTINGS)) if FileAccess.file_exists(SETTINGS) else null
	return s.quality if s is Dictionary and s.get("quality") in LEVELS else "High"

static func save_quality(q: String):  # keep the other settings (Audio's volume sliders)
	var cur = JSON.parse_string(FileAccess.get_file_as_string(SETTINGS)) if FileAccess.file_exists(SETTINGS) else {}
	if not cur is Dictionary:
		cur = {}
	cur.quality = q
	FileAccess.open(SETTINGS, FileAccess.WRITE).store_string(JSON.stringify(cur))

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
	return {"hour": snappedf(hour, 0.001), "season": season, "frozen": frozen, "day": day}

func load_state(s):
	if s is Dictionary:
		day = int(s.get("day", 0))
		frozen = bool(s.get("frozen", false))
		set_season(s.get("season", "fall") if s.get("season") in SEASONS else "fall")
		set_hour(float(s.get("hour", 18.5)))

func set_season(s: String):
	season = s
	_band_hours = {"day": 0.0, "dusk": 0.0, "dawn": 0.0, "night": 0.0}
	for i in 480:
		_band_hours[band(i * 0.05)] += 0.05
	phys.turbidity = TURBIDITY[s]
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
	var cam := get_viewport().get_camera_3d() if is_inside_tree() else null
	moon_disk.global_position = (cam.global_position if cam else Vector3.ZERO) + _to_moon * MOON_DIST

func _process(dt):
	if moon_disk.mesh and moon_disk.visible and is_inside_tree():
		_place_moon()
	if frozen or get_tree().paused:
		return
	var q := int(hour * 4)
	var h: float = hour + dt / secs_per_hour(hour)
	if h >= 24.0:
		day += 1
	hour = fposmod(h, 24.0)
	_update()
	if int(hour * 4) != q:
		changed.emit()  # quarter-hourly: listeners may be slow-ish

func _update():
	var sp := solar(hour)
	var e := sp.x
	var to_sun := dir(e, sp.y)
	sun.basis = Basis.looking_at(-to_sun, Vector3.UP)  # light shines along its -Z
	var up := clampf((e + 1.0) / 11.0, 0.0, 1.0)      # 0 at -1 deg .. 1 at 10 deg
	sun.light_energy = 1.6 * up
	sun.visible = e > -1.0
	sun.light_color = SUN_WARM.lerp(SUN_HIGH, clampf((e - 10.0) / 30.0, 0.0, 1.0))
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
	moon.light_energy = (0.05 + 0.12 * illum) * clampf((-2.0 - e) / 6.0, 0.0, 1.0)
	RenderingServer.global_shader_parameter_set("night", night)
	var env := world_env.environment
	var t := clampf((-e - 4.0) / 14.0, 0.0, 1.0)
	if e < -4.0:
		env.sky.sky_material = night_sky
		night_sky.set_shader_parameter("sun_dir", to_sun)
		night_sky.set_shader_parameter("moon_dir", to_moon)
		night_sky.set_shader_parameter("phase", moon_phase())
		night_sky.set_shader_parameter("stars", stars_alpha())
		night_sky.set_shader_parameter("twilight", 1.0 - t)
		night_sky.set_shader_parameter("horizon", Color(0.32, 0.26, 0.34).lerp(Color(0.03, 0.04, 0.08), t))
		night_sky.set_shader_parameter("zenith", Color(0.07, 0.1, 0.24).lerp(Color(0.01, 0.015, 0.045), t))
	else:
		env.sky.sky_material = phys
	# fog: neutral by day, warm at golden hour / dusk, cool and dim at night; tinted per season
	var dusk := clampf(1.0 - absf(e - 4.0) / 12.0, 0.0, 1.0)
	var fog: Color = Color(0.82, 0.86, 0.92).lerp(Color(0.97, 0.72, 0.5), dusk).lerp(Color(0.22, 0.27, 0.42), night) * FOG_TINT[season]
	env.fog_light_color = fog
	env.volumetric_fog_albedo = fog
	env.volumetric_fog_emission = Color(0.05, 0.035, 0.02).lerp(Color(0.01, 0.012, 0.02), night)
	env.ambient_light_energy = lerpf(1.0, 0.35, night)
	var wx := get_node_or_null("/root/Weather") if is_inside_tree() else null  # weather/: fog, overcast, snow
	if wx:
		env.fog_density = 0.0004 * float(wx.fog_density)
		env.volumetric_fog_density = 0.006 * float(wx.fog_density)
		sun.light_energy *= 1.0 - 0.6 * float(wx.overcast)
		phys.turbidity = lerpf(TURBIDITY[season], 20.0, float(wx.overcast))
		var grey := fog.lerp(Color(0.6, 0.62, 0.65) * lerpf(1.0, 0.3, night), float(wx.overcast) * 0.7).lerp(Color(0.9, 0.93, 1.0), float(wx.snow) * 0.5)
		env.fog_light_color = grey
		env.volumetric_fog_albedo = grey
		for k in ["weather_wetness", "weather_fog", "weather_overcast", "weather_snow"]:
			RenderingServer.global_shader_parameter_set(k, float(wx.get(k.trim_prefix("weather_").replace("fog", "fog_density"))))

# renderer: "forward_plus" (desktop), "mobile" or "gl_compatibility" (phones, old GPUs).
func apply(q: String, renderer := RenderingServer.get_current_rendering_method()):
	var i := maxi(0, LEVELS.find(q))
	var env := world_env.environment
	var heavy := renderer == "forward_plus"
	env.sdfgi_enabled = heavy and i >= 2
	env.ssr_enabled = heavy and i >= 2
	env.volumetric_fog_enabled = heavy and i >= 1
	env.ssao_enabled = heavy and i >= 1
	env.glow_enabled = true
	env.fog_enabled = not env.volumetric_fog_enabled  # cheap depth fog keeps the haze on Low / mobile
	env.fog_density = 0.0004
	world_env.camera_attributes.dof_blur_far_enabled = i >= 3
	for l in [sun, moon]:
		l.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL if i == 0 else DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
		l.directional_shadow_max_distance = [150.0, 250.0, 400.0, 600.0][i]
	moon.shadow_enabled = i >= 2
	lod_px = [8.0, 6.0, 4.0, 2.0][i] if heavy else 8.0  # mesh LOD change threshold, pixels
	if is_inside_tree():
		get_viewport().mesh_lod_threshold = lod_px

func _ready():
	get_viewport().mesh_lod_threshold = lod_px
