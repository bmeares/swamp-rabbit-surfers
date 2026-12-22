extends RefCounted
# Wearable and ride-kit accessories attach to the rider's
# skeleton with BoneAttachment3D or to the vehicle. The equipped ids live in appearance.gear {slot: id}
# (player.gd normalize keeps them, so co-op peers see the same kit through the replicated look).
# Positions are authored in the rider's rest space (rider faces -Z, head bone at y 1.55) and converted to
# bone space with the bone's global rest, like the jetpack mount, so they follow every animation.
const DATA := "res://data/lifestyle.json"
const RIDER_SLOTS := ["head", "helmet", "neck", "back", "jersey", "trailkit", "costume"]
const RIDE_SLOTS := ["bell", "light", "basket", "flag", "streamers", "paint", "wheels", "deck"]
const SLOTS := RIDER_SLOTS + RIDE_SLOTS
const TUCK_HAIR := ["afro", "bun", "cap", "curls"]  # bulky hair hides under a hat (b36: every style shows tucked + its under piece)
const PARTY_ITEMS := [
 {"id":"party_hat_rabbit","name":"Rabbit ears","slot":"head","color":"e8c547"},
 {"id":"party_hat_duck","name":"Quack cap","slot":"head","color":"f2cc45"},
 {"id":"party_hat_wizard","name":"Starry wizard","slot":"head","color":"7c61b5"},
 {"id":"party_hat_propeller","name":"Propeller cap","slot":"head","color":"5fc9b8"},
 {"id":"party_hat_pirate","name":"Captain's hat","slot":"head","color":"25394b"},
 {"id":"party_hat_antenna","name":"Robot antenna","slot":"head","color":"a8bec9"},
 {"id":"party_hat_topper","name":"Big top hat","slot":"head","color":"a6203c"},
 {"id":"party_hat_frog","name":"Swamp frog cap","slot":"head","color":"7fa34b"},
 {"id":"party_hat_ballpark","name":"Ballpark cap","slot":"head","color":"416f9b"},
 {"id":"party_hat_ranger","name":"River ranger hat","slot":"head","color":"ad9765"},
 {"id":"party_hat_chef","name":"Chef's toque","slot":"head","color":"f3eee0"},
 {"id":"party_hat_hardhat","name":"Trail crew hardhat","slot":"head","color":"edbd48"},
 {"id":"party_hat_firefly","name":"Firefly antennae","slot":"head","color":"7fa34b"},
 {"id":"party_costume_frog","name":"Swamp frog","slot":"costume","color":"7fa34b","hat":"party_hat_frog","outfit":"jogger","hint":"Hop along the Reedy"},
 {"id":"party_costume_ranger","name":"River ranger","slot":"costume","color":"ad9765","hat":"party_hat_ranger","outfit":"flannel","hint":"Keep Greenville green"},
 {"id":"party_costume_slugger","name":"Ballpark slugger","slot":"costume","color":"416f9b","hat":"party_hat_ballpark","outfit":"cycling","hint":"Swing for the skyline"},
 {"id":"party_costume_mechanic","name":"Trail mechanic","slot":"costume","color":"e6ab42","hat":"party_hat_hardhat","outfit":"business","hint":"Ready for a rolling repair"},
 {"id":"party_costume_chef","name":"Downtown chef","slot":"costume","color":"f3eee0","hat":"party_hat_chef","outfit":"casual","hint":"Serve a winning round"},
 {"id":"party_costume_lifeguard","name":"Liberty lifeguard","slot":"costume","color":"e87659","hat":"party_hat_bucket_reedy","outfit":"rainshell","hint":"Making a splash"},
 {"id":"party_costume_busker","name":"Main Street busker","slot":"costume","color":"a74754","hat":"party_hat_topper","outfit":"flannel","hint":"A little street music"},
 {"id":"party_costume_firefly","name":"Reedy firefly","slot":"costume","color":"c8b951","hat":"party_hat_firefly","outfit":"jogger","hint":"Light up the trail"},
 {"id":"party_costume_duck","name":"Rainy duck","slot":"costume","color":"f2cc45","hat":"party_hat_duck","outfit":"rainshell","hint":"Waddle into trouble"},
 {"id":"party_costume_robot","name":"Tin robot","slot":"costume","color":"a8bec9","hat":"party_hat_antenna","outfit":"business","hint":"Beep. Boop. Bonk."},
 {"id":"party_costume_wizard","name":"Park wizard","slot":"costume","color":"7c61b5","hat":"party_hat_wizard","outfit":"hoodie","hint":"Absolutely no spells"},
 {"id":"party_costume_hero","name":"Super rabbit","slot":"costume","color":"e85f66","hat":"party_hat_rabbit","outfit":"jogger","hint":"Cape first, plan later"},
 {"id":"party_costume_pirate","name":"Picnic pirate","slot":"costume","color":"263d4d","hat":"party_hat_pirate","outfit":"flannel","hint":"Steal the snacks"},
 {"id":"party_costume_space","name":"Space cadet","slot":"costume","color":"e9eee8","hat":"party_hat_propeller","outfit":"wintercoat","hint":"One giant belly flop"}
]
static var _items := {}
static var _mats := {}

static func items() -> Dictionary:
	if _items.is_empty() and FileAccess.file_exists(DATA):
		var d = JSON.parse_string(FileAccess.get_file_as_string(DATA))
		if d is Dictionary:
			for it in d.get("progression", {}).get("items", []):
				if it.get("kind", "") == "accessory": _items[it.id] = it
	for entry in PARTY_ITEMS:
		if not _items.has(entry.id):
			var record: Dictionary=entry.duplicate()
			record.kind="accessory"
			_items[entry.id]=record
	# Dressing-room versions preserve the original shop hats while remaining visible on wheels.
	for entry: Dictionary in _items.values():
		if entry.get("slot","")!="head" or not str(entry.get("id","")).begins_with("hat_"): continue
		var alias: String="party_hat_"+str(entry.id).trim_prefix("hat_")
		if _items.has(alias): continue
		var copy: Dictionary=entry.duplicate(); copy.id=alias; copy.base_hat=entry.id; _items[alias]=copy
	return _items

static func item(id: String) -> Dictionary:
	return items().get(id, {})

# The equipped id for a slot, only when it really belongs to that slot.
static func equipped(a: Dictionary, slot: String) -> String:
	var g = a.get("gear", {})
	if not g is Dictionary: return ""
	var id := str(g.get(slot, ""))
	return id if item(id).get("slot", "") == slot else ""

static func clean(g) -> Dictionary:
	var out := {}
	if not g is Dictionary: return out
	for slot in g:
		var id := str(g[slot])
		if str(slot) in SLOTS and item(id).get("slot", "") == str(slot): out[str(slot)] = id
	return out

static func hat_on(a: Dictionary, riding_helmet: bool, helmet_outfit: bool) -> bool:
	return equipped(a,"head").begins_with("party_hat_") or (not riding_helmet and not helmet_outfit and equipped(a,"head")!="")

static func tuck_hair(a: Dictionary) -> bool:
	return str(a.get("hair", "")) in TUCK_HAIR

static func jersey_tint(a: Dictionary) -> Color:
	var id := equipped(a, "jersey")
	if id == "": return Color.WHITE
	return Color.WHITE.lerp(Color(str(item(id).get("color", "ffffff"))), 0.85)

static func mat(color: Color, glow := 0.0) -> StandardMaterial3D:
	var key := "%s:%.2f" % [color.to_html(), glow]
	if _mats.has(key): return _mats[key]
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = 0.7
	if glow > 0.0:
		m.emission_enabled = true
		m.emission = color
		m.emission_energy_multiplier = glow
	_mats[key] = m
	return m

static func _mesh(parent: Node3D, mesh: Mesh, at: Vector3, color: Color, rot_deg := Vector3.ZERO, scale := Vector3.ONE, glow := 0.0) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.position = at
	mi.rotation_degrees = rot_deg
	mi.scale = scale
	mi.material_override = mat(color, glow)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi

static func box(parent: Node3D, size: Vector3, at: Vector3, color: Color, rot_deg := Vector3.ZERO, glow := 0.0) -> MeshInstance3D:
	var b := BoxMesh.new()
	b.size = size
	return _mesh(parent, b, at, color, rot_deg, Vector3.ONE, glow)

static func cyl(parent: Node3D, r_top: float, r_bottom: float, h: float, at: Vector3, color: Color, rot_deg := Vector3.ZERO, glow := 0.0, segments := 12) -> MeshInstance3D:
	var c := CylinderMesh.new()
	c.top_radius = r_top
	c.bottom_radius = r_bottom
	c.height = h
	c.radial_segments = segments
	c.rings = 1
	return _mesh(parent, c, at, color, rot_deg, Vector3.ONE, glow)

static func ball(parent: Node3D, r: float, at: Vector3, color: Color, scale := Vector3.ONE, glow := 0.0) -> MeshInstance3D:
	var s := SphereMesh.new()
	s.radius = r
	s.height = r * 2.0
	s.radial_segments = 10
	s.rings = 6
	return _mesh(parent, s, at, color, Vector3.ZERO, scale, glow)

# A holder whose local space IS the rider's rest space, following `bone`.
static func _mount(sk: Skeleton3D, bone: String, slot: String, id: String) -> Node3D:
	var b := sk.find_bone(bone)
	if b < 0: return null
	var ba := BoneAttachment3D.new()
	ba.name = "Gear_" + slot
	ba.bone_name = bone
	ba.set_meta("srs_gear", slot)
	ba.set_meta("srs_gear_id", id)
	sk.add_child(ba)
	var holder := Node3D.new()
	holder.transform = sk.get_bone_global_rest(b).affine_inverse()
	if bone == "head" and sk.has_meta("kit_head_fit"):  # b40 CHAR kit: the bigger stylised head
		holder.transform = holder.transform * (sk.get_meta("kit_head_fit") as Transform3D)
	# Allow neckwear and bag straps to sit on the fuller sewn coat.
	if sk.get_meta("touring_fit",false):
		if slot=="neck" or id=="trailkit_sunset_scarf":
			holder.transform *= Transform3D(Basis.from_scale(Vector3(1.19,1.,1.18)),Vector3(0,.015,-.024))
		elif slot=="back":
			holder.transform *= Transform3D(Basis.from_scale(Vector3(1.,1.,1.22)),Vector3.ZERO)
	ba.add_child(holder)
	return holder

static func clear(root: Node):
	for n in root.find_children("Gear_*", "", true, false):
		if n.has_meta("srs_gear"):
			n.get_parent().remove_child(n)
			n.free()

# --- rider -------------------------------------------------------------------------------------------
static func rider(r: Node3D, a: Dictionary, riding_helmet: bool, helmet_outfit: bool):
	clear(r)
	var sks := r.find_children("*", "Skeleton3D", true, false)
	if sks.is_empty(): return
	var sk: Skeleton3D = sks[0]
	hair_under(r, a, riding_helmet or helmet_outfit or hat_on(a, riding_helmet, helmet_outfit))
	var chosen_hat:=hat_on(a, riding_helmet, helmet_outfit)
	if chosen_hat:
		for helmet_mesh in r.find_children("helmet_riding", "MeshInstance3D", true, false): helmet_mesh.visible=false
		for helmet_root in r.find_children("RidingHelmet", "Node3D", true, false): helmet_root.visible=false
		_hat(sk, equipped(a, "head"))
	if not chosen_hat and (riding_helmet or helmet_outfit) and equipped(a, "helmet") != "": _helmet_addon(sk, equipped(a, "helmet"))
	if equipped(a, "costume") != "": _costume(sk,equipped(a,"costume"))
	if equipped(a, "neck") != "": _neck(sk, equipped(a, "neck"))
	# Back kits cover the ordinary bag visually; its saved selection/effects remain intact.
	if equipped(a, "back") != "" and equipped(a, "trailkit") not in ["trailkit_picnic_pack", "trailkit_firefly_wings"]: _back(sk, equipped(a, "back"))
	if equipped(a, "trailkit") != "": _trailkit(sk, equipped(a, "trailkit"))

# Free wardrobe silhouettes, built in rest space so both builds and LODs follow the same animated bones.
static func _trailkit(sk: Skeleton3D, id: String):
	var scarf := id == "trailkit_sunset_scarf"
	var h := _mount(sk, "neck" if scarf else "spine", "trailkit", id)
	if h == null: return
	if not scarf: h.get_parent().name = "Gear_back" # jetpack hides back-mounted cosmetics too
	match id:
		"trailkit_sunset_scarf":
			cyl(h, 0.095, 0.145, 0.09, Vector3(0, 1.43, 0), Color("ed765b"))
			for side in [-1.0, 1.0]:
				box(h, Vector3(0.072, 0.28, 0.022), Vector3(side * 0.065, 1.28, -0.145), Color("ed765b"), Vector3(-8, 0, side * -12))
				box(h, Vector3(0.075, 0.028, 0.025), Vector3(side * 0.086, 1.16, -0.16), Color("f9d989"), Vector3(-8, 0, side * -12))
				for j in 4:
					box(h, Vector3(0.009, 0.035, 0.014), Vector3(side * 0.086 + (j - 1.5) * 0.017, 1.125, -0.164), Color("f9d989"))
		"trailkit_picnic_pack":
			var tan := Color("c99a60")
			box(h, Vector3(0.34, 0.31, 0.16), Vector3(0, 1.22, 0.23), tan.darkened(0.22))
			for j in 6:
				box(h, Vector3(0.35, 0.018, 0.17), Vector3(0, 1.095 + j * 0.049, 0.235), tan)
			for x in [-0.13, -0.065, 0.0, 0.065, 0.13]:
				box(h, Vector3(0.019, 0.3, 0.012), Vector3(x, 1.22, 0.328), tan.lightened(0.15))
			box(h, Vector3(0.37, 0.033, 0.19), Vector3(0, 1.39, 0.23), tan.lightened(0.12))
			cyl(h, 0.066, 0.066, 0.39, Vector3(0, 1.475, 0.23), Color("58a997"), Vector3(0, 0, 90))
			for x in [-0.115, 0.115]:
				box(h, Vector3(0.022, 0.17, 0.15), Vector3(x, 1.43, 0.23), Color("f7dfac"))
				box(h, Vector3(0.035, 0.3, 0.018), Vector3(x, 1.29, -0.13), Color("916c48"), Vector3(0, 0, x * 45))
		"trailkit_firefly_wings":
			for side in [-1.0, 1.0]:
				var vertices := PackedVector3Array([Vector3(side * 0.075, 1.39, 0.19), Vector3(side * 0.44, 1.65, 0.26), Vector3(side * 0.54, 1.44, 0.29), Vector3(side * 0.36, 1.21, 0.26), Vector3(side * 0.42, 0.99, 0.24), Vector3(side * 0.12, 1.1, 0.19)])
				var arrays := []
				arrays.resize(Mesh.ARRAY_MAX)
				arrays[Mesh.ARRAY_VERTEX] = vertices
				arrays[Mesh.ARRAY_NORMAL] = PackedVector3Array([Vector3.BACK, Vector3.BACK, Vector3.BACK, Vector3.BACK, Vector3.BACK, Vector3.BACK])
				arrays[Mesh.ARRAY_INDEX] = PackedInt32Array([0, 1, 2, 0, 2, 3, 0, 3, 5, 3, 4, 5])
				var mesh := ArrayMesh.new()
				mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
				var wing := _mesh(h, mesh, Vector3.ZERO, Color("59bdb0"))
				wing.name = "FireflyWing"
				var material := mat(Color("59bdb0")).duplicate() as StandardMaterial3D
				material.cull_mode = BaseMaterial3D.CULL_DISABLED
				wing.material_override = material
				for point in [Vector3(side * 0.36, 1.48, 0.31), Vector3(side * 0.28, 1.29, 0.29), Vector3(side * 0.31, 1.13, 0.28)]:
					ball(h, 0.027, point, Color("f7df8b"), Vector3.ONE, 0.7)
			box(h, Vector3(0.055, 0.26, 0.07), Vector3(0, 1.3, 0.19), Color("315f63"))

# b36: under a helmet or a hat the head shows hair_tucked, plus hair_under_<style> where the wardrobe glb has one
# (ponytail: a low tail out from under the back of the helmet; bob / long: the length below the rim). Short and bulky
# styles stay tucked. Runs after player.gd apply_look, so it only adjusts the hair meshes; LOD1 has no under pieces.
static func hair_under(r: Node3D, a: Dictionary, covered: bool):
	var under := "hair_under_" + str(a.get("hair", ""))
	for mi: MeshInstance3D in r.find_children("hair_*", "MeshInstance3D", true, false):
		var n := String(mi.name)
		if n.begins_with("hair_under_"): mi.visible = covered and n == under
		elif covered: mi.visible = n == "hair_tucked"

# A costume or hat is a single draw with the same shader as the rider. Keep
# a shared resource per style for the full and distant rider and lobby photos.
static var _festival_meshes := {}
static func _festival(sk: Skeleton3D, id: String, slot: String, bone: String):
	var key: String = item(id).get("base_hat",id)
	if key.is_empty() or not items().has(key): return
	if not _festival_meshes.has(key):
		_festival_meshes[key] = load("res://player/art/festival/%s.res" % key)
	var holder := _mount(sk,bone,slot,id)
	if not holder: return
	var piece := MeshInstance3D.new()
	piece.name = key
	piece.mesh = _festival_meshes[key]
	piece.material_override = load("res://content/char_kit.gd").material()
	holder.add_child(piece)

static func _hat(sk: Skeleton3D, id: String):
	_festival(sk,id,"head","head")

static func _helmet_addon(sk: Skeleton3D, id: String):
	var h := _mount(sk, "head", "helmet", id)
	if h == null: return
	var c := Color(str(item(id).get("color", "777777")))
	match id:
		"helmet_lamp":
			box(h, Vector3(0.07, 0.05, 0.08), Vector3(0, 1.755, -0.12), Color("2a2a2a"))
			var lens := ball(h, 0.024, Vector3(0, 1.755, -0.165), c, Vector3(1, 1, 0.5), 2.5)
			lens.name = "LampLens"
			var lamp := SpotLight3D.new()
			lamp.name = "HelmetLamp"
			lamp.position = Vector3(0, 1.75, -0.18)
			lamp.rotation_degrees = Vector3(-12, 0, 0)
			lamp.spot_range = 14.0
			lamp.spot_angle = 26.0
			lamp.light_energy = 1.3
			lamp.light_color = Color("fff1d0")
			lamp.shadow_enabled = false
			lamp.add_to_group("srs_gear_lamp")
			h.add_child(lamp)
		"helmet_rabbit_ears":
			for side in [-1.0, 1.0]:
				var cap := CapsuleMesh.new()
				cap.radius = 0.03
				cap.height = 0.21
				cap.radial_segments = 8
				cap.rings = 2
				_mesh(h, cap, Vector3(side * 0.06, 1.86, 0.02), c, Vector3(-8, 0, side * -14), Vector3(1, 1, 0.7))
				box(h, Vector3(0.022, 0.13, 0.006), Vector3(side * 0.062, 1.865, 0.007), Color("eab3b8"), Vector3(-8, 0, side * -14))
		"helmet_falls_crest":
			var heights := [0.05, 0.075, 0.09, 0.075, 0.05]
			for i in heights.size():
				var z := -0.1 + i * 0.05
				box(h, Vector3(0.028, heights[i], 0.045), Vector3(0, 1.78 + heights[i] * 0.5, z), c if i % 2 == 0 else Color("f2f6f7"))
		_:
			box(h, Vector3(0.05, 0.05, 0.05), Vector3(0, 1.8, 0), c)

static func _neck(sk: Skeleton3D, id: String):
	var h := _mount(sk, "neck", "neck", id)
	if h == null: return
	var c := Color(str(item(id).get("color", "777777")))
	match id:
		"neck_bandana_peach":
			cyl(h, 0.088, 0.135, 0.085, Vector3(0, 1.435, -0.008), c)
			box(h, Vector3(0.15, 0.15, 0.016), Vector3(0, 1.405, -0.128), c.darkened(0.06), Vector3(-16, 0, 45))
			ball(h, 0.022, Vector3(0, 1.44, -0.12), c.darkened(0.2))
		"neck_binoculars":
			for x in [-0.034, 0.034]:
				cyl(h, 0.026, 0.03, 0.085, Vector3(x, 1.26, -0.165), c, Vector3(90, 0, 0))
			box(h, Vector3(0.05, 0.03, 0.04), Vector3(0, 1.26, -0.165), c.lightened(0.15))
			for x in [-0.07, 0.07]:
				box(h, Vector3(0.012, 0.2, 0.012), Vector3(x, 1.36, -0.12), Color("1d1d1d"), Vector3(-15, 0, -x * 200.0))
		"neck_trail_medal":
			for x in [-0.03, 0.03]:
				box(h, Vector3(0.022, 0.16, 0.006), Vector3(x, 1.33, -0.128), Color("2f6f8f"), Vector3(-10, 0, -x * 380.0))
			cyl(h, 0.036, 0.036, 0.01, Vector3(0, 1.235, -0.14), c, Vector3(90, 0, 0), 0.4)
		_:
			cyl(h, 0.08, 0.1, 0.06, Vector3(0, 1.43, 0), c)

static func _back(sk: Skeleton3D, id: String):
	var h := _mount(sk, "spine", "back", id)
	if h == null: return
	var c := Color(str(item(id).get("color", "777777")))
	match id:
		"back_daypack_bwg":
			box(h, Vector3(0.28, 0.34, 0.12), Vector3(0, 1.26, 0.17), c)
			box(h, Vector3(0.2, 0.13, 0.04), Vector3(0, 1.17, 0.245), c.darkened(0.2))
			for x in [-0.1, 0.1]:
				box(h, Vector3(0.045, 0.02, 0.24), Vector3(x, 1.43, 0.04), Color("2b2b2b"))
			box(h, Vector3(0.1, 0.02, 0.01), Vector3(0, 1.36, 0.233), Color("f2f2f2"), Vector3.ZERO, 0.6)
		"back_sling_market":
			box(h, Vector3(0.24, 0.2, 0.09), Vector3(0.07, 1.12, 0.15), c, Vector3(0, 0, 18))
			box(h, Vector3(0.035, 0.62, 0.016), Vector3(0.0, 1.27, -0.125), Color("8f7a55"), Vector3(0, 0, 38))
			box(h, Vector3(0.035, 0.5, 0.016), Vector3(-0.02, 1.3, 0.11), Color("8f7a55"), Vector3(0, 0, -38))
		"back_paddle_reedy":
			var shaft := cyl(h, 0.017, 0.017, 1.25, Vector3(0, 1.22, 0.16), Color("2b2b2b"), Vector3(0, 0, 52))
			shaft.name = "PaddleShaft"
			var dir := Vector3(-sin(deg_to_rad(52.0)), cos(deg_to_rad(52.0)), 0.0)
			for s in [-1.0, 1.0]:
				box(h, Vector3(0.11, 0.24, 0.016), Vector3(0, 1.22, 0.16) + dir * 0.62 * s, c, Vector3(0, 0, 52))
			box(h, Vector3(0.22, 0.04, 0.03), Vector3(0, 1.22, 0.135), Color("3a3a3a"))
		"back_cape_rabbit":
			box(h, Vector3(0.44, 0.06, 0.08), Vector3(0, 1.43, 0.06), c.darkened(0.12))
			box(h, Vector3(0.42, 0.7, 0.02), Vector3(0, 1.08, 0.15), c, Vector3(-9, 0, 0), 0.15)
			box(h, Vector3(0.36, 0.08, 0.022), Vector3(0, 0.72, 0.21), c.darkened(0.15), Vector3(-9, 0, 0))
		_:
			box(h, Vector3(0.25, 0.3, 0.1), Vector3(0, 1.25, 0.17), c)

# --- vehicle -----------------------------------------------------------------------------------------
# p is the player: p.visual (built), p.mode, p.veh_skel (vehicle skeleton or null), p.appearance.
static func vehicle(p: Node):
	var a: Dictionary = p.appearance
	var mode: String = p.mode
	var visual: Node3D = p.visual
	if visual == null: return
	# the jetpack takes the back mount: hide a worn bag/cape while flying
	if mode == "jetpack":
		for n in visual.find_children("Gear_back", "", true, false): n.visible = false
		# b52 JETFX: flames from the two nozzles while the jet burns (player/jet_flame.gd reads the synced p.jet_fire)
		for jp in visual.find_children("jetpack", "", true, false):
			if jp.get_parent() is BoneAttachment3D and jp.get_node_or_null("JetFlame") == null: preload("res://player/jet_flame.gd").attach(p, jp)
	var fits := func(slot: String) -> String:
		var id := equipped(a, slot)
		if id == "": return ""
		var modes: Array = item(id).get("modes", [])
		return id if modes.is_empty() or mode in modes else ""
	var paint: String = fits.call("paint")
	if paint != "": tint_vehicle(visual, Color.WHITE.lerp(Color(str(item(paint).color)), 0.8), p)
	var bars: Node3D = _ride_mount(p, "handlebar", "bars")
	var frame := Node3D.new()
	frame.name = "Gear_frame"
	frame.set_meta("srs_gear", "frame")
	visual.add_child(frame)
	var touring: bool = visual.get_meta("touring",false)
	var controls := Vector3(0,.136,-.073) if touring else Vector3.ZERO
	var id: String = fits.call("bell")
	if id != "" and bars:
		var c := Color(str(item(id).color))
		cyl(bars, 0.032, 0.036, 0.03, Vector3(-0.17, 1.005, -0.42)+controls, c, Vector3.ZERO, 0.2)
		box(bars, Vector3(0.02, 0.03, 0.02), Vector3(-0.17, 0.98, -0.42)+controls, Color("3a3a3a"))
	id = fits.call("light")
	if id != "" and bars:
		var mount := Vector3(0,1.113,-.492) if touring else Vector3(0,.93,-.5)
		box(bars, Vector3(0.08, 0.065, 0.1), mount, Color("2b2b2b"))
		ball(bars, 0.032, mount + Vector3.FORWARD*.055, Color(str(item(id).color)), Vector3(1, 1, 0.5), 3.0)
		var head := visual.get_node_or_null("CycleHeadlight")
		if head:
			head.spot_range = 31.0
			head.light_energy = 2.4
			head.spot_angle = 34.0
	id = fits.call("basket")
	if id != "" and bars and not touring:
		var c := Color(str(item(id).color))
		box(bars, Vector3(0.38, 0.22, 0.28), Vector3(0, 0.82, -0.64), c)
		box(bars, Vector3(0.4, 0.03, 0.3), Vector3(0, 0.935, -0.64), c.darkened(0.25))
		for q in [Vector3(-0.09, 0.95, -0.6), Vector3(0.06, 0.955, -0.66), Vector3(0.0, 0.97, -0.58)]:
			ball(bars, 0.048, q, Color("f0955a"))
	id = fits.call("streamers")
	if id == "garland_santa" and bars:  # events/christmas/gifts.gd: fir and little lights along the bar
		var fir := MeshInstance3D.new()
		fir.mesh = load("res://events/christmas/art/bike_garland.res")
		fir.position = controls
		bars.add_child(fir)
		if touring and mode in ["bike", "ebike"]:
			var rack := MeshInstance3D.new()
			rack.mesh = load("res://events/christmas/art/rack_garland.res")
			frame.add_child(rack)
	elif id != "" and bars:
		var cols := [Color("e14b4b"), Color("f2c14e"), Color("5aa469")]
		for side in [-1.0, 1.0]:
			for i in 3:
				box(bars, Vector3(0.012, 0.2, 0.004), Vector3(side * (0.29 + i * 0.012), 0.88, -0.42 + (i - 1) * 0.012)+controls, cols[i], Vector3(10 * (i - 1), 0, side * 8))
	id = fits.call("flag")
	if id != "":
		var c := Color(str(item(id).color))
		var z := 0.78
		cyl(frame, 0.008, 0.008, 1.5, Vector3(0.14, 1.35, z), Color("e8e8e8"), Vector3(-6, 0, 0))
		box(frame, Vector3(0.008, 0.17, 0.3), Vector3(0.14, 2.0, z + 0.2), c, Vector3(-6, 0, 0), 0.25)
	id = fits.call("wheels")
	if id != "" and mode == "skates" and p.get("veh_skel") != null:
		var glow := 1.8 if id == "wheels_glow" else 0.0
		for foot in ["foot.L", "foot.R"]:
			var fm := _mount(p.veh_skel, foot, "wheels", id)
			if fm == null: continue
			var x := 0.1605 if foot == "foot.L" else -0.1605
			for k in 4:  # a sleeve on each of the four wheels, so the painted hub still shows
				cyl(fm, 0.0385, 0.0385, 0.03, Vector3(x + (0.066 if k % 2 else -0.066), 0.037, 0.066 if k < 2 else -0.142), Color(str(item(id).color)), Vector3(0, 0, 90), glow, 24)

static func _ride_mount(p: Node, bone: String, slot: String) -> Node3D:
	var sk: Skeleton3D = p.get("veh_skel")
	if sk and sk.find_bone(bone) >= 0:
		return _mount(sk, bone, slot, "")
	if p.visual == null: return null
	var n := Node3D.new()
	n.name = "Gear_" + slot
	n.set_meta("srs_gear", slot)
	p.visual.add_child(n)
	return n

static func tint_vehicle(visual: Node3D, tint: Color, p: Node):
	var skip := []
	if p.get("rider_lod1"): skip.append(p.rider_lod1)
	for mi: MeshInstance3D in visual.find_children("*", "MeshInstance3D", true, false):
		var inside_rider := false
		var n: Node = mi
		while n and n != visual:
			if n.name.begins_with("wardrobe_") or n.name.begins_with("Gear_") or n in skip: inside_rider = true; break
			n = n.get_parent()
		if inside_rider or mi.mesh == null or mi.name == "LampLens": continue
		var src := mi.get_active_material(0)
		if src is StandardMaterial3D:
			var m: StandardMaterial3D = src.duplicate()
			m.albedo_color = m.albedo_color * tint
			mi.material_override = m


static func _costume(sk: Skeleton3D,id: String):
	_festival(sk,id,"costume","spine")
