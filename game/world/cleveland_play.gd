extends RefCounted
## Cleveland Park Zoo Entry Playground (October 2026 $3.3M renovation).
## Standalone Godot runtime module for the renovated play area between
## Cleveland Park Drive and the Prisma Health Swamp Rabbit Trail, next to
## the Greenville Zoo (SW Shelter #2 / old #30 through NE Shelter #1 / old #29).
##
## Built by: assets-src/landmarks/cleveland_play_build.py
## Assets:   res://assets/v3/cleveland_play/
##   - cleveland_play_grounds.glb  (park_grounds.gdshader: turf, mulch, curbs, walls, walks, fence, boulders, lamps)
##   - cleveland_play_equip.glb    (4-material PBR + LODs: 27-ft GVL tower, 3 orange slides, 10 shaded swings, ninja course, Ages 2-5 Hedra/canopies/alligator, center plaza umbrellas, bike racks, fountains)
##   - cleveland_play_shelter.glb  (30'x45' hip-roof picnic shelter + LODs, instanced at SW Shelter #2 & NE Shelter #1)
##   - cleveland_play_plan.json    (transforms, keep rings, replaced building centroids, colliders, lamps, seats)

const NAME := "Cleveland Park Zoo Entry Playground"
const HOME := "res://assets/v3/cleveland_play/"
const GROUNDS_SHADER := preload("res://world/park_grounds.gdshader")

# Shared Transverse Mercator site frame (exact match to assets-src/landmarks/cleveland_play_geo.py)
const ORIGIN_XZ := Vector2(1375.3, -150.4)
const BASE_Y := -18.92
const YAW := 0.740240  # +42.41 deg CCW: +X_local SW->NE along corridor, +Z_local NW->SE toward Swamp Rabbit Trail

const NEAR_EQUIP := 115.0
const FAR_EQUIP := 520.0
const NEAR_GROUND := 95.0
const FAR_GROUND := 420.0
const NEAR_SHELTER := 90.0
const FAR_SHELTER := 460.0

# Five smoothly graded level pads (local cx, cz, hx, hz, target_y, blend)
const GRADE_PADS := [
	{"id": "shelter_sw", "cx": -66.4, "cz": 0.6, "hx": 6.2, "hz": 8.4, "y": -18.84, "blend": 5.5},
	{"id": "play_sw", "cx": -26.0, "cz": 0.0, "hx": 24.0, "hz": 12.6, "y": -18.92, "blend": 5.5},
	{"id": "plaza_center", "cx": 5.8, "cz": -10.5, "hx": 6.4, "hz": 4.2, "y": -18.62, "blend": 4.5},
	{"id": "play_ne", "cx": 35.5, "cz": -4.2, "hx": 21.5, "hz": 10.6, "y": -18.54, "blend": 5.5},
	{"id": "shelter_ne", "cx": 66.6, "cz": 0.2, "hx": 6.2, "hz": 8.4, "y": -18.40, "blend": 5.5},
]

# Centroids of the two old OSM picnic shelter footprints in buildings.bin/json replaced by our shelters
const REPLACED_SHELTERS := [
	Vector2(1325.2, -105.2),  # old Shelter #30 (SW -> new Shelter #2)
	Vector2(1423.0, -195.4),  # old Shelter #29 (NE -> new Shelter #1)
]

static var _plan: Dictionary = {}
static var _grounds_mat: ShaderMaterial = null
static var _pbr_mats: Dictionary = {}


static func frame() -> Transform3D:
	return Transform3D(Basis(Vector3.UP, YAW), Vector3(ORIGIN_XZ.x, BASE_Y, ORIGIN_XZ.y))


static func plan_xy(p: Vector2) -> Vector2:
	var d := p - ORIGIN_XZ
	var c := cos(YAW)
	var s := sin(YAW)
	return Vector2(d.x * c - d.y * s, d.x * s + d.y * c)


static func world_xy(p: Vector2) -> Vector2:
	var c := cos(YAW)
	var s := sin(YAW)
	return Vector2(ORIGIN_XZ.x + p.x * c + p.y * s, ORIGIN_XZ.y - p.x * s + p.y * c)


static func plan() -> Dictionary:
	if _plan.is_empty():
		var path := HOME + "cleveland_play_plan.json"
		if FileAccess.file_exists(path):
			var parsed = JSON.parse_string(FileAccess.get_file_as_string(path))
			if parsed is Dictionary:
				_plan = parsed
	return _plan


static func keep_rings() -> Array[PackedVector2Array]:
	var out: Array[PackedVector2Array] = []
	for ring in plan().get("keep_rings", []):
		var poly := PackedVector2Array()
		for p in ring:
			poly.append(Vector2(float(p[0]), float(p[1])))
		if poly.size() >= 3:
			out.append(poly)
	return out


## Returns true if an OSM/county building centroid should be suppressed because
## one of the two renovated 30'x45' picnic shelters replaces it.
static func replaces(c: Vector2) -> bool:
	for q: Vector2 in REPLACED_SHELTERS:
		if c.distance_squared_to(q) < 12.0 * 12.0:
			return true
	return false


static func reserve(w: Node) -> void:
	if w.has_method("_index_poly"):
		for ring in keep_rings():
			w._index_poly(ring)


## Smoothly grades the 5 site pads in terrain.img while preserving Cleveland Park Drive
## (lz <= -17.5) and the Prisma Health Swamp Rabbit Trail (lz >= +18.5).
static func grade(terrain: Node) -> void:
	var img: Image = terrain.get("img")
	if img == null:
		return
	var px: float = float(terrain.get("px"))
	var origin: Vector2 = terrain.get("origin")
	var lo := Vector2i(((ORIGIN_XZ - Vector2(92.0, 92.0) - origin) / px).floor())
	var hi := Vector2i(((ORIGIN_XZ + Vector2(92.0, 92.0) - origin) / px).ceil())
	for j in range(maxi(0, lo.y), mini(img.get_height(), hi.y)):
		for i in range(maxi(0, lo.x), mini(img.get_width(), hi.x)):
			var wp := origin + Vector2(i, j) * px
			var lp := plan_xy(wp)
			if absf(lp.x) > 84.0 or lp.y < -20.0 or lp.y > 21.0:
				continue
			var best_w := 0.0
			var num := 0.0
			var den := 0.0
			for p: Dictionary in GRADE_PADS:
				var dx := maxf(0.0, absf(lp.x - float(p.cx)) - float(p.hx))
				var dz := maxf(0.0, absf(lp.y - float(p.cz)) - float(p.hz))
				var dist := sqrt(dx * dx + dz * dz)
				var blend := float(p.blend)
				if dist >= blend:
					continue
				var w := 1.0 - smoothstep(0.0, blend, dist)
				if w > 0.0:
					best_w = maxf(best_w, w)
					num += w * float(p.y)
					den += w
			if best_w <= 0.0:
				continue
			var road_guard := smoothstep(-19.2, -15.2, lp.y)
			var trail_guard := 1.0 - smoothstep(15.5, 19.8, lp.y)
			var w_eff := best_w * road_guard * trail_guard
			if w_eff > 0.0:
				var cur := img.get_pixel(i, j).r
				img.set_pixel(i, j, Color(lerpf(cur, num / den, w_eff), 0.0, 0.0))


## Finished pad top elevation for walkers/cyclists (NAN outside the 5 graded pads).
static func floor_y(at: Vector2) -> float:
	var lp := plan_xy(at)
	if absf(lp.x) > 76.0 or absf(lp.y) > 16.0:
		return NAN
	# Shelter pads (top +0.08 m above pad grade)
	if absf(lp.x + 66.4) <= 5.3 and absf(lp.y - 0.6) <= 7.6:
		return -18.84 + 0.08
	if absf(lp.x - 66.6) <= 5.3 and absf(lp.y - 0.2) <= 7.6:
		return -18.40 + 0.08
	# SW Big-Kid & Ninja Lobe (+0.045 m turf / +0.035 m mulch)
	if lp.x >= -49.6 and lp.x <= -1.4 and lp.y >= -12.0 and lp.y <= 11.6:
		return -18.92 + 0.045
	# Center Gathering Plaza (+0.055 m concrete)
	if lp.x >= -0.8 and lp.x <= 12.4 and lp.y >= -14.0 and lp.y <= -6.2:
		return -18.62 + 0.055
	# NE Ages 2-5 Lobe (+0.045 m turf)
	if lp.x >= 13.0 and lp.x <= 57.2 and lp.y >= -12.4 and lp.y <= 4.8:
		return -18.54 + 0.045
	return NAN


static func grounds_material() -> ShaderMaterial:
	if _grounds_mat == null:
		_grounds_mat = ShaderMaterial.new()
		_grounds_mat.shader = GROUNDS_SHADER
	return _grounds_mat


static func _pbr_mat(key: String) -> StandardMaterial3D:
	if _pbr_mats.has(key):
		return _pbr_mats[key]
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	match key:
		"gloss":
			m.roughness = 0.32
			m.metallic = 0.06
		"metal":
			m.roughness = 0.34
			m.metallic = 0.72
		"canopy":
			m.roughness = 0.86
			m.metallic = 0.0
		"skylight":
			m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			m.albedo_color = Color(0.85, 0.94, 1.0, 0.38)
			m.roughness = 0.12
			m.metallic = 0.05
		"roof":
			m.roughness = 0.42
			m.metallic = 0.55
		_:
			m.roughness = 0.65
	_pbr_mats[key] = m
	return m


## Loads a GLB via Godot's ResourceLoader when imported, or falls back cleanly
## to runtime GLTFDocument loading when unimported (safe for isolated tests).
static func _load_glb(res_path: String) -> Node3D:
	if ResourceLoader.exists(res_path):
		var res = ResourceLoader.load(res_path)
		if res is PackedScene:
			return res.instantiate() as Node3D
	var abs_path := ProjectSettings.globalize_path(res_path)
	if not FileAccess.file_exists(abs_path):
		push_error("ClevelandPlay: missing GLB " + res_path)
		return null
	var doc := GLTFDocument.new()
	var state := GLTFState.new()
	var err := doc.append_from_file(abs_path, state)
	if err != OK:
		push_error("ClevelandPlay: GLTFDocument failed (%d) for %s" % [err, res_path])
		return null
	return doc.generate_scene(state) as Node3D


static func _style_grounds(node: Node3D) -> void:
	for m: MeshInstance3D in node.find_children("*", "MeshInstance3D", true, false):
		m.material_override = grounds_material()
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if m.name.ends_with("_far"):
			m.visibility_range_begin = NEAR_GROUND
			m.visibility_range_end = FAR_GROUND
		else:
			m.visibility_range_begin = 0.0
			m.visibility_range_end = NEAR_GROUND


static func _style_equip(node: Node3D) -> void:
	for m: MeshInstance3D in node.find_children("*", "MeshInstance3D", true, false):
		var is_far := m.name.ends_with("_far")
		if "metal" in m.name:
			m.material_override = _pbr_mat("metal")
		elif "canopy" in m.name:
			m.material_override = _pbr_mat("canopy")
		elif "skylight" in m.name:
			m.material_override = _pbr_mat("skylight")
			m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		else:
			m.material_override = _pbr_mat("gloss")
		if is_far:
			m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			m.visibility_range_begin = NEAR_EQUIP
			m.visibility_range_end = FAR_EQUIP
		else:
			m.visibility_range_begin = 0.0
			m.visibility_range_end = NEAR_EQUIP


static func _style_shelter(node: Node3D) -> void:
	for m: MeshInstance3D in node.find_children("*", "MeshInstance3D", true, false):
		var is_far := m.name.ends_with("_far")
		if "roof" in m.name:
			m.material_override = _pbr_mat("roof")
		else:
			m.material_override = grounds_material()
		if is_far:
			m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			m.visibility_range_begin = NEAR_SHELTER
			m.visibility_range_end = FAR_SHELTER
		else:
			m.visibility_range_begin = 0.0
			m.visibility_range_end = NEAR_SHELTER


static func _make_shape(entry: Dictionary) -> Shape3D:
	if str(entry.get("kind", "box")) == "cylinder":
		var cs := CylinderShape3D.new()
		cs.radius = float(entry.radius)
		cs.height = float(entry.height)
		return cs
	var bs := BoxShape3D.new()
	var sz: Array = entry.size
	bs.size = Vector3(float(sz[0]), float(sz[1]), float(sz[2]))
	return bs


static func _register_colliders(w: Node, site_root: Node3D) -> int:
	var xf_site := frame()
	var use_world_collide := w != null and w.has_method("_collide")
	var body: StaticBody3D = null
	if not use_world_collide:
		body = StaticBody3D.new()
		body.name = "ClevelandPlayCollision"
		site_root.add_child(body)
	var count := 0
	var d := plan()
	for entry: Dictionary in d.get("colliders", []):
		var shape := _make_shape(entry)
		var p: Array = entry.pos
		var local_xf := Transform3D(Basis(Vector3.UP, float(entry.get("yaw", 0.0))), Vector3(float(p[0]), float(p[1]), float(p[2])))
		if use_world_collide:
			w._collide(shape, xf_site * local_xf)
		else:
			var col := CollisionShape3D.new()
			col.name = str(entry.get("name", "col_%d" % count))
			col.shape = shape
			col.transform = local_xf
			body.add_child(col)
		count += 1
	var sh_cols: Array = d.get("shelter_colliders_local", [])
	for sh: Dictionary in d.get("shelters", []):
		var lp: Array = sh.local
		var sh_xf := Transform3D(Basis.IDENTITY, Vector3(float(lp[0]), float(lp[1]), float(lp[2])))
		for entry: Dictionary in sh_cols:
			var shape := _make_shape(entry)
			var p: Array = entry.pos
			var c_xf := sh_xf * Transform3D(Basis(Vector3.UP, float(entry.get("yaw", 0.0))), Vector3(float(p[0]), float(p[1]), float(p[2])))
			if use_world_collide:
				w._collide(shape, xf_site * c_xf)
			else:
				var col := CollisionShape3D.new()
				col.name = "%s_%s_%d" % [str(sh.id), str(entry.get("name", "c")), count]
				col.shape = shape
				col.transform = c_xf
				body.add_child(col)
			count += 1
	return count


## Main world_builder hook: instantiates visuals, colliders, lamp pool marks, and seats.
static func add(w: Node3D) -> Node3D:
	var root := Node3D.new()
	root.name = "ClevelandParkPlayground"
	root.transform = frame()
	w.add_child(root)

	var is_server := bool(w.get("server")) if w.get("server") != null else false
	if not is_server:
		var grounds := _load_glb(HOME + "cleveland_play_grounds.glb")
		if grounds:
			grounds.name = "cleveland_play_grounds"
			_style_grounds(grounds)
			root.add_child(grounds)

		var equip := _load_glb(HOME + "cleveland_play_equip.glb")
		if equip:
			equip.name = "cleveland_play_equip"
			_style_equip(equip)
			root.add_child(equip)

		for sh: Dictionary in plan().get("shelters", []):
			var sh_node := _load_glb(HOME + "cleveland_play_shelter.glb")
			if sh_node:
				sh_node.name = str(sh.id)
				var lp: Array = sh.local
				sh_node.position = Vector3(float(lp[0]), float(lp[1]), float(lp[2]))
				_style_shelter(sh_node)
				root.add_child(sh_node)

	_register_colliders(w, root)

	if w.has_method("_pool_mark"):
		for lm: Array in plan().get("lamps", []):
			w._pool_mark(Vector3(float(lm[0]), float(lm[1]), float(lm[2])))

	var seats = w.get("seats")
	if seats is Array:
		for s: Array in plan().get("seats", []):
			seats.append([Vector3(float(s[0]), float(s[1]), float(s[2])), float(s[3])])

	return root


## Standalone builder for isolated test scenes (no world_builder required).
static func build_standalone(parent: Node3D) -> Node3D:
	return add(parent)
