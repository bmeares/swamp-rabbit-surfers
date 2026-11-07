extends RefCounted
# b32 wearable and ride-kit accessories: cheap primitive meshes (PS1/PS2 style), attached to the rider's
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

static func _hat(sk: Skeleton3D, id: String):
	var h := _mount(sk, "head", "head", id)
	if h == null: return
	var c := Color(str(item(id).get("color", "777777")))
	var dark := c.darkened(0.35)
	id=str(item(id).get("base_hat",id))
	match id:
		"party_hat_frog":
			ball(h,.16,Vector3(0,1.735,0),c,Vector3(1,.75,1))
			for side in [-1,1]:
				ball(h,.067,Vector3(side*.095,1.84,-.075),c)
				ball(h,.043,Vector3(side*.095,1.85,-.125),Color("f5eacb"),Vector3(1,1,.45))
				ball(h,.021,Vector3(side*.095,1.85,-.15),Color("25394b"),Vector3(1,1,.4))
			box(h,Vector3(.20,.025,.13),Vector3(0,1.70,-.15),c.lightened(.1))
		"party_hat_ballpark":
			ball(h,.15,Vector3(0,1.735,0),c,Vector3(1,.72,1))
			ball(h,.14,Vector3(0,1.69,-.15),c,Vector3(1,.1,1.3))
			ball(h,.032,Vector3(0,1.76,-.145),Color("f5eacb"),Vector3(1,1,.2))
		"party_hat_ranger":
			cyl(h,.11,.14,.15,Vector3(0,1.76,0),c)
			cyl(h,.25,.25,.025,Vector3(0,1.69,0),c)
			cyl(h,.141,.141,.035,Vector3(0,1.72,0),Color("617b4a"))
			ball(h,.025,Vector3(0,1.76,-.142),Color("e8c547"),Vector3(1,1,.2))
		"party_hat_chef":
			cyl(h,.13,.14,.17,Vector3(0,1.77,0),c)
			for at in [Vector3(-.09,1.91,0),Vector3(.09,1.91,0),Vector3(0,1.95,-.035)]: ball(h,.105,at,c)
		"party_hat_hardhat":
			ball(h,.17,Vector3(0,1.75,0),c,Vector3(1,.68,1))
			cyl(h,.19,.19,.025,Vector3(0,1.69,0),c)
			box(h,Vector3(.025,.10,.28),Vector3(0,1.78,0),c.lightened(.15))
		"party_hat_firefly":
			ball(h,.15,Vector3(0,1.73,0),c,Vector3(1,.6,1))
			for side in [-1,1]:
				cyl(h,.012,.012,.20,Vector3(side*.095,1.88,0),Color("25394b"),Vector3(0,0,side*-20))
				ball(h,.035,Vector3(side*.13,1.98,0),Color("edd274"),Vector3.ONE,.2)
		"party_hat_rabbit":
			cyl(h,.14,.14,.035,Vector3(0,1.70,0),c)
			for side in [-1,1]:
				ball(h,.075,Vector3(side*.075,1.88,0),Color("f5eacb"),Vector3(.6,2.3,.5))
				ball(h,.048,Vector3(side*.075,1.89,-.028),Color("ef96bf"),Vector3(.5,2.2,.3))
		"party_hat_duck":
			ball(h,.155,Vector3(0,1.74,-.01),c,Vector3(1,.84,1))
			box(h,Vector3(.23,.04,.18),Vector3(0,1.69,-.19),Color("f39439"))
			for side in [-1,1]:
				ball(h,.032,Vector3(side*.075,1.79,-.13),Color("f9f5dd"))
				ball(h,.014,Vector3(side*.075,1.79,-.155),Color("25394b"))
		"party_hat_wizard":
			cyl(h,0,.18,.47,Vector3(0,1.94,0),c,Vector3(0,0,-12))
			cyl(h,.235,.235,.025,Vector3(0,1.70,0),c)
			for at in [Vector3(-.06,1.84,-.13),Vector3(.02,2.00,-.08),Vector3(.06,1.76,-.16)]:
				box(h,Vector3(.045,.045,.01),at,Color("ffe194"),Vector3(0,0,45))
		"party_hat_propeller":
			ball(h,.15,Vector3(0,1.735,0),c,Vector3(1,.7,1))
			box(h,Vector3(.22,.02,.12),Vector3(0,1.69,-.16),Color("f08a6c"))
			cyl(h,.018,.018,.12,Vector3(0,1.9,0),Color("e8c547"))
			box(h,Vector3(.44,.018,.06),Vector3(0,1.96,0),Color("f08a6c"),Vector3(0,25,0))
			box(h,Vector3(.06,.018,.44),Vector3(0,1.96,0),Color("70baf0"),Vector3(0,25,0))
		"party_hat_pirate":
			cyl(h,.12,.14,.16,Vector3(0,1.78,0),c)
			cyl(h,.29,.29,.035,Vector3(0,1.70,0),c,Vector3.ZERO,0,3)
			box(h,Vector3(.10,.075,.015),Vector3(0,1.79,-.145),Color("f5eacb"))
		"party_hat_antenna":
			cyl(h,.14,.15,.07,Vector3(0,1.71,0),c)
			cyl(h,.018,.018,.22,Vector3(0,1.84,0),c)
			ball(h,.045,Vector3(0,1.98,0),Color("ef96bf"),Vector3.ONE,.35)
		"party_hat_topper":
			cyl(h,.135,.135,.30,Vector3(0,1.84,0),c)
			cyl(h,.24,.24,.025,Vector3(0,1.69,0),c)
			cyl(h,.138,.138,.055,Vector3(0,1.745,0),Color("e8c547"))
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


# Foam costume pieces follow the torso and wrists, with no collision/gameplay modifiers.
static func _costume(sk: Skeleton3D,id: String):
	var h:=_mount(sk,"spine","costume",id)
	if h==null: return
	var color:=Color(str(item(id).get("color","ffffff")))
	match id:
		"party_costume_frog":
			ball(h,.31,Vector3(0,1.12,0),color,Vector3(1,1.14,.8))
			ball(h,.23,Vector3(0,1.12,-.20),Color("d8df97"),Vector3(1,1.1,.16))
			for at in [Vector3(-.17,1.29,.18),Vector3(.16,1.17,.23),Vector3(-.08,.94,.20)]: ball(h,.055,at,color.darkened(.25),Vector3(1,1,.2))
		"party_costume_ranger":
			for side in [-1,1]:
				box(h,Vector3(.19,.38,.05),Vector3(side*.14,1.19,-.16),color)
				box(h,Vector3(.11,.10,.035),Vector3(side*.14,1.08,-.21),color.darkened(.12))
			box(h,Vector3(.30,.35,.14),Vector3(0,1.17,.24),Color("617b4a"))
			cyl(h,.065,.065,.34,Vector3(0,1.38,.28),color,Vector3(0,0,90))
			ball(h,.038,Vector3(-.14,1.28,-.20),Color("e8c547"),Vector3(1,1,.2))
		"party_costume_slugger":
			box(h,Vector3(.39,.39,.035),Vector3(0,1.17,-.165),Color("ede9dc"))
			for i in 3: ball(h,.012,Vector3(0,1.30-i*.10,-.19),color)
			for side in [-1,1]: box(h,Vector3(.025,.39,.015),Vector3(side*.17,1.17,-.19),color)
			box(h,Vector3(.10,.025,.015),Vector3(.10,1.28,-.20),color)
			box(h,Vector3(.025,.12,.015),Vector3(.13,1.23,-.20),color,Vector3(0,0,-15))
		"party_costume_mechanic":
			for side in [-1,1]:
				box(h,Vector3(.20,.38,.05),Vector3(side*.14,1.19,-.17),color)
				box(h,Vector3(.025,.32,.02),Vector3(side*.14,1.20,-.205),Color("f3eee0"))
			box(h,Vector3(.47,.07,.08),Vector3(0,.96,-.12),Color("76523c"))
			box(h,Vector3(.05,.22,.035),Vector3(.18,.95,-.19),Color("a8bec9"))
			for side in [-1,1]: box(h,Vector3(.035,.07,.035),Vector3(.18+side*.035,1.07,-.19),Color("a8bec9"))
		"party_costume_chef":
			box(h,Vector3(.40,.48,.025),Vector3(0,1.05,-.18),color)
			box(h,Vector3(.16,.14,.025),Vector3(0,1.32,-.17),color)
			box(h,Vector3(.15,.10,.015),Vector3(0,1.09,-.20),Color("d3d1c4"))
			for side in [-1,1]: box(h,Vector3(.025,.26,.02),Vector3(side*.16,1.29,-.14),color)
		"party_costume_lifeguard":
			for side in [-1,1]: box(h,Vector3(.19,.38,.08),Vector3(side*.14,1.20,-.17),color)
			var ring:=TorusMesh.new();ring.inner_radius=.16;ring.outer_radius=.26;ring.rings=16;ring.ring_segments=8
			_mesh(h,ring,Vector3(0,1.17,.26),Color("f3c75d"),Vector3(90,0,0))
			box(h,Vector3(.17,.045,.025),Vector3(0,1.21,-.23),Color("f5eacb"))
			box(h,Vector3(.045,.17,.025),Vector3(0,1.21,-.23),Color("f5eacb"))
		"party_costume_busker":
			box(h,Vector3(.11,.34,.035),Vector3(-.10,1.25,-.17),color,Vector3(0,0,-12))
			ball(h,.18,Vector3(.03,1.08,.27),Color("b17c4c"),Vector3(.9,1.18,.35))
			ball(h,.13,Vector3(.03,1.28,.27),Color("b17c4c"),Vector3(1,1,.35))
			box(h,Vector3(.065,.39,.05),Vector3(.03,1.51,.27),Color("76523c"))
			for x in [-.015,0,.015]: box(h,Vector3(.004,.55,.006),Vector3(.03+x,1.30,.33),Color("e5d9bc"))
		"party_costume_firefly":
			ball(h,.22,Vector3(0,1.02,.27),color,Vector3(.9,1.35,.65),.12)
			for side in [-1,1]:
				ball(h,.20,Vector3(side*.23,1.25,.26),Color("c4d5bb"),Vector3(1.1,.65,.14))
				ball(h,.16,Vector3(side*.20,1.06,.28),Color("b0c7a4"),Vector3(1,.65,.14))
		"party_costume_duck":
			ball(h,.32,Vector3(0,1.12,-.025),color,Vector3(1,1.16,.85))
			ball(h,.19,Vector3(0,1.09,-.25),Color("fff2ae"),Vector3(1,1.2,.2))
			for side in [-1,1]: ball(h,.20,Vector3(side*.30,1.13,.01),color,Vector3(.4,1,.8))
			ball(h,.11,Vector3(0,1.0,.28),color,Vector3(1,.8,1.5))
		"party_costume_robot":
			box(h,Vector3(.57,.52,.37),Vector3(0,1.17,0),color)
			box(h,Vector3(.34,.20,.025),Vector3(0,1.21,-.20),Color("25394b"))
			for i in 3: ball(h,.027,Vector3(-.09+i*.09,1.21,-.225),[Color("5fc9b8"),Color("e8c547"),Color("f08a6c")][i],Vector3.ONE,.2)
			for side in [-1,1]: cyl(h,.075,.075,.12,Vector3(side*.35,1.34,0),Color("e8c547"),Vector3(0,0,90))
		"party_costume_wizard", "party_costume_hero", "party_costume_pirate":
			var cape_color:=color if id!="party_costume_pirate" else Color("a63d40")
			var arrays:=[]; arrays.resize(Mesh.ARRAY_MAX)
			arrays[Mesh.ARRAY_VERTEX]=PackedVector3Array([Vector3(-.22,1.43,.18),Vector3(.22,1.43,.18),Vector3(.42,.62,.34),Vector3(-.42,.62,.34)])
			arrays[Mesh.ARRAY_NORMAL]=PackedVector3Array([Vector3.BACK,Vector3.BACK,Vector3.BACK,Vector3.BACK])
			arrays[Mesh.ARRAY_INDEX]=PackedInt32Array([0,1,2,0,2,3])
			var mesh:=ArrayMesh.new(); mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
			var cape:=_mesh(h,mesh,Vector3.ZERO,cape_color)
			cape.name="PartyCape"; var material:=mat(cape_color).duplicate() as StandardMaterial3D; material.cull_mode=BaseMaterial3D.CULL_DISABLED; cape.material_override=material
			if id=="party_costume_hero":
				ball(h,.115,Vector3(0,1.22,-.17),Color("e8c547"),Vector3(1,1,.15))
				for side in [-1,1]: ball(h,.035,Vector3(side*.04,1.28,-.194),Color("f5eacb"),Vector3(.5,1.7,.3))
			elif id=="party_costume_wizard":
				cyl(h,.24,.35,.48,Vector3(0,.80,0),color)
			else:
				for side in [-1,1]: box(h,Vector3(.16,.08,.30),Vector3(side*.27,1.41,0),Color("e8c547"))
		"party_costume_space":
			box(h,Vector3(.36,.40,.18),Vector3(0,1.18,.25),color)
			for side in [-1,1]:
				cyl(h,.09,.09,.38,Vector3(side*.14,1.17,.32),Color("a8bec9"))
				cyl(h,.11,.11,.035,Vector3(side*.14,.98,.32),Color("f08a6c"))
			box(h,Vector3(.24,.19,.06),Vector3(0,1.25,-.17),color)
			for i in 3: box(h,Vector3(.035,.035,.015),Vector3(-.06+i*.06,1.25,-.21),[Color("5fc9b8"),Color("f08a6c"),Color("70baf0")][i])
