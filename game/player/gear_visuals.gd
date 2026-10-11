extends RefCounted
# b32 wearable and ride-kit accessories: cheap primitive meshes (PS1/PS2 style), attached to the rider's
# skeleton with BoneAttachment3D or to the vehicle. The equipped ids live in appearance.gear {slot: id}
# (player.gd normalize keeps them, so co-op peers see the same kit through the replicated look).
# Positions are authored in the rider's rest space (rider faces -Z, head bone at y 1.55) and converted to
# bone space with the bone's global rest, like the jetpack mount, so they follow every animation.
const DATA := "res://data/lifestyle.json"
const RIDER_SLOTS := ["head", "helmet", "neck", "back", "jersey", "trailkit"]
const RIDE_SLOTS := ["bell", "light", "basket", "flag", "streamers", "paint", "wheels", "deck"]
const SLOTS := RIDER_SLOTS + RIDE_SLOTS
const TUCK_HAIR := ["afro", "bun", "cap", "curls"]  # bulky hair hides under a hat (b36: every style shows tucked + its under piece)
static var _items := {}
static var _mats := {}

static func items() -> Dictionary:
	if _items.is_empty() and FileAccess.file_exists(DATA):
		var d = JSON.parse_string(FileAccess.get_file_as_string(DATA))
		if d is Dictionary:
			for it in d.get("progression", {}).get("items", []):
				if it.get("kind", "") == "accessory": _items[it.id] = it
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
	return not riding_helmet and not helmet_outfit and equipped(a, "head") != ""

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
	if hat_on(a, riding_helmet, helmet_outfit): _hat(sk, equipped(a, "head"))
	if (riding_helmet or helmet_outfit) and equipped(a, "helmet") != "": _helmet_addon(sk, equipped(a, "helmet"))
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

static func _hat(sk: Skeleton3D, id: String):
	var h := _mount(sk, "head", "head", id)
	if h == null: return
	var c := Color(str(item(id).get("color", "777777")))
	var dark := c.darkened(0.35)
	match id:
		# b36: the brimmed hats and the visor sit down on the head (brim just above the brow, like the riding helmet's
		# front lip at 1.656 m) instead of perching on the crown with a gap under the brim
		"hat_bucket_reedy":
			cyl(h, 0.118, 0.135, 0.11, Vector3(0, 1.73, -0.01), c)
			cyl(h, 0.19, 0.2, 0.014, Vector3(0, 1.675, -0.01), c.darkened(0.08))
			cyl(h, 0.136, 0.136, 0.02, Vector3(0, 1.69, -0.01), dark)
		"hat_straw_market":
			cyl(h, 0.11, 0.125, 0.095, Vector3(0, 1.735, -0.01), c)
			cyl(h, 0.26, 0.26, 0.01, Vector3(0, 1.687, -0.01), c.lightened(0.05))
			cyl(h, 0.127, 0.127, 0.026, Vector3(0, 1.703, -0.01), Color("6b3a2a"))
		"hat_beanie_paris":
			# b36: pulled down to the brow (the riding helmet's front lip height) so the cuff closes over the hair
			# under it (hair_tucked + hair_under_<style>) instead of perching on the crown
			ball(h, 0.14, Vector3(0, 1.72, -0.005), c, Vector3(1.0, 0.82, 1.0))
			cyl(h, 0.144, 0.144, 0.05, Vector3(0, 1.665, -0.005), dark)
			ball(h, 0.035, Vector3(0, 1.845, -0.005), c.lightened(0.25))
		"hat_visor_ballpark":
			var band := cyl(h, 0.137, 0.137, 0.035, Vector3(0, 1.69, -0.005), c)
			(band.mesh as CylinderMesh).cap_top = false  # an open visor band: no lid for the crown to poke through
			(band.mesh as CylinderMesh).cap_bottom = false
			var bm := (band.material_override as BaseMaterial3D).duplicate() as BaseMaterial3D  # mat() is shared
			bm.cull_mode = BaseMaterial3D.CULL_DISABLED
			band.material_override = bm
			box(h, Vector3(0.21, 0.012, 0.13), Vector3(0, 1.68, -0.192), c, Vector3(-8, 0, 0))  # starts at the band, not inside the brow
		"hat_ranger":
			cyl(h, 0.105, 0.122, 0.12, Vector3(0, 1.74, -0.01), c)
			cyl(h, 0.235, 0.235, 0.012, Vector3(0, 1.682, -0.01), c.darkened(0.1))
			cyl(h, 0.124, 0.124, 0.024, Vector3(0, 1.698, -0.01), Color("3d2a1c"))
			box(h, Vector3(0.03, 0.03, 0.006), Vector3(0, 1.71, -0.125), Color("e3bb63"))
		_:
			cyl(h, 0.12, 0.13, 0.1, Vector3(0, 1.8, -0.01), c)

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
	var id: String = fits.call("bell")
	if id != "" and bars:
		var c := Color(str(item(id).color))
		cyl(bars, 0.032, 0.036, 0.03, Vector3(-0.17, 1.005, -0.42), c, Vector3.ZERO, 0.2)
		box(bars, Vector3(0.02, 0.03, 0.02), Vector3(-0.17, 0.98, -0.42), Color("3a3a3a"))
	id = fits.call("light")
	if id != "" and bars:
		box(bars, Vector3(0.08, 0.065, 0.1), Vector3(0, 0.93, -0.5), Color("2b2b2b"))
		ball(bars, 0.032, Vector3(0, 0.93, -0.555), Color(str(item(id).color)), Vector3(1, 1, 0.5), 3.0)
		var head := visual.get_node_or_null("CycleHeadlight")
		if head:
			head.spot_range = 31.0
			head.light_energy = 2.4
			head.spot_angle = 34.0
	id = fits.call("basket")
	if id != "" and bars:
		var c := Color(str(item(id).color))
		box(bars, Vector3(0.38, 0.22, 0.28), Vector3(0, 0.82, -0.64), c)
		box(bars, Vector3(0.4, 0.03, 0.3), Vector3(0, 0.935, -0.64), c.darkened(0.25))
		for q in [Vector3(-0.09, 0.95, -0.6), Vector3(0.06, 0.955, -0.66), Vector3(0.0, 0.97, -0.58)]:
			ball(bars, 0.048, q, Color("f0955a"))
	id = fits.call("streamers")
	if id != "" and bars:
		var cols := [Color("e14b4b"), Color("f2c14e"), Color("5aa469")]
		for side in [-1.0, 1.0]:
			for i in 3:
				box(bars, Vector3(0.012, 0.2, 0.004), Vector3(side * (0.29 + i * 0.012), 0.88, -0.42 + (i - 1) * 0.012), cols[i], Vector3(10 * (i - 1), 0, side * 8))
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
			var x := 0.14 if foot == "foot.L" else -0.14
			for k in 4:
				cyl(fm, 0.032, 0.032, 0.026, Vector3(x, 0.033, -0.105 + k * 0.07), Color(str(item(id).color)), Vector3(0, 0, 90), glow)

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
