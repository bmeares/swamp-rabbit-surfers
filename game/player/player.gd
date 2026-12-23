# Third-person rider. Built in code so the MultiplayerSpawner can create it from a peer id.
# Loads Codex's glbs from docs/ASSET_SPEC.md paths when present, else a capsule placeholder.
extends CharacterBody3D

# speed m/s, accel m/s^2, turn deg/s, rider offset on the vehicle,
# anims [walk|pedal (throttle held), run|coast, idle]
# Trishaw acceleration stays gentle; releasing the throttle coasts. Pull back to brake.
const NEW_RIDES = preload("res://player/new_rides.gd")
const MODES = {
	"longboard": {"speed": 11.0, "accel": 5.0, "turn": 100.0, "offset": Vector3(0,.05,0), "anims": ["ride/drive", "ride/coast", "ride/coast"]},
	"bmx": {"speed": 12.0, "accel": 26.0, "turn": 145.0, "offset": Vector3.ZERO, "anims": ["ride/drive", "ride/coast", "ride/coast"]},
	"cargo_bike": {"speed": 12.0, "accel": 18.0, "turn": 95.0, "offset": Vector3.ZERO, "anims": ["pedal", "coast", "idle"]},
	"scooter": {"speed": 16.0, "accel": 20.0, "turn": 120.0, "offset": Vector3(0, .15, 0), "anims": ["ride/drive", "ride/coast", "ride/coast"]},
	"walk":    {"speed": 4.8,  "accel": 20.0, "turn": 200.0, "offset": Vector3.ZERO,             "anims": ["walk", "run", "idle"]},
	"bike":    {"speed": 14.0, "accel": 22.0, "turn": 110.0, "offset": Vector3.ZERO,             "anims": ["pedal", "coast", "idle"]},
	"ebike":   {"speed": 18.0, "accel": 24.0, "turn": 100.0, "offset": Vector3.ZERO,             "anims": ["pedal", "coast", "idle"]},
	"skates":  {"speed": 10.0, "accel": 7.0,  "turn": 150.0, "offset": Vector3(0, 0.08, 0),      "anims": ["skate", "skate", "idle"]},  # b40 MOVE: 7 -> 10 m/s cruise, accel 5 -> 7
	"trishaw": {"speed": 6.0,  "accel": 1.8,  "turn": 70.0,  "offset": Vector3(0, 0, 0.22),      "anims": ["pedal", "coast", "idle"]},
	"jetpack": {"speed": 21.0, "accel": 36.0, "turn": 180.0, "offset": Vector3.ZERO,             "anims": ["walk", "run", "idle"]},
	"plane":   {"speed": 70.0, "accel": 6.0,  "turn": 0.0,   "offset": Vector3.ZERO,             "anims": ["sit", "sit", "sit"]},
}
const SPRINT = 1.8          # x walk speed while stamina lasts
const SPRINT_WHEELS = 1.35  # x the vehicle's speed (bike 9 -> 12 m/s) while stamina lasts
const SPRINT_SKATES = 1.4   # b40 MOVE: skates sprint 10 -> 14 m/s (b39: 7 -> 9.45); still under the bike's 14 -> 18.9
const SPRINT_MODES = ["cargo_bike", "scooter", "walk", "bike", "ebike", "skates", "longboard", "bmx", "trishaw"]
var free_play := false      # Settings > Free play (main.gd): every vehicle; sprint never tires
static func sprint_mult(mode_id: String, on := true) -> float:
	if not on: return 1.0
	return SPRINT if mode_id == "walk" else (SPRINT_SKATES if mode_id == "skates" else SPRINT_WHEELS)
func free_play_boost() -> bool:
	return free_play
const STAMINA_DRAIN = 1.0 / 6.0   # per s sprinting (6 s from full)
const STAMINA_REGEN = 0.25
const RACE_HANDLING = preload("res://party/racing_handling.gd")
const JUMP_H = 1.9          # m on foot (b38: one hop clears a ~1.55 m car roof and lands on it); wheels get a bunny hop
const HOP_H = 1.8           # b38: the ground bunny hop on every vehicle also clears a car roof (was 0.5, a sidewalk edge)
const JET_ACCEL = 15.0      # m/s^2 up while thrusting (gravity 9.8), plus forward push
const JET_FWD = 6.0
const PILOT_SCALE = 0.8    # pilot fitted to the airplane cabin (see _build_plane)
const JET_CLIMB = 4.5       # m/s max climb while Space (power) is held; releasing with no forward input = gravity
const JET_DESCEND = 5.0     # m/s descent with jet_down
const JET_HOVER_BURN = 0.032 # fuel per s while hovering
const JET_BURN = 0.16       # fuel per s (6.25 s from full), refuel 0.5 / s on the ground
const JET_REFUEL = 0.5
# Arcade plane: throttle 0..1 -> airspeed up to MODES.plane.speed; lift proportional to speed reaches
# gravity at LIFT_V (no stall: slow = sink, never spin). Touchdown faster than LAND_VY down = crash.
const LIFT_V = 30.0
const LAND_VY = 3.0
const CURB_STEP := 0.24 # streets/sidewalks in compact Greenville are 0.12-0.18 m above the road
const STEP_FOOT := 0.35     # on foot / jetpack skimming the ground: legs step over low edges
const STEP_WHEEL := 0.25    # skates, board, scooter, bikes, trishaw
const STEP_COYOTE := 0.12   # s after leaving the floor that a blocked move may still step up (small bumps)
const PITCH_RATE = 40.0     # deg/s
const ROLL_RATE = 80.0
const YAW_RATE = 25.0
const PLANE_MESH = "res://assets/v2/vehicles/airplane.glb"
signal crashed  # plane touchdown too hard; main respawns at KGMU
signal plane_requested  # main.gd owns the free-play clear-run spawn
# b35 Swamp Rabbit ears (explore/rabbit_ears.gd sets air_hops_max = ears found, 0-14): on foot, Jump in the air is one
# more hop per ear, each a little weaker (HOP_DECAY). A hop ADDS its height to the arc wherever it is pressed while
# rising (energy-additive: mashing never wastes one); falling, it starts a fresh hop. Landing refreshes them all.
const HOP_DECAY := 0.93
signal air_hopped(index: int)   # 1 = the first midair hop
signal jump_started            # accepted takeoff, including touch and buffered jumps
signal hops_refreshed           # landed with hops spent
var air_hops_max := 0
var air_hops_used := 0
# b37 vehicle contact (player/vehicle_contact.gd): standing on a roof, and the calm comic knock-down
const CONTACT = preload("res://player/vehicle_contact.gd")
const HOLE_PATCH = preload("res://player/hole_collision_patch.gd")
const RIDE_CONTACT = preload("res://player/ride_contact.gd")
signal knocked(side: float)
var contact = CONTACT.new(self)
var on_roof := false
var knock_t := 0.0                # s of knock-down left (0 = up)
const KNOCK_DUR := 1.9
const KNOCK_DOWN := 0.35          # s to fall
const KNOCK_RISE := 0.6           # s to get up
var _knock_vel := Vector2.ZERO
var _knock_side := 1.0
var _knock_duration := KNOCK_DUR
var _contact_push := Vector2.ZERO
var _dive_t := 0.0
var _dive_push := Vector2.ZERO
var _dive_floor_time := -1.0
var _dive_elapsed := 0.0
var _dive_jump_buffer := 0.0
const DIVE_DURATION := 1.65
const DIVE_SLIDE := .48
var _bounce_press_age := 99.0
var _bounce_window := 0.0
var _bounce_base_speed := 0.0
var _bounce_air_control := false
var _bounce_horizontal := Vector2.ZERO
var bounce_pump_serial := 0
signal trampoline_launched(pumped: bool)
var motion_hint := Vector2.ZERO # replicated vertical speed / grounded state for co-op posing
var toybox_holder := ""
var _toybox_throw_t := 0.0
var _toybox_impulse := Vector3.ZERO
var _toybox_saved_clip := ""
var _hop_pulse := 0.0
func grounded() -> bool:
	return is_on_floor() or on_roof
const WHEEL_HOP_H := 1.5   # b37 (1.0), b38 (1.5): the midair hop's base height on a bike / skates / scooter / trishaw (the ground bunny hop is HOP_H)
const HOP_MODES := ["walk", "bike", "ebike", "cargo_bike", "scooter", "skates", "longboard", "bmx", "trishaw"]  # b37: ear hops work on every ground vehicle
static func hop_height(index: int, jump_mult := 1.0, base := JUMP_H) -> float:  # m added by midair hop `index` (1-based)
	return base * jump_mult * pow(HOP_DECAY, index)
static func reach_height(hops: int, jump_mult := 1.0) -> float:  # apex over the take-off: the jump plus `hops` midair hops
	var h := JUMP_H * jump_mult
	for i in hops: h += hop_height(i + 1, jump_mult)
	return h
const RIDER = "res://assets/v2/rider/rider_%s.glb"      # Codex v2 outfits; v1 rider as fallback
const RIDER_V1 = "res://assets/models/rider/rider.glb"
const OUTFITS = ["casual", "cycling", "furman"]  # legacy fixed looks (crowd.gd riders, main.gd's Cafe buttons)
# Player look (docs/CHECKPOINT-wardrobe.md): build + outfit + hair + face + skin tone + hair colour, from the
# "wardrobe" contract in life_catalog.json: one glb per build with every part as a named mesh, colours on
# npc_tint.gdshader. Saved as save["appearance"], synced to co-op peers through Sync (".:appearance").
const CATALOG = "res://assets/v2/rider/life_catalog.json"
const TINT = preload("res://content/npc_tint.gdshader")
const GEAR = preload("res://player/gear_visuals.gd")  # b32 wearable / ride-kit accessories
const KIT = preload("res://content/char_kit.gd")  # b40 CHAR stylised character kit (behind KIT.on)
const SETTINGS = "user://settings.json"   # a mirror of the last look (a New Game keeps it, like the outfit)
static var _wardrobe := {}

static func wardrobe() -> Dictionary:
	if _wardrobe.is_empty() and FileAccess.file_exists(CATALOG):
		var d = JSON.parse_string(FileAccess.get_file_as_string(CATALOG))
		_wardrobe = d.get("wardrobe", {}) if d is Dictionary else {}
	return _wardrobe

static func ids(group: String, build := "male") -> Array:
	var w := wardrobe()
	var src: Array = w.get("faces", {}).get(build, []) if group == "faces" else w.get(group, [])
	return src.map(func(e): return e.id)

# Every key present and valid; the old single "outfit" value (save.json before the wardrobe) migrates in.
static func normalize(a, legacy_outfit := "") -> Dictionary:
	var w := wardrobe()
	var d: Dictionary = w.get("defaults", {"build": "male", "outfit": "casual", "hair": "crop", "face": "oval", "skin_tone": 3, "hair_colour": 1})
	var src: Dictionary = a if a is Dictionary else {}
	var out := {}
	out.build = src.get("build", d.build) if src.get("build", "") in ["male", "female"] else d.build
	var outfit: String = src.get("outfit", legacy_outfit if legacy_outfit != "" else d.outfit)
	out.outfit = outfit if outfit in ids("outfits") else d.outfit
	out.hair = src.get("hair", d.hair) if src.get("hair", "") in ids("hair") else d.hair
	out.face = src.get("face", d.face) if src.get("face", "") in ids("faces", out.build) else d.face
	out.glasses = src.get("glasses", "round" if src.get("face", "") == "glasses" else "none")  # they used to be one of the faces
	if not out.glasses in ids("glasses"): out.glasses = "none"
	out.glasses_colour = clampi(int(src.get("glasses_colour", 0)), 0, maxi(0, w.get("glasses_colours", []).size() - 1))
	out.skin_tone = clampi(int(src.get("skin_tone", d.skin_tone)), 0, maxi(0, w.get("skin_tones", []).size() - 1))
	out.helmet_colour = clampi(int(src.get("helmet_colour", 1)), 0, HELMET_COLOURS.size() - 1)
	out.hair_colour = clampi(int(src.get("hair_colour", d.hair_colour)), 0, maxi(0, w.get("hair_colours", []).size() - 1))
	var gear := GEAR.clean(src.get("gear", {}))  # b32 accessories {slot: id}; absent when nothing is worn
	if not gear.is_empty(): out.gear = gear
	return out

# A pair for about one in three, often in the color that suits it.
static func random_glasses() -> Dictionary:
	var pair: Dictionary = wardrobe().glasses.pick_random()
	if randf() > .36 or pair.id == "none": return {"glasses": "none"}
	return {"glasses": pair.id, "glasses_colour": pair.colour if randf() < .5 else randi() % wardrobe().glasses_colours.size()}

static func helmet(outfit_id: String) -> bool:
	return outfit_id in wardrobe().get("helmet_outfits", ["cycling", "skater"])

# The build's glb (or its LOD1) with the look applied; null when the wardrobe assets are missing.
static func wardrobe_rider(a: Dictionary, lod1 := false, riding_helmet := false) -> Node3D:
	var b: Dictionary = {}
	for e in wardrobe().get("builds", []):
		if e.id == a.get("build", "male"):
			b = e
	var path: String = b.get("lod1" if lod1 else "glb", "")
	var kit_path: String = KIT.RIDER % ("rider_wardrobe_%s%s" % [a.get("build", "male"), "_lod1" if lod1 else ""])
	if KIT.on and ResourceLoader.exists(kit_path):  # b40 CHAR: the stylised kit on the same rider rig and clips
		path = kit_path
	if path == "" or not ResourceLoader.exists(path):
		return null
	var r: Node3D = (KIT.scene(path) if KIT.is_kit(path) else load(path)).instantiate()
	if KIT.is_kit(path):
		r.set_meta("kit", path)
	r.name = "wardrobe_" + a.build + ("_lod1" if lod1 else "")
	apply_look(r, a, riding_helmet)
	return r

# Show exactly one outfit / hair / face (hair_tucked under a helmet outfit), tint skin and hair on the shared
# npc_tint material. Also used live by the Wardrobe preview (no reload unless the build changes).
static func apply_look(r: Node3D, a: Dictionary, riding_helmet := false):
	if r.has_meta("kit"):
		KIT.apply_rider_look(r, a, riding_helmet, helmet(a.outfit), wardrobe(), Color(HELMET_COLOURS[clampi(int(a.get("helmet_colour", 1)), 0, HELMET_COLOURS.size() - 1)]))
		GEAR.rider(r, a, riding_helmet, helmet(a.outfit))
		return
	var w := wardrobe()
	var hat: bool = GEAR.hat_on(a, riding_helmet, helmet(a.outfit))
	var hair_node: String = "hair_tucked" if helmet(a.outfit) or riding_helmet or (hat and GEAR.tuck_hair(a)) else "hair_" + a.hair
	var want := {"outfit_" + a.outfit: true, hair_node: true, "face_" + a.face: true, "body": true}
	var skin := Color(w.skin_tones[a.skin_tone].srgb) if w.get("skin_tones", []).size() > a.skin_tone else Color.WHITE
	var hair := Color(w.hair_colours[a.hair_colour].srgb) if w.get("hair_colours", []).size() > a.hair_colour else Color.WHITE
	var mat: ShaderMaterial = r.get_meta("tint") if r.has_meta("tint") else null
	for mi: MeshInstance3D in r.find_children("*", "MeshInstance3D", true, false):
		var n := String(mi.name)
		if n.begins_with("outfit_") or n.begins_with("hair_") or n.begins_with("face_") or n == "body":
			mi.visible = want.has(n)
		if mat == null:
			var src := mi.get_active_material(0) as BaseMaterial3D
			mat = ShaderMaterial.new()
			mat.shader = TINT
			if src:
				mat.set_shader_parameter("albedo_tex", src.albedo_texture)
				mat.set_shader_parameter("orm_tex", src.roughness_texture)
			mat.set_shader_parameter("outfit_tint", Color.WHITE)
			r.set_meta("tint", mat)
		mi.material_override = mat
	if mat:
		mat.set_shader_parameter("skin_tint", skin)
		mat.set_shader_parameter("hair_tint", hair)
		mat.set_shader_parameter("outfit_tint", GEAR.jersey_tint(a))  # b32 kit dye (white = the outfit's own colours)
	if riding_helmet and not helmet(a.outfit):
		for old in r.find_children("RidingHelmet", "", true, false):  # a live re-apply replaces, never stacks, the helmet
			old.get_parent().remove_child(old)
			old.free()
		_add_riding_helmet(r, a)
	GEAR.rider(r, a, riding_helmet, helmet(a.outfit))

# Riding helmet: the character agent's skinned helmet glb (mesh `helmet_riding`), tinted through the rider's own tint
# material; the old sphere helmet below is the fallback when the asset is missing.
const HELMET_GLB = "res://assets/v2/rider/rider_helmet_%s.glb"
const HELMET_COLOURS = ["#FFFFFF", "#356B78", "#C8342B", "#E8C23A", "#1E1E1E", "#2F5FA8"]

static func _add_riding_helmet(r: Node3D, a: Dictionary = {}):
	var sks := r.find_children("*", "Skeleton3D", true, false)
	var sk: Skeleton3D = sks.front() if not sks.is_empty() else null
	var path: String = HELMET_GLB % String(a.get("build", "male"))
	if sk == null or not ResourceLoader.exists(path):
		_add_riding_helmet_fallback(r)
		return
	var scene: Node = load(path).instantiate()
	var src: MeshInstance3D = scene.find_child("helmet_riding", true, false) as MeshInstance3D
	if src == null:
		scene.free()
		_add_riding_helmet_fallback(r)
		return
	src.get_parent().remove_child(src)
	scene.free()
	src.name = "RidingHelmet"
	sk.add_child(src)
	src.skeleton = NodePath("..")
	src.transform = Transform3D.IDENTITY
	var tint: ShaderMaterial = r.get_meta("tint") if r.has_meta("tint") else null
	if tint:
		var m: ShaderMaterial = tint.duplicate()
		var idx: int = clampi(int(a.get("helmet_colour", 1)), 0, HELMET_COLOURS.size() - 1)
		m.set_shader_parameter("outfit_tint", Color(HELMET_COLOURS[idx]))
		src.material_override = m

static func _add_riding_helmet_fallback(r: Node3D):
	var sk: Skeleton3D = r.find_children("*", "Skeleton3D", true, false).front() if r.find_children("*", "Skeleton3D", true, false) else null
	if sk == null or sk.find_bone("head") < 0:
		return
	var cap := BoneAttachment3D.new()
	cap.name = "RidingHelmet"
	cap.bone_name = "head"
	sk.add_child(cap)
	var shell := MeshInstance3D.new()
	shell.name = "HelmetShell"
	var mesh := SphereMesh.new()
	mesh.radius = 0.205
	mesh.height = 0.28
	shell.mesh = mesh
	shell.position = Vector3(0, 0.145, 0)
	var paint := StandardMaterial3D.new()
	paint.albedo_color = Color("#356B78")
	paint.metallic = 0.08
	paint.roughness = 0.54
	shell.material_override = paint
	cap.add_child(shell)
	var dark := StandardMaterial3D.new()
	dark.albedo_color = Color("#1D3037")
	dark.roughness = 0.78
	var rim := MeshInstance3D.new()
	rim.name = "HelmetRim"
	var rim_mesh := TorusMesh.new()
	rim_mesh.inner_radius = 0.183
	rim_mesh.outer_radius = 0.211
	rim.mesh = rim_mesh
	rim.position.y = 0.065
	rim.material_override = dark
	cap.add_child(rim)
	for x in [-0.095, 0.095]:
		for z in [-0.085, 0.075]:
			var vent := MeshInstance3D.new()
			vent.name = "HelmetVent"
			var vent_mesh := CapsuleMesh.new()
			vent_mesh.radius = 0.018
			vent_mesh.height = 0.095
			vent.mesh = vent_mesh
			vent.position = Vector3(x, 0.251, z)
			vent.rotation.x = PI * 0.5
			vent.material_override = dark
			cap.add_child(vent)
	for side in [-1.0, 1.0]:
		var strap := MeshInstance3D.new()
		strap.name = "HelmetChinStrap"
		var band := BoxMesh.new()
		band.size = Vector3(0.014, 0.23, 0.018)
		strap.mesh = band
		strap.position = Vector3(side * 0.155, -0.035, 0.005)
		strap.rotation.z = side * -0.35
		strap.material_override = dark
		cap.add_child(strap)

# This rider's look from the save (the host's copy via set_save), else the settings mirror, else the old outfit.
static func story_look(source: Dictionary) -> Dictionary:
	var look := normalize(source)
	look.gear = look.get("gear", {}).duplicate()
	for slot in look.gear.keys():
		if str(look.gear[slot]).begins_with("party_") or str(look.gear[slot]) == "trailkit_firefly_wings": look.gear.erase(slot)
	return look

static func saved_look(save: Dictionary) -> Dictionary:
	if save.get("appearance") is Dictionary:  # the legacy "outfit" writers (main.wear, the Cafe) win for the outfit
		var a := normalize(save.appearance)
		if save.get("outfit", "") in ids("outfits"):
			a.outfit = save.outfit
		return story_look(a)
	var st = JSON.parse_string(FileAccess.get_file_as_string(SETTINGS)) if FileAccess.file_exists(SETTINGS) else null
	if st is Dictionary and st.get("appearance") is Dictionary:
		return story_look(normalize(st.appearance, save.get("outfit", "")))
	return normalize({}, save.get("outfit", ""))
const VEHICLE = "res://assets/v2/vehicles/%s.glb"
const VEHICLE_V1 = "res://assets/models/vehicles/%s.glb"
const CLIPS = ["idle", "walk", "run", "sprint", "jump", "pedal", "coast", "skate", "fly", "sit", "lie"]
const JETPACK_ROOT = Vector3(0, 1.12, 0.26)  # Codex: jetpack root in rider rest space, behind the torso (b36: +6 cm back so the ponytail shows under the helmet)
const WHEEL_R = {"wheel_front": 0.34, "wheel_rear": 0.34, "wheel_L": 0.30, "wheel_R": 0.30}  # radius m (Codex)
const GRAVITY = 9.8
func gravity_acceleration() -> float:
	if not party_stats.is_empty():
		var party_main := get_node_or_null("/root/Main")
		var party := party_main.get_node_or_null("Party") if party_main else null
		if party and party.active() and party.has_method("venue_gravity"):
			return GRAVITY * clampf(float(party.venue_gravity()), .3, 1.0)
	return GRAVITY
const SEAT_HIP = 0.58       # rider sit clip: pelvis above the rider root (Codex, as the plane seat)
# Third-person rider camera (all tiers): pivot at hip height + 1.4 m, orbit distance by mode, pitch -25..+55 deg
# (default +12, looking slightly down), FOV 65, a slight lead in the move direction, one spring-arm ray per physics
# frame (terrain, buildings), never under the ground. Look: touch drag (ui/touch_controls.gd), right mouse drag, right stick.
const TOUCH = preload("res://ui/touch_controls.gd")
const CAM_HIP := 0.95
const CAM_LIFT := 1.4
const CAM_DIST := {"cargo_bike": 6.0, "scooter": 5.0,"walk": 4.5, "jetpack": 4.5, "skates": 4.5, "bike": 6.0, "ebike": 6.0, "trishaw": 6.0, "plane": 9.0, "longboard": 5.0, "bmx": 5.5}
const CAM_PITCH_MIN := -25.0
const CAM_PITCH_MAX := 55.0
const CAM_PITCH0 := 12.0
const CAM_FOV := 65.0
const FIRST_PERSON_FOV := 76.0
const FIRST_PERSON_PITCH := 0.28  # mounted gaze: grips and arms along the bottom of the wider view
# b40 FEEL (docs/CHECKPOINT-b40-feel.md parameter table): calm juice. Everything marked (rm) is off with Settings >
# Reduce motion (player/feel_prefs.gd); FEEL_ON = false puts the whole pass back to b39.
const FEEL = preload("res://player/feel_prefs.gd")
static var FEEL_ON := true  # a static var (not const) so render_b40_feel.gd can shoot before / after
const LEAN_MAX := {"bike": 12.0, "ebike": 11.0, "cargo_bike": 8.0, "scooter": 8.0, "skates": 7.0, "trishaw": 2.0, "longboard": 10.0, "bmx": 13.0}  # deg into a turn (b40 CAMTUNE; FEEL 16/15/11/11/9/2.5)
const LEAN_RATE := 5.0          # 1/s ease toward the lean (about 0.2 s)
const CAM_ROLL := 0.07          # (rm) camera roll = this x the rider's lean: under 1 deg at full bike lean (b40 CAMTUNE; FEEL 0.18, ~3 deg)
const FOV_KICK := 3.5           # (rm) deg added at full sprint speed (b40 CAMTUNE; FEEL 6)
const FOV_RATE := 2.5           # 1/s ease in and out of the kick
const SQUASH_MAX := 0.14        # (rm) landing squash: height -14 % (width +7 %) at a hard landing
const SQUASH_FROM := 3.0        # m/s of fall where squash starts; full at SQUASH_FROM + 9
const SQUASH_TIME := 0.32       # s to spring back
const COYOTE := 0.12            # s after running off an edge that Jump still jumps from the ground
const JUMP_BUFFER := 0.15       # s a Jump pressed just before landing is kept (when no ear hop is left)
const TOGGLE_SPRINT_IDLE := 0.35  # s with no forward input that ends a toggled sprint
# b40 CAMTUNE (playtester, Steam Deck on 2.19: bike panning too twitchy on a stick, camera tilt too dramatic, the canopy
# dip disorienting; docs/CHECKPOINT-b40-camtune.md). A static var so renders can shoot before / after.
static var CAMTUNE_ON := true
const STICK_EXP := 1.8          # stick response: out = sign(x) |x|^1.8 after the 0.2 action deadzone (keys stay 0 / 1)
const LOOK_YAW := 1.7           # rad/s right-stick yaw at full tilt, x Settings > Camera sensitivity (b40: 2.4, linear)
const LOOK_PITCH := 1.1         # rad/s right-stick pitch at full tilt (b40: 1.6)
const STEER_AT_SPEED := 0.6     # wheels: the turn rate x this from 14 m/s (x1 up to 4 m/s), for keys and stick alike
const STEER_EASE := 6.0         # 1/s wheels ease the steer input toward the stick / keys (0 -> full in ~0.17 s)
const CAM_FOLLOW_WHEELS := 4.0  # 1/s the view swings after the rider's heading on wheels (b40: 6 for every mode)

static func stick_curve(x: float) -> float:
	return signf(x) * pow(absf(x), STICK_EXP)

# wheels: 1 up to 4 m/s, down to STEER_AT_SPEED at 14 m/s and above
static func steer_speed_k(spd: float) -> float:
	return lerpf(1.0, STEER_AT_SPEED, clampf((absf(spd) - 4.0) / 10.0, 0.0, 1.0)) if CAMTUNE_ON else 1.0
static var _trishaw_seat = null

# Codex trishaw.glb `seat` empty (0111): passenger pelvis centred over the cushion, trishaw-local metres.
static func trishaw_seat() -> Vector3:
	if _trishaw_seat == null:
		_trishaw_seat = Vector3(0, 0.64, -0.79)
		if ResourceLoader.exists(VEHICLE % "trishaw"):
			var v: Node3D = load(VEHICLE % "trishaw").instantiate()
			var s: Node3D = v.find_child("seat", true, false)
			if s: _trishaw_seat = s.position
			v.free()
	return _trishaw_seat

var mode := "walk":
	set(v):
		mode = v
		if v not in ["walk", "plane"]: _last_ride = v
		if is_node_ready():  # before _ready (a replicated spawn sets it on entering the tree) _ready builds it
			_build_visual()
var outfit: String:  # legacy view of appearance.outfit: main.gd sets it from the save on every set_save
	get:
		return appearance.get("outfit", "casual")
	set(v):
		_pull_look()
		if v in ids("outfits") and v != appearance.get("outfit", ""):
			var a := appearance.duplicate()
			a.outfit = v
			appearance = a
var appearance := {}:  # the wardrobe look (normalize()); replicated ON_CHANGE, a change rebuilds the rider
	set(v):
		var n := normalize(v)
		if n != appearance:
			appearance = n
			if is_node_ready():
				_build_visual()
var chute_phase := -1.     # Unity Park only, actual travel and then stand-up progress
var hold_clip := ""          # activity pose (sit / lie) overriding locomotion; "" = none
var party_stats := {} # session-only balanced competitive loadout
var party_locked := false
var race_kart: RefCounted = null # Greenville Cup only: owner-side kart state (party/racing_kart.gd)
var race_sprint := 1.0       # Cup HUD contract: sprint meter 0..1 (owner side; remote riders keep 1.0)
var race_power := {"speed":0,"sprint":0,"jump":0} # Cup HUD contract: power stacks 0..3 each (from the host roster)
const RACE_KART_RIDER = preload("res://party/racing_kart_rider.gd")
var speed_mult := 1.0        # restaurant speed buff
var gear_regen := 1.0
var gear_endurance := 1.0
var gear_fuel := 1.0
var gear_climb_fuel := 1.0 # reserve tiers 2–4 improve upward thrust; cruise retains the legacy tank's rate
var regen_mult := 1.0        # restaurant stamina buff
# b32 progression (content/progression.gd sets these every half second from perks, worn gear and snack buffs)
var gear_speed := 1.0        # top speed multiplier
var gear_jump := 1.0         # jump / hop height multiplier
var gear_walk_endurance := 1.0  # on-foot sprint drain multiplier
var speed := 0.0            # synced so remote riders animate
var throttle := 0.0         # synced: pedal vs coast
var allowed: Array = ["walk"]  # set by main from the save; debug builds may cycle everything
var jet_strafe := 0.0
var carried_by = null        # b52 CARRY: player/carry.gd, the local rider whose trishaw / jetpack carries this one
var carrying = null          # b52 CARRY: the passenger this rider carries
var jet_fire := 0.0          # b52 JETFX: synced flame size for player/jet_flame.gd (0 off, ~0.35 pilot, 1 full thrust)
var _jet_push := 0.0
var _mode_hold := 0.0
var _mode_armed := false
var _last_ride := "bike"      # what a tap of the ride button gets her back onto
var _taps := 0                # taps in quick succession
var _tap_t := 0.0
var selector: CanvasLayer
var cam: Camera3D
var cam_xf := Transform3D()           # the camera pose, computed even headless (tools/check_camera.gd)
var cam_pivot := Vector3.ZERO
var cam_yaw := 0.0                    # look offset from the rider's heading, rad
var _cam_rider_yaw := 0.0             # previous rider heading, for independent camera look
var cam_pitch := deg_to_rad(CAM_PITCH0)
var cam_fov := CAM_FOV
var _cam_heading := 0.0
var _cam_dist := 4.5
var _cam_arm := 4.5
var _cam_fresh := true
var _overpass := preload("res://camera/bridge_clearance.gd").new()
var _look_idle := 0.0
var _mouse_look := Vector2.ZERO
var _passive: Node            # b36 CAMERA: camera/passive_cam.gd, the orbit while parked (bus, seat, actions)
var _cam_home := 0.0          # b36 CAMERA: s left to ease back behind the rider after a passive orbit
var _terrain: Node
var visual: Node3D
var rider_anim: AnimationPlayer
var rider_anim_lod1: AnimationPlayer
var rider_skel: Skeleton3D
var veh_skel: Skeleton3D
var veh_skel1: Skeleton3D   # Codex vehicle LOD1 (beyond 40 m, remote riders): same bones, own indices (0114)
var _veh_bones: Array = []
var _yaw_last := 0.0
var _bar := 0.0             # handlebar steer angle, rad
var rider_lod1: Node3D
var wheel_angle := 0.0
var _cycle_phase := PI / 2 # mechanical phase survives drive/coast clip changes
var indoors := false
var house_view: Node = null   # home/house_view.gd while her cottage is seen from above: it owns the camera and says where the stick points
var _mouse_fire_pending := false
var _mouse_fire_tick := 0
var _mouse_fire_release_pending := false
var _mouse_fire_release_tick := 0
var _first_person_was := false
var _first_person_mounted_was := false
var stamina_rings := 1
var rabbit_sprint_speed := 1.0
var stamina := 1.0
var fuel := 1.0
var sprinting := false
var sprint_exhausted := false
var thr := 0.0              # plane throttle 0..1
var sink := 0.0             # plane: m/s down from missing lift
var gear_down := true
var airborne := false       # plane left the ground since the last touchdown
var last_vy := 0.0
var landings := 0
var crashes := 0
var plane_skel: Skeleton3D
var lean := 0.0              # b40: rad, the rider + vehicle roll into a turn (visual only)
var _lean_yaw_last := 0.0
var _squash := 0.0           # b40: 0..SQUASH_MAX, springs back over SQUASH_TIME
var _squash_t := 0.0
var _fall_vy := 0.0          # b40: the last airborne vertical speed (landing impact)
var _was_floor := true
var _coyote := 0.0
var _party_jump_hold := 0.0
var _party_jump_takeoff := 0.0
var _jump_buf := 0.0
var _jumped := false         # took off with a jump (no coyote jump on the way down)
var _sprint_latch := false   # b40 toggle sprint
var _sprint_idle := 0.0
var _steer_s := 0.0          # b40 CAMTUNE: the eased steer input on wheels
var speed_lines := 0.0       # b40: 0..1 strength for camera/speed_lines.gd (already 0 with Reduce motion)
signal wall_hit(pace: float)  # m/s she rode against a wall with
signal landed(impact: float)  # b40: m/s down at touchdown (>= SQUASH_FROM), for dust / audio
var rumble: RefCounted        # player/rumble.gd: the small touches of the gamepad

func _init():
	var col := CollisionShape3D.new()
	col.shape = CapsuleShape3D.new()
	col.shape.radius = 0.35
	col.shape.height = 1.8
	col.position.y = 0.9
	add_child(col)
	var sync := MultiplayerSynchronizer.new()
	sync.name = "Sync"
	var cfg := SceneReplicationConfig.new()
	for p in [".:position", ".:rotation", ".:mode", ".:speed", ".:throttle", ".:appearance", ".:hold_clip", ".:jet_fire", ".:trick_kind", ".:trick_time", ".:trick_duration", ".:trick_controlled", ".:trick_balance", ".:_dive_t", ".:_dive_floor_time", ".:motion_hint", ".:chute_phase"]:  # the look carries the outfit
		cfg.add_property(p)
		cfg.property_set_replication_mode(p, SceneReplicationConfig.REPLICATION_MODE_ON_CHANGE if p in [".:mode", ".:outfit", ".:appearance", ".:trick_kind", ".:trick_controlled", ".:chute_phase"] else SceneReplicationConfig.REPLICATION_MODE_ALWAYS)
	sync.replication_config = cfg
	add_child(sync)

func _enter_tree():
	# ponytail: client-authoritative movement (DESIGN.md). b48 local co-op riders (coop/coop.gd) belong to this instance.
	set_multiplayer_authority(multiplayer.get_unique_id() if coop_index > 0 else name.to_int())

# b48 LOCAL CO-OP: player 1 reads the project's actions; a local rider 2-6 reads "p2_jump"... (coop/coop.gd builds them
# at runtime for that player's own pad). Every gameplay read in this file goes through these.
var coop_index := 0         # 0: the instance's own rider (player 1 / an online peer); 2-6: a local co-op rider
var input_prefix := ""      # "" or "p2_".."p6_"
func _act(a: String) -> StringName:
	return StringName(a) if input_prefix == "" else StringName(input_prefix + a)
func _ip(a: String) -> bool:
	return InputMap.has_action(_act(a)) and Input.is_action_pressed(_act(a))
func _ijp(a: String) -> bool:
	return InputMap.has_action(_act(a)) and Input.is_action_just_pressed(_act(a))
func party_fire_pressed() -> bool:
	if parked or get_tree().paused or ControllerUI.blocks_gameplay():
		_mouse_fire_pending = false
		_mouse_fire_release_pending = false
		return false
	var clicked := _mouse_fire_pending and Engine.get_physics_frames()<=_mouse_fire_tick+1
	_mouse_fire_pending = false
	return _ijp("gear") or clicked
func party_fire_released() -> bool:
	if parked or party_locked or get_tree().paused or ControllerUI.blocks_gameplay():
		_mouse_fire_release_pending = false
		return false
	var clicked := _mouse_fire_release_pending and Engine.get_physics_frames() <= _mouse_fire_release_tick + 1
	_mouse_fire_release_pending = false
	return _ijr("gear") or clicked
func _ijr(a: String) -> bool:
	return InputMap.has_action(_act(a)) and Input.is_action_just_released(_act(a))
func _iax(neg: String, pos: String) -> float:
	return Input.get_axis(_act(neg), _act(pos)) if InputMap.has_action(_act(neg)) and InputMap.has_action(_act(pos)) else 0.0

# The local rider takes its look from main's save (set_save brings the host's copy; hello sent ours).
func _pull_look():
	if not is_inside_tree() or not is_multiplayer_authority() or coop_index > 0:  # a co-op rider wears its own profile's look
		return
	var m := get_parent().get_parent() if get_parent() else null
	if m and m.get("save") is Dictionary:
		var a := saved_look(m.save)
		if a != appearance:
			appearance = a

func _ensure_passive_camera():
	if is_instance_valid(_passive): return
	_passive = load("res://camera/passive_cam.gd").new()
	add_child(_passive)

func _ready():
	if appearance.is_empty():
		appearance = normalize({})
	_pull_look()
	_build_visual()
	rumble = preload("res://player/rumble.gd").new(self)
	if is_multiplayer_authority() or multiplayer.is_server():
		add_to_group("collide_focus")  # world streams tile colliders around these
	if coop_index > 0:  # b48: coop/coop.gd gives it a camera in its split view (none with the shared camera); no picker
		if has_node("Sync"): get_node("Sync").queue_free()
		_ensure_passive_camera()  # split-view passengers also need the moving chase/orbit owner
		return
	if is_multiplayer_authority() and (not DisplayServer.get_name() == "headless" or "--cam" in OS.get_cmdline_user_args()):
		cam = Camera3D.new()
		cam.top_level = true
		cam.far = 3000
		cam.fov = CAM_FOV
		add_child(cam)
		# Physics may be held until local terrain is ready: start the camera beside its rider.
		cam.global_position = global_position + Vector3(0, 2.2, 8)
		cam.look_at(global_position + Vector3.UP * 1.3)
		# The cause of the "glued to the feet" view: world/terrain.gd adds a non-current proxy Camera3D (Terrain3D
		# collision streaming) that sits AT the rider's feet, and it was the first camera in the tree. This camera
		# was never made current, so once the title camera went away the viewport fell back to the proxy.
		cam.make_current()
		_ensure_passive_camera()
		if FEEL_ON and DisplayServer.get_name() != "headless":
			add_child(load("res://camera/speed_lines.gd").new(self))
	if is_multiplayer_authority() and DisplayServer.get_name() != "headless":
		selector = load("res://ui/vehicle_selector.gd").new(self)
		add_child(selector)

# The removable bag rests on the touring rack, separate from the
# rider's clothes, front basket and permanent inventory.
var _loaves := 0
const LOAF_BAGS := [null,preload("res://world/market/bread_last.res"),
	preload("res://world/market/bread_pair.res"),preload("res://world/market/bread_bag.res")]

func show_bread_bag(loaves:int):
	_loaves=clampi(loaves,0,3)
	if not visual or not visual.has_meta("touring"): return
	var bag:=visual.get_node_or_null("BreadBag") as MeshInstance3D
	if _loaves==0:
		if bag: bag.free()
		return
	if not bag:
		bag=MeshInstance3D.new()
		bag.name="BreadBag"
		bag.position=Vector3(0.,.807,.691)
		bag.scale=Vector3.ONE*.752
		visual.add_child(bag)
	bag.mesh=LOAF_BAGS[_loaves]

func _build_visual():
	if has_meta(&"put_on") and preload("res://interact/spare_body.gd").put_on(self): return   # out of the river: the body that waited at the bank
	stop_trick()
	var physical:=preload("res://party/physical_ragdoll.gd").find_pose(self)
	if physical and physical.has_method("activate"):physical.finish()
	if visual:
		visual.free()
	visual = Node3D.new()
	_gear_lamps = []
	add_child(visual)
	rider_anim = null
	rider_anim_lod1 = null
	rider_skel = null
	veh_skel = null
	veh_skel1 = null
	_veh_bones.clear()
	_cycle_phase=0.0 if mode=="bmx" else PI/2
	var rider: Node3D
	if mode == "plane":  # rider hidden inside the plane until Codex's airplane.glb has a seat
		_build_plane()
		_keep_local_detail()
		return
	var rpath: String = RIDER % outfit if ResourceLoader.exists(RIDER % outfit) else RIDER_V1
	var riding_helmet: bool = mode in ["cargo_bike", "scooter", "bike", "ebike", "trishaw", "skates", "longboard", "bmx", "jetpack"]
	var look: Node3D = wardrobe_rider(appearance, false, riding_helmet) if not appearance.is_empty() else null
	if look:
		rpath = "res://assets/v2/rider/wardrobe"  # v2: the LOD1 below comes from the same contract
	if look or ResourceLoader.exists(rpath):
		rider = look if look else load(rpath).instantiate()
		rider_anim = rider.find_children("*", "AnimationPlayer", true, false).front() if rider.find_children("*", "AnimationPlayer", true, false) else null
		var sk := rider.find_children("*", "Skeleton3D", true, false)
		rider_skel = sk.front() if sk else null
		if rider_anim:
			for a in rider_anim.get_animation_list():  # glTF has no loop flag; jump plays once (Codex)
				rider_anim.get_animation(a).loop_mode = Animation.LOOP_NONE if a == "jump" else Animation.LOOP_LINEAR
	else:
		rider = MeshInstance3D.new()
		rider.mesh = CapsuleMesh.new()
		rider.position.y = 0.9
	rider.position += MODES[mode].offset
	visual.add_child(rider)
	rider_lod1 = null
	var l1: String = RIDER % (outfit + "_lod1")
	var look1: Node3D = wardrobe_rider(appearance, true, riding_helmet) if look else null
	if look1 or (rpath.contains("/v2/") and ResourceLoader.exists(l1)):  # Codex ~7.8k-tri rider beyond 40 m
		rider_lod1 = look1 if look1 else load(l1).instantiate()
		rider_lod1.position = rider.position
		visual.add_child(rider_lod1)
		for m: MeshInstance3D in rider.find_children("*", "MeshInstance3D", true, false):
			m.visibility_range_end = 40.0
		for m: MeshInstance3D in rider_lod1.find_children("*", "MeshInstance3D", true, false):
			m.visibility_range_begin = 40.0
			m.visibility_range_end = 400.0
	preload("res://player/locomotion.gd").install(rider_anim, rider_skel)
	preload("res://player/water_motion.gd").install(rider_anim, rider_skel)
	if rider_lod1:
		var animations := rider_lod1.find_children("*", "AnimationPlayer", true, false)
		var skeletons := rider_lod1.find_children("*", "Skeleton3D", true, false)
		if not animations.is_empty() and not skeletons.is_empty():
			rider_anim_lod1 = animations[0]
			preload("res://player/locomotion.gd").install(rider_anim_lod1, skeletons[0])
			preload("res://player/water_motion.gd").install(rider_anim_lod1, skeletons[0])
	var vehicle_id: String = "bike" if mode == "cargo_bike" else mode
	var vpath: String = VEHICLE % vehicle_id if ResourceLoader.exists(VEHICLE % vehicle_id) else VEHICLE_V1 % vehicle_id
	if mode == "jetpack" and ResourceLoader.exists(vpath) and rider_skel:
		# worn on the back: BoneAttachment3D on `spine`, offset = spine rest^-1 * Codex's rest-space root
		var ba := BoneAttachment3D.new()
		ba.bone_name = "spine"
		rider_skel.add_child(ba)
		var jp: Node3D = load(vpath).instantiate()
		jp.name = "jetpack"
		# ponytail: assumes the rig and skeleton sit at the rider origin (true for Codex's v2 riders; check_rider asserts it)
		jp.transform = rider_skel.get_bone_global_rest(rider_skel.find_bone("spine")).affine_inverse() * Transform3D(Basis(), JETPACK_ROOT)
		ba.add_child(jp)
	elif mode != "walk" and ResourceLoader.exists(vpath):
		var veh: Node3D = load(vpath).instantiate()
		var sk := veh.find_children("*", "Skeleton3D", true, false)
		veh_skel = sk.front() if sk else null
		visual.add_child(veh)
		if KIT.on and mode in ["bike", "ebike", "cargo_bike"] and vpath.contains("/v2/"):
			preload("res://player/touring.gd").dress(rider, veh, mode, appearance)
		if mode == "skates" and rider_skel and veh_skel and not rider_skel.skeleton_updated.is_connected(_skate_feet):  # connect once when reusing the rider rig
			rider_skel.skeleton_updated.connect(_skate_feet)
		var v1: String = VEHICLE % (vehicle_id + "_lod1")
		if vpath.contains("/v2/") and ResourceLoader.exists(v1):  # Codex ~6k-tri bike / ebike beyond 40 m, like the rider
			var veh1: Node3D = load(v1).instantiate()
			visual.add_child(veh1)
			var sk1 := veh1.find_children("*", "Skeleton3D", true, false)
			veh_skel1 = sk1.front() if sk1 else null
			if KIT.on and mode in ["bike", "ebike", "cargo_bike"]:
				var enamel: String = GEAR.equipped(appearance, "paint")
				preload("res://player/touring.gd").distant(veh1, Color(str(GEAR.item(enamel).color)) if enamel != "" else Color.TRANSPARENT)
			for m: MeshInstance3D in veh.find_children("*", "MeshInstance3D", true, false):
				m.visibility_range_end = 40.0
			for m: MeshInstance3D in veh1.find_children("*", "MeshInstance3D", true, false):
				m.visibility_range_begin = 40.0
				m.visibility_range_end = 400.0
	if mode in ["longboard", "bmx", "scooter"]:
		NEW_RIDES.build(visual,mode,deck_color(mode))
		NEW_RIDES.install(rider_anim, rider_skel, mode)
		if rider_lod1:
			var skeletons := rider_lod1.find_children("*", "Skeleton3D", true, false)
			if not skeletons.is_empty(): NEW_RIDES.install(rider_anim_lod1, skeletons[0], mode)
	_new_vehicle_detail()
	if mode in ["bike", "ebike", "cargo_bike", "bmx"]:
		_build_cycle_lights()
	GEAR.vehicle(self)
	if _loaves: show_bread_bag(_loaves)
	_gear_lamps = visual.find_children("HelmetLamp", "SpotLight3D", true, false)
	if not _gear_lamps.is_empty(): _update_cycle_lights()
	preload("res://player/first_person_visual.gd").prepare(self)
	_keep_local_detail()
	_cache_vehicle_bones()
	if not has_node("BodyMotion"):
		var motion:=preload("res://player/body_motion.gd").new()
		motion.name="BodyMotion";add_child(motion);motion.setup(self)
	# The shop builds a mannequin off-tree, then transfers only its visual.
	# SkeletonModifier3D.get_skeleton() is available on live players.
	if is_inside_tree() and mode in ["bike","ebike","cargo_bike","trishaw","bmx","scooter"]:
		var rc:=get_node_or_null("RideContact")
		if rc==null:
			rc=RIDE_CONTACT.new();rc.name="RideContact";add_child(rc);rc.setup(self)
		rc.sync()

func deck_color(ride: String) -> Color:
	if ride!="scooter": return Color("c47d43")
	var deck: String=GEAR.equipped(appearance,"deck")
	return Color(str(GEAR.item(deck).color)) if deck!="" else Color("47947c")

func _cache_vehicle_bones():
	_veh_bones.clear()
	for vs: Skeleton3D in [veh_skel, veh_skel1]:
		if vs == null:
			continue
		var wheels := []
		for b in WHEEL_R:
			var i := vs.find_bone(b)
			if i >= 0:
				wheels.append([i, vs.get_bone_rest(i).basis.get_rotation_quaternion(), WHEEL_R[b]])
		var c := vs.find_bone("crank")
		var cq := vs.get_bone_rest(c).basis.get_rotation_quaternion() if c >= 0 else Quaternion.IDENTITY
		var h := vs.find_bone("handlebar")
		var wf := vs.find_bone("wheel_front")
		var bar_i := h if (h >= 0 and wf >= 0 and vs.get_bone_parent(wf) == h) else -1
		var bar_q := vs.get_bone_rest(bar_i).basis.get_rotation_quaternion() if bar_i >= 0 else Quaternion.IDENTITY
		_veh_bones.append({"skel": vs, "wheels": wheels, "crank_i": c, "crank_q": cq, "bar_i": bar_i, "bar_q": bar_q})

func _keep_local_detail():
	if not is_inside_tree() or visual==null or get_meta("party_bot",false):return
	var main:=get_parent().get_parent() if get_parent() else null
	var coop: Node=main.get("coop") if main else null
	if coop_index<=0 and (coop==null or not coop.active()):return
	# A wardrobe or vehicle switch rebuilds meshes between Coop's periodic
	# checks. Preserve detail immediately so small split views cannot drop them.
	for mesh: GeometryInstance3D in visual.find_children("*","GeometryInstance3D",true,false):mesh.lod_bias=8.0
	visual.set_meta("lod_kept",true)

func _vehicle_box(size: Vector3, at: Vector3, color: Color):
	var m := MeshInstance3D.new()
	var b := BoxMesh.new()
	b.size = size
	m.mesh = b
	m.position = at
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	m.material_override = mat
	visual.add_child(m)

func _new_vehicle_detail():
	if mode == "cargo_bike" and not visual.get_meta("touring",false):
		_vehicle_box(Vector3(.65, .08, .55), Vector3(0, .9, -.75), Color("9b7551"))
		for x in [-.32, .32]: _vehicle_box(Vector3(.035, .3, .55), Vector3(x, 1.05, -.75), Color("9b7551"))
		for z in [-1.02, -.48]: _vehicle_box(Vector3(.65, .3, .035), Vector3(0, 1.05, z), Color("9b7551"))

func _build_cycle_lights():
	var head := SpotLight3D.new()
	head.name = "CycleHeadlight"
	head.position = Vector3(0, .98, -.62) if mode == "bmx" else Vector3(0, 0.9, -0.75)
	if visual.get_meta("touring",false): head.position.z = -1.132 if mode=="cargo_bike" else -.905
	head.rotation.x = -0.18
	head.spot_angle = 30.0
	head.spot_range = 18.0
	head.light_energy = 1.7
	head.light_color = Color("#FFF2C8")
	head.shadow_enabled = false
	visual.add_child(head)
	var tail := OmniLight3D.new()
	tail.name = "CycleTaillight"
	tail.position = Vector3(0, .79, .35) if mode == "bmx" else Vector3(0, 0.72, 0.85)
	if visual.get_meta("touring",false): tail.position = Vector3(0,.728,.896)
	tail.omni_range = 3.0
	tail.light_energy = 0.35
	tail.light_color = Color("#E93425")
	tail.shadow_enabled = false
	visual.add_child(tail)
	for light in [head, tail]:
		light.add_to_group("srs_rider_lamp")  # b34: world_builder counts them against the Mobile per-mesh light budget
		var lens := MeshInstance3D.new()
		lens.name = "LampLens"
		var shape := SphereMesh.new()
		shape.radius = 0.045
		shape.height = 0.09
		lens.mesh = shape
		var mat := StandardMaterial3D.new()
		mat.albedo_color = light.light_color
		mat.emission_enabled = true
		mat.emission = light.light_color
		mat.emission_energy_multiplier = 2.5
		lens.material_override = mat
		light.add_child(lens)
	_update_cycle_lights()

var _gear_lamps: Array = []
func _update_cycle_lights():
	if visual == null or (mode not in ["bike", "ebike", "bmx"] and _gear_lamps.is_empty()):
		return
	var m := get_node_or_null("/root/Main") if is_inside_tree() else null  # store / collection mannequins are off-tree
	var env = m.get("env") if m else null
	set_cycle_lights(env.sun_elevation() if env != null and env.has_method("sun_elevation") else 90.0)

func set_cycle_lights(sun_degrees: float):
	if visual == null:
		return
	var on := sun_degrees <= 0.0
	for n in ["CycleHeadlight", "CycleTaillight"]:
		var lamp := visual.get_node_or_null(n)
		if lamp:
			lamp.visible = on
	for lamp in _gear_lamps:  # b32 helmet lamp: lit after sunset
		if is_instance_valid(lamp): lamp.visible = on

func _build_plane():
	var pl := plane_visual()
	var sk := pl.find_children("*", "Skeleton3D", true, false)
	plane_skel = sk.front() if sk else null
	visual.add_child(pl)
	var seat: Node3D = pl.find_child("seat", true, false)
	var pilot: Node3D = wardrobe_rider(appearance) if seat and not appearance.is_empty() else null
	if seat and (pilot or ResourceLoader.exists(RIDER % outfit)):  # Codex: seat = pilot hip target; rider root 0.58 m below
		var r: Node3D = pilot if pilot else load(RIDER % outfit).instantiate()
		# Cabin fit (Bennett: rider clipped out of the plane): the airplane.glb high-wing cabin is ~1.1 m wide with a roof at
		# ~1.9 m and the seat hip at 1.08 m, so the pilot is scaled down about the hip and hair is tucked (no tall
		# styles through the roof). Both builds and every outfit share the same rig, so one factor fits all.
		r.scale = Vector3.ONE * PILOT_SCALE
		r.position = seat.position + Vector3.DOWN * 0.58 * PILOT_SCALE
		for mi: MeshInstance3D in r.find_children("hair_*", "MeshInstance3D", true, false):
			mi.visible = mi.name == "hair_tucked"
		visual.add_child(r)
		rider_anim = r.find_children("*", "AnimationPlayer", true, false).front()
		rider_anim.get_animation("sit").loop_mode = Animation.LOOP_LINEAR
		rider_anim.play("sit")

# Codex's airplane.glb when present (bones per ASSET_SPEC.md), else a placeholder box plane:
# fuselage along -Z, wings on X, tail fin. Also used for the planes parked at KGMU.
static func plane_visual() -> Node3D:
	if ResourceLoader.exists(PLANE_MESH):
		return load(PLANE_MESH).instantiate()
	var root := Node3D.new()
	for part in [[Vector3(1.2, 1.2, 8), Vector3(0, 1.2, 0)], [Vector3(10, 0.15, 1.6), Vector3(0, 1.4, -0.5)],
			[Vector3(3.4, 0.12, 1.0), Vector3(0, 1.5, 3.6)], [Vector3(0.12, 1.4, 1.0), Vector3(0, 2.2, 3.6)]]:
		var m := MeshInstance3D.new()
		m.mesh = BoxMesh.new()
		m.mesh.size = part[0]
		m.position = part[1]
		root.add_child(m)
	return root

var _trail_steering := preload("res://player/trail_steering.gd").new()
var river_ride: Node3D  # only while riding with Mary in Free Play
var parked := false  # hammock, bus, photo mode: no driving, animation keeps running
var _blocked_move_s := 0.0
var _hung_s := 0.0  # b47 GEOMETRY: s wedged off the ground (neither falling nor moving)
func _ix_air_mode() -> bool:  # swimming or gliding: held in the air / water by Interact, not wedged
	var ix := get_node_or_null("/root/Interact")
	return afloat or (ix != null and coop_index == 0 and ix.glide and ix.glide.active)
var _falls_hole_terrain_rid: RID
var _hole_patch: Node

# Terrain3D's HeightMapShape3D encodes Falls control holes as NaN heights.
# GodotPhysics normalizes those nonfinite faces during move_and_slide(), even
# while its neighbouring finite cell is supporting the rider. Keep authored
# gorge colliders; where ordinary terrain is needed beside a hole, a bounded
# patch supplies exactly the finite native triangles before excluding that
# NaN-bearing body. Restore native collision outside the hole neighborhood.
func _clear_hole_collision():
	if _hole_patch: _hole_patch.reset()
	if _falls_hole_terrain_rid.is_valid():
		# Terrain3D owns the body's lifetime. A replaced / freed native body
		# already loses its exception in the server; never query its stale RID.
		if is_instance_valid(_terrain) and _terrain.t3d != null:
			var collision = _terrain.t3d.get_collision()
			if collision and collision.get_rid() == _falls_hole_terrain_rid:
				PhysicsServer3D.body_remove_collision_exception(get_rid(), _falls_hole_terrain_rid)
		_falls_hole_terrain_rid = RID()

func _falls_hole_collision_exception(dt := 0.0) -> void:
	if not is_instance_valid(_terrain):
		_clear_hole_collision()
		_terrain = null
		var main := get_node_or_null("/root/Main")
		if main:
			var world := main.get_node_or_null("World")
			_terrain = world.get("terrain") if world else null
	if _terrain == null or _terrain.t3d == null:
		_clear_hole_collision()
		return
	var collision = _terrain.t3d.get_collision()
	if collision == null:
		_clear_hole_collision()
		return
	var rid: RID = collision.get_rid()
	if not rid.is_valid():
		_clear_hole_collision()
		return
	if _hole_patch == null:
		_hole_patch = HOLE_PATCH.new()
		add_child(_hole_patch)
	_hole_patch.watch(_terrain.t3d.data, self)
	var p := global_position
	var over_hole: bool = _terrain.t3d.data.get_control_hole(p)
	# b40 MOVE: a NaN hole vertex poisons every heightmap face around it, and GodotPhysics warns once per poisoned face
	# in the capsule's query box on every move_and_slide (smoke: ~40 warnings a tick beside the Falls, 20-30 fps lost).
	# Authored support keeps the old narrow exception; otherwise preserve the
	# finite terrain cells in a local patch rather than deleting needed support.
	var near := rid.is_valid() and _near_hole(p)
	if not over_hole and near:
		over_hole = _supported_without(rid, p)
		if not over_hole:
			over_hole = _hole_patch.update(_terrain, self, rid, dt)
		elif _hole_patch:
			_hole_patch.clear()
	elif _hole_patch:
		_hole_patch.clear()
	if over_hole and rid.is_valid():
		if _falls_hole_terrain_rid != rid:
			PhysicsServer3D.body_add_collision_exception(get_rid(),rid)
			_falls_hole_terrain_rid = rid
	elif _falls_hole_terrain_rid.is_valid():
		if _falls_hole_terrain_rid == rid: PhysicsServer3D.body_remove_collision_exception(get_rid(), rid)
		_falls_hole_terrain_rid = RID()

# A hole vertex within reach of the capsule's query box. The lattice is px = 4 m and a NaN vertex poisons the faces of
# every cell round it; GodotPhysics then warns up to ~9 m from the hole vertex (measured on the Falls bank walks).
# Holes are not only the Falls rectangles (the SRT slot, RiverPlace), so the answer is memoised per 8 m cell: the first
# visit reads every lattice vertex within HOLE_REACH of the cell (<= 64 control-map reads), then it's one lookup a tick.
# Entries expire after HOLE_MEMO_S (a region streaming in can bring holes).
const HOLE_REACH := 10.5
const HOLE_CELL := 8.0
const HOLE_MEMO_S := 20.0
var _hole_memo := {}   # Vector2i cell -> [bool, expires msec]
func _near_hole(p: Vector3) -> bool:
	var c := Vector2i(floori(p.x / HOLE_CELL), floori(p.z / HOLE_CELL))
	var now := Time.get_ticks_msec()
	var m = _hole_memo.get(c)
	if m != null and int(m[1]) > now: return bool(m[0])
	var d = _terrain.t3d.data
	var px: float = float(_terrain.get("px")) if _terrain.get("px") != null else 4.0
	var x0 := c.x * HOLE_CELL - HOLE_REACH
	var z0 := c.y * HOLE_CELL - HOLE_REACH
	var x1 := (c.x + 1) * HOLE_CELL + HOLE_REACH
	var z1 := (c.y + 1) * HOLE_CELL + HOLE_REACH
	var hit := false
	for ix in range(ceili(x0 / px), floori(x1 / px) + 1):
		for iz in range(ceili(z0 / px), floori(z1 / px) + 1):
			if d.get_control_hole(Vector3(ix * px, p.y, iz * px)):
				hit = true
				break
		if hit: break
	if _hole_memo.size() > 4096: _hole_memo.clear()
	_hole_memo[c] = [hit, now + int(HOLE_MEMO_S * 1000.0)]
	return hit

# An authored collider under the rider, and the terrain can't be what holds the rider here: either the authored surface
# is at or above the terrain's (within 0.3 m), or the rider is already below the terrain raster (the gorge floor under
# the old surface the raster keeps beside a hole). So dropping the terrain body never lets the rider sink or fall through
# a terrain lip. Airborne, it looks all the way down.
func _supported_without(terrain_rid: RID, p: Vector3) -> bool:
	var q := PhysicsRayQueryParameters3D.create(p + Vector3.UP * 0.6, p + Vector3.DOWN * (1.5 if is_on_floor() else 60.0))
	var exclusions: Array[RID] = [get_rid(), terrain_rid]
	if _hole_patch and is_instance_valid(_hole_patch.body): exclusions.append(_hole_patch.body.get_rid())
	q.exclude = exclusions
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	if hit.is_empty(): return false
	var th: float = _terrain.height(p.x, p.z)
	return hit.position.y >= th - 0.3 or th > p.y + 0.3

func _physics_process(dt):
	var _pt := Time.get_ticks_usec()
	_physics_process_body(dt)
	PerfTelemetry.add(&"player_phys", Time.get_ticks_usec() - _pt)

func _physics_process_body(dt):
	if is_multiplayer_authority():
		_movement_intent_tick(dt)
		if not party_stats.is_empty(): air_hops_max = int(party_stats.get("hops", 2))
		jet_fire = 0.0  # b52 JETFX: the jetpack branch of _drive relights it; parked / menus / knocked = no flame
		if party_stats.is_empty(): CARRY.tick(self, dt)  # b52 CARRY: Interact by a friend's trishaw / jetpack rides along (parks this rider)
		if parked:
			_blocked_move_s = 0.0
			_mode_input(dt)  # closes a held picker when a seat, bus or glide takes control
			if on_roof:
				contact._leave()
		else:
			_drive(dt)
		_trick_input(dt)
		_feel_tick(dt)
		if rumble: rumble.tick(dt)  # the computer riders of a party have none
		motion_hint=Vector2(velocity.y,(1.0 if grounded() else 0.0)+(RACE_KART_RIDER.hint(self) if party_stats.get("racing",false) else 0.0))
	else:
		if not party_locked and not get_meta("party_physics_hold",false):_dive_t = maxf(0.0, _dive_t - dt)
	_animate(dt)
	_post_visual(dt)

# --- b37 knock-down: walking / riding into the front of a moving vehicle sits the rider down for ~2 s (no damage) -------
func knock(push: Vector2, side := 1.0):
	if knock_t > 0.0 or mode == "plane" or parked:
		return
	var response: Dictionary=preload("res://party/vehicle_rules.gd").contact(self,push)
	if not response.topple:
		contact_shove(response.push)
		return
	_party_jump_hold=0.0;_party_jump_takeoff=0.0
	stop_trick()
	var dive_pose:=get_node_or_null("PartyDivePose")
	if dive_pose and not dive_pose.has_method("activate"): dive_pose.finish()
	_knock_duration=float(response.duration)
	preload("res://party/bonks.gd").flop(self, push, _knock_duration)
	_dive_t = 0.0
	_dive_floor_time = -1.0
	knock_t = _knock_duration
	_knock_vel = response.push
	_knock_side = side
	speed = 0.0
	sprinting = false
	knocked.emit(side)
	var au := get_node_or_null("/root/Audio")
	if au and au.has_method("play_event"):
		au.play_event("party_bump", null, -5.0)  # playful contact cue; real falls keep their own audio

func contact_shove(push: Vector2):
	# The heavy trishaw yields a little without overturning or losing its rider.
	_contact_push=(_contact_push+push).limit_length(8.0)
	var physical:=preload("res://party/physical_ragdoll.gd").find_pose(self)
	if physical and physical.has_method("react"):physical.react(Vector3(push.x,0,push.y),.24)
	var au:=get_node_or_null("/root/Audio")
	if au and au.has_method("play_event"): au.play_event("party_bump",null,-5.0)

func party_bump(push: Vector2, lift: float):
	# Inflatable contacts change momentum without taking steering away. This is
	# separate from vehicle knockdowns and cannot affect Story or other rounds.
	if not party_stats.get("bounce_bump",false) or parked or party_locked or not push.is_finite() or not is_finite(lift): return
	var motion:=get_node_or_null("BodyMotion")
	if motion: motion._compression_speed=maxf(motion._compression_speed,3.5)
	var physical:=preload("res://party/physical_ragdoll.gd").find_pose(self)
	if physical and physical.has_method("react"):physical.react(Vector3(push.x,clampf(lift,0,4),push.y),.36)
	if not is_multiplayer_authority(): return
	_party_jump_hold=0.0;_party_jump_takeoff=0.0
	push=push.limit_length(12.0)
	_contact_push=(_contact_push+push).limit_length(14.0)
	var horizontal: Vector2=(Vector2(velocity.x,velocity.z)+push).limit_length(24.0)
	_bounce_horizontal=horizontal
	_bounce_air_control=true
	velocity=Vector3(horizontal.x,maxf(velocity.y,clampf(lift,0,8)),horizontal.y)
	if _dive_t>0: _dive_push=(_dive_push+push).limit_length(20.0)

func reset_party_bounce():
	_party_jump_hold = 0.0
	_party_jump_takeoff = 0.0
	_contact_push=Vector2.ZERO;_bounce_horizontal=Vector2.ZERO;_bounce_air_control=false
	_bounce_window=0;_bounce_press_age=99
	_dive_t=0;_dive_floor_time=-1;_dive_jump_buffer=0;_dive_push=Vector2.ZERO
	var pose:=preload("res://party/physical_ragdoll.gd").find_pose(self)
	if pose:
		if pose.has_method("reset_at_owner"):pose.reset_at_owner()
		else:pose.finish()

func dive(push: Vector2):
	if mode != "walk" or parked or knock_t > 0.0 or party_locked or _dive_t > 0.0 or not push.is_finite(): return
	_party_jump_hold=0.0;_party_jump_takeoff=0.0
	stop_trick()
	_dive_t = DIVE_DURATION
	_dive_floor_time = -1.0
	_dive_elapsed = 0.0
	_dive_jump_buffer = 0.0
	_bounce_air_control = false
	_dive_push = (push+Vector2(velocity.x,velocity.z)*.3).limit_length(13.0)
	var old_pose := get_node_or_null("PartyDivePose")
	if old_pose and not old_pose.has_method("activate"): old_pose.finish()
	if is_instance_valid(visual):
		if not party_stats.is_empty():
			preload("res://party/physical_ragdoll.gd").sync(self)
			var pose:=preload("res://party/physical_ragdoll.gd").find_pose(self)
			if pose and pose.has_method("activate"):pose.activate("dive",_dive_push,DIVE_DURATION)
		else:
			var pose := preload("res://party/dive_pose.gd").new()
			pose.name="PartyDivePose"; add_child(pose); pose.begin(visual,_dive_push,DIVE_DURATION)
	if is_multiplayer_authority(): velocity=Vector3(_dive_push.x,maxf(velocity.y,4.2),_dive_push.y)

func _dive_steer(dt: float):
	var axes := Vector2(_iax("move_left", "move_right"), _iax("move_forward", "move_back"))
	var main := get_node_or_null("/root/Main")
	var party := main.get_node_or_null("Party") if main else null
	var has_arena: bool=party and is_instance_valid(party.get("_arena_camera"))
	var overview: bool = has_arena and party._arena_camera.enabled()
	var fps: bool=(indoors or FEEL.first_person()) and not overview
	var arena_scheme:=false
	if has_arena and not fps:
		arena_scheme=overview if get_meta("party_bot",false) else _arena_walk_controls(overview,axes)
	else:
		_arena_walk_held=false;_arena_walk_scheme=false
	if axes.length_squared() < .01 or _dive_push.length_squared() < .01: return
	var target := _dive_push
	if arena_scheme:
		var direction: Vector3 = party._arena_camera.walk_direction(axes) if party else Vector3(axes.x,0,axes.y)
		target = Vector2(direction.x,direction.z)
	elif fps:
		var direction := Basis(Vector3.UP,rotation.y)*Vector3(axes.x,0,axes.y)
		target = Vector2(direction.x,direction.z)
	else:
		# Chase-view steering stays consistent with normal walking. It bends the
		# existing trajectory; holding forward cannot manufacture dive speed.
		target = _dive_push.rotated(axes.x*1.45*dt)
	var angle := clampf(_dive_push.angle_to(target),-1.45*dt,1.45*dt)
	_dive_push = _dive_push.rotated(angle)
	rotation.y = lerp_angle(rotation.y,atan2(-_dive_push.x,-_dive_push.y),1.0-exp(-12.0*dt))

func _finish_dive(hop := false):
	_party_jump_hold=0.0;_party_jump_takeoff=0.0
	_dive_t = 0.0
	_dive_jump_buffer = 0.0
	speed = maxf(0.0,-global_basis.z.dot(Vector3(_dive_push.x,0,_dive_push.y)))
	var pose := get_node_or_null("PartyDivePose")
	if pose: pose.recover(.16)
	if hop:
		velocity.y = sqrt(2.0*GRAVITY*JUMP_H*.72)
		_jump_buf = 0.0; _coyote = 0.0; _jumped = true
		jump_started.emit()

func _dive_drive(dt: float):
	_dive_t=maxf(0,_dive_t-dt)
	_dive_elapsed += dt
	_dive_jump_buffer=maxf(0.0,_dive_jump_buffer-dt)
	if _ijp("jump"):_dive_jump_buffer=.16
	throttle=0; sprinting=false
	_dive_steer(dt)
	var landing := grounded() and velocity.y <= 0.0
	_dive_push=_dive_push.move_toward(Vector2.ZERO,dt*(13.5 if landing else .9))
	var impact_speed := maxf(0.0,-velocity.y)
	velocity=Vector3(_dive_push.x,velocity.y-gravity_acceleration()*dt,_dive_push.y)
	_falls_hole_collision_exception(dt)
	move_and_slide()
	for i in get_slide_collision_count():
		var normal:=get_slide_collision(i).get_normal()
		if normal.y<.55:
			var side:=Vector2(normal.x,normal.z).normalized()
			if _dive_push.dot(side)<0:
				var wall_speed := -_dive_push.dot(side)
				_dive_push=_dive_push.bounce(side)*.45
				var pose:=get_node_or_null("PartyDivePose")
				if pose: pose.impact(normal,wall_speed)
	if grounded() and velocity.y <= 0.0:
		if _dive_floor_time < 0.0:
			_dive_floor_time = 0.0
			_dive_t = minf(_dive_t,DIVE_SLIDE)
			var pose := get_node_or_null("PartyDivePose")
			if pose: pose.impact(Vector3.UP,impact_speed)
			if air_hops_used > 0: air_hops_used = 0; hops_refreshed.emit()
		_dive_floor_time += dt
		velocity.y = 0.0
	speed=0
	if _dive_floor_time >= .10 and grounded() and _dive_jump_buffer>0.0:
		_finish_dive(true)
	elif _dive_t<=0:
		_finish_dive()
	_ride_height(dt)
	_follow_cam(dt)

# Trampoline intent is sampled on the rider's owning device. A press is consumed
# at most once, and the ordinary launch works without pressing anything.
func _movement_intent_tick(dt: float):
	_bounce_press_age = minf(99.0,_bounce_press_age+maxf(0,dt))
	_bounce_window = maxf(0.0,_bounce_window-dt)
	if parked or party_locked or not _trampoline_controls_enabled():
		_bounce_press_age=99.0;_bounce_window=0.0;_bounce_air_control=false
		return
	if _ijp("jump") and not ControllerUI.blocks_gameplay(): _bounce_press_age=0.0

func _trampoline_controls_enabled() -> bool:
	return mode in HOP_MODES and (party_stats.is_empty() or party_stats.get("bounce",false))

func party_bounce_intent() -> bool:
	return is_multiplayer_authority() and _trampoline_controls_enabled() and _bounce_press_age <= .18 and not parked and not party_locked and not ControllerUI.blocks_gameplay()

func _reserve_trampoline_jump() -> bool:
	if not _trampoline_controls_enabled() or velocity.y >= -.1 or not is_inside_tree(): return false
	var depth := clampf(-velocity.y*.18+.18,.35,4.5)
	var query := PhysicsRayQueryParameters3D.create(global_position+Vector3.UP*.10,global_position-Vector3.UP*depth,collision_mask,[get_rid()])
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	return not hit.is_empty() and hit.collider.get_meta("party_trampoline",false) and hit.normal.y > .65

func trampoline_bounce(base_speed: float) -> bool:
	if not is_multiplayer_authority() or parked or party_locked or mode not in HOP_MODES or not is_finite(base_speed) or base_speed<=0.0: return false
	var pumped := party_bounce_intent()
	_bounce_base_speed = clampf(base_speed,0.0,32.0)
	velocity.y = minf(32.0,_bounce_base_speed*(1.13 if pumped else 1.0))
	_bounce_window = 0.0 if pumped else .12
	_bounce_press_age = 99.0
	_bounce_air_control = true
	_bounce_horizontal = Vector2(velocity.x,velocity.z)
	air_hops_used=0;_jump_buf=0.0;_jumped=true;_coyote=0.0;_party_jump_hold=0.0
	if _dive_t > 0: _finish_dive()
	if pumped: bounce_pump_serial+=1
	jump_started.emit();hops_refreshed.emit();trampoline_launched.emit(pumped)
	return pumped

func _pump_trampoline_jump() -> bool:
	if _bounce_window <= 0.0 or not party_bounce_intent(): return false
	# Add just the missing energy, without undoing gravity elapsed since contact.
	var added_energy := pow(_bounce_base_speed*1.13,2)-pow(_bounce_base_speed,2)
	velocity.y=minf(32.0,sqrt(maxf(0,velocity.y*velocity.y+added_energy)))
	_bounce_window=0.0;_bounce_press_age=99.0;bounce_pump_serial+=1
	trampoline_launched.emit(true)
	return true

func _knocked_drive(dt: float):
	knock_t = maxf(0.0, knock_t - dt)
	speed = 0.0
	throttle = 0.0
	_knock_vel = _knock_vel.lerp(Vector2.ZERO, 1.0 - exp(-3.5 * dt))
	var fl := grounded()
	var vy: float = 0.0 if fl else velocity.y - gravity_acceleration() * dt
	velocity = Vector3(_knock_vel.x, vy, _knock_vel.y)
	contact.carry(dt)
	_move_with_curb_step(dt, fl)
	if is_on_floor() and velocity.y < 0:
		velocity.y = 0
	contact.after_move(dt)
	if not contact.over_top:
		_push_out()
		_bus_push()
	_ride_height(dt)
	_follow_cam(dt)

# A Party grab is an effect, never a transfer of movement authority. Only this rider's
# owner moves its CharacterBody; throws keep their ballistic momentum across frames.
func toybox_effect(holder: String, impulse: Vector3, duration: float):
	var had_effect := toybox_holder != "" or _toybox_throw_t > 0
	if toybox_holder == "" and holder != "": _toybox_saved_clip = hold_clip
	if holder == "" and toybox_holder != "": hold_clip = _toybox_saved_clip
	toybox_holder = holder
	_toybox_throw_t = clampf(duration, 0, 1.2)
	_toybox_impulse = impulse.limit_length(20) if impulse.is_finite() else Vector3.ZERO
	if holder != "" or _toybox_throw_t > 0 or had_effect:
		stop_trick()
		for pose_name in ["PartyDivePose", "PartyBonkPose", "PartyBodyPhysics"]:
			var pose := get_node_or_null(pose_name)
			if pose: pose.finish()
		_dive_t = 0; knock_t = 0; speed = 0; throttle = 0
	if holder != "":
		hold_clip = "fly"
		if is_multiplayer_authority(): velocity = Vector3.ZERO
	elif _toybox_throw_t > 0:
		preload("res://party/bonks.gd").flop(self, Vector2(impulse.x, impulse.z), _toybox_throw_t)
		if is_multiplayer_authority(): velocity = _toybox_impulse

func _toybox_drive(dt: float) -> bool:
	if toybox_holder == "" and _toybox_throw_t <= 0: return false
	var party_main := get_node_or_null("/root/Main")
	var party := party_main.get_node_or_null("Party") if party_main else null
	if not party or not party.active() or not party.has_method("toybox"):
		toybox_effect("", Vector3.ZERO, 0)
		return false
	if get_tree().paused or party.state.get("circuit_paused", false): return true
	if toybox_holder != "":
		var helper: Node = party.toybox()
		if _ijp("jump"): helper.request_action(self, "escape")
		var at: Vector3 = helper.holder_anchor(toybox_holder, str(party._id(self)))
		if at.is_finite():
			# Sweeping the real capsule prevents a carried rider from passing through walls.
			var holder: Node = party._riders().get(toybox_holder)
			if is_instance_valid(holder): add_collision_exception_with(holder)
			move_and_collide((at - global_position).limit_length(24 * dt))
			if is_instance_valid(holder): remove_collision_exception_with(holder)
		velocity = Vector3.ZERO; speed = 0; throttle = 0
	else:
		_toybox_throw_t = maxf(0, _toybox_throw_t - dt)
		var horizontal := Vector2(velocity.x, velocity.z).move_toward(Vector2.ZERO, dt * (7.0 if is_on_floor() else .8))
		velocity = Vector3(horizontal.x, maxf(-30, velocity.y - gravity_acceleration() * dt), horizontal.y)
		move_and_slide()
		for index in get_slide_collision_count():
			var normal := get_slide_collision(index).get_normal()
			if normal.y < .55 and velocity.dot(normal) < 0: velocity = velocity.bounce(normal) * .55
		speed = 0; throttle = 0
	_follow_cam(dt)
	return true

# 0 = standing, 1 = lying: fall, stay down, get up
func knock_lie() -> float:
	if knock_t <= 0.0:
		return 0.0
	var t := _knock_duration - knock_t
	return smoothstep(0.0, KNOCK_DOWN, t) * (1.0 - smoothstep(_knock_duration - KNOCK_RISE, _knock_duration, t))

func _post_visual(dt: float):
	if visual == null or mode == "plane":
		return
	var motion:=get_node_or_null("BodyMotion")
	if motion:motion.sync(dt)
	var ride_contact:=get_node_or_null("RideContact")
	if ride_contact==null and mode in ["bike","ebike","cargo_bike","trishaw","bmx","scooter"]:
		ride_contact=preload("res://player/ride_contact.gd").new();ride_contact.name="RideContact";add_child(ride_contact);ride_contact.setup(self)
	if ride_contact:ride_contact.sync()
	preload("res://party/physical_ragdoll.gd").sync(self)
	if knock_t > 0.0 and get_node_or_null("PartyBonkPose"):
		_squash_step(dt)
		return
	if _dive_t > 0.0 and get_node_or_null("PartyDivePose"):
		_squash_step(dt)
		return
	if knock_t > 0.0 or _hop_pulse > 0.0:
		var k := knock_lie()
		if mode == "walk" or mode == "scooter" or mode == "skates":
			visual.rotation.x = deg_to_rad(82.0) * k
		else:
			if knock_t > 0.0:  # b40: a hop pulse alone keeps the rider's lean
				visual.rotation.z = deg_to_rad(78.0) * k * _knock_side  # the bike goes over with the rider
			visual.rotation.x = deg_to_rad(10.0) * k
		if _hop_pulse > 0.0:
			_hop_pulse = maxf(0.0, _hop_pulse - dt)
			visual.rotation.x += -sin(PI * (1.0 - _hop_pulse / 0.35)) * 0.22
		if knock_t > 0.0:
			visual.position.y += 0.1 * k
	_squash_step(dt)

# --- b40 FEEL -------------------------------------------------------------------------------------------------------
const PUFF = preload("res://player/hop_puff.gd")
const CARRY = preload("res://player/carry.gd")  # b52 CARRY
const DUCK_DERBY = preload("res://party/duck_derby.gd")

# Lean into a turn on wheels: the roll a real rider needs for this speed and yaw rate (atan(v w / g)), capped per vehicle
# and eased, from the synced rotation so remote riders lean too. Upright when parked, knocked down or doing air tricks.
func _lean_step(dt: float) -> float:
	var yaw_rate := wrapf(rotation.y - _lean_yaw_last, -PI, PI) / maxf(dt, 1e-4)
	_lean_yaw_last = rotation.y
	var want := 0.0
	if FEEL_ON and LEAN_MAX.has(mode) and not parked and knock_t <= 0.0 and not air_tricks:
		var cap := deg_to_rad(float(LEAN_MAX[mode]) * (1.5 if party_stats.get("racing",false) and not FEEL.reduce_motion() else 1.0))
		want = clampf(atan(speed * clampf(yaw_rate, -4.0, 4.0) / GRAVITY), -cap, cap)
	lean = lerpf(lean, want, 1.0 - exp(-LEAN_RATE * dt))
	return lean

# Local rider only: landing impact (squash, dust, the landed signal) and the speed-line strength.
func _feel_tick(dt: float):
	var g := grounded()
	if not g:
		_fall_vy = velocity.y
	elif not _was_floor:
		var impact := -_fall_vy
		_fall_vy = 0.0
		if impact >= SQUASH_FROM and mode != "plane" and FEEL_ON:
			landed.emit(impact)
			var audio:=get_node_or_null("/root/Audio")
			if audio and audio.has_method("rider_fall"): audio.rider_fall(self,impact)
			if not FEEL.reduce_motion():
				_squash = SQUASH_MAX * clampf((impact - SQUASH_FROM) / 9.0, 0.15, 1.0)
				_squash_t = SQUASH_TIME
			if impact > 7.0:
				PUFF.spawn(self, global_position + Vector3.UP * 0.05, clampf(impact / 14.0, 0.4, 1.0), true)
	_was_floor = g
	var want := 0.0
	if FEEL_ON and sprinting and not FEEL.reduce_motion() and not parked:
		var v := Vector2(velocity.x, velocity.z).length()
		want = clampf((v - (6.0 if mode == "walk" else 10.0)) / 4.0, 0.0, 1.0)
	speed_lines = move_toward(speed_lines, want, dt * (1.5 if want > speed_lines else 2.5))

# Squash on landing, springing back through a small stretch (about the feet: the visual's origin).
func _squash_step(dt: float):
	var physical := preload("res://party/physical_ragdoll.gd").find_pose(self)
	# The jointed body already absorbs a landing. Scaling its muscle targets
	# would change bone lengths and physical bat contacts with motion settings.
	if physical and physical.has_method("bone_world_transform"):
		_squash_t = 0.0
	if _squash_t <= 0.0:
		if visual.scale != Vector3.ONE:
			visual.scale = Vector3.ONE
		return
	_squash_t = maxf(0.0, _squash_t - dt)
	var u := 1.0 - _squash_t / SQUASH_TIME
	var amt := _squash * pow(1.0 - u, 2.0) * cos(u * PI * 1.5)
	visual.scale = Vector3(1.0 + amt * 0.5, 1.0 - amt, 1.0 + amt * 0.5)

func can_select_vehicle() -> bool:
	if party_locked or knock_t > 0.0 or _dive_t > 0.0: return false
	if not party_stats.is_empty() and not party_stats.get("vehicles",false): return false
	if parked or mode == "plane" or house_view:   # no bicycles in her living room, for a guest either
		return false
	var m := get_node_or_null("/root/Main")
	if m:
		var map_ui = m.get("map")
		var menus = m.get("menus")
		var other_menu = m.get("menu")
		var travel_ui = m.get("travel")
		var content_ui = m.get("content")
		if (map_ui and map_ui.visible) or (menus and (menus.pause_ui or menus.title_ui)) or (other_menu and other_menu.visible) or (travel_ui and travel_ui.visible):
			return false
		if content_ui and ((content_ui.talk and content_ui.talk.is_visible_in_tree()) or (content_ui.menu and content_ui.menu.is_visible_in_tree()) or content_ui.photo_cam):
			return false
	var ix := get_node_or_null("/root/Interact")
	if afloat or (ix and coop_index == 0 and ix.glide and ix.glide.active):
		return false
	return true

func vehicle_choices() -> Array:
	var result := []
	for id in ["walk", "bike", "ebike", "cargo_bike", "scooter", "skates", "longboard", "bmx", "trishaw", "jetpack", "plane"]:
		var available: bool=id in allowed or (id=="plane" and free_play and party_stats.is_empty())
		if party_stats.has("selected_vehicle"): available=bool(party_stats.get("vehicles",false)) and id in ["walk",party_stats.selected_vehicle]
		result.append({"id": id, "available": available, "current": id == mode})
	return result

func select_vehicle(id: String) -> bool:
	if not can_select_vehicle() or not MODES.has(id):
		return false
	if party_stats.has("selected_vehicle") and id not in ["walk",party_stats.selected_vehicle]: return false
	if id == "plane":
		if not free_play or not party_stats.is_empty():
			return false
		plane_requested.emit()
		return true
	if id not in allowed and (not party_stats.is_empty() or not OS.is_debug_build()):
		return false
	if mode == "walk" and _points():  # on foot she may face anywhere. The ride stands the way the picture looks, so "forward" stays forward.
		_face(_view_heading())
	mode = id
	return true

const MODE_HOLD := 0.25  # s: longer than a tap
const TAP_AGAIN := 0.9   # s: tapped again so soon, she wants another ride than the one she got

# A tap gets her off the ride, and from her feet back onto the last one, or onto the one somebody has just lent her. Whoever
# keeps tapping goes on through all the rides, and the list (hold) has everything at a glance.
func _tapped_ride() -> String:
	var rides: Array = []
	for choice: Dictionary in vehicle_choices():
		if choice.available and choice.id not in ["walk", "plane"]: rides.append(choice.id)
	_taps = _taps + 1 if _tap_t > 0.0 else 1
	_tap_t = TAP_AGAIN
	if rides.is_empty() or (mode != "walk" and _taps == 1): return "walk"
	if mode == "walk" and _taps <= 2:
		var main := get_node_or_null("/root/Main")
		if not free_play and party_stats.is_empty() and main and main.get("save") is Dictionary and allowed.back() in rides and allowed.back() not in main.save.get("owned", []):
			return allowed.back()  # lent rides stand at the end (main.gd _apply_play)
		return _last_ride if _last_ride in rides else rides[0]
	return (["walk"] + rides)[(rides.find(mode) + 2) % (rides.size() + 1)]

func _mode_input(dt: float):
	var party_main := get_node_or_null("/root/Main")
	var party := party_main.get_node_or_null("Party") if party_main else null
	if mode == "walk" and not party_stats.is_empty() and party and party.active():
		_mode_armed = false
		_mode_hold = 0
		if selector: selector.hide_selector()
		# Y already maps to cycle_mode on every bound pad, including local seats.
		if not parked and not party_locked and knock_t <= 0 and toybox_holder == "" and _toybox_throw_t <= 0 and not get_tree().paused and not ControllerUI.blocks_gameplay() and _ijp("cycle_mode"):
			party.rider_action(self, "dive")
		return
	if not can_select_vehicle():
		_mode_armed = false
		_mode_hold = 0.0
		if selector: selector.hide_selector()
		return
	_tap_t = maxf(0.0, _tap_t - dt)
	if _ijp("cycle_mode"):
		_mode_armed = true
		_mode_hold = 0.0
	if _mode_armed and _ip("cycle_mode"):
		_mode_hold += dt
		if _mode_hold >= MODE_HOLD and selector and not selector.is_open:
			selector.open_selector(vehicle_choices())  # it chooses by itself when the button is let go
	if _mode_armed and _ijr("cycle_mode"):
		var id := _tapped_ride()
		if id != mode: select_vehicle(id)
		_mode_armed = false

const ROLLING = preload("res://player/rolling.gd")
var _board_push_phase := 0.0
var _arena_walk_held := false
var _arena_walk_scheme := false

func _arena_walk_controls(overview: bool, stick: Vector2) -> bool:
	# An automatic camera fallback must not reinterpret a held movement gesture.
	# Choose the new view's controls when the player next releases the stick.
	if stick.length_squared() < .01:
		_arena_walk_held = false
		_arena_walk_scheme = overview
	elif not _arena_walk_held:
		_arena_walk_held = true
		_arena_walk_scheme = overview
	return _arena_walk_scheme

# On foot she walks where the thumb points in the picture (Settings > Comfort > "Walk where I point"; off: the stick turns and
# pushes her, as on wheels). Parties keep their own controls, and in first person there is nobody to turn.
const COMFORT = preload("res://ui/comfort_prefs.gd")
const FOOT_TURN := 10.0   # rad/s at most, about a third of a second to face about
var _behind_t := 0.0      # s: the click of the right stick brings the view round behind her
var afloat := false       # interact/swim.gd moves her, by the same stick
var _thumb := Vector2.ZERO  # the way the left stick points on foot, length 1

func _points() -> bool:
	return mode == "walk" and party_stats.is_empty() and not indoors and not FEEL.first_person() and COMFORT.on("walk_point")

# Heading of the picture she is seen in: her own view, or player 1's while everybody shares one.
func _view_heading() -> float:
	if coop_index > 0 and cam == null:
		var main := get_node_or_null("/root/Main")
		var host: Node3D = main.me() if main else null
		if host: return host.rotation.y + host.cam_yaw
	return rotation.y + cam_yaw

# Turns her without moving the view.
func _face(yaw: float):
	cam_yaw = wrapf(cam_yaw + rotation.y - yaw, -PI, PI)
	rotation.y = wrapf(yaw, -PI, PI)
	_cam_rider_yaw = rotation.y

# The left stick alone, x to the right, y towards her, length 0..1 past a round dead zone. RT also means "forward" and LT "back"
# on wheels; on foot RT is only for running, and without the stick it runs straight ahead.
func _walk_stick() -> Vector2:
	var hurry := _ip("trigger_right")
	var stick := Input.get_vector(_act("move_left"), _act("move_right"), _act("stick_up" if hurry else "move_forward"), _act("stick_down" if _ip("trigger_left") else "move_back"))
	return Vector2(0.0, -1.0) if hurry and stick == Vector2.ZERO else stick

# Returns how much of her pace she may use while she still turns: she looks first, then goes.
func _walk_turn(stick: Vector2, dt: float) -> float:
	_thumb = stick.normalized()
	if stick == Vector2.ZERO: return 0.0
	var off := wrapf(_view_heading() + atan2(-stick.x, -stick.y) - rotation.y, -PI, PI)
	var most := (FOOT_TURN if grounded() and not afloat else FOOT_TURN * .35) * dt  # a jump or a swimmer bends, nobody flips round
	_face(rotation.y + clampf(off * minf(1.0, 16.0 * dt), -most, most))
	return smoothstep(-.25, .75, cos(off))

const STAND_S := .4       # s
var _stand_t := STAND_S
var _bump_t := 0.0        # s against a wall on wheels

static func drive_acceleration(id: String, accel: float, input: float, current: float, target: float) -> float:
	# Wheels coast on release; the rolling step applies slope gravity separately.
	if id in ROLLING.MODES and is_zero_approx(input): return ROLLING.resistance(current, id)
	return accel * (2.0 if absf(target) < absf(current) else 1.0)

func _drive(dt):
	# Eliminated riders keep one harmless mischief action even while normal movement is locked.
	if party_locked and (_ijp("gear") or _ijp("bell") or _ijp("use") or _ijp("interact")):
		var ghost_main := get_node_or_null("/root/Main")
		var ghost_party := ghost_main.get_node_or_null("Party") if ghost_main else null
		if ghost_party and ghost_party.active() and ghost_party.has_method("toybox"):
			ghost_party.toybox().request_action(self, "ghost", -global_basis.z)
	if party_locked:
		_mouse_fire_pending = false
		_mouse_fire_release_pending = false
		_bounce_press_age=99.0;_bounce_window=0.0;_bounce_air_control=false
		velocity = Vector3.ZERO
		speed = 0.0
		if party_stats.get("racing",false): RACE_KART_RIDER.locked(self,dt) # Cup start: throttle timing into GO
		_follow_cam(dt)
		return
	if party_stats.get("duck_derby",false) and DUCK_DERBY.drive(self,dt): return # Duck Derby: this body is the duck (party/duck_derby.gd)
	if ControllerUI.blocks_gameplay():
		_mouse_fire_pending = false
		_mouse_fire_release_pending = false
		_bounce_press_age=99.0;_bounce_window=0.0;_bounce_air_control=false
		velocity = Vector3.ZERO
		speed = 0.0
		return
	if _toybox_drive(dt): return
	_mode_input(dt)
	if selector and selector.is_open:
		velocity = Vector3.ZERO
		speed = 0.0
		return
	var m: Dictionary = MODES[mode]
	var party_main := get_node_or_null("/root/Main")
	var party := party_main.get_node_or_null("Party") if party_main else null
	if party and party.active() and not party_stats.is_empty():
		m = party.drive_config(self, m)
		if _ijp("bell"): party.rider_action(self, "dive" if mode == "walk" else "use")
		if _ijp("use") or _ijp("interact"): party.rider_action(self, "interact")
		if party_fire_pressed(): party.rider_action(self, "use")
		if party.state.get("kind","") == "soccer" and party_fire_released(): party.rider_action(self,"use_release")
		elif party.state.get("kind","") != "soccer": _mouse_fire_release_pending = false
	if mode == "plane":
		_fly(dt)
		return
	var toys := party_main.get_node_or_null("FreePlayToys") if party_main else null
	if toys and toys.active_for(self): m = toys.drive_config(self,m)
	if knock_t > 0.0:
		_knocked_drive(dt)
		return
	if _dive_t > 0.0:
		_dive_drive(dt)
		return
	if _ijp("bell") and mode in ["bike", "ebike", "trishaw", "skates", "bmx", "longboard"]:  # Audio.ring_bell: 0.4 s cooldown, NPCs make way
		var au := get_node_or_null("/root/Audio")
		if au and au.has_method("ring_bell") and au.ring_bell(self) and rumble: rumble.give("bell")
	throttle = _iax("move_back", "move_forward")
	var steer := _iax("move_right", "move_left")
	var fps_walk: bool = mode == "walk" and house_view == null and not get_meta("party_bot",false) and (indoors or FEEL.first_person()) and not (party and party.get("_arena_camera") and party._arena_camera.enabled())
	var fps_direction := Vector3.ZERO
	if fps_walk:
		var axes := Vector2(_iax("move_left","move_right"),-throttle).limit_length()
		fps_direction = Basis(Vector3.UP,rotation.y)*Vector3(axes.x,0,axes.y)
		throttle = axes.length()
		steer = 0.0
	elif house_view:
		var way: Vector3 = house_view.walk_direction(Vector2(_iax("move_left","move_right"),-throttle))
		throttle = way.length()
		steer = 0.0
		if throttle > .05: rotation.y = rotate_toward(rotation.y,atan2(-way.x,-way.z),12.0*dt)
	var arena_walk := false
	if not fps_walk and mode == "walk" and not party_stats.is_empty() and not party_stats.get("stationary", false) and party and is_instance_valid(party.get("_arena_camera")):  # b95: a seated turret gunner's W/A/S/D aim (party/fort_turret.gd steer_local), never a facing snap
		var overview: bool = party._arena_camera.enabled()
		# Bot steering already resolves the active view afresh at each AI tick.
		arena_walk = overview if get_meta("party_bot", false) else _arena_walk_controls(overview, Vector2(steer, -throttle))
	else:
		_arena_walk_held = false
		_arena_walk_scheme = false
	var pointing := not fps_walk and not arena_walk and _points()
	var turned := 1.0
	if pointing:
		var stick := _walk_stick()
		throttle = stick.length()
		steer = 0.0
		turned = _walk_turn(stick, dt)
	# Out and about (parties have their own physics): LT is the brake even while the stick still says forward, a push to the side
	# rolls her round from a standstill, and after braking she stands for a moment before she rolls backwards.
	var wheels: bool = mode in ROLLING.MODES and party_stats.is_empty()
	if wheels:
		if _ip("trigger_left"): throttle = -Input.get_action_strength(_act("trigger_left")) if speed > .05 or not _ip("stick_up") else 0.0
		elif absf(throttle) < .15 and absf(speed) < 2.2 and absf(steer) > .5: throttle = .18
		if throttle > -.05: _stand_t = STAND_S
		elif speed > .05: _stand_t = STAND_S
		elif _stand_t > 0.0:
			_stand_t -= dt
			throttle = 0.0
	if arena_walk:
		var direction: Vector3 = party._arena_camera.walk_direction(Vector2(_iax("move_left", "move_right"), -throttle))
		throttle = direction.length()
		steer = 0.0
		if throttle > 0.01:
			rotation.y = atan2(-direction.x, -direction.z)
	if CAMTUNE_ON:  # b40 CAMTUNE: a curve for the stick (small tilts steer gently); wheels also ease the input
		steer = RACE_HANDLING.stick(steer) if party_stats.get("racing",false) else stick_curve(steer)
		if coop_index > 0 or (not Input.is_physical_key_pressed(KEY_A) and not Input.is_physical_key_pressed(KEY_D) and not Input.is_physical_key_pressed(KEY_LEFT) and not Input.is_physical_key_pressed(KEY_RIGHT)):
			if party_stats.get("racing",false): steer = RACE_HANDLING.sensitivity(steer, 1.0 if get_meta("party_bot",false) else FEEL.turn_sensitivity()) # Cup: shapes the stick, keeps full lock
			else: steer *= FEEL.turn_sensitivity()
		if mode != "walk" and mode != "jetpack" and not party_stats.get("racing",false): # Cup: the kart owns its steer ramp
			_steer_s = move_toward(_steer_s, steer, STEER_EASE * dt)
			steer = _steer_s
	if river_ride and mode in ROLLING.CYCLES:
		var pace: Vector2 = river_ride.pedal(throttle,steer,dt)
		throttle = pace.x
		steer = pace.y
		_trail_steering.reset()
	elif free_play and mode in ROLLING.CYCLES and not indoors and party_stats.is_empty() and multiplayer.multiplayer_peer is OfflineMultiplayerPeer:
		var trail := _trail_steering.pedal(party_main,self,throttle,steer,dt)
		throttle = trail.x
		steer = trail.y
	else:
		_trail_steering.reset()
	var race_guided := false
	if party_stats.get("racing",false):
		var assist := get_node_or_null("PartyRaceJetpack")
		if assist:
			var guided: Dictionary = assist.controls(m,throttle,steer,dt)
			if not guided.is_empty():
				m=guided.drive; throttle=guided.throttle; steer=guided.steer
				race_guided=bool(guided.get("guided",false))
		var victory: Dictionary = preload("res://party/racing_finish.gd").autopilot(self,m,throttle,steer,dt) # Cup finishers cruise a victory lap
		if not victory.is_empty():
			m=victory.drive; throttle=victory.throttle; steer=victory.steer; race_guided=true
	# world-content round (Bennett: "Shift = sprint on the bike too"): on foot and on wheels (bike, ebike, skates,
	# trishaw) Shift / L3 gives extra speed while stamina lasts; wheels drain it a little slower
	var ready := sprint_ready()
	var sprint_input := _sprint_input(dt)  # update the toggle latch even while exhaustion blocks sprinting
	sprinting = ready and mode in SPRINT_MODES and sprint_input and throttle > 0.1 and (stamina > 0.0 or free_play_boost())
	var match_loadout := not party_stats.is_empty()
	var endurance: float = (1.0 if match_loadout else gear_walk_endurance) if mode == "walk" else .75 * (1.0 if match_loadout else gear_endurance)
	var recovery: float = 1.0 if match_loadout else regen_mult * gear_regen
	var capacity: int = 1 if match_loadout else maxi(1,stamina_rings)
	var drain: float = STAMINA_DRAIN * endurance * (0.0 if free_play_boost() or party_stats.get("racing",false) else 1.0) # Cup: the kart has its own sprint meter
	stamina = clampf(stamina + (-drain if sprinting else STAMINA_REGEN * recovery) * dt / capacity, 0.0, 1.0)
	# Party supplies balanced ride stats, but sprint is still a real input ability.
	# Exploration equipment bonuses stay outside matches; rocket sweeps stay bounded.
	var top: float = m.speed * (1.0 if party_stats.get("racing",false) else sprint_mult(mode, sprinting)) * (1.0 if not party_stats.is_empty() else speed_mult * gear_speed)
	if sprinting and party_stats.is_empty(): top *= rabbit_sprint_speed
	if not party_stats.is_empty(): top = minf(top, 38.0)
	var target: float = throttle * top * (1.0 if throttle >= 0 else 0.3) * turned
	var floor := grounded()
	# Airborne riders carry launch momentum through sprint release or exhausted stamina.
	if party_stats.get("racing",false): # Cup ride: slip, sprint meter, start turbo; turns rotation.y itself
		RACE_KART_RIDER.drive(self, throttle, steer, top, m.accel, floor, sprint_input and not race_guided, dt)
	elif wheels and mode in ROLLING.WEIGHT and not air_tricks:  # the trick park's ramps were built for the quick start of step()
		speed = ROLLING.ride(speed, throttle, top * _trail_steering.draft, float(m.accel) / float(MODES[mode].accel) * (1.4 if sprinting else 1.0), get_floor_normal() if is_on_floor() else Vector3.UP, -global_basis.z, dt, mode, floor)
	elif floor and mode in ROLLING.MODES:
		if wheels and absf(throttle) < .05 and absf(speed) < .05: speed = 0.0  # a foot on the ground, on any hill
		else: speed = ROLLING.step(speed, throttle, top, m.accel, get_floor_normal() if is_on_floor() else Vector3.UP, -global_basis.z, dt, mode)
	elif floor or mode == "jetpack" or absf(target) > absf(speed) or bool(party_stats.get("bounce_bump", false)):
		speed = move_toward(speed, target, drive_acceleration(mode, m.accel, throttle, speed, target) * dt)
	elif pointing and (throttle < .3 or turned < .3):  # in the air on foot: letting go, or pulling back, shortens the jump
		speed = move_toward(speed, target, 9.0 * dt)
	if air_tricks and not floor and not arena_walk:  # trick park (content/mission_arena.gd): steering in the air spins the rider, not the line
		air_spin += deg_to_rad(AIR_SPIN_RATE) * steer * dt
	else:
		if party_stats.get("racing",false):
			pass # the Cup kart step above already turned the heading
		else:
			rotation.y += deg_to_rad(m.turn) * steer * dt * (1.0 if mode == "walk" else (0.7 if mode == "jetpack" else clampf(absf(speed) / 2.0, 0.0, 1.0) * steer_speed_k(speed)))
	var vy: float = velocity.y - gravity_acceleration() * dt
	# b40: coyote time (Jump just after running off an edge is still a ground jump) and a jump buffer (Jump pressed just
	# before touchdown, with no ear hop left, jumps on landing). Not on the jetpack, where Space is the thruster.
	var jump_pressed := _ijp("jump") and not indoors and not bool(party_stats.get("stationary",false)) and not race_guided
	if jump_pressed and _pump_trampoline_jump():
		vy = velocity.y-gravity_acceleration()*dt
		jump_pressed = false
	elif jump_pressed and _reserve_trampoline_jump():
		# Landing on the marked membrane owns this press. On other surfaces the
		# normal air hop/coyote/buffer path below is unchanged.
		jump_pressed = false
		_jump_buf = 0.0
	if indoors or race_guided or bool(party_stats.get("stationary",false)): _jump_buf = 0.0
	var feel_jump: bool = FEEL_ON and mode != "jetpack"
	if floor:
		_coyote = COYOTE
		_jumped = false
	else:
		_coyote = maxf(0.0, _coyote - dt)
	_jump_buf = maxf(0.0, _jump_buf - dt)
	var ground_jump := false
	if jump_pressed or (floor and _jump_buf > 0.0 and feel_jump):
		ground_jump = floor or (feel_jump and _coyote > 0.0 and not _jumped and velocity.y <= 0.5)
	if ground_jump:
		vy = sqrt(2.0 * GRAVITY * (JUMP_H if mode in ["walk", "jetpack"] else HOP_H) * (clampf(float(party_stats.get("hop_scale",1.0)),.5,2.5) if not party_stats.is_empty() else gear_jump))
		_jumped = true
		_coyote = 0.0
		_jump_buf = 0.0
		if mode != "jetpack":
			_party_jump_hold = .30
			_party_jump_takeoff = vy
		jump_started.emit()
	if floor:
		if air_hops_used > 0:
			air_hops_used = 0
			hops_refreshed.emit()
	elif ground_jump:
		pass
	elif feel_jump and jump_pressed and not (mode in HOP_MODES and air_hops_used < air_hops_max):
		_jump_buf = JUMP_BUFFER
	elif mode in HOP_MODES and air_hops_used < air_hops_max and jump_pressed:
		air_hops_used += 1
		var v_hop := sqrt(2.0 * GRAVITY * hop_height(air_hops_used, clampf(float(party_stats.get("hop_scale",1.0)),.5,2.5) if not party_stats.is_empty() else gear_jump, JUMP_H if mode == "walk" else WHEEL_HOP_H))
		vy = sqrt(vy * vy + v_hop * v_hop) if vy > 0.0 else v_hop
		if mode == "walk":
			if rider_anim and rider_anim.has_animation("jump"):  # every hop kicks off again
				rider_anim.stop()
				rider_anim.play("jump", 0.05)
		else:
			_hop_pulse = 0.35  # a little nose-up pop on the wheels (_post_visual)
		if FEEL_ON: PUFF.spawn(self, global_position + Vector3.UP * 0.15, 1.0 - 0.04 * air_hops_used)
		if mode != "jetpack":
			_party_jump_hold = .30
			_party_jump_takeoff = vy
		air_hopped.emit(air_hops_used)
		jump_started.emit()
	# Only an intentional ground/air jump owns hold control. Automatic trampoline
	# launches and ragdoll recovery retain their full physical impulse.
	if _party_jump_hold > 0.0:
		if mode == "jetpack" or vy <= 0.0:
			_party_jump_hold = 0.0
		elif not _ip("jump"):
			var held := .30 - _party_jump_hold
			vy = minf(vy, _party_jump_takeoff * lerpf(.38, 1.0, clampf(held/.30,0.0,1.0)))
			_party_jump_hold = 0.0
		else:
			_party_jump_hold = maxf(0.0,_party_jump_hold-dt)
	var push := Vector3.ZERO
	if mode == "jetpack":
		jet_strafe = lerpf(jet_strafe, -steer * m.speed, 1.0 - exp(-5.0 * dt))
		var thrusting: bool = _ip("jump") and (fuel > 0.0 or free_play) and not (floor and _ijp("jump"))
		# Playtest rules: Space = power (climb). Forward input (W / stick forward) leans the rider into the jetpack and holds
		# altitude (level flight). No forward and no climb input = no hover: gravity applies and the rider falls / lands.
		# Shift / Ctrl / C (sprint, jet_down) makes a controlled descent. Pitch comes only from forward input, never from climbing.
		var can_fly: bool = fuel > 0.0 or free_play
		var forward_input: bool = throttle > 0.1 and can_fly and not floor
		_jet_push = move_toward(_jet_push, JET_FWD if forward_input else 0.0, m.accel * dt)
		# Shift (the sprint key) descends in the air, same rate as Ctrl / B / LT (jet_down); Space still wins. RT is "sprint" too, but
		# there it only leans into the flight.
		var descend: bool = ((_ip("sprint") and not _ip("trigger_right")) or _ip("jet_down")) and not floor
		if thrusting:
			vy = move_toward(velocity.y, JET_CLIMB * (0.75 if is_instance_valid(carrying) else 1.0), JET_ACCEL * dt)  # b52 CARRY: a passenger slows the climb
			if not free_play:
				var burn := gear_fuel if party_stats.is_empty() else 1.0
				if vy > 0.0 and party_stats.is_empty(): burn *= gear_climb_fuel
				fuel = maxf(0.0, fuel - JET_BURN * burn * dt)
		elif floor:
			fuel = minf(1.0, fuel + JET_REFUEL * dt)
		elif descend and can_fly:
			vy = move_toward(velocity.y, -JET_DESCEND, JET_ACCEL * dt)
		elif forward_input:
			vy = move_toward(velocity.y, 0.0, JET_ACCEL * dt)  # level flight while moving forward
			if not free_play:
				fuel = maxf(0.0, fuel - JET_HOVER_BURN * (gear_fuel if party_stats.is_empty() else 1.0) * dt)
		if party_stats.get("flight_float",false) and not thrusting and not descend:
			vy=move_toward(velocity.y,0.0,JET_ACCEL*dt)
		jet_fire = 1.0 if thrusting else (0.0 if floor else (0.4 if forward_input else (0.22 if descend and can_fly else (0.12 if can_fly else 0.0))))  # b52 JETFX
		push = transform.basis.x * jet_strafe - transform.basis.z * _jet_push
	else:
		jet_strafe = 0.0
		_jet_push = 0.0
	var move_from: Vector3 = global_position
	if _dive_t > 0.0:
		_dive_t = maxf(0.0, _dive_t - dt)
		push += Vector3(_dive_push.x, 0, _dive_push.y) * smoothstep(0.0, .18, _dive_t)
	_contact_push=_contact_push.lerp(Vector2.ZERO,1.0-exp(-(3.0 if party_stats.get("bounce_bump",false) else 5.0)*dt))
	push+=Vector3(_contact_push.x,0,_contact_push.y)
	velocity = (fps_direction.normalized()*speed if fps_walk else -transform.basis.z*speed) + push + Vector3.UP * vy
	var race_planar := Vector2.INF
	if race_kart != null and party_stats.get("racing",false): # Cup: heading and velocity are separate (slip)
		race_planar = race_kart.planar
		velocity = Vector3(race_planar.x, 0.0, race_planar.y) + push + Vector3.UP * vy
	if _bounce_air_control and _trampoline_controls_enabled():
		if floor and vy <= .0:
			_bounce_air_control=false
		else:
			_bounce_horizontal=_bounce_horizontal.move_toward(Vector2(velocity.x,velocity.z),dt*clampf(float(party_stats.get("bounce_steer_accel",17.0)),17.0,30.0))
			velocity.x=_bounce_horizontal.x;velocity.z=_bounce_horizontal.y
	_falls_hole_collision_exception(dt)
	contact.carry(dt)
	var before := Vector2(global_position.x, global_position.z)
	_move_with_curb_step(dt, floor)
	if wheels: _wall_bump(before.distance_to(Vector2(global_position.x, global_position.z)) / maxf(dt, .001), dt)
	if is_on_floor() and velocity.y < 0:
		velocity.y = 0
	if race_planar.is_finite(): RACE_KART_RIDER.after_move(self, race_planar, Vector2(push.x, push.z)) # Cup fence scrape
	contact.after_move(dt)
	if not contact.over_top:
		_push_out()
		_bus_push()
	if knock_t > 0.0:
		_ride_height(dt)
		_follow_cam(dt)
		return
	# Recover only a rider who keeps asking to move but makes almost no ground
	# progress. Standing still, waiting at a stop, or pausing never arms it.
	var moved_mps: float = Vector2(global_position.x - move_from.x, global_position.z - move_from.z).length() / maxf(dt, 0.001)
	if not party_stats.get("racing",false) and not indoors and mode != "jetpack" and absf(throttle) > 0.35 and absf(speed) > 0.5 and grounded() and moved_mps < maxf(0.15, absf(speed) * 0.08):
		_blocked_move_s += dt
	else:
		_blocked_move_s = 0.0
	# b47 GEOMETRY: a rider wedged between colliders off the ground (hung on a ledge, a gap between two buildings): not on
	# a floor, not jetting or flying, not swimming or gliding, and neither falling nor moving for 1.5 s.
	if not party_stats.get("racing",false) and not indoors and mode not in ["jetpack", "plane"] and not grounded() and absf(global_position.y - move_from.y) < 0.002 \
			and Vector2(global_position.x - move_from.x, global_position.z - move_from.z).length() < 0.004 and not _ix_air_mode():
		_hung_s += dt
	else:
		_hung_s = 0.0
	# Falling below the ground (inside a house or between two things there may be no floor): set her down beside it.
	if not party_stats.get("racing",false) and not indoors and mode != "plane" and velocity.y < -6.0 and not grounded() and not _ix_air_mode() and _sunk():
		_hung_s = 9.0
	if not party_stats.get("racing",false) and (_blocked_move_s >= (5.0 if mode == "walk" else 2.0) or _hung_s >= 1.5):  # leaning on a tree or a fence is no emergency
		var hung := _hung_s >= 1.5
		_blocked_move_s = 0.0
		_hung_s = 0.0
		var main := get_node_or_null("/root/Main")
		if main and main.has_method("recover_stuck"):
			if not (main.recover_stuck(self) if coop_index > 0 else main.recover_stuck()) and hung:
				_hung_s = -8.0  # nowhere clear to go yet (the ground still streaming in): try again later, quietly
	_ride_height(dt)
	_follow_cam(dt)

# A wall takes the way off a ride: without this she would shoot away at full speed as soon as she has turned aside. Three
# ticks, so that the seam between two walls is no wall, and a rest of speed, so that she can still turn on it.
func _wall_bump(real: float, dt: float):
	_bump_t = _bump_t + dt if speed > 2.2 and real < speed * .5 and is_on_wall() else 0.0
	if _bump_t < .045: return
	_bump_t = 0.0
	wall_hit.emit(speed)
	speed = maxf(real, 2.2)

# CharacterBody3D treats a vertical curb face as a wall. World-content round (Bennett: "only bikes pop curbs"): every ground
# mode steps over the compact world's 12-18 cm sidewalk lips (feet 0.35 m, wheels 0.25 m): retry blocked horizontal travel
# from a raised pose, then settle onto the top. A short coyote window keeps it working across a one-frame floor loss, and
# the jetpack skimming the ground slides up edges too. _step_smooth eases the visual so the body's snap is not a pop.
func _step_height() -> float:
	return STEP_FOOT if mode in ["walk", "jetpack"] else STEP_WHEEL

# True while she falls under everything one could stand on here: more than 3 m below both the ground and the trail under a bridge.
func _sunk() -> bool:
	var w := _world_node()
	if w == null or not w.has_method("ground_y"): return false
	var at := Vector2(global_position.x, global_position.z)
	var low := minf(w.ground_y(at), w.ground_y(at, true))
	if not is_finite(low) or global_position.y > low - 3.0: return false
	global_position.y = low + 0.3  # recover_stuck looks for clear ground near her own height
	return true

func _world_node() -> Node:
	return get_parent().get_parent().get_node_or_null("World") if get_parent() and get_parent().get_parent() else null

func _height_above_ground() -> float:
	var w := _world_node()
	if w and w.has_method("surface_y"):
		return global_position.y - w.surface_y(Vector2(global_position.x, global_position.z))
	return 0.0

var _floor_grace := 0.0
var _step_smooth := 0.0
func _move_with_curb_step(dt: float, was_on_floor: bool) -> void:
	var start := global_transform
	var horizontal := Vector3(velocity.x, 0.0, velocity.z) * dt
	var rising: bool = velocity.y > 1.5
	_floor_grace = STEP_COYOTE if was_on_floor else maxf(0.0, _floor_grace - dt)
	var grounded: bool = _floor_grace > 0.0
	if mode == "jetpack" and not grounded and not rising:
		grounded = _height_above_ground() < 0.5  # skimming just over the pavement
	move_and_slide()
	if not grounded or rising or get_slide_collision_count() == 0:
		return
	if horizontal.length_squared() < 0.0001:
		return
	var wall_hit := false
	for i in get_slide_collision_count():
		var normal: Vector3 = get_slide_collision(i).get_normal()
		if normal.dot(horizontal.normalized()) < -0.15 and normal.y < 0.9:
			wall_hit = true
			break
	if not wall_hit:
		return
	var h := _step_height()
	var after := global_transform
	global_transform = start
	var raised := start
	raised.origin += Vector3.UP * h
	# The capsule's initial sweep would hit the curb side before it clears the top; probe the
	# horizontal path from the raised pose instead. Taller walls still block this probe.
	if test_move(raised, horizontal):
		global_transform = after  # too tall: keep the normal slide result
		return
	global_transform = raised
	move_and_collide(horizontal)
	move_and_collide(Vector3.DOWN * (h + 0.05))
	velocity.y = 0.0
	_step_smooth = clampf(_step_smooth - (global_position.y - start.origin.y), -h, 0.0)

# World-content round ("bike wheels sink into the ground"): the trail / street / walk ribbons are drawn 12-20 cm over the
# terrain collider the body stands on; on the ground the visual (rider, vehicle, wheels) rides on the ribbon's top
# (world_builder.lift_at), eased so a kerb is a small step, not a pop. Off the terrain (a deck, a floor) no lift.
# World-content round ("collision with NPCs and cars broken"): crowd agents, cars, the trolley and the Bike Taxis have no
# physics bodies (they are hundreds of streamed visuals); Crowd.push_out gives the overlap of the rider's circle with
# each (agents a soft circle, vehicles their footprint box) and the rider is moved out of it: walking into a person or
# a parked car stops you at its surface, a moving car shoves you aside; speed into the obstacle is cut.
func _push_out():
	var cr := get_node_or_null("/root/Crowd")
	if cr == null or not cr.has_method("push_out") or mode == "plane" or party_stats.get("racing",false):
		return
	# Each obstacle checks its actual world height, including over/underpasses.
	var r: float = 0.35 if mode in ["walk", "jetpack"] else (0.8 if mode == "trishaw" else 0.5)
	var c: Vector2 = cr.push_out(Vector2(global_position.x, global_position.z), r, global_position.y)
	if c == Vector2.ZERO:
		return
	global_position += Vector3(c.x, 0.0, c.y)
	var fwd := -global_transform.basis.z
	if Vector2(fwd.x, fwd.z).dot(c.normalized()) < -0.3 and speed > 0.0:  # moving into it
		speed = _pressed_pace()
	elif Vector2(fwd.x, fwd.z).dot(c.normalized()) > 0.3 and speed < 0.0:
		speed = maxf(speed, -0.6)

# What is left of her pace while she presses against somebody. On wheels she rolls on past at walking pace, she does not stand
# there until they have gone.
func _pressed_pace() -> float:
	if mode in ROLLING.MODES and party_stats.is_empty(): return minf(speed, lerpf(speed, 2.5, .2))
	return minf(speed, 0.6)

# Build 3 (Bennett: "add collision from player to bus"): the Greenlink buses are content.gd visuals with no body, so like
# the crowd's cars they push the rider out of their 2.6 x 12 m footprint (content.bus_footprints). Skipped aboard a bus.
const BUS_TOP := 3.4  # m above ground: feet higher than this clear a bus roof
# The push that takes a circle out of an oriented box (Crowd._box_out's maths; yaw: rotation.y, forward = local -Z).
static func _bus_box_out(p: Vector2, r: float, c: Vector2, yaw: float, half: Vector2) -> Vector2:
	var fw := Vector2(-sin(yaw), -cos(yaw))
	var rt := Vector2(-fw.y, fw.x)
	var d := p - c
	var l := Vector2(d.dot(rt), d.dot(fw))
	var q := Vector2(clampf(l.x, -half.x, half.x), clampf(l.y, -half.y, half.y))
	var e := l - q
	if e.length_squared() > 1e-8:
		var L := e.length()
		return (rt * e.x + fw * e.y) / L * (r - L) if L < r else Vector2.ZERO
	var px := half.x - absf(l.x) + r  # centre inside the box: out through the nearest side
	var py := half.y - absf(l.y) + r
	return rt * signf(l.x if l.x != 0.0 else 1.0) * px if px < py else fw * signf(l.y if l.y != 0.0 else 1.0) * py

func _bus_push():
	if mode == "plane" or party_stats.get("racing",false):
		return
	var m := get_node_or_null("/root/Main")
	var ct = m.get("content") if m else null
	if ct == null or ct.riding != null or not ct.has_method("bus_footprints"):
		return
	var here := Vector2(global_position.x, global_position.z)
	var r: float = 0.35 if mode in ["walk", "jetpack"] else (0.8 if mode == "trishaw" else 0.5)
	var out := Vector2.ZERO
	for f: Array in ct.bus_footprints(here, r):
		if not preload("res://player/vehicle_contact.gd").overlaps_height(global_position.y, f[3], BUS_TOP): continue
		out += _bus_box_out(here + out, r, f[0], f[1], f[2])
	if out == Vector2.ZERO:
		return
	global_position += Vector3(out.x, 0.0, out.y)
	var fwd := -global_transform.basis.z
	if Vector2(fwd.x, fwd.z).dot(out.normalized()) < -0.3 and speed > 0.0:
		speed = _pressed_pace()
	elif Vector2(fwd.x, fwd.z).dot(out.normalized()) > 0.3 and speed < 0.0:
		speed = maxf(speed, -0.6)

# Freeze on the support surface, clearing hop and kerb offsets before dialogue.
func ground_for_conversation():
	var m := get_node_or_null("/root/Main")
	if m == null: return
	var support: Vector3 = m.ground(Vector2(global_position.x, global_position.z), false, true, global_position.y)
	if support.is_finite(): global_position = support
	velocity = Vector3.ZERO
	speed = 0.0
	throttle = 0.0
	stop_trick()
	ground_lift = 0.0
	_step_smooth = 0.0
	_hop_pulse = 0.0
	if visual: visual.position.y = 0.0
	reset_physics_interpolation()

var ground_lift := 0.0
func _ride_height(dt: float):
	if visual == null:
		return
	var want := 0.0
	var w: Node = _world_node()
	if w and w.has_method("lift_at") and is_on_floor() and mode != "plane":
		var xz := Vector2(global_position.x, global_position.z)
		if absf(global_position.y - w.surface_y(xz)) < 0.12:
			want = w.lift_at(xz)
	ground_lift = move_toward(ground_lift, want, dt * 1.5)
	_step_smooth = move_toward(_step_smooth, 0.0, dt * 1.5)
	visual.position.y = ground_lift + _step_smooth

func first_person_mouse_look() -> bool:
	return (indoors or (FEEL.first_person() and mode != "plane")) and not parked \
		and is_multiplayer_authority() and coop_index == 0 and cam != null \
		and get_viewport().get_camera_3d() == cam

func _unhandled_input(e: InputEvent):
	if not e is InputEventMouse or not is_multiplayer_authority() or coop_index > 0:  # b48: the mouse and touch look belong to player 1
		return
	if parked or get_tree().paused or ControllerUI.blocks_gameplay(): return
	if e is InputEventMouseButton and e.button_index==MOUSE_BUTTON_LEFT and e.device!=InputEvent.DEVICE_ID_EMULATION:
		var main := get_node_or_null("/root/Main")
		var party := main.get_node_or_null("Party") if main else null
		var toys := main.get_node_or_null("FreePlayToys") if main else null
		if (party and party.active()) or (toys and toys.active_for(self)):
			if e.pressed:
				_mouse_fire_pending = true
				_mouse_fire_tick = Engine.get_physics_frames()
			else:
				_mouse_fire_release_pending = true
				_mouse_fire_release_tick = Engine.get_physics_frames()
			get_viewport().set_input_as_handled()
	# First person follows the mouse continuously. Third person retains right-drag.
	# Touch look has its own path; ignoring emulated mouse avoids applying it twice.
	if e is InputEventMouseMotion and e.device != InputEvent.DEVICE_ID_EMULATION \
		and (first_person_mouse_look() or (e.button_mask & MOUSE_BUTTON_MASK_RIGHT)):
		_mouse_look += e.screen_relative if e.screen_relative != Vector2.ZERO else e.relative

# `off` (legacy callers: glide, swim) only sets the orbit distance; the rig is the same everywhere.
# b38: tree crowns have no colliders, so the spring arm cannot see them: walk the arm in (down to CANOPY_MIN_ARM) until the
# lens is outside every crown and no crown sits between lens and rider. Eased: in at 7 m/s, back out at 3 m/s; in the open the cap
# is the plain arm and nothing changes.
const CANOPY_CAM = preload("res://camera/canopy.gd")
const CANOPY_MIN_ARM := 1.8
var _canopy_cap := -1.0
func _canopy_arm(pivot: Vector3, dir: Vector3, arm: float, dt: float) -> float:
	if CAMTUNE_ON: return _canopy_arm_calm(pivot, dir, arm, dt)
	var wn = CANOPY_CAM.world()
	if wn == null or not wn.has_method("trees_near") or wn.tree_spots.is_empty() or mode == "plane" or arm <= CANOPY_MIN_ARM \
			or (FEEL_ON and CANOPY_CAM.in_crown(global_position + Vector3.UP * CANOPY_HEAD, wn)):  # b40: the head is "in" a crown: pulling in cannot help
		_canopy_cap = -1.0
		return arm
	var a := arm
	var guard := 0
	while a > CANOPY_MIN_ARM and guard < 12 and (CANOPY_CAM.is_in_canopy(pivot + dir * a, wn) or CANOPY_CAM.occluded_by_canopy(pivot + dir * a, pivot + dir * 0.6, wn)):
		a = maxf(CANOPY_MIN_ARM, a - 0.5)
		guard += 1
	if _canopy_cap < 0.0 or _cam_fresh:
		_canopy_cap = a
	elif a < _canopy_cap:
		_canopy_cap = maxf(a, _canopy_cap - 7.0 * dt)
	else:
		_canopy_cap = minf(a, _canopy_cap + 3.0 * dt)
	return minf(arm, _canopy_cap)

# b40 FEEL: under trees, first drop the view a little (up to CANOPY_DIP) so the lens slips under the crowns instead of
# walking the arm in to a cramped 1.8 m; the arm shortening above is the fallback. Decided at 10 Hz, eased (~17 deg/s).
const CANOPY_DIP := 0.42   # rad (24 deg) at most (b40 FEEL 0.28; MOVE: low crepe myrtle crowns over the Falls bank walks)
const CANOPY_DIP_FLOOR := -0.17  # b40 MOVE (FEEL -0.035): the lens may drop to head height under a low crown (-10 deg at the
                                 # 1.8 m arm is still ~2 m above the path), never lower
const CANOPY_DIP_IN := 1.5  # rad/s
const CANOPY_DUCK := 0.85   # m the cam pivot may drop under a crown just over the head (pivot 2.35 -> 1.5 m, eye level)
var _canopy_duck := 0.0
var _canopy_duck_want := 0.0
const CANOPY_HEAD := 1.6    # b40 MOVE: "in a crown" means the rider's head, not the cam pivot 2.35 m up (a low crown over the
                            # path holds the pivot but the lens can still dip under it)
var _canopy_dip := 0.0
var _canopy_dip_want := 0.0
var _canopy_dip_t := 0.0
func _canopy_blocked(wn: Node, pivot: Vector3, heading: float, pitch: float) -> bool:
	var d := Basis(Vector3.UP, heading) * Vector3(0.0, sin(pitch), cos(pitch))
	var lens := pivot + d * _cam_dist
	if CANOPY_CAM.is_in_canopy(lens, wn) or CANOPY_CAM.occluded_by_canopy(lens, pivot + d * 0.6, wn): return true
	# b40 MOVE: look 0.9 s ahead too, so the tilt has begun before the lens reaches a crown (tight bank curves)
	var ahead := Vector3(velocity.x, 0.0, velocity.z).limit_length(8.0) * 0.9
	return ahead.length_squared() > 0.25 and CANOPY_CAM.is_in_canopy(lens + ahead, wn)

func _canopy_dip_step(pivot: Vector3, heading: float, pitch: float, dt: float) -> float:
	if CAMTUNE_ON:  # b40 CAMTUNE: no dip and no duck; the canopy shader clears the crowns instead (_canopy_arm_calm)
		_canopy_dip_want = 0.0
		_canopy_duck_want = 0.0
		_canopy_dip = 0.0 if _cam_fresh else move_toward(_canopy_dip, 0.0, dt * 0.3)
		_canopy_duck = 0.0 if _cam_fresh else move_toward(_canopy_duck, 0.0, dt * 0.5)
		return _canopy_dip
	_canopy_dip_t -= dt
	if _canopy_dip_t <= 0.0 or _cam_fresh:
		_canopy_dip_t = 0.1
		_canopy_dip_want = 0.0
		_canopy_duck_want = 0.0
		var wn = CANOPY_CAM.world()
		if FEEL_ON and mode != "plane" and wn != null and wn.has_method("trees_near") and not wn.tree_spots.is_empty() \
				and not CANOPY_CAM.in_crown(global_position + Vector3.UP * CANOPY_HEAD, wn) and _canopy_blocked(wn, pivot, heading, pitch):
			_canopy_dip_want = maxf(0.0, pitch - maxf(pitch - CANOPY_DIP, CANOPY_DIP_FLOOR))
			var cleared := false
			for k in [1, 2, 3]:
				var pp := maxf(pitch - CANOPY_DIP * k / 4.0, CANOPY_DIP_FLOOR)
				if not _canopy_blocked(wn, pivot, heading, pp):
					_canopy_dip_want = maxf(0.0, pitch - pp)
					cleared = true
					break
			# b40 MOVE: a crown hanging just over the rider's head (crepe myrtles beside the Falls bank walks): the full dip
			# can't clear it, so the pivot ducks too (up to CANOPY_DUCK), bringing the lens under the leaves at head height
			if not cleared and _canopy_blocked(wn, pivot, heading, pitch - _canopy_dip_want):
				_canopy_duck_want = CANOPY_DUCK
		if _canopy_dip_want <= 0.0: _canopy_duck_want = 0.0
		if _cam_fresh:
			_canopy_dip = _canopy_dip_want
			_canopy_duck = _canopy_duck_want
	_canopy_duck = move_toward(_canopy_duck, _canopy_duck_want, dt * (4.0 if _canopy_duck_want > _canopy_duck else 0.5))
	# b40 MOVE: tilt down quickly (1.5 rad/s: the full dip in ~0.3 s, before a tight bank curve swings the lens into a
	# crown), back up gently (0.3 rad/s)
	_canopy_dip = move_toward(_canopy_dip, _canopy_dip_want, dt * (CANOPY_DIP_IN if _canopy_dip_want > _canopy_dip else 0.3))
	return _canopy_dip

# b40 CAMTUNE (playtester: "the camera dipping low under trees is disorienting"). The camera keeps its normal height,
# pitch and distance under trees. world/canopy.gdshader shrinks the leaf blobs within CANOPY clear_near of the lens and
# along the sight line to the rider (camera/canopy.gd set_clearance, kept in step with the arm here at 10 Hz). Only when
# the lens itself sits inside a crown's body does the arm come in, gently (1.2 m/s in, 1 m/s out) and by at most
# CANOPY_PULL (never under CANOPY_PULL_MIN). The spring arm against buildings and bridges is unchanged.
const CANOPY_PULL := 0.25       # at most 25 % shorter
const CANOPY_PULL_MIN := 3.5    # m
var _canopy_calm_t := 0.0
var _canopy_calm_want := -1.0
func _canopy_arm_calm(pivot: Vector3, dir: Vector3, arm: float, dt: float) -> float:
	_canopy_calm_t -= dt
	if _canopy_calm_t <= 0.0 or _cam_fresh:
		_canopy_calm_t = 0.1
		var vc := get_viewport().get_camera_3d() if is_inside_tree() else null
		if coop_index == 0: CANOPY_CAM.set_clearance(mode != "plane" and (cam == null or vc == cam), _cam_arm)  # b48: player 1's lens only
		_canopy_calm_want = INF  # no crown: no limit (the spring arm alone)
		var wn = CANOPY_CAM.world()
		if mode != "plane" and arm > CANOPY_PULL_MIN and wn != null and wn.has_method("trees_near") and not wn.tree_spots.is_empty() \
				and CANOPY_CAM.in_crown(pivot + dir * arm, wn):
			var lo := maxf(CANOPY_PULL_MIN, arm * (1.0 - CANOPY_PULL))
			var a := arm
			while a > lo and CANOPY_CAM.in_crown(pivot + dir * a, wn):
				a = maxf(lo, a - 0.5)
			_canopy_calm_want = a
	var want := minf(_cam_dist, _canopy_calm_want)  # only the crown limit eases; walls and bridges stay the spring arm's
	if _canopy_cap < 0.0 or _cam_fresh:
		_canopy_cap = want
	else:
		_canopy_cap = move_toward(_canopy_cap, want, dt * (1.2 if want < _canopy_cap else 1.0))
	return minf(arm, _canopy_cap)

# What stands between two points, as the camera sees it.
func _view_ray(from: Vector3, to: Vector3) -> Dictionary:
	if not is_inside_tree() or not from.is_finite() or not to.is_finite(): return {}  # b36: a non-finite ground under a carrier must not spam ray warnings
	var q := PhysicsRayQueryParameters3D.create(from, to)
	q.collision_mask &= ~1024 # Ball-only arena nets do not obstruct player cameras.
	if party_stats.get("racing",false): q.collision_mask &= ~16384 # Track safety rails must not shorten the chase camera.
	q.exclude = [get_rid()]
	var hole_rid: RID = _passive.hole_terrain_rid(_terrain, from, to) if _passive else RID()
	if not hole_rid.is_valid() and _falls_hole_terrain_rid.is_valid(): hole_rid = _falls_hole_terrain_rid  # b40 MOVE: the rider's near-hole exception covers the arm too
	if hole_rid.is_valid():  # b36: the Falls' NaN hole cells warn on every ray; the gorge has its own colliders
		q.exclude = [get_rid(), hole_rid]
	return get_world_3d().direct_space_state.intersect_ray(q)

# How far the lens may stay back before a wall or a roof (x), and how far away the first slim thing on that line stands (y, INF for
# none). A lamp, a porch post or a trunk hides her for a moment at most, so the line goes on behind it.
const SLIM := [.7, 1.2]   # m to both sides of the line that must be free; the second for a lamp right beside a tree
func _sight(pivot: Vector3, dir: Vector3, dist: float) -> Vector2:
	var end := pivot + dir * (dist + 0.3)
	var from := pivot
	var slim := INF
	for i in 3:
		var hit := _view_ray(from, end)
		if hit.is_empty(): return Vector2(dist, slim)
		var far := pivot.distance_to(hit.position)
		if i == 2 or not party_stats.is_empty() or not (_passes_by(hit.position, dir, SLIM[0], hit) or _passes_by(hit.position, dir, SLIM[1], hit)):
			return Vector2(maxf(0.5, far - 0.3), slim)
		slim = minf(slim, far)
		from = hit.position + dir * .65
	return Vector2(dist, slim)

func _passes_by(at: Vector3, dir: Vector3, side: float, thing := {}) -> bool:
	var aside := dir.cross(Vector3.UP).normalized() * side
	var front := at - dir * .3
	for s: Vector3 in [aside, -aside]:
		if not _view_ray(front + s, at + dir * .7 + s).is_empty(): return false
		if thing.is_empty(): continue
		var wall := _view_ray(front, front + s)  # met at a slant a wall leaves free air on both sides too, on one of them behind the bricks
		if wall and wall.rid == thing.rid and wall.shape == thing.shape: return false
	return true

# A trunk that only crosses the line of sight is let pass: a jump of the camera for every tree she walks by is far worse than
# half a second of bark. The lens never goes into the wood, and if she stays behind the tree the view comes round to her side.
const TRUNK_WAIT := .5
var _trunk_t := 0.0
var _trunk_near := false  # the lens is on her side of the trunk already
var _hidden := false      # she stands so close behind it that only another direction helps (_make_room)
func _trunk_arm(pivot: Vector3, dir: Vector3, arm: float, slim: float, dt: float) -> float:
	var clear := CANOPY_CAM.trunk_arm(pivot, dir, arm)
	var bark := CANOPY_CAM.lens_in_bark or absf(slim - arm) < .5
	if slim < arm and (bark or _trunk_t <= TRUNK_WAIT or not _passes_by(pivot + dir * slim, dir, .22)):  # behind a thin post she stays in sight
		clear = minf(clear, maxf(0.5, slim - .3))
	_hidden = false
	if clear >= arm:
		_trunk_t = 0.0 if slim >= arm else _trunk_t
		_trunk_near = false
		return arm
	_trunk_t += dt
	_trunk_near = _trunk_near or bark or _trunk_t > TRUNK_WAIT
	if not _trunk_near: return arm
	_hidden = clear < CRAMPED and _points()
	return arm if _hidden and not bark else clear

# With her back to a wall there is no room for the picture, it would end in her hair. Then the view comes round to the nearest side
# with room, the way a friend with a camera steps aside. The same when she stops right behind a post. If she has turned the view
# with her own hand it stays until she walks on.
const CRAMPED := 1.8      # m
const CRAMPED_SOON := 3.4 # m, while she walks towards the lens and pushes it into the wall
var _room_t := 0.0
var _room_turn := 0.0     # rad the view still comes round
var _room_pace := 1.0
var _own_view := false
func _make_room(arm: float, pitch: float, dt: float):
	var soon := speed > 1.0 and cos(cam_yaw) < -.5
	var cramped := arm < (CRAMPED_SOON if soon else CRAMPED) or _hidden
	if absf(speed) > 1.0:
		_own_view = false
		_stepped_aside = false
	if not _points() or FEEL.separate_camera():
		_room_turn = 0.0
		_room_t = .2
	elif _room_turn != 0.0:
		var step := clampf(_room_turn * 3.5, -2.4, 2.4) * _room_pace * dt
		cam_yaw = wrapf(cam_yaw + step, -PI, PI)
		_room_turn -= step
		if absf(_room_turn) < .03: _room_turn = 0.0
	elif not _own_view and (cramped or (_veiled and absf(speed) < .5)):
		_room_t -= dt * (4.0 if soon else 1.0 if cramped else .15)  # behind a post she may stand for a moment
		if _room_t > 0.0: return
		_room_t = .5
		_room_pace = 1.0 if cramped else .4
		var first := -1.0 if cam_yaw > 0.0 else 1.0  # rather round behind her than round in front
		_room_turn = _roomy([.6 * first, -.6 * first, 1.1 * first, -1.1 * first, 1.6 * first, -1.6 * first, 2.2 * first, -2.2 * first, PI], pitch)
		_stepped_aside = _room_turn != 0.0
	else:
		_room_t = .2

# One view for walking and looking, unless Settings > "Separate camera from movement" is on. The more she walks to the side, the
# faster it turns after her, as if she steered a bike; straight towards the lens it stays, or she could never come closer. Once she
# has stood for a moment it comes to rest behind her. Not where there is no room for it, and not when it was turned by hand: then
# it waits until she walks on.
const SWING := 130.0      # deg/s with the thumb all the way to the side, x Settings > Steering sensitivity
const REST_SWING := 1.8   # rad/s at most
const REST_S := .8        # s
var _swing := 0.0         # rad/s
var _rest_t := REST_S     # s until the next look at what is behind her
var _resting := false
var _stepped_aside := false
var _led_t := 0.0         # s: a scene shows her something (content/gaze.gd, content/valet/stage.gd)
func _swing_round(dt: float):
	var want := 0.0
	if absf(speed) > .5:
		_rest_t = REST_S
		_resting = false
		var pace := minf(_cam_lead.length() * 10.0 / float(MODES.walk.speed), 1.0)  # the way she really makes: not in front of a wall
		want = -stick_curve(_thumb.x) * deg_to_rad(SWING) * FEEL.turn_sensitivity() * pace
	else:
		_rest_t -= dt
		if _rest_t <= 0.0:
			_rest_t = .3
			_resting = not _own_view and not _stepped_aside and absf(cam_yaw) > .02 and _room_behind_her()
		if _resting: want = clampf(-cam_yaw * 2.4, -REST_SWING, REST_SWING)
	if _room_turn != 0.0 or _led_t > 0.0: want = 0.0
	_swing = move_toward(_swing, want * smoothstep(.5, 1.5, _look_idle), 5.0 * dt)
	cam_yaw = wrapf(cam_yaw + _swing * dt, -PI, PI)
	if _look_idle > 1.5 and _led_t <= 0.0 and (_resting or absf(speed) > .5): cam_pitch = lerpf(cam_pitch, deg_to_rad(CAM_PITCH0), clampf(dt * .8, 0.0, 1.0))

func _room_behind_her() -> bool:
	var look := Basis(Vector3.UP, rotation.y) * Vector3(0.0, sin(cam_pitch), cos(cam_pitch))
	var free := _sight(cam_pivot, look, _cam_dist)
	return CANOPY_CAM.trunk_arm(cam_pivot, look, minf(free.x, free.y)) > CRAMPED_SOON and _clear_line(rotation.y - _cam_heading, cam_pitch)

# Something slim between her and the lens (a lamp she has just walked round, a porch post, a trunk): the lens takes a small step
# towards the side that is free, as anybody with a camera would. Ten looks a second; what only flits by is let pass, and the
# thumb still points the same way.
const ASIDE := [.12, -.12, .22, -.22, .32, -.32]  # rad
var _aside := 0.0
var _aside_v := 0.0
var _aside_want := 0.0
var _aside_t := 0.0
var _aside_looks := 0  # in a row with something in the way (up to 3), or without (down to -8)
var _veiled := false   # no small step helps
func _step_aside(pitch: float, set_down: bool, dt: float):
	if mode == "plane" or not party_stats.is_empty():
		_aside = 0.0
		_veiled = false
		return
	_aside_t -= dt
	if set_down or _aside_t <= 0.0:
		_aside_t = .1
		if set_down: _aside_want = 0.0
		if _clear_line(0.0, pitch):
			_veiled = false
			_aside_looks = maxi(mini(_aside_looks, 0) - 1, -8)
			if (_aside_looks == -8 and absf(speed) > .5) or (_aside_want != 0.0 and not _clear_line(_aside_want, pitch)): _aside_want = 0.0  # while she stands the picture stands
		else:
			_aside_looks = mini(maxi(_aside_looks, 0) + 1, 3)
			if set_down or _aside_looks == 3:
				_veiled = _aside_want == 0.0 or not _clear_line(_aside_want, pitch)
				if _veiled:
					for turn: float in ASIDE:
						if _aside < 0.0: turn = -turn
						if _clear_line(turn, pitch):
							_aside_want = turn
							_veiled = false
							break
		if set_down:
			_aside = _aside_want
			_aside_v = 0.0
	_aside_v += ((_aside_want - _aside) * 36.0 - _aside_v * 12.0) * dt
	_aside += _aside_v * dt

static var _lens: PhysicsShapeQueryParameters3D
func _clear_line(turn: float, pitch: float) -> bool:
	var look := Basis(Vector3.UP, _cam_heading + turn) * Vector3(0.0, sin(pitch), cos(pitch))
	if CANOPY_CAM.trunk_arm(cam_pivot, look, _cam_dist) < _cam_dist - .05: return false
	if not is_inside_tree() or not cam_pivot.is_finite(): return true
	if _lens == null:
		_lens = PhysicsShapeQueryParameters3D.new()
		_lens.shape = SphereShape3D.new()
		_lens.shape.radius = .3
		_lens.collision_mask = ~1024  # as _view_ray
	var skip: Array[RID] = [get_rid()]
	if _falls_hole_terrain_rid.is_valid(): skip.append(_falls_hole_terrain_rid)
	var main := get_node_or_null("/root/Main")
	if main and main.get("coop"):  # whoever rides right behind her is company, not a post
		for member: Dictionary in main.coop.members:
			if is_instance_valid(member.rider): skip.append(member.rider.get_rid())
		if coop_index > 0 and main.me(): skip.append(main.me().get_rid())
	_lens.exclude = skip
	_lens.transform = Transform3D(Basis(), cam_pivot)
	_lens.motion = look * _cam_dist
	return get_world_3d().direct_space_state.cast_motion(_lens)[1] >= 1.0

# Right before a wall the lens looks her in the face instead of over her head at the bricks. Measured at the usual height, so that
# looking lower never changes the answer.
var _close := 0.0
var _close_want := 0.0
var _close_t := 0.0
func _close_step(dt: float) -> float:
	if _cam_fresh:
		_close = 0.0
		_close_want = 0.0
	_close_t -= dt
	if _close_t <= 0.0:
		_close_t = .125
		_close_want = 0.0
		if (_cam_arm < 3.0 or _close > 0.0) and party_stats.is_empty() and mode != "plane":
			var over := global_position + Vector3.UP * (CAM_HIP + CAM_LIFT)
			var look := Basis(Vector3.UP, _cam_heading) * Vector3(0.0, sin(cam_pitch), cos(cam_pitch))
			_close_want = .75 * (1.0 - smoothstep(1.2, 3.0, _sight(over, look, _cam_dist).x))
	_close = move_toward(_close, _close_want, dt * 2.0)
	return _close

# The first of these turns with room for the whole picture, or else the one with the most; 0 when it is tight all around.
func _roomy(turns: Array, pitch: float) -> float:
	var best := 0.0
	var most := CRAMPED + .4
	for turn: float in turns:
		var look := Basis(Vector3.UP, _cam_heading + turn) * Vector3(0.0, sin(pitch), cos(pitch))
		var free := _sight(cam_pivot, look, _cam_dist)
		var arm := CANOPY_CAM.trunk_arm(cam_pivot, look, minf(free.x, free.y))
		if arm >= _cam_dist - .2 and not _clear_line(turn, pitch): arm *= .7
		if arm > most:
			most = arm
			best = turn
		if arm >= _cam_dist - .2: break
	return best

var _cam_lead := Vector3.ZERO
var _cam_was := Vector3.ZERO  # where she was at the last look
var _in_hair := false

# Low ceilings: on a porch the point the camera looks at (2.35 m up) sits right under the boards and the view ends in the back of
# her head. A look straight up, eight times a second, lowers that point to stay clear of them.
const CEILING_ROOM := .7
var _ceiling := 0.0
var _ceiling_want := 0.0
var _ceiling_t := 0.0
func _ceiling_step(dt: float) -> float:
	_ceiling_t -= dt
	if _ceiling_t <= 0.0 or _cam_fresh:
		_ceiling_t = .125
		_ceiling_want = 0.0
		if mode != "plane" and not indoors:
			var from := global_position + Vector3.UP * 1.5
			var up := CAM_HIP + CAM_LIFT + CEILING_ROOM - 1.5
			var hit := _view_ray(from, from + Vector3.UP * up)
			if hit: _ceiling_want = clampf(from.y + up - hit.position.y, .4, .9)
		if _cam_fresh: _ceiling = _ceiling_want
	_ceiling = move_toward(_ceiling, _ceiling_want, dt * (3.0 if _ceiling_want > _ceiling else 1.0))
	return _ceiling

# Under a roof the usual look from above would end at the boards: look a little lower instead, so that the camera keeps its
# distance. Found with one ray along the look she would like, eight times a second.
var _roof_limit := INF
var _roof_want := INF
var _roof_t := 0.0
func _roof_pitch(preference: float, dt: float) -> float:
	_roof_t -= dt
	if _roof_t <= 0.0:
		_roof_t = .125
		_roof_want = INF
		if preference > .02:
			var look := Basis(Vector3.UP, _cam_heading + _aside) * Vector3(0.0, sin(preference), cos(preference))
			var over := cam_pivot + Vector3.UP * minf(.4, _ceiling)  # on a porch the edge of the roof must not cut off her head either
			var hit := _view_ray(over, over + look * (_cam_dist + .3))
			if hit and absf(hit.normal.y) > .6 and hit.position.y > cam_pivot.y + .05:
				_roof_want = asin(clampf((hit.position.y - .35 - cam_pivot.y) / _cam_dist, -.09, 1.0))
	if is_nan(_roof_limit): _roof_limit = _roof_want  # just set down here: no easing
	if _roof_want < preference:
		_roof_limit = maxf(_roof_want, minf(_roof_limit, preference) - dt * .9)
	elif _roof_limit < preference:
		_roof_limit += dt * .3
	else:
		_roof_limit = INF
	return minf(preference, _roof_limit)

func _follow_cam(dt: float, off := Vector3.ZERO):
	if house_view:
		preload("res://player/first_person_visual.gd").apply(self,false)
		_cam_fresh = true
		return
	if preload("res://party/spectator_view.gd").apply(self): return
	if preload("res://party/racing_finish.gd").apply_camera(self,dt): return
	if preload("res://party/launch_camera.gd").apply(self,dt): return
	var first_person: bool = not get_meta("party_bot",false) and (indoors or (FEEL.first_person() and mode != "plane" and not party_stats.get("duck_derby",false)))  # Duck Derby: always the chase view; the saved preference is untouched
	var mounted := not indoors and mode in preload("res://player/first_person_visual.gd").MOUNTED
	if first_person != _first_person_was or (first_person and mounted != _first_person_mounted_was):
		cam_pitch = (FIRST_PERSON_PITCH if mounted else 0.0) if first_person else deg_to_rad(CAM_PITCH0)
		cam_yaw = 0.0
		_cam_fresh = true
		_first_person_was = first_person
	_first_person_mounted_was = mounted
	if visual: visual.visible = get_node_or_null("PartyBonkPose") == null and not visual.has_meta("party_pose_hidden")
	# In the tightest corner the lens ends up in her hair. Then it looks past her, as if through her own eyes.
	var in_hair := cam_xf.origin.distance_to(global_position + Vector3.UP * 1.45)
	_in_hair = party_stats.is_empty() and not _cam_fresh and in_hair < (1.15 if _in_hair else .95)
	preload("res://player/first_person_visual.gd").apply(self, first_person or _in_hair)
	var dist: float = CAM_DIST.get(mode, 4.5) if off == Vector3.ZERO else clampf(off.length() * 0.75, 3.5, 12.0)
	if _passive and _passive.handoff:  # b36: a passive state just ended (off the bus, up from the bench): go on from its view
		var from: Transform3D = _passive.release()
		if first_person:
			cam_pitch = FIRST_PERSON_PITCH if not indoors and mode in preload("res://player/first_person_visual.gd").MOUNTED else 0.0
			cam_yaw = 0.0
			_cam_fresh = true
		elif from.origin.is_finite() and from.origin.distance_to(global_position) < 60.0:  # not after a teleport (fast travel)
			cam_take_over(from)
			_cam_fresh = false
	var pointing: bool = not first_person and _points() and (not parked or afloat)
	if pointing and _cam_fresh: cam_yaw = 0.0  # set down somewhere new: look from behind her, wherever the thumb had turned her
	var separate: bool = FEEL.separate_camera() and mode != "plane" and not get_meta("party_bot",false)
	# Keep the world-space view heading as the left stick turns the rider. The
	# right stick/mouse/touch remains the only source of look rotation.
	if separate and not _cam_fresh and (not first_person or mounted):
		cam_yaw = wrapf(cam_yaw + _cam_rider_yaw - rotation.y, -PI, PI)
	_cam_rider_yaw = rotation.y
	var sens: float = FEEL.camera_sensitivity() if CAMTUNE_ON else 1.0  # b40 CAMTUNE: Settings > Controls > Camera sensitivity
	var look := (TOUCH.take_look() * Vector2(0.0055, 0.0045) * TOUCH.look_sensitivity() if coop_index == 0 else Vector2.ZERO) + _mouse_look * Vector2(0.0024, 0.0024) * sens
	_mouse_look = Vector2.ZERO
	if mode != "plane":  # the plane's pitch uses the right stick
		var lx := _iax("look_left", "look_right")
		var ly := _iax("look_up", "look_down")
		if CAMTUNE_ON:  # b40 CAMTUNE: response curve + calmer rates (b40: linear, 2.4 / 1.6 rad/s)
			look += Vector2(stick_curve(lx) * LOOK_YAW, stick_curve(ly) * LOOK_PITCH) * sens * dt
		else:
			look += Vector2(lx * 2.4, ly * 1.6) * dt
	if first_person:
		if separate and mounted: cam_yaw = wrapf(cam_yaw-look.x,-PI,PI)
		else:
			rotation.y = wrapf(rotation.y-look.x,-PI,PI)
			cam_yaw = 0.0
		_cam_rider_yaw = rotation.y
		cam_pitch = clampf(cam_pitch + look.y, -1.35, 1.35)
		cam_xf = Transform3D(Basis(Vector3.UP, rotation.y + cam_yaw) * Basis(Vector3.RIGHT, -cam_pitch), preload("res://player/first_person_visual.gd").eye(self,dt))
		cam_fov = FIRST_PERSON_FOV
		_cam_fresh = not (separate and mounted)
		if cam:
			cam.global_transform = cam_xf
			cam.fov = cam_fov
		if coop_index == 0: CANOPY_CAM.set_clearance(false, 0.0)
		return
	_cam_home = maxf(_cam_home - dt, 0.0)
	_led_t = maxf(_led_t - dt, 0.0)
	if look != Vector2.ZERO or not pointing or separate: _swing = 0.0
	if look != Vector2.ZERO:
		_look_idle = 0.0
		_cam_home = 0.0
		_room_turn = 0.0
		_room_t = 1.0
		_own_view = true
		cam_yaw = wrapf(cam_yaw - look.x, -PI, PI)
		cam_pitch = clampf(cam_pitch + look.y, deg_to_rad(CAM_PITCH_MIN), maxf(deg_to_rad(CAM_PITCH_MAX), minf(cam_pitch, cam_pitch + look.y)))  # b36: a higher orbit pitch handed over is never snapped down
	else:
		_look_idle += dt
		if _behind_t > 0.0:
			_behind_t -= dt
			cam_yaw = lerp_angle(cam_yaw, 0.0, clampf(dt * 7.0, 0.0, 1.0))
			cam_pitch = lerpf(cam_pitch, deg_to_rad(CAM_PITCH0), clampf(dt * 7.0, 0.0, 1.0))
		elif pointing and (absf(speed) > .5 or _cam_home <= 0.0):
			if not separate: _swing_round(dt)  # separate: the view stays where her own thumb left it
		elif (not separate and _look_idle > 1.5 and absf(speed) > 1.0) or _cam_home > 0.0:  # united view follows movement; an explicit passive-camera handoff still eases home
			var r := clampf(dt * 1.6, 0.0, 1.0)
			cam_yaw = lerp_angle(cam_yaw, 0.0, r)
			cam_pitch = lerpf(cam_pitch, deg_to_rad(CAM_PITCH0), r)
	var hv := Vector3(velocity.x, 0.0, velocity.z)
	# A little ahead of her, by the way she really makes: at the lip of a bridge her speed reads zero for one tick, and in front of
	# a wall it reads full while she stands, and then the point the lens looks at would slip into the bricks.
	if _cam_fresh or not party_stats.is_empty():
		_cam_lead = hv.limit_length(12.0) * 0.1
	else:
		var way := (global_position - _cam_was) / maxf(dt, .001)
		var lead := Vector3(way.x, 0.0, way.z).limit_length(12.0) * 0.1
		_cam_lead = _cam_lead.lerp(lead, clampf(dt * (20.0 if lead.length_squared() < _cam_lead.length_squared() else 8.0), 0.0, 1.0))
	_cam_was = global_position
	var want_pivot := global_position + Vector3.UP * (CAM_HIP + CAM_LIFT - _canopy_duck - maxf(_ceiling_step(dt), _close_step(dt))) + _cam_lead
	if mode == "plane":
		want_pivot = global_position + Vector3.UP * 2.2
	# Shift slightly to the right of the saddle while the two bikes are
	# together. Keep the manual orbit, spring arm and accessibility options.
	var side := 0.
	if river_ride and not separate and not FEEL.reduce_motion() and mode in ROLLING.CYCLES:
		side = .185*(1.-smoothstep(.03,.62,absf(cam_yaw)))
		want_pivot += global_basis.x * (side*2.8) + Vector3.UP*side
	var k := clampf(dt * lerpf(10.0, 3.0, clampf(_cam_home / 3.0, 0.0, 1.0)), 0.0, 1.0)  # b36: softer pivot just after a hand-over
	var set_down := _cam_fresh
	if set_down:
		_overpass.reset()
		_roof_t = 0.0
		_roof_limit = NAN
		_trunk_t = TRUNK_WAIT  # nothing to let pass: she has just been set down here
		cam_pivot = want_pivot
		_cam_heading = rotation.y + cam_yaw + side
		_cam_dist = dist
		_room_turn = 0.0
		if pointing and _sight(cam_pivot, Basis(Vector3.UP, _cam_heading) * Vector3(0.0, sin(cam_pitch), cos(cam_pitch)), dist).x < CRAMPED:
			# She has just come out of a door: the picture shows her from the street, and "towards me" leads out to it.
			cam_yaw = wrapf(cam_yaw + _roomy([PI, 2.4, -2.4, 1.6, -1.6, .8, -.8], cam_pitch), -PI, PI)
			_cam_heading = rotation.y + cam_yaw
		_cam_arm = dist
		_cam_fresh = false
	cam_pivot = cam_pivot.lerp(want_pivot, k)
	var follow := CAM_FOLLOW_WHEELS if CAMTUNE_ON and not mode in ["walk", "jetpack", "plane"] else 6.0  # b40 CAMTUNE: a calmer swing on wheels
	_cam_heading = lerp_angle(_cam_heading, rotation.y + cam_yaw + side, clampf(dt * follow, 0.0, 1.0))
	_cam_dist = lerpf(_cam_dist, dist, clampf(dt * 3.0, 0.0, 1.0))
	var view_pitch := cam_pitch - _canopy_dip_step(cam_pivot, _cam_heading, cam_pitch, dt)
	if mode!="plane" and not indoors and not party_stats.get("racing",false):
		view_pitch = _overpass.pitch(_world_node(),cam_pivot,_cam_heading,_cam_dist,view_pitch,dt)
		view_pitch = _roof_pitch(view_pitch, dt)
	_step_aside(view_pitch, set_down, dt)
	var dir := Basis(Vector3.UP, _cam_heading + _aside) * Vector3(0.0, sin(view_pitch), cos(view_pitch))
	# spring arm: one ray pivot -> camera; stop 0.3 m short of what it hits; snap in, ease back out
	var sight := _sight(cam_pivot, dir, _cam_dist)
	var arm := _trunk_arm(cam_pivot, dir, sight.x, sight.y, dt)
	_make_room(arm, view_pitch, dt)
	arm = _canopy_arm(cam_pivot, dir, arm, dt)
	# b36: just off the bus / trolley the stop beside it is between the orbit pose and the rider: ease in, don't snap
	if arm < _cam_arm and _cam_home <= 0.0:
		_cam_arm = arm if set_down else lerpf(minf(_cam_arm, sight.x), arm, clampf(dt * 9.0, 0.0, 1.0))  # at once before a wall, gently round a trunk or a lamp
	else:
		var out := lerpf(_cam_arm, arm, clampf(dt * (5.0 if arm < _cam_arm else 4.0), 0.0, 1.0))
		_cam_arm = minf(out, _cam_arm + 6.0 * dt) if party_stats.is_empty() else out  # away from a wall without a rush
	var at := cam_pivot + dir * _cam_arm
	if _terrain == null and get_parent() and get_parent().get_parent():
		var w := get_parent().get_parent().get_node_or_null("World")
		_terrain = w.get("terrain") if w else null
	if _terrain and _terrain.has_method("height"):  # streamed terrain colliders can lag: never under the surface
		var floor_y: float = _terrain.height(at.x, at.z) + 0.35
		# b40: except over the Falls control holes, where the heightmap is the old surface above the gorge's own colliders:
		# lifting to it put the lens up through the S Main St deck over the trail (render_b40_feel.gd)
		if floor_y > at.y and not (_terrain.has_method("opened") and _terrain.opened(at.x, at.z)):
			at.y = floor_y
	var calm: bool = FEEL_ON and not FEEL.reduce_motion()
	if (cam_pivot - at).length() > 0.01:
		cam_xf = Transform3D(Basis.looking_at(cam_pivot - at, Vector3.UP), at)
		if calm and absf(lean) > 0.001:  # b40: the view rolls a little with the rider's lean
			cam_xf.basis = cam_xf.basis * Basis(Vector3.BACK, lean * CAM_ROLL)
	var fov_want := CAM_FOV
	if calm and sprinting and mode != "plane":  # b40: a slight widening at sprint speed
		fov_want += FOV_KICK * clampf(hv.length() / maxf(float(MODES[mode].speed), 1.0), 0.0, 1.0)
	cam_fov = lerpf(cam_fov, fov_want, 1.0 - exp(-FOV_RATE * dt))
	if cam:
		cam.global_transform = cam_xf
		cam.fov = cam_fov
		var vc := cam.get_viewport().get_camera_3d() if cam.is_inside_tree() else null  # b48: a co-op rider's camera is in its split view
		if cam.is_inside_tree() and (vc == null or (vc != cam and vc.get_parent() and vc.get_parent().has_method("height"))):
			cam.make_current()  # never render through the terrain's streaming proxy

# b36 CAMERA: continue the follow rig from a camera pose (camera/passive_cam.gd's last orbit), then ease behind.
# The pivot starts on the old view's line of sight (the camera keeps its exact pose on the first frame, even when the
# rider stepped off beside the bus or the orbit looked from lower than the follow rig's pivot) and then eases to the
# rider (cam_pivot's own lerp), the distance to the mode's and the heading behind the rider over _cam_home.
func cam_take_over(xf: Transform3D):
	if not xf.origin.is_finite():
		return
	var want := global_position + Vector3.UP * (CAM_HIP + CAM_LIFT)
	var d := clampf(xf.origin.distance_to(want), 1.0, 30.0)
	var v := xf.basis.z.normalized() * d  # camera - pivot: back along its view
	if not v.is_finite() or v.length() < 0.05:
		return
	_cam_heading = atan2(v.x, v.z)
	cam_yaw = wrapf(_cam_heading - rotation.y, -PI, PI)
	_cam_rider_yaw = rotation.y
	cam_pitch = clampf(asin(clampf(v.y / d, -1.0, 1.0)), deg_to_rad(CAM_PITCH_MIN), deg_to_rad(65.0))
	v = Basis(Vector3.UP, _cam_heading) * Vector3(0.0, sin(cam_pitch), cos(cam_pitch)) * d  # as _follow_cam builds it
	cam_pivot = xf.origin - v
	_aside = 0.0
	_aside_want = 0.0
	_cam_dist = d
	_cam_arm = _cam_dist
	_look_idle = 0.0
	_cam_home = 3.0

# Arcade flight. Throttle W/S (RT/LT), pitch Up/Down arrows (right stick), roll A/D (left stick),
# yaw Q/E (LB/RB), gear G (B). Bank turns the plane; on the ground it taxis with roll/pitch held level.
func _fly(dt):
	var m: Dictionary = MODES.plane
	var on_ground := is_on_floor()
	thr = clampf(thr + _iax("throttle_down", "throttle_up") * 0.5 * dt, 0.0, 1.0)
	var brake := on_ground and _ip("throttle_down") and thr == 0.0
	speed = move_toward(speed, thr * m.speed, (10.0 if brake else m.accel) * dt)
	var pitch_in := _iax("pitch_down", "pitch_up")
	var roll_in := _iax("move_right", "move_left")
	if CAMTUNE_ON: roll_in = stick_curve(roll_in)  # b40 CAMTUNE: the same stick curve as the wheels
	var yaw_in := _iax("yaw_right", "yaw_left")
	if _ijp("gear"):
		gear_down = not gear_down
	rotation.x = clampf(rotation.x + deg_to_rad(PITCH_RATE) * pitch_in * dt, deg_to_rad(-35), deg_to_rad(35))
	if on_ground:
		rotation.x = maxf(rotation.x if speed > LIFT_V * 0.8 else 0.0, 0.0)  # nose up only once fast enough to rotate
		rotation.z = move_toward(rotation.z, 0.0, dt)
		rotation.y += deg_to_rad(YAW_RATE * 1.5) * (yaw_in + roll_in) * dt * clampf(speed / 5.0, 0.0, 1.0)  # taxi steering
	else:
		rotation.z = clampf(rotation.z + deg_to_rad(ROLL_RATE) * roll_in * dt, deg_to_rad(-60), deg_to_rad(60))
		if roll_in == 0.0:
			rotation.z = move_toward(rotation.z, 0.0, 0.5 * dt)  # arcade: wings self-level
		rotation.y += (deg_to_rad(YAW_RATE) * yaw_in + sin(rotation.z) * 0.6) * dt
	var lift := clampf(speed / LIFT_V, 0.0, 1.0)
	sink = move_toward(sink, (1.0 - lift) * 15.0, GRAVITY * dt)  # no stall: slow just sinks
	var fwd := Basis.from_euler(Vector3(rotation.x, rotation.y, 0)) * Vector3.FORWARD
	velocity = fwd * speed + Vector3.DOWN * sink
	if on_ground and velocity.y < 0:
		velocity.y = -0.5  # stay glued while taxiing
	last_vy = velocity.y
	move_and_slide()
	if airborne and is_on_floor():
		airborne = false
		if last_vy < -LAND_VY or not gear_down:
			crashes += 1
			speed = 0.0
			thr = 0.0
			crashed.emit()
		else:
			landings += 1
	elif not is_on_floor() and global_position.y > floor_y + 3.0:
		airborne = true
	if is_on_floor():
		floor_y = global_position.y
	_follow_cam(dt)

var floor_y := 0.0  # plane: height of the last ground contact, for the "airborne" test

func sprint_ready() -> bool:
	var capacity: int = 1 if not party_stats.is_empty() else maxi(1,stamina_rings)
	if stamina * capacity <= 0.001: sprint_exhausted = true
	if stamina * capacity >= 0.5: sprint_exhausted = false
	return not sprint_exhausted or free_play_boost()

# b40: Settings > Sprint Hold / Toggle (player/feel_prefs.gd). Toggle: one press starts, the next press, letting go of
# forward for TOGGLE_SPRINT_IDLE or running out of stamina ends it.
func _sprint_input(dt: float) -> bool:
	if not FEEL.sprint_toggle():
		_sprint_latch = false
		return _ip("sprint")
	if _ijp("sprint"):
		_sprint_latch = not _sprint_latch
		_sprint_idle = 0.0
	_sprint_idle = _sprint_idle + dt if throttle <= 0.1 else 0.0
	if _sprint_idle > TOGGLE_SPRINT_IDLE or (sprint_exhausted and not party_stats.get("racing",false)): # Cup: Story stamina never ends a toggled sprint
		_sprint_latch = false
	return _sprint_latch

var _jump_motion := preload("res://player/jump_motion.gd").new()

const AIR_SPIN_RATE = 560.0  # deg/s while air_tricks is on
var air_tricks := false
var air_spin := 0.0           # visual-only yaw in the air; the line of travel never changes
var trick_kind := ""
var trick_time := 0.0
var trick_duration := 2.0
var _trick_applied := false
var _trick_base := Transform3D.IDENTITY
var trick_controlled := false # Direct riding tricks; scripted activities keep their timed poses.
var trick_balance := 0.0      # Synced visual lift, eased up while held and down on release.
var _trick_airborne := false
var _trick_air_choice := 0

func can_ride_trick() -> bool:
	if mode not in ["bike", "ebike", "cargo_bike", "bmx", "scooter", "skates", "longboard"]: return false
	if parked or indoors or knock_t > 0.0 or party_locked or hold_clip != "" or is_instance_valid(carried_by): return false
	if get_tree().paused or ControllerUI.blocks_gameplay() or _ix_air_mode(): return false
	if selector and selector.is_open: return false
	var main := get_node_or_null("/root/Main")
	if main and (bool(main.get("travel_pending")) or (main.get("cutscenes") and main.cutscenes.active())): return false
	return true

# The click never changes steering, velocity, contacts or jump counts.
func _trick_input(dt: float):
	if _points() and _ijp("trick"): _behind_t = .6
	if not can_ride_trick():
		if trick_controlled: stop_trick()
		return
	var floor := grounded()
	if trick_controlled:
		if trick_kind in ["wheelie", "manual"]:
			trick_balance = move_toward(trick_balance, 1.0 if _ip("trick") and floor else 0.0, dt * 5.0)
			if trick_balance <= 0.0:
				stop_trick()
				return
		elif _trick_airborne and floor:
			stop_trick()
			return
	if trick_kind != "": return # An activity's scripted trick owns its pose until it finishes.
	if floor and _ip("trick") and mode != "skates":
		if start_trick("manual" if mode == "longboard" else "wheelie"):
			trick_controlled = true
			trick_balance = minf(1.0, dt * 5.0)
	elif _ijp("trick") and (not floor or mode == "skates"):
		var kind: String = "twirl" if mode == "skates" else ["tabletop", "superman"][_trick_air_choice % 2]
		if start_trick(kind, 0.85):
			trick_controlled = true
			_trick_airborne = not floor
			_trick_air_choice += 1

func start_trick(kind: String, duration: float = 2.0) -> bool:
	if trick_kind != "" or not ((kind == "hop" and mode in ["bike","ebike","cargo_bike","bmx","skates"]) or (kind in ["superman", "tabletop"] and mode in ["bike", "ebike", "cargo_bike", "scooter", "skates", "bmx", "longboard"]) or (kind == "wheelie" and mode in ["bike", "ebike", "cargo_bike", "bmx", "scooter"]) or (kind == "manual" and mode == "longboard") or (kind in ["twirl", "backwards"] and mode == "skates")): return false
	trick_kind = kind
	trick_time = 0
	trick_duration = maxf(.3,duration)
	return true

func stop_trick():
	if _trick_applied and visual: visual.transform = _trick_base
	_trick_applied = false
	trick_kind = ""
	trick_controlled = false
	trick_balance = 0.0
	_trick_airborne = false

# b33 mission accomplished (ui/mission_complete.gd): on foot a double hop with a full spin while the arms wave
# overhead (the rider's "wave" clip); on wheels a double hop. Visual only, like the tricks; never moves the body.
var _celebrate_clip := ""
func celebrate(duration := 2.4) -> bool:
	if not visual or mode == "plane": return false
	stop_trick()
	trick_kind = "celebrate"
	trick_time = 0
	trick_duration = maxf(0.6, duration)
	if mode == "walk" and hold_clip == "" and rider_anim and rider_anim.has_animation("wave"):
		hold_clip = "wave"
		_celebrate_clip = "wave"
		get_tree().create_timer(trick_duration).timeout.connect(func():
			if _celebrate_clip != "" and hold_clip == _celebrate_clip: hold_clip = ""
			_celebrate_clip = "")
	return true

func animate_trick(dt: float):
	if trick_kind == "" or not visual: return
	trick_time += dt
	var t := clampf(trick_time / trick_duration,0,1)
	if (t >= 1 and not (trick_controlled and trick_kind in ["wheelie", "manual"])) or (trick_kind == "wheelie" and mode not in ["bike","ebike","cargo_bike","bmx","scooter"]) or (trick_kind == "manual" and mode != "longboard") or (trick_kind in ["twirl","backwards"] and mode != "skates"):
		stop_trick()
		return
	_trick_base = visual.transform
	_trick_applied = true
	var basis := Basis.IDENTITY
	var pivot := Vector3.ZERO
	if trick_kind in ["wheelie", "manual"]:
		var lift := smoothstep(0.0, 1.0, trick_balance) if trick_controlled else sin(t*PI)
		basis = Basis(Vector3.RIGHT, lift * (.30 if trick_kind == "manual" else .65))
		pivot = Vector3(0,0,.55)
	elif trick_kind == "hop":
		visual.transform = _trick_base * Transform3D(Basis.IDENTITY,Vector3.UP*sin(t*PI)*.7)
		return
	elif trick_kind == "celebrate":  # b33: two hops (the second smaller), on foot with one full spin
		if mode == "walk" and Vector2(velocity.x, velocity.z).length() > 1.5 and t > 0.15:  # walked off: stop cheering
			if _celebrate_clip != "" and hold_clip == _celebrate_clip: hold_clip = ""
			_celebrate_clip = ""
			trick_kind = ""
			return
		var lift := absf(sin(t * TAU)) * (0.55 if t < 0.5 else 0.32)
		var spin := Basis(Vector3.UP, TAU * smoothstep(0.08, 0.5, t)) if mode == "walk" else Basis.IDENTITY
		visual.transform = _trick_base * Transform3D(spin, Vector3.UP * lift)
		return
	elif trick_kind == "superman":
		basis = Basis(Vector3.RIGHT, -sin(t*PI)*.45)
		pivot = Vector3(0,.4,.3)
	elif trick_kind == "tabletop":
		basis = Basis(Vector3.FORWARD, sin(t*PI)*1.05)
		pivot = Vector3(0,.5,0)
	elif trick_kind == "twirl": basis = Basis(Vector3.UP,TAU*smoothstep(0,1,t))
	else: basis = Basis(Vector3.UP,PI*smoothstep(0,.2,t)*(1-smoothstep(.8,1,t)))
	visual.transform = _trick_base * Transform3D(basis,pivot-basis*pivot)

func _animate(dt):
	var animation_grounded: bool=grounded() if is_multiplayer_authority() else motion_hint.y>.5
	var animation_vy: float=velocity.y if is_multiplayer_authority() else motion_hint.x
	if _trick_applied and visual: visual.transform = _trick_base
	_trick_applied = false
	if visual and (air_tricks or visual.rotation.y != 0.0): visual.rotation.y = air_spin if air_tricks else 0.0
	_update_cycle_lights()
	if visual:
		var bank := -clampf(jet_strafe / 7.0, -1.0, 1.0) * 0.22 if mode == "jetpack" else _lean_step(dt)
		# visual's -Z is forward; negative local X pitches the rider's head/chest into flight.
		var pitch := -clampf(_jet_push / JET_FWD, 0.0, 1.0) * deg_to_rad(78.0) if mode == "jetpack" else 0.0
		if party_stats.get("racing",false) and not FEEL.reduce_motion():
			# Anticipate takeoff and settle nose-first before the existing landing spring.
			pitch=-clampf(animation_vy*.026,-.20,.22) if not animation_grounded else -clampf(absf(speed)-14,0,8)*.009
		visual.rotation.z = lerpf(visual.rotation.z, bank, clampf(dt * 5.0, 0.0, 1.0))
		visual.rotation.x = lerpf(visual.rotation.x, pitch, clampf(dt * 5.0, 0.0, 1.0))
	var actual := get_real_velocity()
	var gait_speed: float = (0.0 if parked else Vector2(actual.x, actual.z).length()) if is_multiplayer_authority() else absf(speed)
	var gait_sign: float = signf(-global_basis.z.dot(actual)) if is_multiplayer_authority() else signf(speed)
	var anims: Array = MODES[mode].anims
	var slow: bool = gait_speed < 1.8 if mode == "walk" else absf(speed) < 2.6 if mode == "jetpack" else throttle > 0.1
	var clip: String = anims[2] if gait_speed < 0.3 else (anims[0] if slow else anims[1])
	# Stay seated with hands at the controls when stopped on a bicycle.
	# The standing idle left shoulders beside the lens and hands off the bars.
	if mode in ["bike","ebike","cargo_bike","trishaw"] and clip=="idle": clip="coast"
	if sprinting and mode == "walk" and gait_speed > 4.9:
		clip = "sprint" if rider_anim and rider_anim.has_animation("motion/sprint") else "run"
	if rider_anim:
		rider_anim.speed_scale = 1.35 if sprinting and mode != "walk" else 1.0  # a faster cadence on wheels
	if mode == "jetpack" and not is_on_floor():
		clip = "fly"
	elif hold_clip != "":
		clip = "motion/chute" if hold_clip=="motion/slide" and chute_phase>=0. else hold_clip
		if rider_anim and not rider_anim.has_animation(clip) and clip.begins_with("home/"): preload("res://home/poses.gd").install(self)   # somebody else's screen
		if rider_anim and clip == "water/swim": rider_anim.speed_scale = 1.3 if sprinting else 1.0
	elif not animation_grounded and mode == "walk":
		clip = "jump" if animation_vy > .5 else "motion/fall"
	if mode == "walk":
		if clip in ["walk","run","sprint"]:
			clip = "motion/" + clip
			if rider_anim: rider_anim.speed_scale = preload("res://player/locomotion.gd").cadence(rider_skel, clip.trim_prefix("motion/"), gait_speed * gait_sign)
	if SKATE_POSE_ON and mode == "skates" and hold_clip == "" and rider_anim and rider_anim.has_animation("motion/skate"):
		# b40 MOVE: a skating stance (knees bent, a slight forward crouch) and, sprinting, the speed-skater stride: a deep
		# crouch, long side-and-back pushes, arms swinging (player/locomotion.gd bakes them on this rider's rig). Also
		# picked from the speed alone, so a co-op peer's sprint reads the same. In the air: the tucked stand.
		var fast: bool = sprinting or gait_speed > MODES.skates.speed * 1.12
		if not animation_grounded or gait_speed < 0.6 or throttle <= .1: clip = "motion/skate_stand"
		elif fast: clip = "motion/skate_sprint"
		else: clip = "motion/skate"
		rider_anim.speed_scale = 1.0 if clip == "motion/skate_stand" else clampf(gait_speed / (SKATE_SPRINT_REF if fast else SKATE_REF), 0.55, 1.35)
	if mode in ["longboard", "bmx", "scooter"] and hold_clip=="":
		if mode == "longboard":
			_board_push_phase = _board_push_phase + dt if throttle > .1 else 0.0
			if not ROLLING.board_push(_board_push_phase, throttle, gait_speed, MODES.longboard.speed * sprint_mult(mode, sprinting)): clip = "ride/coast"
		if not animation_grounded or parked or gait_speed < .3: clip = "ride/coast"
		if rider_anim: rider_anim.speed_scale = clampf(gait_speed / (8.0 if mode=="scooter" else 7.0 if mode == "longboard" else 6.0), .65, 1.55 if mode=="scooter" else 1.7) if clip == "ride/drive" else 1.0
		if mode=="bmx" and clip=="ride/drive":_cycle_phase=fposmod(_cycle_phase+TAU*dt*(rider_anim.speed_scale if rider_anim else 1.0),TAU)
		NEW_RIDES.animate(visual,gait_speed*gait_sign,dt,_cycle_phase/TAU if mode=="bmx" else 0.0)
	if mode == "plane":
		_animate_plane(dt)
		return
	var jump_pose: Dictionary = _jump_motion.update(dt, mode == "walk" and hold_clip == "" and trick_kind == "" and not parked, animation_grounded, animation_vy, gait_speed)
	if not jump_pose.is_empty(): clip = jump_pose.clip
	if rider_anim and rider_anim.has_animation(clip) and rider_anim.current_animation != clip and not (clip == "jump" and rider_anim.assigned_animation == "jump"):
		var gait_phase := preload("res://player/locomotion.gd").transition_phase(rider_anim, clip)
		# The shortest mount is 190 ms. Finish bending the knees before
		# the rider starts down the bed, even at 30 Hz.
		var blend:=.10 if clip=="motion/chute" else float(jump_pose.get("blend",0.2))
		# Hold the clip clock, not the mixer clock. The cross-fade from
		# walking still needs real time while we scrub the seated pose.
		var rate := 0. if clip=="motion/chute" else 1.
		rider_anim.play(clip, blend, rate)
		preload("res://player/locomotion.gd").restore_phase(rider_anim, clip, gait_phase)
		var la: AnimationPlayer = rider_anim_lod1
		if la and la.has_animation(clip):
			la.get_animation(clip).loop_mode = rider_anim.get_animation(clip).loop_mode
			la.play(clip, blend, rate)
			preload("res://player/locomotion.gd").restore_phase(la, clip, gait_phase)
	if rider_anim_lod1 and rider_anim: rider_anim_lod1.speed_scale = rider_anim.speed_scale
	if clip=="motion/chute":
		for track:AnimationPlayer in [rider_anim,rider_anim_lod1]:
			if track and track.current_animation==clip:
				track.speed_scale=1.
				track.seek(chute_phase*track.current_animation_length,false)
	elif hold_clip!="motion/slide":
		chute_phase=-1.
	_jump_motion.apply(jump_pose, rider_anim, rider_anim_lod1)
	animate_trick(dt)
	if veh_skel == null:
		return
	var wheel_speed: float = gait_speed * gait_sign
	wheel_angle += wheel_speed * dt
	# handlebar: the steer angle that gives this yaw rate (1.05 m wheelbase), from the synced rotation so remote
	# riders steer too; the front wheel hangs under the handlebar bone, so it turns with it
	var yaw_rate := wrapf(rotation.y - _yaw_last, -PI, PI) / maxf(dt, 1e-4)
	_yaw_last = rotation.y
	_bar = lerpf(_bar, clampf(atan2(1.05 * yaw_rate, maxf(absf(speed), 1.0)), -0.6, 0.6), clampf(dt * 8.0, 0.0, 1.0))
	var pedaling := rider_anim != null and rider_anim.current_animation == "pedal"
	# A freewheel holds the last pedal position when the rider coasts. Restart
	# from that angle rather than jumping the controls to a new clip's zero.
	if pedaling:_cycle_phase=fposmod(_cycle_phase+TAU*dt*rider_anim.speed_scale,TAU)
	var phase:=_cycle_phase
	for entry in _veh_bones:  # LOD0 and LOD1 bind their own cached bone indices & rests
		var vs: Skeleton3D = entry.skel
		if not is_instance_valid(vs):
			continue
		for w in entry.wheels:  # axle is bone-local Y (skeleton X at rest), per Codex
			vs.set_bone_pose_rotation(w[0], w[1] * Quaternion(Vector3.UP, -wheel_angle / w[2]))
		if entry.crank_i >= 0:
			vs.set_bone_pose_rotation(entry.crank_i, entry.crank_q * Quaternion(Vector3.UP, -phase))
		if entry.bar_i >= 0:
			vs.set_bone_pose_rotation(entry.bar_i, entry.bar_q * Quaternion(Vector3.UP, _bar))
	if mode == "skates" and rider_skel and not rider_skel.skeleton_updated.is_connected(_skate_feet):
		_skate_feet()  # boots follow the rider's feet (normally from the rider skeleton's skeleton_updated signal)

# b40 MOVE (Bennett: "skates detach from / sink through the feet"): the skates.glb boot was modelled around the Codex
# foot (foot bone rest y 0.12, sole at y 0). The kit shoe is longer (toe at z -0.305 vs the boot's -0.235) and its
# sole sat in the skate's wheel frame. SKATE_FIT maps the skate's rest-space footbed onto the kit shoe: uniform scale
# about the footbed centre, then the footbed onto the shoe sole. Measured from rider_wardrobe_{male,female}.glb (both
# builds share the shoe) and skates.glb; tools/check_b40_move.gd re-measures them and fails if they drift.
const SKATE_REF := 9.0          # m/s at which motion/skate plays at 1x (one push per leg every 0.6 s)
const SKATE_SPRINT_REF := 13.0  # m/s at which motion/skate_sprint plays at 1x
static var SKATE_FIT_ON := true   # b40 MOVE flag: false = the b39 1:1 boot copy (before stills)
static var SKATE_POSE_ON := true  # b40 MOVE flag: false = the b39 glb "skate" clip
const SKATE_FIT_SCALE := 1.12
const SKATE_BED := Vector3(0.145, 0.07, -0.071)     # skates.glb left footbed centre, rider rest space
const SKATE_SOLE := Vector3(0.1275, 0.0, -0.121)    # kit left shoe sole centre, rider rest space
static func skate_fit(side_sign: float) -> Transform3D:  # rider rest space: skate rest geometry -> on the kit shoe
	var bed := Vector3(SKATE_BED.x * side_sign, SKATE_BED.y, SKATE_BED.z)
	var sole := Vector3(SKATE_SOLE.x * side_sign, SKATE_SOLE.y, SKATE_SOLE.z)
	var b := Basis.from_scale(Vector3.ONE * SKATE_FIT_SCALE)
	return Transform3D(b, sole - b * bed)

# Runs right after the rider skeleton has posed this frame (skeleton_updated), so the boots never lag a frame behind
# the stride. A Codex rider (kit off) keeps the 1:1 copy the boots were modelled for.
func _skate_feet():
	if mode != "skates" or veh_skel == null or rider_skel == null or not is_instance_valid(veh_skel) or not is_instance_valid(rider_skel): return
	sync_skate_feet(rider_skel, veh_skel)

# The skates' own bones and hers. The boots have a soft ankle: their cuffs lean with her shins.
const SKATE_BONES := {"foot.L": "foot.L", "foot.R": "foot.R", "cuff.L": "shin.L", "cuff.R": "shin.R"}

static func sync_skate_feet(rider_skel: Skeleton3D, veh_skel: Skeleton3D):
	var kit := SKATE_FIT_ON and rider_skel.has_meta("kit_head_fit")
	var to_veh := veh_skel.global_transform.affine_inverse() * rider_skel.global_transform
	for f: String in SKATE_BONES:
		var vi := veh_skel.find_bone(f)
		var ri := rider_skel.find_bone(SKATE_BONES[f])
		if vi < 0 or ri < 0: continue
		var pose := rider_skel.get_bone_global_pose(ri)
		var fit := skate_fit(1.0 if f.ends_with("L") else -1.0) if kit else Transform3D.IDENTITY
		if kit or f.begins_with("cuff"):
			pose = pose * rider_skel.get_bone_global_rest(ri).affine_inverse() * fit * veh_skel.get_bone_global_rest(vi)
		veh_skel.set_bone_global_pose(vi, to_veh * pose)

# airplane.glb bones (ASSET_SPEC.md): prop spins with throttle, control surfaces follow the stick,
# gear retracts. Rotation axes are bone-local X (hinges) and Y (prop), to confirm with Codex.
func _animate_plane(dt):
	if plane_skel == null:
		return
	wheel_angle += thr * 60.0 * dt
	var pose := func(b: String, q: Quaternion):
		var i := plane_skel.find_bone(b)
		if i >= 0:
			plane_skel.set_bone_pose_rotation(i, plane_skel.get_bone_rest(i).basis.get_rotation_quaternion() * q)
	pose.call("prop", Quaternion(Vector3.UP, wheel_angle))
	var roll_in := _iax("move_right", "move_left")
	pose.call("aileron_L", Quaternion(Vector3.RIGHT, 0.35 * roll_in))
	pose.call("aileron_R", Quaternion(Vector3.RIGHT, -0.35 * roll_in))
	pose.call("elevator", Quaternion(Vector3.RIGHT, 0.35 * _iax("pitch_down", "pitch_up")))
	pose.call("rudder", Quaternion(Vector3.UP, 0.35 * _iax("yaw_right", "yaw_left")))
	var flap := 0.35 if gear_down and speed < LIFT_V * 1.3 else 0.0  # flaps out for take-off / landing
	pose.call("flap_L", Quaternion(Vector3.RIGHT, flap))
	pose.call("flap_R", Quaternion(Vector3.RIGHT, flap))
	for g in ["gear_nose", "gear_L", "gear_R"]:
		pose.call(g, Quaternion(Vector3.RIGHT, 0.0 if gear_down else PI / 2))
