# Renovated Nicholtown Community Center (112 Rebecca Street, Greenville, SC 29607).
# Rebuilt from City of Greenville 2026 renovation references, County/City GIS footprints,
# and the 4 m elevation heightmap. Generator: assets-src/landmarks/nicholtown_center.py.
extends RefCounted

const HOME := "res://assets/v3/nicholtown/"
const GLB_PATH := HOME + "nicholtown_center.glb"
const JSON_PATH := HOME + "nicholtown_center.json"
const SHADER := preload("res://world/nicholtown_center.gdshader")

const PIVOT := Vector3(2042.6, 13.85, 531.4)
const NEAR := 95.0
const FAR := 650.0
const SIGN_FAR := 420.0

# World-space Rect2 suppressing generic park picnic shelters, swingsets, tables, and interior Duke poles
const PARK_EXCLUDE_RECT := Rect2(2017.6, 497.4, 51.0, 90.0)

static var _plan: Dictionary = {}
static var _paint: ShaderMaterial
static var _floor_ready := false
static var _floor_cm := PackedInt32Array()
static var _floor_origin := Vector2.ZERO
static var _floor_step := 0.5
static var _floor_wide := 0
static var _floor_deep := 0
static var _floor_box := Rect2()


static func plan() -> Dictionary:
	if _plan.is_empty():
		var raw := FileAccess.get_file_as_string(JSON_PATH)
		if not raw.is_empty():
			var parsed: Variant = JSON.parse_string(raw)
			if parsed is Dictionary:
				_plan = parsed
	return _plan


static func paint() -> ShaderMaterial:
	if _paint == null:
		_paint = ShaderMaterial.new()
		_paint.shader = SHADER
	return _paint


static func pivot() -> Vector3:
	return PIVOT


static func markers() -> Dictionary:
	return plan().get("markers", {})


static func bounds_world() -> AABB:
	var bw: Dictionary = plan().get("bounds_world", {})
	if bw.is_empty():
		return AABB(PIVOT - Vector3(25, 4, 34), Vector3(51, 15, 90))
	var lo: Array = bw.min
	var hi: Array = bw.max
	var p0 := Vector3(lo[0], lo[1], lo[2])
	var p1 := Vector3(hi[0], hi[1], hi[2])
	return AABB(p0, p1 - p0)


# Exclusion polygons for world_builder.lm_keep (suppresses scatter trees, bushes, generic props, lamps).
static func keep_rings() -> Array:
	var rings := []
	for ring: Array in plan().get("keep_rings", []):
		var packed := PackedVector2Array()
		for p: Array in ring:
			packed.append(Vector2(p[0], p[1]))
		if packed.size() >= 3:
			rings.append(packed)
	return rings


# Fast exclusion check for park furniture (generic picnic shelter, swing set, picnic tables, interior poles).
static func exclude_park_prop(p: Vector2) -> bool:
	return PARK_EXCLUDE_RECT.has_point(p)


# Smoothly grade the 4 m heightmap pads for the Main Center, Gym Wing, and North Shelter
# while preserving Rebecca Street and its sidewalk (x >= 2066.6) untouched.
static func grade(terrain: Node) -> void:
	if terrain == null:
		return
	var img: Image = terrain.get("img")
	if img == null:
		return
	var px: float = float(terrain.px)
	var origin: Vector2 = terrain.origin
	var pads: Array = plan().get("grade_pads_local", [])
	if pads.is_empty():
		return
	var lo := Vector2i(((Vector2(PIVOT.x - 32.0, PIVOT.z - 40.0) - origin) / px).floor())
	var hi := Vector2i(((Vector2(PIVOT.x + 28.0, PIVOT.z + 62.0) - origin) / px).ceil())
	for j in range(maxi(0, lo.y), mini(img.get_height(), hi.y + 1)):
		for i in range(maxi(0, lo.x), mini(img.get_width(), hi.x + 1)):
			var wp := origin + Vector2(i, j) * px
			var lx := wp.x - PIVOT.x
			var lz := wp.y - PIVOT.z
			var street_protect := 1.0 - smoothstep(19.5, 24.0, lx)
			if street_protect <= 0.0:
				continue
			var best_w := 0.0
			var best_y := 0.0
			for pad: Dictionary in pads:
				var dx := maxf(float(pad.x0) - lx, maxf(0.0, lx - float(pad.x1)))
				var dz := maxf(float(pad.z0) - lz, maxf(0.0, lz - float(pad.z1)))
				var d := sqrt(dx * dx + dz * dz)
				var r_out := float(pad.r_out)
				if d >= r_out:
					continue
				var w := (1.0 - smoothstep(float(pad.r_in), r_out, d)) * street_protect
				if w > best_w:
					best_w = w
					best_y = float(pad.y_world)
			if best_w > 0.0:
				var cur := img.get_pixel(i, j).r
				img.set_pixel(i, j, Color(lerpf(cur, best_y, best_w), 0.0, 0.0))


static func _init_floor() -> void:
	if _floor_ready:
		return
	_floor_ready = true
	var f: Dictionary = plan().get("floor", {})
	if f.is_empty():
		return
	_floor_origin = Vector2(float(f.x), float(f.z))
	_floor_step = float(f.get("step", 0.5))
	_floor_wide = int(f.wide)
	_floor_deep = int(f.deep)
	_floor_cm = PackedInt32Array(f.cm)
	_floor_box = Rect2(
		_floor_origin,
		Vector2((_floor_wide - 1) * _floor_step, (_floor_deep - 1) * _floor_step)
	)


# Surface height on the concrete entry plaza, accessible ramp, covered porch, breezeway,
# or north shelter pad; returns NAN outside paved surfaces (matches honor_plaza.gd::floor_y).
static func floor_y(at: Vector2) -> float:
	if not _floor_ready:
		_init_floor()
	if _floor_cm.is_empty() or not _floor_box.has_point(at):
		return NAN
	var q := (at - _floor_origin) / _floor_step
	var ci := clampi(roundi(q.x), 0, _floor_wide - 1)
	var cj := clampi(roundi(q.y), 0, _floor_deep - 1)
	if _floor_cm[cj * _floor_wide + ci] == 0:
		return NAN
	var i := clampi(int(floorf(q.x)), 0, _floor_wide - 2)
	var j := clampi(int(floorf(q.y)), 0, _floor_deep - 2)
	var fx := q.x - float(i)
	var fz := q.y - float(j)
	var sum := 0.0
	var share := 0.0
	for c in 4:
		var ix := i + (c % 2)
		var iz := j + (c / 2)
		var cm := _floor_cm[iz * _floor_wide + ix]
		if cm == 0:
			continue
		var part := absf(1.0 - float(c % 2) - fx) * absf(1.0 - float(c / 2) - fz)
		sum += part * float(cm)
		share += part
	return (sum / share) * 0.01 if share > 1e-6 else NAN


# Load GLB via Godot's native imported PackedScene when up-to-date (or in exported builds),
# or seamlessly via GLTFDocument when the .glb is unimported or newer than its .import cache.
static func _load_scene() -> Node3D:
	var use_imported := OS.has_feature("standalone")
	if not use_imported and FileAccess.file_exists(GLB_PATH + ".import"):
		var imp_txt := FileAccess.get_file_as_string(GLB_PATH + ".import")
		var glb_mtime := FileAccess.get_modified_time(GLB_PATH)
		var imp_mtime := FileAccess.get_modified_time(GLB_PATH + ".import")
		var scn_mtime := imp_mtime
		var path_pos := imp_txt.find("path=\"res://.godot/imported/")
		if path_pos >= 0:
			var q0 := imp_txt.find("\"", path_pos) + 1
			var q1 := imp_txt.find("\"", q0)
			if q1 > q0:
				var scn_path := imp_txt.substr(q0, q1 - q0)
				if FileAccess.file_exists(scn_path):
					scn_mtime = FileAccess.get_modified_time(scn_path)
		use_imported = scn_mtime >= glb_mtime
	if use_imported:
		var packed: Variant = ResourceLoader.load(GLB_PATH)
		if packed is PackedScene:
			var inst := (packed as PackedScene).instantiate()
			if inst is Node3D:
				return inst as Node3D
	var bytes := FileAccess.get_file_as_bytes(GLB_PATH)
	if bytes.is_empty():
		push_error("NicholtownCenter: missing GLB at " + GLB_PATH)
		return null
	var doc := GLTFDocument.new()
	var state := GLTFState.new()
	var err := doc.append_from_buffer(bytes, "", state)
	if err != OK:
		push_error("NicholtownCenter: GLTFDocument failed (%d) for %s" % [err, GLB_PATH])
		return null
	var scene := doc.generate_scene(state)
	return scene as Node3D if scene is Node3D else null


static func _convert_colonly(root: Node3D) -> int:
	var bodies := 0
	var to_convert: Array[MeshInstance3D] = []
	for child in root.find_children("*", "MeshInstance3D", true, false):
		var mi := child as MeshInstance3D
		if mi.name.ends_with("-colonly"):
			to_convert.append(mi)
	for mi in to_convert:
		if mi.mesh != null:
			var body := StaticBody3D.new()
			body.name = mi.name.trim_suffix("-colonly") + "_col"
			body.transform = mi.transform
			var shape := CollisionShape3D.new()
			shape.shape = mi.mesh.create_trimesh_shape()
			body.add_child(shape)
			mi.get_parent().add_child(body)
			bodies += 1
		mi.get_parent().remove_child(mi)
		mi.queue_free()
	return bodies


# Instantiate Nicholtown Community Center onto `parent` (typically world_builder).
# Handles near/far LOD ranges, night_only glow group, pooled night lights, and static colliders.
static func add(w: Node3D) -> Node3D:
	_init_floor()
	var root := _load_scene()
	if root == null:
		return null
	root.name = "nicholtown_community_center"
	root.position = PIVOT

	# Ensure -colonly meshes always become StaticBody3D colliders (on both client and server)
	_convert_colonly(root)

	var sv: Variant = w.get("server")
	var is_server := sv is bool and bool(sv)
	if is_server:
		# Strip visual meshes on headless server, keeping only collision bodies
		for mi: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
			mi.get_parent().remove_child(mi)
			mi.queue_free()
		w.add_child(root)
		return root

	var mat := paint()
	for mi: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
		mi.material_override = mat
		var n := mi.name
		if n == "night_glow":
			mi.visible = false
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			mi.visibility_range_end = FAR
			mi.add_to_group("night_only")
		elif n.ends_with("_far"):
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			mi.visibility_range_begin = NEAR
			mi.visibility_range_end = SIGN_FAR if n.begins_with("monument_sign") else FAR
		else:
			mi.visibility_range_end = NEAR
			if n == "site_grounds":
				mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON

	w.add_child(root)

	# Register pooled night light anchors if host world supports _pool_mark
	if w.has_method("_pool_mark"):
		for lt: Dictionary in plan().get("lights", []):
			var wp: Array = lt.world
			w._pool_mark(Vector3(wp[0], wp[1], wp[2]))

	return root


static func register(w: Node3D) -> Node3D:
	return add(w)
